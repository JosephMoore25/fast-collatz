The standalone CUDA program collatz_cudav7.cu verifies convergence of the Collatz function up to 2^N for some N.
Set MAXBITS (N) in the source before compiling. Algorithm and paper: https://github.com/vigleik0/collatz

    nvcc -std=c++17 -O3 -arch=sm_120 -maxrregcount=34 -o collatz_cudav7 collatz_cudav7.cu
    echo "3 2 2 9 1 0" | ./collatz_cudav7

Benchmarks (full run, RTX 5070 Ti, CUDA 13.5):

| N  | Time   | Hash     |
|----|--------|----------|
| 45 | 7.8 s  | 67ADD238 |
| 46 | 12.1 s | 3351AA47 |
| 47 | 20.8 s | 8B8E4CD6 |
| 48 | 37.2 s | DA4CEAAF |
| 49 | 68.8 s | F1C5814E |
| 50 | 126 s  | 9B4A1985 |
| 52 | 446 s  | D3DDFAE9 |

Hashes do not depend on block size or on splitting the range into cases.

Estimated 2^60: ~20-26 hours. Runs are currently CPU-bound (~58% of wall time), so GPU utilisation is low.
With an Nvidia RTX 3060 verification up to 2^60 takes about 24 hours.
