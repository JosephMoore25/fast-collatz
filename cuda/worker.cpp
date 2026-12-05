#include "worker.hpp"

#include <curl/curl.h>
#include <nlohmann/json.hpp>

#include <algorithm>
#include <atomic>
#include <cerrno>
#include <chrono>
#include <condition_variable>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <sstream>
#include <stdexcept>
#include <string_view>
#include <thread>
#include <vector>

#include <fcntl.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>

extern char** environ;

namespace {

using Json = nlohmann::json;
using Clock = std::chrono::steady_clock;
using namespace std::chrono_literals;
using U128 = __uint128_t;
volatile std::sig_atomic_t stopping = 0;

void interrupt(int signal) { stopping = signal; }

void pause(std::chrono::milliseconds duration) {
    const auto until = Clock::now() + duration;
    while (!stopping && Clock::now() < until)
        std::this_thread::sleep_for(std::min(100ms, std::chrono::ceil<std::chrono::milliseconds>(until - Clock::now())));
}

struct Response {
    long status = 0;
    std::string body;

    bool retryable() const { return status == 0 || status == 408 || status == 429 || status >= 500; }
    Json json() const {
        if (status != 200)
            throw std::runtime_error("lease API returned HTTP " + std::to_string(status) + ": " + body);
        return Json::parse(body);
    }
};

size_t receive(char* data, size_t size, size_t count, void* destination) {
    auto& body = *static_cast<std::string*>(destination);
    const size_t length = size * count;
    if (length > 65536 - body.size()) return 0;
    body.append(data, length);
    return length;
}

class HTTP {
public:
    HTTP(std::string base, const std::string& token) : base_(std::move(base)) {
        if (!handle_) throw std::runtime_error("cannot create HTTP client");
        add_header("Authorization: Bearer " + token);
        add_header("Content-Type: application/json");
        curl_easy_setopt(handle_.get(), CURLOPT_HTTPHEADER, headers_.get());
        curl_easy_setopt(handle_.get(), CURLOPT_PROTOCOLS_STR, "http,https");
        curl_easy_setopt(handle_.get(), CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(handle_.get(), CURLOPT_CONNECTTIMEOUT_MS, 2000L);
        curl_easy_setopt(handle_.get(), CURLOPT_WRITEFUNCTION, receive);
    }

    Response send(const char* method, const std::string& route, const Json& data,
                  std::chrono::milliseconds timeout = 8000ms) {
        Response response;
        const auto url = base_ + route;
        const auto request = data.dump();
        curl_easy_setopt(handle_.get(), CURLOPT_URL, url.c_str());
        curl_easy_setopt(handle_.get(), CURLOPT_CUSTOMREQUEST, method);
        curl_easy_setopt(handle_.get(), CURLOPT_POSTFIELDS, request.c_str());
        curl_easy_setopt(handle_.get(), CURLOPT_POSTFIELDSIZE, static_cast<long>(request.size()));
        curl_easy_setopt(handle_.get(), CURLOPT_TIMEOUT_MS, static_cast<long>(timeout.count()));
        curl_easy_setopt(handle_.get(), CURLOPT_WRITEDATA, &response.body);
        const auto rc = curl_easy_perform(handle_.get());
        if (rc == CURLE_OK)
            curl_easy_getinfo(handle_.get(), CURLINFO_RESPONSE_CODE, &response.status);
        else
            response.body = curl_easy_strerror(rc);
        return response;
    }

private:
    void add_header(const std::string& text) {
        auto* list = curl_slist_append(headers_.get(), text.c_str());
        if (!list) throw std::runtime_error("cannot allocate HTTP headers");
        headers_.release();
        headers_.reset(list);
    }

    std::string base_;
    std::unique_ptr<curl_slist, decltype(&curl_slist_free_all)> headers_{nullptr, curl_slist_free_all};
    std::unique_ptr<CURL, decltype(&curl_easy_cleanup)> handle_{curl_easy_init(), curl_easy_cleanup};
};

std::chrono::milliseconds ttl_of(const Json& payload) {
    const auto ttl = payload.at("ttl_ms").get<long>();
    if (ttl < 3000 || ttl > 86400000) throw std::runtime_error("invalid lease duration");
    return std::chrono::milliseconds(ttl);
}

class Heartbeat {
public:
    Heartbeat(const std::string& server, const std::string& bearer, std::string route,
              Clock::time_point issued, std::chrono::milliseconds ttl)
        : client_(server, bearer), route_(std::move(route)),
          thread_([this, issued, ttl] { renew(issued, ttl); }) {}

