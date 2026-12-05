.DEFAULT_GOAL := help

GO ?= go
NVCC ?= nvcc
ARCH ?= sm_120
BITS ?= 28
CUDA_FLAGS ?= -DARU_PRUNED=1 -DARU_LOOKAHEAD_BITS=24
WORKER_CFLAGS ?= $(shell pkg-config --cflags libcurl 2>/dev/null)
WORKER_LIBS ?= $(shell pkg-config --libs libcurl 2>/dev/null)
BUILD := $(abspath build)
CUDA_SOURCES := $(wildcard cuda/*.cu cuda/*.cuh cuda/*.hpp)
CUDA_OPTIONS := -std=c++17 -O3 -arch=$(ARCH) -DARU_MAXBITS=$(BITS) $(CUDA_FLAGS)
# Quote input to the shell so flags with spaces or apostrophes hash as supplied.
quote = '$(subst ','"'"',$(1))'
CUDA_KEY := $(word 1,$(shell printf '%s\n' $(call quote,$(NVCC) $(CUDA_OPTIONS)) | sha256sum))
WORKER_KEY = $(word 1,$(shell printf '%s\n' $(call quote,$(CUDA_KEY) $(CXX) $(CPPFLAGS) $(CXXFLAGS) $(WORKER_CFLAGS) $(WORKER_LIBS)) | sha256sum))
CUDA_BIN := $(BUILD)/cuda/$(CUDA_KEY)/collatz
WORKER_BIN = $(BUILD)/worker/$(WORKER_KEY)/collatz

.PHONY: help server cuda worker test verify-gpu
help:
	@printf '%s\n' 'make server       Build the Go lease API' \
		'make cuda         Build the standalone CUDA verifier' \
		'make worker       Build the CUDA verifier with native worker mode' \
		'make test         Run the Go tests (SQLite, plus PostgreSQL when configured)' \
		'make verify-gpu   Compare a small CUDA run with the independent CPU reference'

server:
	mkdir -p "$(BUILD)"
	cd server && CGO_ENABLED=0 $(GO) build -o "$(BUILD)/collatz-server" ./cmd/collatz-server

cuda: $(CUDA_BIN)
	ln -sfn "cuda/$(CUDA_KEY)/collatz" "$(BUILD)/collatz"

worker: $(WORKER_BIN)
	ln -sfn "worker/$(WORKER_KEY)/collatz" "$(BUILD)/collatz-worker"

$(CUDA_BIN): $(CUDA_SOURCES) Makefile
	mkdir -p "$(@D)"
	$(NVCC) $(CUDA_OPTIONS) -o "$@" cuda/collatz_cudav7.cu

$(BUILD)/worker/%/worker.o: cuda/worker.cpp cuda/worker.hpp Makefile
	@test -n "$(strip $(WORKER_LIBS))" || { printf '%s\n' 'Install the libcurl development files or set WORKER_LIBS.' >&2; exit 1; }
	mkdir -p "$(@D)"
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(WORKER_CFLAGS) -std=c++20 -O2 -pthread -c -o "$@" $<

$(BUILD)/worker/%/collatz: $(BUILD)/worker/%/worker.o $(CUDA_SOURCES) Makefile
	$(NVCC) $(CUDA_OPTIONS) -DARU_DISTRIBUTED_WORKER -Xcompiler=-pthread \
		-o "$@" cuda/collatz_cudav7.cu "$<" $(WORKER_LIBS)

test:
	cd server && $(GO) test ./...

verify-gpu:
	ARCH="$(ARCH)" NVCC="$(NVCC)" bash cuda/tools/validate_small.sh "$(BUILD)/verify-gpu" 28 24:13:1:81
