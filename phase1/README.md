# Rayhoon Phase 1 · Decision review

**Recommendation — continue validation, hold full development.** Use a single resident Rust process with a retained window, native activation and hotkey adapters, immutable in-memory catalog, bounded top-32 scan, and host-rendered recipes. Keep GPUI as the shared-view candidate and AppKit as the Mac fallback. Keep a native Windows reference. Defer executable packages and a prefix index. No production launcher was started.

This is a local engineering run against [the plan](../PLAN.md), not a two-platform acceptance test. [Raw observations](results/) and [distribution summary](results/stats.txt) include failures.

## A · Keep the window

| macOS candidate | Retained p50 / p95 ms | Rebuilt p50 / p95 ms | Focus observed after correction |
|---|---:|---:|---:|
| AppKit | 10.23 / 12.53 | 17.14 / 22.03 | 120/120 |
| GPUI 0.2.2 with AppKit restoration | 6.77 / 10.78 | 18.39 / 22.16 | 120/120 |

Each mode had 60 programmatic shows, alternating pairs over three blocks, with one editable field and seven fixed rows. AppKit waited for the key panel after display with a 10 ms event pump. GPUI polled active window and logical field focus every 2 ms after requesting activation. AppKit ordered out a panel for about 10 ms, GPUI hid the app for about 60 ms. These are different boundaries. Compare modes **within** a toolkit. Neither measures physical input, a committed first character, or compositor presentation. The 50 ms gate remains open.

The initial AppKit harness pumped a run loop without dispatching application events. GPUI sampled the next-frame callback before confirmed focus. Both logged 0/120 focused shows. The revised tests added event dispatch or explicit native restoration and a wait up to 100 ms. Changes were bundled, so the first logs cannot isolate toolkit defects. See [initial sources](initial/). GPUI compiled with runtime shaders because Xcode lacked the separate Metal compiler. The GPUI input adapts Zed's Apache-2.0 example. The [Win32 reference](win.cpp) is uncompiled here. No Windows measurements are inferred.

## B · Keep the scan, improve typo recovery

Both matchers share normalized strings, aliases, title, prefix and initial tiers, a bounded heap and stable ID ties. Method 0 checks subsequences, method 1 uses nucleo-matcher 0.3.1 for the fuzzy tier. Timing covers normalization through sorted top 32 on one thread, excluding a worker queue and paint. Seed 47 changes method order. Per candidate there are 10,008 edits at 10k and 432 each at 1k and 100k. The same 24 queries repeat. No learning or index.

The first all-Unicode run (b.csv) gave nucleo 9.61 ms p95 at 10k. Selecting its ASCII path where possible (mixed.csv) lowered that to 4.27 ms against 0.75 ms simple. Both runs overlapped compilation. The fixture used 2,664,575 requested heap bytes at 10k and 27,254,914 at 100k, excluding matcher setup and process overhead. Up to seven counted allocator calls per query. These counts do not measure footprint.

After compilation, the [repeat run](results/recheck.csv) started on AC with a short overlap with the end of the GPUI cycles. This is the preferred local comparison. Nucleo's 10k p95 interval spans the 2 ms target. The simpler scan has substantially more headroom.

| Entries | Simple p50 / p95 / p99 ms | Nucleo p50 / p95 / p99 ms |
|---|---:|---:|
| 1,000 | 0.031 / 0.062 / 0.227 | 0.122 / 0.354 / 0.650 |
| 10,000 | 0.204 / 0.355 / 0.757 | 0.980 / 2.040 / 4.305 |
| 100,000 | 1.654 / 1.877 / 1.994 | 8.549 / 10.369 / 10.549 |

The small set gave 20/22 top-one, 21/22 top-three and 0.932 reciprocal rank for both, excluding two unlabeled probes. A separate [500-case generated check](results/validation.log) used distinct command IDs. Both ranked 400/500 first, including 100/100 aliases, and missed all 100 extra-letter cases. MRR was 0.80. Numeric IDs make clean examples easy. This fixed synthetic mix cannot establish the 95% human relevance goal. Test bounded typo recovery on weak results against independently labeled multilingual queries before adoption.

## C · Ship recipes first

The recipe runs in the host. JS and Wasm both use fresh Node child processes, with the Wasm predicate compiled from Rust and invoked per item by JS. This measures a common Node transport, not independent deployable engines. Cold includes fork. Warm reuses that child. Large filters 100,000 rows and transfers 14,286 matches. Timing ends at seven host-side titles, before paint. Recipe cold means first call in the block. Each cell has 36 observations. Raw RSS is a child snapshot before serialization, not incremental physical footprint. Blank recipe RSS means no child.