    ~Heartbeat() {
        {
            std::lock_guard lock(mutex_);
            finished_ = true;
        }
        wake_.notify_one();
        thread_.join();
    }

    bool lost() const { return lost_; }

private:
    void renew(Clock::time_point issued, std::chrono::milliseconds ttl) {
        try {
            auto deadline = issued + ttl;
            auto next = issued + ttl / 3;
            for (;;) {
                {
                    std::unique_lock lock(mutex_);
                    if (wake_.wait_until(lock, next, [this] { return finished_; })) return;
                }
                const auto sent = Clock::now();
                const auto remaining = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - sent);
                if (remaining <= 0ms) break;
                const auto response = client_.send("POST", route_ + "/renew", Json::object(),
                                                   std::min(remaining, 2000ms));
                if (response.status == 410) break;
                if (response.retryable()) {
                    next = std::min(deadline, Clock::now() + 250ms);
                    continue;
                }
                ttl = ttl_of(response.json());
                deadline = sent + ttl;
                next = sent + ttl / 3;
            }
        } catch (const std::exception& error) {
            std::fprintf(stderr, "Lease renewal failed: %s\n", error.what());
        }
        lost_ = true;
    }

    HTTP client_;
    std::string route_;
    std::mutex mutex_;
    std::condition_variable wake_;
    bool finished_ = false;
    std::atomic<bool> lost_{false};
    std::thread thread_;
};

U128 decimal(const std::string& text) {
    if (text.empty() || (text.size() > 1 && text.front() == '0'))
        throw std::runtime_error("invalid lease endpoint");
    U128 value = 0;
    for (char digit : text) {
        if (digit < '0' || digit > '9' || value > (~U128(0) - (digit - '0')) / 10)
            throw std::runtime_error("invalid lease endpoint");
        value = 10 * value + (digit - '0');
    }
    return value;
}

std::string hex(U128 value) {
    const char digits[] = "0123456789ABCDEF";
    std::string text;
    do {
        text.push_back(digits[value & 15]);
        value >>= 4;
    } while (value != 0);
    std::reverse(text.begin(), text.end());
    return text;
}

bool hex_digits(const std::string& text, size_t length) {
    return text.size() == length && text.find_first_not_of("0123456789abcdefABCDEF") == std::string::npos;
}

void check_call(int error, const char* operation) {
    if (error != 0) throw std::runtime_error(std::string(operation) + ": " + std::strerror(error));
}

using File = std::unique_ptr<FILE, decltype(&std::fclose)>;

File temporary_file() {
    File file(std::tmpfile(), std::fclose);
    if (!file || fcntl(fileno(file.get()), F_SETFD, FD_CLOEXEC) == -1)
        check_call(errno, "prepare CUDA stream file");
    return file;
}

class SpawnActions {
public:
    SpawnActions() { check_call(posix_spawn_file_actions_init(&actions), "initialize CUDA subprocess"); }
    ~SpawnActions() { posix_spawn_file_actions_destroy(&actions); }
    posix_spawn_file_actions_t actions;
};

class Compute {
public:
    explicit Compute(const std::string& start) {
        File input = temporary_file();
        if (std::fputs("1 3 2 2 9 1 0\n", input.get()) == EOF || std::fflush(input.get()) != 0 ||
            std::fseek(input.get(), 0, SEEK_SET) != 0)
            check_call(errno, "write CUDA stream input");
        SpawnActions spawn;
        check_call(posix_spawn_file_actions_adddup2(&spawn.actions, fileno(input.get()), STDIN_FILENO), "redirect CUDA stdin");
        check_call(posix_spawn_file_actions_adddup2(&spawn.actions, fileno(output_.get()), STDOUT_FILENO), "redirect CUDA stdout");

        std::string start_env = "COLLATZ_START=" + start;
        char stream_env[] = "COLLATZ_STREAM=1";
        std::vector<char*> environment;
        for (char** entry = environ; *entry; ++entry) {
            const std::string_view variable(*entry);
            if (!variable.starts_with("COLLATZ_") || variable.starts_with("COLLATZ_THREADS="))
                environment.push_back(*entry);
        }
        environment.insert(environment.end(), {start_env.data(), stream_env, nullptr});
        char name[] = "collatz";
        char* arguments[] = {name, nullptr};
        check_call(posix_spawn(&pid_, "/proc/self/exe", &spawn.actions, nullptr, arguments, environment.data()),
                   "start CUDA computation");
    }

