# fast-collatz

- `cuda/` contains the verifier, Python coordinator, correctness tools, and benchmarks.
- Run Make targets from the repository root. Use `make cuda` to build the case-file verifier and `make verify-gpu` to compare a small GPU run against the independent CPU reference.
- Keep the case-file and CUDA stream formats compatible with the Python launcher. Check changes to CUDA rules and cutoff handling against the documented reference hashes.
- The standalone `2^52` reference has hash `4471B1B3` and two cutoff starts, checked with `cuda/verify_cutoffs.py`.

## Distributed work

- `server/` contains the Go lease API and SQL store. Use `make server`, `make worker`, and `make test` from the repository root. Set `COLLATZ_TEST_POSTGRES_DSN` to include the PostgreSQL lifecycle tests.
- Match the CUDA binary's bit count and rules signature to the server run. Each lease covers one full `2^N` window.
- Keep lease bounds as decimal strings in JSON and use exact arithmetic for range checks and cutoff replay. Use the current lease token to authorize completion and preserve idempotent acknowledgements.

## Commits

- Use Conventional Commits for commit messages and squash-merge titles. Write `type(scope): summary`, with an optional scope, for example `fix(cuda): handle empty input`.
- Use `fix:` for patches and `feat:` for minor releases. Mark breaking changes with `!` before the colon or a `BREAKING CHANGE:` footer. Use types such as `docs:`, `refactor:`, and `ci:` for changes that normally do not trigger a release.
