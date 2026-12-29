# Launcher performance check

The [before](optimization-before.csv) and [after](optimization-after.csv) runs used the local Apple Silicon Mac with 150 discovered applications. Both used the same 16-query workload and the same timing code in [Performance.swift](../tests/Performance.swift). Samples in the CSV files are in milliseconds. Each percentile uses the nearest rank.

## Measurements

These are consecutive runs of the two signed executables. The second started after the first finished recording its timed panel cycles. Both panels acquired focus in all 100 cycles. The system CPU sample was 75% during the first run and 38% during the second. The lighter load favors the updated build, so the percentages below describe the observed difference and cannot isolate the effect of the code changes.

| Stage | Before median | After median | Before p95 | After p95 | Reduction at p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 10,000 searches across the Swift/Rust boundary | 3.71 µs | 1.12 µs | 5.71 µs | 3.75 µs | 34% |
| 1,000 edits through layout | 2.05 ms | 1.37 ms | 5.28 ms | 4.17 ms | 21% |
| 100 show, focus and dismiss cycles | 16.34 ms | 9.44 ms | 22.43 ms | 13.57 ms | 39% |

The executable shrank from 2,095,440 to 950,624 bytes, a 55% reduction. The local disk image shrank from 2,123,098 to 1,701,613 bytes.

### Variability

The [earlier baseline](optimization-baseline.csv) recorded 26% system CPU at the visible sample. Its p95 edit and panel times were 3.60 and 14.73 ms. The [updated build under higher load](optimization-load.csv) sampled 84% system CPU and recorded 4.41 and 15.98 ms. The consecutive runs above reduce the time between measurements, but the machine was in use throughout. A single CPU reading describes one sample. These timing improvements are local observations.

The 1,000 edits include setting the field value, refreshing the model and laying out AppKit views. The timed loop runs without typing pauses. The delayed window shrink falls outside that loop. The 100 panel cycles include ordering the window, requesting display, checking key status and field editor availability, and dismissing. The benchmark excludes physical key input, actual compositor presentation and target app startup. System load and window server activity can affect these results.

The benchmark leaves the panel hidden for six seconds before sampling process CPU for about a minute. The two hidden intervals overlapped. Both samplers stopped. Hidden process CPU rose from 0.093% to 0.108% of one core and physical footprint fell from 33.30 to 28.58 MiB. Footprint includes benchmark allocations. Treat these short idle measurements as checks for runaway work.

## Changes

- The panel prepares its field editor before showing, with a fallback after ordering the window. It reuses the existing layout when the size, details, countdown and appearance are unchanged.
- The results table updates retained cells during typing. Changing the section boundaries or switching between a long catalog and filtered results uses a fresh table layout. Each result draws its labels together and keeps an accessible label and an asynchronous icon.
- An unchanged discovery scan skips serialization, preference writes and index reconstruction. A changed scan encodes its cache on the discovery queue. Pins and recents move into a priority prefix in a single pass over the sorted catalog.
- Battery reads run off the main thread with at most one lookup in flight. CPU sampling still stops when the launcher is hidden.
- The optimized build uses Swift whole-module optimization and linker dead-code stripping.

## Shared search engine

The indexed search stores a 64-bit character filter per catalog row, including its alias. A query with missing characters can skip a full comparison. Typo recovery allows one missing character. Collisions only admit extra comparisons. A regression test compares complete results against the unfiltered scorer, including scores, stable ties, aliases, normalized Unicode, numeric suffixes and single edits.

These separate measurements use the same [synthetic benchmark](../../core/examples/search.rs) with each Rust build. The workload repeats 20 queries on numbered titles, with 4,000 calls for the smaller catalogs and 400 for the largest. Output checksums agreed at each size.

| Synthetic entries | Previous search p95 | Optimized search p95 |
| ---: | ---: | ---: |
| 150 | 3.50 µs | 1.38 µs |
| 10,000 | 186.75 µs | 47.46 µs |
| 100,000 | 1.96 ms | 1.11 ms |

## Reproduce

From the repository root, with the Rust toolchain on PATH, run the following. The GUI checks need an uninterrupted desktop session. Let the panel keep keyboard focus until it dismisses itself. The standalone smoke test includes extra checks on reused views and deferred catalog updates. Benchmark mode preserves the original warm-up.

```sh
cargo test --manifest-path core/Cargo.toml --release --locked
cargo run --manifest-path core/Cargo.toml --release --locked --example search
cd macos
bash build.sh
dist/Rayhoon.app/Contents/MacOS/Rayhoon --self-test
dist/Rayhoon.app/Contents/MacOS/Rayhoon --self-test --bench
```

The timing harness writes the latest raw samples to `.build/performance.csv`.