    ~Compute() {
        if (pid_ > 0) {
            kill(pid_, SIGKILL);
            while (waitpid(pid_, nullptr, 0) == -1 && errno == EINTR) {}
        }
    }

    bool done() {
        int status;
        const auto waited = waitpid(pid_, &status, WNOHANG);
        if (waited == 0 || (waited == -1 && errno == EINTR)) return false;
        if (waited == -1) check_call(errno, "wait for CUDA computation");
        pid_ = -1;
        if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
            throw std::runtime_error("CUDA computation exited unsuccessfully");
        return true;
    }

    Json result(unsigned bits, const std::string& rules) {
        if (std::fseek(output_.get(), 0, SEEK_SET) != 0) check_call(errno, "read CUDA stream output");
        char line[512];
        const std::string identity = "R maxbits=" + std::to_string(bits) + " rules=" + rules + " ";
        if (!std::fgets(line, sizeof(line), output_.get()) || !std::string_view(line).starts_with(identity))
            throw std::runtime_error("CUDA stream did not report the expected build and start");
        Json result;
        while (std::fgets(line, sizeof(line), output_.get())) {
            std::string_view record(line);
            if (!record.ends_with('\n')) throw std::runtime_error("truncated CUDA stream record");
            if (record.starts_with("P ")) continue;
            if (!record.starts_with("D ") || !result.is_null())
                throw std::runtime_error("unexpected CUDA stream record");
            std::istringstream fields(line + 2);
            std::string id, hash, extra;
            uint64_t prefixes, count;
            double seconds;
            if (!(fields >> id >> hash >> prefixes >> count >> seconds) || fields >> extra ||
                id != "1" || !hex_digits(hash, 8) || count > 65536)
                throw std::runtime_error("invalid CUDA completion record");
            Json cutoffs = Json::array();
            for (uint64_t index = 0; index < count; ++index) {
                unsigned char packed[12];
                if (std::fread(packed, 1, sizeof(packed), output_.get()) != sizeof(packed))
                    throw std::runtime_error("truncated CUDA cutoff record");
                U128 start = 0;
                for (int byte = 11; byte >= 0; --byte) start = (start << 8) | packed[byte];
                cutoffs.push_back(hex(start));
            }
            result = {{"hash", hash}, {"cutoffs", std::move(cutoffs)}};
        }
        if (std::ferror(output_.get()) || result.is_null())
            throw std::runtime_error("CUDA computation did not emit one complete result");
        return result;
    }

private:
    File output_ = temporary_file();
    pid_t pid_ = -1;
};

void do_work(HTTP& http, const std::string& server, const std::string& bearer,
             const Json& grant, Clock::time_point issued, unsigned bits, const std::string& rules) {
    const auto token = grant.at("token").get<std::string>();
    const auto start = grant.at("start").get<std::string>();
    const auto end = grant.at("end").get<std::string>();
    const auto lower = decimal(start), upper = decimal(end);
    if (!hex_digits(token, 48) || upper <= lower || upper - lower != (U128(1) << bits) ||
        lower % (U128(1) << (bits - 10)) != 0 || upper >= (U128(1) << 86) || upper >= (U128(1) << (bits + 18)))
        throw std::runtime_error("server returned an invalid lease");
    const std::string route = "/v1/leases/" + token;
    Heartbeat heartbeat(server, bearer, route, issued, ttl_of(grant));
    std::fprintf(stderr, "Acquired [%s, %s)\n", start.c_str(), end.c_str());
    Compute compute(start);
    while (!stopping && !heartbeat.lost() && !compute.done()) pause(100ms);
    if (stopping) return;
    if (heartbeat.lost()) {
        std::fprintf(stderr, "Lease lost for [%s, %s)\n", start.c_str(), end.c_str());
        return;
    }
    const auto output = compute.result(bits, rules + (lower ? "-S" + hex(lower) : ""));
    // An acknowledgement may have committed even if its response was lost. Retry with the same token.
    auto delay = 250ms;
    const auto retry_until = Clock::now() + 30s;
    while (!stopping) {
        const auto response = http.send("PUT", route + "/result", output);
        if (response.status == 410) {
            std::fprintf(stderr, "Lease expired before completing [%s, %s)\n", start.c_str(), end.c_str());
            return;
        }
        if (!response.retryable()) {
            if (response.json().at("state") != "completed") throw std::runtime_error("invalid acknowledgement");
            std::fprintf(stderr, "Completed [%s, %s) hash=%s cutoffs=%zu\n", start.c_str(), end.c_str(),
                         output.at("hash").get<std::string>().c_str(), output.at("cutoffs").size());
            return;
        }
        if (heartbeat.lost() && Clock::now() >= retry_until)
            throw std::runtime_error("could not confirm the completion before losing the lease");
        pause(delay);
        delay = std::min(delay * 2, 4000ms);
    }
}

} // namespace

