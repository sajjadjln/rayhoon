# File search in Rayhoon 0.4.0

One local run of the ad-hoc signed release build on an Apple M1 with macOS 15.6.1 and Spotlight enabled. The [raw measurements](files.txt) record sample number, result count, milliseconds to final results and milliseconds to first matches. A value of −1 means the query found no matches.

| Measurement | Samples | Median | p95 | Slowest |
| --- | ---: | ---: | ---: | ---: |
| First matches for nonempty queries | 45 | 56.99 ms | 64.51 ms | 105.86 ms |
| Completed searches including misses | 55 | 115.35 ms | 153.81 ms | 229.62 ms |
| Repeated refinements and backspaces | 100 | 0.52 ms | 0.55 ms | 0.58 ms |

The [benchmark](../tests/FilePerformance.swift) repeats 11 queries five times. Each query waits for completion before starting the next. The first call includes Spotlight startup in this process. The edit test starts with a completed search for `.swi`, then cycles through `.swif`, `.swift`, `.swif` and `.swi`. That small result set fits the cache on this machine. A broader prefix can require a new Spotlight query. The test measures search submission to main-queue delivery, including the 16 ms coalescing interval on cache misses. It excludes AppKit layout, rendering and opening files. Index size, content, system load and warm caches affect latency.

Run from the macos directory with Spotlight available.

```sh
bash build.sh
dist/Rayhoon.app/Contents/MacOS/Rayhoon --file-bench
```

The measured executable has SHA-256 `cc95d6bbe74da1dd61879584470e7c5c23f18cc594f1c32084cd02673021c112`.

The preview uses synthetic filenames. Generate it with `--self-test --preview-files`.

![File results with parent folders and keyboard shortcuts](Files.png)
