# fast-collatz

- `cuda/` contains the verifier, Python coordinator, correctness tools, and benchmarks.
- Run Make targets from the repository root. Use `make cuda` to build the case-file verifier and `make verify-gpu` to compare a small GPU run against the independent CPU reference.
- Keep the case-file and CUDA stream formats compatible with the Python launcher. Check changes to CUDA rules and cutoff handling against the documented reference hashes.
- The standalone `2^52` reference has hash `4471B1B3` and two cutoff starts, checked with `cuda/verify_cutoffs.py`.
