# Rayhoon · Desktop launcher research

**Review draft · 28 December 2026** · [Implementation plan and validation protocol](PLAN.md)

## Decision in brief

Build the fastest useful loop first. Press a shortcut, type two letters, recognize the intended action and execute it without losing a keystroke. A fast frame showing the wrong target is a failure. The success measure is elapsed time to the correct action, including corrections.

Recommend a **Rust core, provisionally GPUI, narrow AppKit and Win32 adapters, and a host-rendered extension protocol**. Keep the resident launcher useful even if every optional worker is unavailable. Test GPUI against small native controls before investing in a design system. Offer portable, data-only commands first. Evaluate a restricted JavaScript worker for TypeScript authors against a WebAssembly worker before promising a runtime.

Only research and planning are complete. No new launcher, prototype, toolchain installation or comparative speed claim. Published observations, local measurements and proposed targets are distinguished below.

## What Raycast actually does

### Interaction model

- [Root Search](https://manual.raycast.com/search-bar) unifies apps, commands and other objects. Empty input provides favorites and recent context. Fuzzy matching accommodates abbreviations, and query-specific frequency and recency influence future selection. Resetting ranking per command is a valuable recovery path. Measure ambiguity and learned shortcuts separately.
- [Aliases and global shortcuts](https://manual.raycast.com/command-aliases-and-hotkeys) turn discoveries into repeatable muscle memory. The searchable [Action Panel](https://manual.raycast.com/action-panel) turns each result into a set of verbs. A quick default action and accessible secondary actions are more useful than adding every verb to the root.
- [Quickstart](https://manual.raycast.com/quickstart) shows the breadth of the product, from files, windows and snippets to AI. [Themes](https://manual.raycast.com/themes) expose visual choices. The hard design problem is keeping this breadth out of the way of the person launching one app.
- A practical benchmark suite should include opening Calendar against Calculator, opening the same app by alias, revealing a file instead of opening it, changing a shortcut, and acting on a result while another provider responds. Count errors and extra keys as well as time.

### Distinguish two generations

Raycast’s [engineering deep dive](https://www.raycast.com/blog/a-technical-deep-dive-into-the-new-raycast) describes the transition from native macOS v1 to a v2 architecture, described as beta in that article. It is not safe to infer a particular installed build’s behavior from this account.

| Layer | Documented approach | Lesson for Rayhoon |
|---|---|---|
| Host | Swift/AppKit and C#/.NET WPF own native windows, shortcuts and integration | Treat activation, dismissal and focus as platform features with separate tests |
| Views | Shared React and TypeScript in system WebViews, independent window entry points | Share interaction rules. Test reopening after long periods hidden, font fallback and compositor throttling |
| Services | Long-lived Node backend, typed messaging across processes, Rust for selected shared work | Version the protocol. Keep keystrokes and local ranking in one process |
| Files | v1 used Spotlight. v2 describes a separate Rust indexer for integrated results | System search saves maintenance and storage but has coverage gaps. Measure misses before owning an index |
| Memory | Vendor reports roughly 200–300 MB for v1 and 350–450 MB for v2 after some use | Different workloads and accounting prevent direct comparison. The article identifies WebContent and Node as major costs |

The engineering rationale for web UI is credible. It buys fast iteration, rich text and shared product development. A launcher focused on short interactions has less need for rich documents. That difference makes a compact renderer and deferred runtimes worth testing. A larger suite with chat, notes and collaboration could reverse the decision.

### Extensions and distribution

Raycast’s [API architecture](https://www.raycast.com/blog/how-raycast-api-extensions-work), [developer guide](https://developers.raycast.com/) and [manifest reference](https://developers.raycast.com/information/manifest) separate developer ergonomics from window ownership. Authors use familiar TypeScript, React and Node tooling. Manifests describe platforms, commands, preferences and execution modes including views, headless actions and menu bar commands. Reconciliation and RPC let authors express interfaces without implementing desktop windows. The [public repository](https://github.com/raycast/extensions) supplies examples and a shared contribution channel. The [FAQ](https://developers.raycast.com/misc/faq) distinguishes simple scripts from rich extensions.

Raycast’s [security documentation](https://developers.raycast.com/information/security) describes review, automated checks, a managed Node child and per-extension V8 isolates. It explicitly describes unrestricted Node file and network policies in that model. Worker isolation and restricting access to the host API address different risks from limiting ambient OS access. This documentation describes a particular runtime model, not an audit of every current release.

**Opportunity** — make the permission grant, activity history, startup cost, source and uninstall controls visible together. A user should be able to install a theme or search shortcut without granting execution rights. A developer should be able to publish outside a central store. The cost is that packages expecting arbitrary Node modules or shell access will require adaptation. Do not promise binary or source compatibility.

### Local evidence

An existing installation made downloading unnecessary. REA performed a bounded, read-only desktop bundle inventory of Raycast.app (420 entries examined within the reported view). Bundle metadata reported 1.104.39 on Apple Silicon, macOS 15.6.1. Static markers cannot establish active runtimes. No code extraction, private database access, keystroke capture or interaction with user workflows was involved.

A separate process-counter observation sampled the existing main executable 31 times at roughly one-second intervals. Process age began at 17 days 07:41:46. Elapsed span was 30 seconds. Cumulative CPU time increased from 207.18 to 207.19 seconds, approximately **0.033% of one core** at the displayed precision. Main-process RSS varied from **16.13 to 18.14 MiB**. Reproduction on macOS uses ps with the identified PID and fields etime,rss,time,comm. The following raw RSS values are in KiB, in time order.

    18576 18576 17440 17264 16512 16528 16528 16720 16720 16720
    16720 16720 16720 16720 16912 17552 17552 17552 17552 17552
    17552 17552 17552 17552 17408 17408 17408 17408 17408 17408 17408

This is a low-activity spot check. Window state, user activity, compression, helpers, GPU use and cache state were uncontrolled. CPU resolution is coarse relative to the delta. RSS excludes nonresident pages. **Do not compare this number to the vendor totals or use it as an idle budget.** No Windows measurement or end-to-end timing was taken.

## Competitive landscape

| Reference | What matters | Product decision |
|---|---|---|
| [Alfred workflows](https://www.alfredapp.com/help/workflows/) | Connect triggers, filters and actions, with setup on import | Make small reusable recipes exportable early. Defer a visual graph editor |
| [PowerToys Command Palette](https://learn.microsoft.com/en-us/windows/powertoys/command-palette/extensibility-overview) | Extensions run in separate processes and use COM | Compare real Windows activation and failure recovery. Avoid requiring COM for portable packages |
| [Gauntlet](https://github.com/project-gauntlet/gauntlet) | Rust, Iced and React-style plugins with Deno permissions | A close precedent. Benchmark a familiar JS authoring path and make permissions explicit. Rust alone is no differentiator |
| [Spotlight metadata](https://developer.apple.com/documentation/Foundation/NSMetadataQuery) and [Windows Search](https://learn.microsoft.com/windows/win32/search/using-sql-and-aqs-to-query-the-index) | Existing indexes can answer queries asynchronously or through a worker | Use as optional file sources with a coverage indicator and a graceful unavailable state |

The defensible product bets are **predictable selection under asynchronous results**, **portable personal configuration** and **extensions that are dormant until invited**. Each has a test in the plan. These are design proposals, not claims that no competitor offers similar features.

## Technology shortlist

Prioritize reliable native input and accessibility, then tail latency and background cost, then authoring speed and shared code. A broken screen reader or a dropped first key disqualifies a candidate even if its median is excellent.

| Approach | Benefits | Main risk and disposition |
|---|---|---|
| Rust + [GPUI](https://github.com/zed-industries/gpui) | Shared rendering, Metal and DirectX 11 paths, keyboard actions, controllable drawing | Prototype first. Verify overlay behavior, IME composition, GPU recovery and hidden resource retention |
| Rust library + AppKit and Windows native controls | Direct platform text editing, accessibility and lifecycle control | Mandatory comparison. Two view implementations and a stable FFI boundary cost more. Prefer this if shared UI fails native requirements |
| Rust + [Tauri 2](https://v2.tauri.app/concept/architecture/) | Shared HTML/CSS, mature front-end tools, quick settings and rich content | System WebView lifecycle and cross-runtime cost need measurement. Fallback experiment if GPUI fails and dual views are too expensive |
| Rust + [Iced](https://github.com/iced-rs/iced) or [Slint](https://slint.dev/) | Shared declarative UI, alternate rendering and component models | Investigate if GPUI maintenance or renderer integration is the blocker. Verify control semantics, distribution terms and custom panel support first |
| Electron or custom web shells | Extensive JS ecosystem and flexible rich content | Bundled browser or custom integration work is difficult to justify for this narrow initial surface. No speed ranking inferred |
| Custom Metal/D3D renderer | Maximum control over scheduling | Reject initially. Text shaping, assistive technology, drivers and IME would become core product maintenance |

[Zed’s standalone GPUI announcement](https://zed.dev/blog/gpui-own-repository) and [repository](https://github.com/zed-industries/gpui) establish a separate Apache-2.0 framework with an evolving toolchain. [GPUI accessibility](https://gpui.rs/docs/app/accessibility/) uses AccessKit and requires meaningful semantics from the application. Neither an editor’s frame rate nor the existence of accessibility APIs proves launcher suitability. Pin a tested release, toolchain and lockfile. Isolate framework types to the view crate. Review fonts and other assets separately. Avoid a permanent fork for window behavior.

### Buy versus build

- **Reuse** OS launch services, indexes, font shaping, graphics stacks, secret storage, signing and accessibility. Evaluate [global-hotkey](https://github.com/tauri-apps/global-hotkey) with the actual GUI event loop, [nucleo-matcher](https://github.com/helix-editor/nucleo) for fuzzy scoring, Serde/TOML for configuration, and SQLite through rusqlite for durable state. Upstream matcher benchmarks do not represent our ranking workload.
- **Build** the command identity model, ranking policy, selection guarantees, capability broker, configuration transaction, action vocabulary, performance traces and reference packages. Avoid a custom database, cryptography, browser or general-purpose plugin language.
- **Defer** Tokio until concurrent network work warrants it. Start with bounded queues and sleeping workers. Compare simple scans against indexes before adding memory maps, SIMD specializations, persistent caches or parallel search. Inspect transitive dependencies, binary size, licenses and maintenance before adoption.
- **Runtime candidates** — [QuickJS-NG](https://github.com/quickjs-ng/quickjs) with [Rust bindings](https://docs.rs/rquickjs-core/latest/rquickjs_core/runtime/struct.Runtime.html) for bundled JavaScript, [Wasmi](https://github.com/wasmi-labs/wasmi) for interpreted Wasm, [Wasmtime](https://docs.wasmtime.dev/security.html) if throughput or tooling justifies its footprint. Compare a real package on each. A JS engine requires OS containment for untrusted code. Wasm imports constrain authority, but [execution limits](https://docs.wasmtime.dev/api/wasmtime/struct.Config.html) do not cancel blocking host operations. Never count runtime quotas as the sole security boundary.
