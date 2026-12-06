.DEFAULT_GOAL := help

GO ?= go
NVCC ?= nvcc
ARCH ?= sm_120
BITS ?= 28
CUDA_FLAGS ?= -DARU_PRUNED=1 -DARU_LOOKAHEAD_BITS=24
BUILD := $(abspath build)
CUDA_SOURCES := $(wildcard cuda/*.cu cuda/*.cuh cuda/*.hpp)
CUDA_OPTIONS := -std=c++17 -O3 -arch=$(ARCH) -DARU_MAXBITS=$(BITS) $(CUDA_FLAGS)
# Quote input to the shell so flags with spaces or apostrophes hash as supplied.
quote = '$(subst ','"'"',$(1))'
CUDA_KEY := $(word 1,$(shell printf '%s\n' $(call quote,$(NVCC) $(CUDA_OPTIONS)) | sha256sum))
CUDA_BIN := $(BUILD)/cuda/$(CUDA_KEY)/collatz

.PHONY: help server cuda verify-gpu
help:
	@printf '%s\n' 'make server       Build the Go HTTP server' \
		'make cuda         Build the standalone CUDA verifier' \
		'make verify-gpu   Compare a small CUDA run with the independent CPU reference'

server:
	mkdir -p "$(BUILD)"
	cd server && $(GO) build -o "$(BUILD)/collatz-server" ./cmd/collatz-server

cuda: $(CUDA_BIN)
	ln -sfn "cuda/$(CUDA_KEY)/collatz" "$(BUILD)/collatz"

$(CUDA_BIN): $(CUDA_SOURCES) Makefile
	mkdir -p "$(@D)"
	$(NVCC) $(CUDA_OPTIONS) -o "$@" cuda/collatz_cudav7.cu

verify-gpu:
	ARCH="$(ARCH)" NVCC="$(NVCC)" bash cuda/tools/validate_small.sh "$(BUILD)/verify-gpu" 28 24:13:1:81
