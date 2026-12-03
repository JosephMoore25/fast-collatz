The standalone CUDA program collatz_cudav7.cu verifies convergence of the Collatz function up to 2^N for some N.
Set MAXBITS (N) in the source before compiling. Algorithm and paper: https://github.com/vigleik0/collatz

    nvcc -std=c++17 -O3 -arch=sm_120 -maxrregcount=34 -o collatz_cudav7 collatz_cudav7.cu
    echo "3 2 2 9 1 0" | ./collatz_cudav7          # whole range, 1 process
    ./run_parallel.sh 6 cases_tiny ./collatz_cudav7   # same range split over 6 processes

Each input line is one case of the search; cases_tiny splits the whole range into 55 cases.
The combined hash is the XOR of the case hashes, and equals the single-run hash.
A failed CPU spot check stops the program with exit code 1.

Benchmarks (full run, RTX 5070 Ti, CUDA 13.5, 8-core CPU):

| N  | 1 process | 6 processes | Hash     |
|----|-----------|-------------|----------|
| 45 | 7.8 s     | 6.0 s       | 67ADD238 |
| 46 | 12.1 s    | 7.9 s       | 3351AA47 |
| 47 | 20.8 s    | 11.7 s      | 8B8E4CD6 |
| 48 | 37.2 s    | 19.1 s      | DA4CEAAF |
| 49 | 68.8 s    | 32.9 s      | F1C5814E |
| 50 | 126 s     | 61.1 s      | 9B4A1985 |
| 52 | 446 s     | 208 s       | D3DDFAE9 |

![Relative cost per number checked vs N](scaling.svg)

Each extra bit costs ~1.85x the time, less than double, so cost per number falls as N grows (chart: 1.0 = linear).
Estimated 2^60 with 6 processes: roughly 8-15 hours.
With an Nvidia RTX 3060 (1 process) verification up to 2^60 takes about 24 hours.
