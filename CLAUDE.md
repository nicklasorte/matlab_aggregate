# CLAUDE.md

- This repository is public. Use made-up values only: no real sites, coordinates,
  study inputs, or results.
- Target MATLAB R2025b. Use built-in and toolbox functions first.
- `app` is the first argument of every function. Name files `name_revN.m`.
- Fail with `error()` and an identifier. Never use `pause` or an endless retry.
- Code must give the same result with and without parallel workers, and when several
  servers share one Rev folder.
- Every function in `src/` has a test. Work out expected values by hand first.
- Write in plain language, in the Google developer documentation style.
