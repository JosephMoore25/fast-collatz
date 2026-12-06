# Model check of the 128-bit arithmetic (2026-12-06)

The summary, findings and the "not covered" list are in section 10 of
`CERTIFICATES_AND_STORAGE.md` ("Bit-precise model check"). The full per-query table (885
z3 results) is `results/full_table.md`; raw logs are in `logs/` (`summary.txt`,
`versions.txt`, `diff_solver.log` with the n = 2^120 + 12345 counterexample,
`seed_bound_table.txt`, `guard_reachability.txt`). `run_all.sh` re-runs everything.