[Post-build repeat](results/workers.csv) follows. The initial c.csv run during compilation measured JS and Wasm cold p95 of 78.69 and 95.32 ms. No runtime winner follows from these noisy measurements.

| Path | Cold p95 ms | Warm p95 ms | Large p95 ms | Median warm child RSS MiB |
|---|---:|---:|---:|---:|
| Recipe | 0.011 | 0.004 | 0.350 | — |
| JS | 33.06 | 0.214 | 8.07 | 37.41 |
| Wasm | 33.45 | 0.171 | 8.86 | 41.50 |

Both workers passed the local broker checks for malformed requests, denial, revocation during a mock call, cancellation, allowed completion, forced termination of spinning work and exit. [Integrity test](integrity.cjs) rejected mutated bytes and reloaded local bytes against an in-memory digest. The Wasm fixture imports nothing. Node still has ambient permissions. These tests do not enforce package isolation, authenticate publishers, bundle a runtime, test author onboarding or establish the 40 MiB budget. Require independent containment review before code packages.

## D · Validate and acquire before publishing

[AppKit settings probe](native.swift) recorded 150 atomic JSON replacements during field-editor insertion, with directory notifications, a 20 ms coalescing delay, reload, hotkey acquisition, theme, font size, rows, width and display. From completed write to display, p50 was 31.02 ms, p95 33.58 ms and p99 38.99 ms. All 150 retained focus and expected text. Every edit exercised malformed JSON, writing to a directory, and an occupied Carbon binding. All 450 checks completed with previous settings and registration handle preserved.

Use temporary preview snapshots and acquire replacement bindings before releasing old ones. The probe simulates an external writer in-process, synchronously waits for a directory signal, and keeps a fixed selection index. It does not prove asynchronous responsiveness, real shortcut delivery, live selection movement, next-frame preview or IME safety. The malformed input enters the validator directly.

## Conditions and remaining decisions

Apple M1, 8 GiB, macOS 15.6.1 build 24G90, 2560×1600 Retina, Metal 3. Rust 1.101.0 release, Swift -O, Node 18.13.0. Local builds without release signing. Battery was at 3–5% with transitions between AC and battery. Compilation overlapped early tests. Three blocks per experiment share a process and are not independent sessions. Summary columns after group keys are count, p50, p95, p99 when n ≥ 100, maximum in ms, then a 95% percentile bootstrap interval for p95 (300 resamples, seed 47). Repeated queries and system load limit inference.

Before committing, repeat on Windows 11 x64 and stable-power Macs with matched presentation traces, real shortcut and first-key replay, IME, screen readers, mixed displays, full screen, sleep, 1 s/1 min/30 min hidden, and idle CPU, memory and growth checks. Include startup, populated and blank profiles, 100 dormant manifests, long-cycle checks and the planned user study. Retain GPUI only if those gates pass. Fall back per platform after a bounded fix. Repeat relevance with curated tasks and cold/learned splits. Keep full development paused for review.

## Reproduction

Run in this directory. The local Rust installation uses env.sh. Elsewhere use a normal Rust installation with wasm32-unknown-unknown. Use separate output files to preserve the measured runs. GUI probes briefly change foreground focus and register Control–Option–Command–Y, plus T for settings swaps. Run one at a time. Both accept manual as an argument for interactive inspection.

```sh
source env.sh
mkdir -p rerun
cargo build --locked --release --bin phase1
target/release/phase1 >rerun/recheck.csv
target/release/phase1 validate >rerun/validation.log
rustc -O --crate-type cdylib --target wasm32-unknown-unknown filter.rs
node workers.cjs >rerun/workers.csv
node integrity.cjs
swiftc -O native.swift -o mac.bin
./mac.bin >rerun/native.csv
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer cargo build --locked --release --features gpui --bin panel
target/release/panel >rerun/gpui.csv
python3 summarize.py rerun
```

On Windows use the MSVC command in win.cpp and run win.exe. Build the Rust binaries with Cargo. GPUI's global shortcut bridge and the settings probe are Mac-only. The Windows GPUI build, activation semantics and Windows settings adapter remain unverified. Run python3 summarize.py without arguments for the archived data.
