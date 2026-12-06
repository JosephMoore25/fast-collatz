#pragma once
// Stream mode (COLLATZ_STREAM=1): one long-lived process per GPU verifies a stream of
// work units for an external scheduler (hero_run.py) and reports each unit's own result.
//
// stdin, one unit per line:   <unit id> <case> [<case> ...]
//   where each case is the six fields of a case-file line (base k odd value doubleeven
//   evens). EOF: finish every unit, then exit.
// stdout, written only by the committer thread:
//   R maxbits=<N> rules=<rules> threads=<T> setup=<seconds>     once, when ready
//   P <prefixes>                       cumulative prefixes retired, every ~2 s
//   D <id> <hash> <prefixes> <cutoffs> <seconds>
//     then <cutoffs> x 12 bytes: each cutoff start as little-endian u32 lo, mid, hi
//     (ARU_WIDE: x 16 bytes, lo, mid, hi, top; the rules in the R line carry -WIDE, before any -S),
//     sorted. hash is 16 hex digits (the 64-bit hash; its low 8 digits are the original
//     32-bit hash, which journals from older builds hold); prefixes counts the unit's depth-(N-10) prefixes
//     (GPU and CPU), which the scheduler checks against its plan.
//
// The XOR of the unit hashes equals the hash of one run over all the units' cases,
// because the hash is an XOR over candidates and every candidate belongs to one unit.
//
// No barrier and no pipeline drain between units. Each unit is split into subtrees
// (tasks) that the host threads take in order from one queue. Every GPU batch records
// the unit its records came from (ShardBatch::owner) and credits that unit when it
// retires, which may be well after its thread has moved on. At a unit boundary a thread
// only submits its partial batches for the old unit and credits the old unit with its
// host-side work (CPU-fallback leaves); it never waits for the GPU. A unit is complete
// once every task has been run and credited and every batch it owns has retired. It is
// reported once, in addition, every whole-batch spot check queued by then has passed
// (the checker runs jobs in order, so comparing counts is enough). A failed check still
// ends the process with exit code 1, before the unit is reported.

#include <list>

struct StreamUnit {
    u64 id = 0;
    size_t tasks = 0;    // subtrees the unit was split into
    size_t credited = 0; // of which run and credited by their worker
    u64 open_batches = 0;
    Hash hash = 0;
    u64 prefixes = 0;
    u64 spot_seq = 0;    // spot checks queued by the time of its last batch
    std::vector<u32> cutoffs;
    std::chrono::steady_clock::time_point start;
};

static struct StreamState {
    std::mutex mutex;
    std::condition_variable work_ready, commit_ready;
    std::deque<std::pair<Task, StreamUnit*>> queue;
    std::list<StreamUnit> units;          // every unit not yet reported
    std::vector<StreamUnit*> complete;    // waiting for spot checks, then reported
    bool input_done = false, workers_done = false;
} STREAM;

// Under STREAM.mutex.
static void stream_check_complete(StreamUnit* unit) {
    if (unit->credited == unit->tasks && unit->open_batches == 0) {
        STREAM.complete.push_back(unit);
        STREAM.commit_ready.notify_one();
    }
}

static void stream_batch_opened(StreamUnit* unit) {
    std::lock_guard<std::mutex> lock(STREAM.mutex);
    ++unit->open_batches;
}

static void stream_batch_retired(StreamUnit* unit, Hash hash, u64 prefixes, const std::vector<u32>& cutoffs,
                                 u64 queued_checks) {
    std::lock_guard<std::mutex> lock(STREAM.mutex);
    unit->hash ^= hash;
    unit->prefixes += prefixes;
    unit->cutoffs.insert(unit->cutoffs.end(), cutoffs.begin(), cutoffs.end());
    unit->spot_seq = std::max(unit->spot_seq, queued_checks);
    --unit->open_batches;
    stream_check_complete(unit);
}

static std::string stream_rules() {
    char text[256];
    snprintf(text, sizeof(text), "B%u/%u/%u-K%u-M%d-P%u-C%u", ARU_LOOKAHEAD_BITS, ARU_LOOKAHEAD_WIDE_GROUPS,
             ARU_LOOKAHEAD_NARROW_BITS, ARU_JUMP_BITS, ARU_MERGE_EXITS, ARU_PREIMAGE_MOD, CUTOFFPOWER);
    std::string rules = text;
#if ARU_WINDOW_SHIFT
    rules += "-W" + std::to_string(ARU_WINDOW_SHIFT);
#endif
    if (ARU_WIDE) rules += "-WIDE"; // cutoff records are 16 bytes
    // The window start (COLLATZ_START) last: hero_run.py's split_rules takes everything
    // after "-S" as the start.
    if (START != 0) rules += "-S" + u128_hex(START);
    return rules;
}

