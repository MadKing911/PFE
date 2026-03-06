# Update Notes (Crash Stability)

This file explains, in plain English, what was changed to reduce crashes during very large imports/analyze runs (for example 9,000+ files).

## What was fixed first (highest impact)

1. Backend reference caching
- Problem: For many batches, the server was repeatedly rebuilding reference data from the database.
- Risk: High CPU/memory pressure during long runs, which can lead to freezes or crashes.
- Fix: Added in-memory caching for reference data and duplicate-hash lookups, with automatic refresh when new reference files are inserted.
- Result: Much less repeated heavy work per batch.

2. Batched processing on frontend requests
- Problem: Sending too many files in one request can overload the app/server.
- Fix: Analyze/import now run in controlled batches.
- Current setting: `50` files per batch for both analysis and reference import.
- Result: Lower peak load and better stability across machines.

3. Batch progress feedback in UI
- Problem: Large operations looked stuck, and users thought app was frozen.
- Fix: Added progress text like `Analyzing batch X/Y` and `Importing batch X/Y`.
- Result: Better visibility during long operations.

## Additional stability cleanup

4. Reduced terminal logging noise
- Removed noisy debug logs during file transfer and response handling.
- Result: Cleaner terminal output and slightly less runtime overhead.

5. Kept full mismatch details (as requested)
- You asked to keep full mismatch detail output instead of truncating it.
- Current behavior: all mismatch details are returned as before.

## Important note

- The app is now more stable for large workloads, but very large full-detail result payloads can still be heavy on weaker machines.
- If needed later, we can add an optional "summary mode" (without removing full mode) for extreme volumes.