int run_distributed_worker(int argc, char** argv, unsigned bits, const std::string& rules) {
    try {
        std::string server, worker;
        for (int arg = 0; arg < argc; arg += 2) {
            const std::string_view flag(argv[arg]);
            if (arg + 1 == argc) throw std::runtime_error("missing value for " + std::string(flag));
            if (flag == "--server" && server.empty()) server = argv[arg + 1];
            else if (flag == "--worker-id" && worker.empty()) worker = argv[arg + 1];
            else throw std::runtime_error("unexpected worker argument: " + std::string(flag));
        }
        const char* token = std::getenv("COLLATZ_TOKEN");
        if (!(server.starts_with("http://") || server.starts_with("https://")) ||
            worker.empty() || !token || !*token || std::strpbrk(token, " \t\r\n"))
            throw std::runtime_error("usage: COLLATZ_TOKEN=... collatz worker --server URL --worker-id ID");
        while (server.ends_with('/')) server.pop_back();
        if (bits < 12 || bits > 72) throw std::runtime_error("worker bits must be between 12 and 72");
        if (curl_global_init(CURL_GLOBAL_DEFAULT) != CURLE_OK)
            throw std::runtime_error("cannot initialize libcurl");
        struct Cleanup { ~Cleanup() { curl_global_cleanup(); } } cleanup;
        std::signal(SIGINT, interrupt);
        std::signal(SIGTERM, interrupt);

        const std::string bearer(token);
        HTTP http(server, bearer);
        const Json identity = {{"worker_id", worker}, {"bits", bits}, {"rules", rules}};
        auto delay = 250ms;
        while (!stopping) {
            const auto issued = Clock::now();
            const auto response = http.send("POST", "/v1/leases", identity);
            if (response.retryable()) {
                pause(delay);
                delay = std::min(delay * 2, 4000ms);
                continue;
            }
            delay = 250ms;
            const auto grant = response.json();
            const auto state = grant.at("state").get<std::string>();
            if (state == "finished") {
                std::fprintf(stderr, "Run complete\n");
                return EXIT_SUCCESS;
            }
            if (state == "wait") {
                pause(std::chrono::milliseconds(std::clamp(grant.at("retry_ms").get<long>(), 100L, 10000L)));
            } else if (state == "leased" && !stopping) {
                do_work(http, server, bearer, grant, issued, bits, rules);
            } else if (!stopping) {
                throw std::runtime_error("invalid lease response");
            }
        }
        return 128 + stopping;
    } catch (const std::exception& error) {
        std::fprintf(stderr, "Distributed worker: %s\n", error.what());
        return EXIT_FAILURE;
    }
}