static int run_stream(u32* d_flat, u32* d_mod9, u32 nthreads, double setup_seconds) {
    using Clock = std::chrono::steady_clock;
    const char* split_env = std::getenv("COLLATZ_SPLITDEPTH");
    StreamState& S = STREAM;
    std::mutex out_mutex;

    auto emit = [&](const StreamUnit& u) {
#if ARU_WIDE
        std::vector<std::array<u32, 4>> starts(u.cutoffs.size() / 4);
        for (size_t i = 0; i < starts.size(); ++i) {
            starts[i] = {u.cutoffs[4 * i], u.cutoffs[4 * i + 1], u.cutoffs[4 * i + 2], u.cutoffs[4 * i + 3]};
        }
        std::sort(starts.begin(), starts.end(), [](const auto& a, const auto& b) {
            return std::tie(a[3], a[2], a[1], a[0]) < std::tie(b[3], b[2], b[1], b[0]);
        });
#else
        std::vector<std::array<u32, 3>> starts(u.cutoffs.size() / 3);
        for (size_t i = 0; i < starts.size(); ++i) {
            starts[i] = {u.cutoffs[3 * i], u.cutoffs[3 * i + 1], u.cutoffs[3 * i + 2]};
        }
        std::sort(starts.begin(), starts.end(), [](const auto& a, const auto& b) {
            return std::tie(a[2], a[1], a[0]) < std::tie(b[2], b[1], b[0]);
        });
#endif
        const double seconds = std::chrono::duration<double>(Clock::now() - u.start).count();
        std::lock_guard<std::mutex> lock(out_mutex);
        fprintf(stdout, "D %" PRIu64 " %016llX %" PRIu64 " %zu %.3f\n", u.id, (unsigned long long)u.hash, u.prefixes,
                starts.size(), seconds);
        for (const auto& s : starts) {
            fwrite(s.data(), sizeof(u32), s.size(), stdout); // little-endian on every CUDA host
        }
        fflush(stdout);
    };

    // Report the complete units whose spot checks have all passed. Under S.mutex.
    auto commit_ready_units = [&](std::unique_lock<std::mutex>& lock) {
        const u64 checked = SPOT_CHECKER.completed.load();
        std::vector<StreamUnit*> ready;
        for (size_t i = 0; i < S.complete.size();) {
            if (S.complete[i]->spot_seq <= checked) {
                ready.push_back(S.complete[i]);
                S.complete[i] = S.complete.back();
                S.complete.pop_back();
            } else {
                ++i;
            }
        }
        if (ready.empty()) return;
        lock.unlock();
        for (StreamUnit* u : ready) emit(*u);
        lock.lock();
        for (StreamUnit* u : ready) {
            S.units.remove_if([u](const StreamUnit& x) { return &x == u; });
        }
    };

    {
        std::lock_guard<std::mutex> lock(out_mutex);
        fprintf(stdout, "R maxbits=%u rules=%s threads=%u setup=%.3f\n", MAXBITS, stream_rules().c_str(),
                nthreads, setup_seconds);
        fflush(stdout);
    }

    std::vector<PrecomputedData> workers(nthreads);
    std::vector<std::vector<u32>> sinks(nthreads);
    std::vector<std::thread> threads;
    for (u32 i = 0; i < nthreads; ++i) {
        workers[i].gen.seed(41439u + i);
        workers[i].prefix_rng.seed(196608u + i);
        workers[i].cutoff_sink = &sinks[i];
        threads.emplace_back([&, i] {
            PrecomputedData& w = workers[i];
            StreamUnit* current = nullptr;
            size_t current_tasks = 0;
            // Leave the current unit: submit its partial batches (they credit it when they
            // retire) and credit it with this worker's host-side work. With wait, also
            // retire everything in flight, so no unit is left waiting on this worker.
            auto leave = [&](bool wait) {
                if (!current) return;
#if ARU_GPU_EXPAND
                submit_expand_batch(&w, d_flat, d_mod9);
#endif
                for (u32 group = 0; group < 16; ++group) {
                    launchkernel(&w, group, d_flat, d_mod9, THREEPOWEROFFSET + group);
                }
                {
                    std::lock_guard<std::mutex> lock(S.mutex);
                    current->hash ^= w.complete_hash;
                    current->prefixes += w.stream_prefixes;
                    current->cutoffs.insert(current->cutoffs.end(), sinks[i].begin(), sinks[i].end());
                    current->credited += current_tasks;
                    stream_check_complete(current);
                }
                w.complete_hash = 0;
                w.stream_prefixes = 0;
                sinks[i].clear();
                current = nullptr;
                current_tasks = 0;
                w.stream_owner = nullptr;
                if (wait) finish_shard_case(&w);
            };
            for (;;) {
                std::unique_lock<std::mutex> lock(S.mutex);
                if (S.queue.empty()) {
                    if (current) { lock.unlock(); leave(true); continue; }
                    if (S.input_done) break;
                    S.work_ready.wait(lock, [&] { return !S.queue.empty() || S.input_done; });
                    continue;
                }
                auto [task, unit] = S.queue.front();
                S.queue.pop_front();
                lock.unlock();
                if (unit != current) {
                    leave(false);
                    current = unit;
                    w.stream_owner = unit;
                }
                w.shard_base = u64(task.base);
                w.shard_depth = task.sigfig;
                search1(task.base, task.sigfig, task.threepower, PrefixValue(task.number),
                        task.doubleeven, task.numevens, &w, d_flat, d_mod9);
                ++current_tasks;
            }
            release_worker(w);
        });
    }

    // Committer: reports units as they become ready, and progress every 2 s.
    std::thread committer([&] {
        auto last_progress = Clock::now() - std::chrono::seconds(10);
        std::unique_lock<std::mutex> lock(S.mutex);
        for (;;) {
            S.commit_ready.wait_for(lock, std::chrono::milliseconds(100));
            commit_ready_units(lock);
            if (Clock::now() - last_progress >= std::chrono::seconds(2)) {
                last_progress = Clock::now();
                std::lock_guard<std::mutex> out(out_mutex);
                fprintf(stdout, "P %" PRIu64 "\n", STREAM_PROGRESS.load());
                fflush(stdout);
            }
            if (S.workers_done && S.complete.empty()) return;
        }
    });

    // Reader (this thread): split each unit into tasks and queue them.
    std::string line;
    size_t line_number = 0;
    int status = EXIT_SUCCESS;
    PrecomputedData collector{};
    while (std::getline(std::cin, line)) {
        ++line_number;
        if (line.find_first_not_of(" \t\r") == std::string::npos) continue;
        std::istringstream input(line);
        std::vector<std::string> fields;
        for (std::string f; input >> f;) fields.push_back(f);
        u64 id = 0;
        bool ok = fields.size() >= 7 && (fields.size() - 1) % 6 == 0;
        if (ok) {
            char* end = nullptr;
            id = strtoull(fields[0].c_str(), &end, 10);
            ok = *end == 0;
        }
        std::vector<Task> tasks;
        collector.tasks = &tasks;
        for (size_t f = 1; ok && f < fields.size(); f += 6) {
            std::string text;
            for (size_t j = f; j < f + 6; ++j) text += fields[j] + " ";
            Task c;
            ok = parse_case(text, c);
            if (!ok) break;
            collector.splitdepth = split_env ? u32(atoi(split_env))
                                             : std::min<u32>(MAXBITSINITIAL, c.sigfig + 8);
            search1(c.base, c.sigfig, c.threepower, PrefixValue(c.number), c.doubleeven, c.numevens,
                    &collector, d_flat, d_mod9);
        }
        if (!ok) {
            fprintf(stderr, "Invalid stream input on line %zu: %s\n", line_number, line.c_str());
            status = EXIT_FAILURE;
            break;
        }
        std::lock_guard<std::mutex> lock(S.mutex);
        S.units.emplace_back();
        StreamUnit* unit = &S.units.back();
        unit->id = id;
        unit->tasks = tasks.size();
        unit->start = Clock::now();
        stream_check_complete(unit); // a unit sieved out above its leaves: hash 0
        for (const Task& t : tasks) S.queue.emplace_back(t, unit);
        S.work_ready.notify_all();
    }
    {
        std::lock_guard<std::mutex> lock(S.mutex);
        S.input_done = true;
    }
    S.work_ready.notify_all();
    for (auto& t : threads) t.join();
    // Every queued spot check must pass before the last units are reported.
    SPOT_CHECKER.finish();
    {
        std::lock_guard<std::mutex> lock(S.mutex);
        S.workers_done = true;
    }
    S.commit_ready.notify_one();
    committer.join();
    {
        std::lock_guard<std::mutex> out(out_mutex);
        fprintf(stdout, "P %" PRIu64 "\n", STREAM_PROGRESS.load());
        fflush(stdout);
    }
    if (!S.units.empty()) {
        fprintf(stderr, "Stream mode: %zu units were not reported\n", S.units.size());
        status = EXIT_FAILURE;
    }
    return status;
}
