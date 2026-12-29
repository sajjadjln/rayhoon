# Pulse 0.2.0 · macOS test notes

Local Apple M1, 8 GiB, macOS 15.6.1. Optimized Swift, C and Rust. Ad-hoc signing. Screenshots use example pins and local system readings.

- **before** records the development executable with synchronous resizing and the installed copy also present in discovery.
- **burst** records the app bundle with delayed shrinking, a 115 ms quiet interval. Results update synchronously. The timer never delays selection or execution. Both short runs captured the panel before the benchmark and sampled hidden CPU for about 15 seconds.
- **release** records the verified mounted disk image. The test allows six seconds to settle before measuring CPU over a minute. It runs without a screenshot.

Each CSV has 10,000 calls across the Swift to Rust boundary, 1,000 programmatic field updates with results and AppKit layout, then 100 full show, focus-check and dismiss cycles. Samples are milliseconds. The 16 queries repeat in a fixed sequence and include empty search, misses, typing prefixes, a calculation and a transposition. The ranking-only loop uses the raw index for all 16. The UI loop includes command handling.

These are burst costs. The main thread does not pause between edits, so a delayed shrink that would run after a real typing pause is outside the edit metric. Window cycles use displayIfNeeded, check the key window and field editor, then hide the window. Neither metric measures hardware input, compositor presentation, or time until the launched app opens. Smoke tests intercept dispatch after checking the chosen bundle. No system-wide keys were synthesized.

The CPU number in the visible line is the system busy fraction at the most recent graph sample. Hidden CPU is process time divided by elapsed time, expressed as percent of one core. Memory uses task physical footprint. The visible reading includes benchmark bookkeeping. The short and minute-long samples cannot substitute for an extended idle test.
