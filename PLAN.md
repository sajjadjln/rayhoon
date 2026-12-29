# Rayhoon · Implementation and validation plan

**For review before development** · [Research, observations and sources](RESEARCH.md)

Approve a bounded evaluation first. An architecture decision follows measured results on both operating systems. All numbers below are proposed targets or planning estimates. No prototype results are implied.

## 1 · Product contract

The first release replaces the daily app launcher. It should work from first launch without an account, network, administrator access, universal file permissions or background extension services. Support macOS on Apple Silicon and Windows 11 x64 first. Test Windows ARM64 and Intel Macs before advertising support. Select exact minimum OS versions after the graphics and signing tests.

### Original interaction design

A compact floating sheet opens on the active display, above center and inside the work area. Start with a 620 logical-unit width, 48-unit input, up to seven 40-unit rows and a 30-unit footer. Clamp to available space. Use system typography, warm graphite or porcelain surfaces, a narrow teal selection marker, subtle tonal selection fill and a visible focus outline. The default is opaque. Blur is an optional measured enhancement. Icons occupy a fixed slot so late decoding never moves text.

    ┌──────────────────────────────────────────────────────────┐
    │  All    cal│                                      Scope  │
    ├──────────────────────────────────────────────────────────┤
    │ ▌Calendar                         App        alias  cal  │
    │  Calculator                       App                    │
    │  Create calendar event            Command                │
    │  ── Files ─────────────────────────────────────────────  │
    │  Calendar notes.md                Documents              │
    ├──────────────────────────────────────────────────────────┤
    │  ↵ Open                       Tab Actions      Esc Close │
    └──────────────────────────────────────────────────────────┘

- Choose an available summon shortcut on setup. Show conflicts and a tray or menu bar recovery command. Never take over an existing binding silently. Register optional launch at login only when enabled.
- Empty input shows pins and local recents. Typing searches immediately. Explicit scopes such as “/files” and “/run” narrow the field. Arrow keys move selection. Enter runs the displayed default. Tab opens a searchable verb list in place, retaining selection and scroll. Provide an alternative shortcut and standard focus navigation for accessibility. Use Command on Mac and Control on Windows for app shortcuts.
- Escape first belongs to active composition, then closes the innermost view, then dismisses. Restore previous focus on cancellation only if still appropriate. Successful launch leaves focus with the target. Dismissal clears input by default. Never reopen sensitive previews automatically.
- “Why this result?” shows matching fields, pin, alias and learning effects with reset and disable controls. Late results can populate a lower section but cannot steal the selected target. A pending action displays the target and consequence. Destructive actions require explicit confirmation.
- Show a usable frame before optional motion. Selection feedback is immediate. Optional 80 ms fades are interruptible and stop when hidden. Respect system motion, contrast and text size preferences. No continuously animating cursor effects. Preview details only on request, with no automatic remote image loads.

## 2 · System boundaries

    Native shortcut / menu / tray
                 ↓
    UI thread — window, input, reducer, selected ID, GPUI views
       │             ↑ immutable result batches with generation IDs
       ├── latest query → search worker → immutable command snapshot
       ├── typed action → native adapter / capability broker
       ├── config watcher → validate and compile → snapshot swap
       └── optional providers → bounded results / extension pipe
                ↑
    Background catalog and storage worker → SQLite + icon cache

Use one resident process with a single UI event loop. Reuse workers where measurements allow. Runtime helpers exist only for active code extensions. No local HTTP server or resident index daemon. The command catalog must be usable without opening settings, spawning plugins or reading the network.

| Rust workspace boundary | Owns | Dependency rule |
|---|---|---|
| core | Command IDs, typed arguments, intents, events, navigation and selection | Pure logic, no UI, storage or OS types |
| search | Normalization, matching, top-k ranking, learning | Takes snapshots and generations, returns IDs and scores |
| desktop | Startup, wiring, logging, cancellation and single-instance handling | Only composition layer chooses concrete services |
| ui | GPUI views, focus, semantic tree, theme tokens and input | Emits intents, never invokes arbitrary plugin code |
| platform-mac / platform-win | Windows, launch, file search, hotkeys, system settings and credential vaults | Thin typed adapter contracts, native calls on required threads |
| state | Settings schema, migration, catalog persistence, history and cache | One database writer, no database access while ranking |
| extensions | Package validation, grants, worker supervision, protocol and SDK fixtures | All external effects mediated by host |

Start these as modules where practical. Separate packages when isolation, testing or compilation benefits justify them. No generic event bus. Use typed requests, replies and explicit cancellation. Keep native handles and unsafe bindings inside the relevant platform layer.

### Startup, search and storage

1. **Start** a single user session, register the hotkey, load last valid settings and a small versioned catalog. On a blank profile make built-ins searchable immediately and populate apps incrementally. Report partial readiness honestly. Measure time to complete app coverage separately. Queue early input through focus acquisition without global keyboard recording.
2. **Catalog** apps by stable platform identity with launch location as secondary disambiguation. Commands use publisher/package/command IDs. Deduplicate equivalent launch targets while retaining distinct installations. Store title, aliases, normalized tokens, keywords and icon reference. Swap immutable snapshots after reconciliation. Coalesce filesystem events and rescan after overflow or resume. Avoid periodic full scans.
3. **Match** against an in-memory vector first. Exact user aliases outrank exact title, prefix, token initials and fuzzy subsequence tiers. Within a tier, rank text quality, bounded local usage and recency, then stable ID. Default learning stores per-command counts and last-use times only. Cap counts and decay on read. No raw search log. Offer per-query learning only after privacy review. Reject alias collisions in the same scope.
4. **Control work** with a single replaceable pending query. Cancel obsolete searches between bounded chunks. Reuse scratch space, keep the best 32 candidates and compute highlights for visible rows only. Preserve original grapheme offsets. Check case folding, composed accents, Persian and Arabic variants, CJK, emoji and right-to-left labels. Test prefix reuse against full rescoring, including deletions and edits mid-string. No debounce for core results.
5. **Commit safely** using query, catalog and configuration revisions. Discard stale batches. Once local results display, bind selection to ID. If Enter precedes current results, hold it for that exact revision and cancel on edit or dismissal. Never execute the previous query. Missing selected items require reselection. Side effects revalidate target, permission and current identity.
6. **Expand** only after local results. Files use OS indexes on demand, initially in explicit scope. Test opt-in root integration later. Show unavailable or incomplete coverage. Network providers run only after an explicit command. Load icons asynchronously with a size-limited cache and placeholders. Release hidden GPU surfaces under pressure. Compare retained and recreated windows after long idle.
7. **Persist** user settings in a versioned text file, derived catalog and optional history in separate SQLite stores. Batch writes away from the UI, bound journals and test abrupt shutdown. Rebuild corrupt derived data without deleting user configuration. Use OS secret stores for credentials. Keep diagnostics local, redacted, bounded and exportable by deliberate action. Skip telemetry by default.

### Native integration contracts

| Area | macOS | Windows |
|---|---|---|
| Summon | Test AppKit [panel key behavior](https://developer.apple.com/documentation/appkit/nspanel/becomeskeyonlyifneeded), Spaces, full-screen apps, menu bar mode and input source changes | RegisterHotKey and [WM_HOTKEY](https://learn.microsoft.com/en-us/windows/desktop/inputdev/wm-hotkey), tray fallback and [foreground restrictions](https://learn.microsoft.com/en-us/windows/desktop/api/winuser/nf-winuser-setforegroundwindow). Respect denied activation |
| Discover and launch | Standard application directories, bundle metadata and [NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace) | Per-user and shared Start Menu links plus AppsFolder and [AUMIDs](https://learn.microsoft.com/en-us/windows/configuration/find-the-application-user-model-id-of-an-installed-app). Test packaged apps separately |
| Files and secrets | Spotlight metadata, Keychain | Windows Search on a COM worker, Credential Manager |
| Quality | VoiceOver, marked text, Retina and external displays, sleep and wake | Narrator and NVDA, IME candidate positioning, mixed DPI, virtual desktops, remote sessions and GPU device loss |
| Release | Signed and notarized app with verified helper packaging | Signed per-user installer, verified helper packaging and clean uninstall |

Use objc2 and windows-rs where bindings fit. Permit a tiny native bridge when platform behavior warrants it. Avoid focus hacks, global input capture and elevated launch. Request accessibility automation access only for features that need it. Provide actionable fallbacks for denied grants. If graphics initialization fails, expose recovery and diagnostics through native UI.

## 3 · Extension SDK and trust model

### Three authoring paths

1. **Recipes** bind typed inputs to built-in actions such as opening an approved HTTPS search template, copying formatted text or chaining a small bounded sequence. No arbitrary shell evaluation. Validate substitutions and URL schemes. Themes are data only.
2. **Interactive packages** declare views and respond to events in a temporary worker. Preferred authoring is TypeScript compiled ahead of distribution to a single JS module, provided containment and performance pass. Test Wasm as an alternative. Ship one code runtime initially. No Node installation for users.
3. **Personal scripts** are a future, explicitly trusted local feature with a separate warning and enable switch. Never silently run an imported script or marketplace package with full user privileges.

Illustrative manifest, for design review only.

    schema = 1
    id = "studio.example/bookmarks"
    version = "1.0.0"
    api = "1.x"
    platforms = ["macos", "windows"]
    entry = "main.js"
    permissions = ["storage.private", "open.https.user-gesture"]

    [[commands]]
    id = "find"
    title = "Find Bookmark"
    mode = "view"
    keywords = ["links", "favorites"]

A manifest contributes static command names even while its worker is absent. Only the active view receives its own query. Root typing is private. Later, explicit opt-in can allow a provider to publish a bounded local catalog through a separate import API.

### Protocol v1

| Direction | Messages | Guarantees |
|---|---|---|
| Host → worker | Hello, Invoke, QueryChanged, Action, Cancel, Dispose | Session, command, revision, deadline and localized context. No ambient clipboard or foreground app details |
| Worker → host | View, Patch, Result, RequestEffect, Error | Stable row IDs, versioned schema and bounded payload. Reject stale or malformed messages |
| Host → worker | EffectResult, Denied, Backpressure | Request IDs, structured errors, retry guidance and explicit revocation |

Use inherited private pipes and length-prefixed UTF-8 JSON first. Negotiate supported API versions. Limit initial payloads to 256 KiB and pages to 100 rows. Measure before adopting binary encoding. Start with complete view snapshots, add patches only if traces justify them. Views comprise List, Detail, Form, Action and feedback states. Grid comes later. The host owns focus, typography, localization, shortcuts, accessible names and navigation. Sanitize Markdown and refuse executable markup. No arbitrary HTML or native widgets.

A bookmark extension should be able to request private storage, filter items, return a list and ask the host to open the selected HTTPS URL on Enter. The host verifies the gesture and shows the destination. A networked package additionally declares exact destinations, receives cancelable fetch through the broker and never receives raw vault credentials when a scoped host operation suffices.

### Containment and lifecycle

- Start one worker per active package. Begin with a maximum of two concurrent workers, 32 MiB guest heap, 5 MiB private storage and a 30-second inactivity teardown. Treat these as trial limits. Separate interactive CPU deadlines from cancelable I/O. Terminate stalled workers after a short grace period. Quarantine repeated failures and offer safe mode.
- Deny ambient filesystem, network, child process, environment and clipboard access. Evaluate a signed sandboxed helper on macOS and AppContainer on Windows with restricted handles. Validate the actual effective rights on packaged builds. If JS cannot be contained, test Wasm with no default WASI capabilities. If neither passes, ship recipes only. A separate process alone is insufficient.
- Bind permissions to verified publisher, package and scope. Broker every request. Scope grants to selected directories or HTTPS origins, recheck redirects and resolved targets, deny local network by default and cap responses. Clipboard read and write are separate, gesture-bound grants. Show changes before updates and cancel outstanding work on revocation. Include a privacy warning for combinations that permit exporting user data.
- Support local archives, self-hosted feeds and a curated registry. Verify signatures and content digests with established libraries. Evaluate [TUF metadata](https://theupdateframework.io/docs/metadata/) for registry updates. Reject unsafe paths, symlinks, oversized extraction and unsupported APIs. Stage installs atomically. Keep a last-known-good compatible version subject to revocation rules. Offline use continues with existing packages. Expose stale trust information. Never execute install hooks.
- Provide scaffold, validate, dev reload, mock-host test, pack, sign and publish commands. Ship a recipe, offline bookmark list and network example with denial tests. Generate SDK types and docs from the protocol schema. Maintain compatibility fixtures, deprecation notices and a migration tool. Manager displays grants, publisher, version, measured startup and storage, disable, pin, roll back, export and uninstall with optional data purge. No account required for local installs.

## 4 · Customization without restart

Use one schema to drive the settings GUI, text validation, docs and import previews. Layer built-in defaults → theme → user profile → platform overrides → temporary preview. Accessibility constraints and grants remain outside theme authority. Account for keyboard layout differences. Show the effective value and its origin.

| Surface | Examples | Apply behavior |
|---|---|---|
| Visual | Semantic colors, contrast, typography, fallback, icon style, border, radius, shadow, opacity | Swap tokens, invalidate affected layouts only |
| Layout | Width, maximum rows, density, section order, preview side, display placement | Reflow with selection and scroll anchor preserved |
| Motion | Duration, easing presets, reduced motion, no animation | Interrupt current transition safely |
| Input | Alias, shortcut, chord, scope, command visibility, default verb | Validate conflicts and acquire new global bindings before releasing old ones |
| Behavior | Ranking weights within safe bounds, pins, providers, history, dismissal and focus | Recompute affected state, expose reset per section |

A settings edit creates a temporary snapshot. Validate types, ranges, font availability, shortcut conflicts and readability. Preview in the actual launcher with side effects disabled. Escape reverts. Save persists via atomic replacement and publishes one revision. Failed registration or persistence restores the prior state. External file changes follow the same pipeline after a short coalescing interval. Prevent self-write loops and detect concurrent edits. Retain the last valid configuration with line-level diagnostics and a safe-start option. Back up before schema migration. Export only selected portable settings, excluding secrets, grants, history and device paths. Imported commands and hotkeys require review. Label runtime or login changes that cannot apply live.

## 5 · Performance contract

Targets apply separately on each reference machine, on signed optimized builds with default settings, 10,000 catalog entries, 100 dormant extension manifests and no remote dependencies. Measure both a fresh profile and a populated one. Publish actual hardware, OS, power state, build hash and raw distributions. Do not average platforms together.

| Metric and boundary | Proposed release gate |
|---|---|
| Fresh process, warm filesystem, spawn to focused searchable frame with saved catalog | p95 ≤ 180 ms |
| Cold post-reboot launch, same boundary after login settles | p95 ≤ 500 ms, exploratory until sufficient independent boots |
| Empty profile, 1,000 installed app fixtures | Built-ins usable p95 ≤ 250 ms on warm filesystem, 99% of eligible apps searchable within 2 s |
| Resident hotkey event to first focused, presented frame | p95 ≤ 50 ms, p99 ≤ 85 ms at 60 Hz. Stretch ≤ 30 ms p95 at 120 Hz |
| OS text event to visible echo and correct local top results | Both p95 ≤ 33 ms at 60 Hz and ≤ 17 ms at 120 Hz. p99 ≤ 50 and 33 ms respectively |
| Query dispatch through ranked top 32, excluding paint | p95 ≤ 2 ms and p99 ≤ 5 ms at 10k. p95 ≤ 10 ms at 100k stress |
| Motion and scrolling | At least 99% of active frames meet display cadence. No continuous hidden rendering |
| Hidden after use, workers retired | ≤ 45 MiB macOS physical footprint or Windows private working set, visible core ≤ 80 MiB. Track GPU and private commit separately |
| Hidden, settled, ten minutes | Mean CPU ≤ 0.1% of one core, ≤ 1 app wakeup/s on average, zero periodic network requests by default |
| Settings | In-app color preview next frame, external valid edit p95 ≤ 150 ms after final write |
| Code extension, local fixture | Invocation to meaningful view p95 ≤ 150 ms cold and ≤ 50 ms warm, incremental active memory ≤ 40 MiB |
| Correctness | Zero lost committed keys, wrong executions or selection theft in 10,000 replay sequences per platform. All exact aliases correct |
| Search relevance | ≥ 95% top-three recall on held-out labeled tasks. Report top-one, reciprocal rank and keystrokes by language and query type |

These are engineering constraints to challenge. A 60 Hz frame lasts 16.67 ms and a 120 Hz frame 8.33 ms. A proposed 120 Hz work allocation is 0.5 ms dispatch, 2 ms ranking, 2 ms layout and paint, 1 ms submission, leaving about 2.8 ms slack. This arithmetic does not account for compositor queues or panel response. Measure presentation separately. No promise of zero latency.

### Benchmark method

- **Machines** — base M1 Mac with 8 GB and a Windows 11 integrated-GPU laptop with 8–16 GB, plus a high-refresh configuration on each OS. Include battery, AC, memory pressure, mixed DPI and low-power runs. Keep system protections enabled. Log driver and display details.
- **Fixtures** — deterministic seeds at 1k, 10k and 100k commands, plus a separate 250k-file tree for provider coverage. Mix duplicates, long paths, typos, short initials, punctuation, emoji, RTL and CJK. Curate at least 500 labeled intent/query pairs with a frozen holdout, separate cold and learned rankings. Use synthetic data or opt-in redacted fixtures.
- **Instrumentation** — monotonic timestamps at OS receipt, focus, edit, query dispatch, rank completion, UI commit, graphics submission, presentation and target dispatch. Correlate IDs across workers. Use Instruments and signposts on macOS, ETW/WPR/WPA and PresentMon on Windows. Verify a subset with a physical key indicator and ≥240 fps camera. Report camera quantization. Submission time alone is insufficient.
- **Sampling** — randomize candidate order. Collect at least 1,000 warm summons, 10,000 edits, 100 fresh-process launches and 30 independent cold boots per platform for release characterization. Report cold raw observations and uncertainty, expand to 100 boots before enforcing cold p95. Run three independent sessions, show p50/p95/p99 where supported, confidence intervals, worst cases and failures. Do not infer p99 from 30 boots.
- **Resource discipline** — measure the launcher and all attributable helpers at first show, after 100 cycles, after 60 seconds hidden and after 30 minutes. Record peak and settled values, shared-page caveats, compression, GPU allocations, CPU time, wakeups and energy. Test 1,000 show/hide cycles for growth. Investigate >5 MiB retained growth after warmup. Compare against an idle desktop control.
- **Fair comparisons** — compare the same local tasks and corpus where import is possible. Separate product defaults from minimal equivalent workloads. Record app version, indexing state and extensions. Run Raycast, Spotlight and PowerToys where available. Do not compare application launch completion across different target app states. Use externally observed timings for closed products.
- **Regression policy** — deterministic correctness checks on each change. Dedicated hardware runs nightly and before releases. Investigate repeatable >10% p95 regressions even below budget. Block on confirmed budget misses, lost input, unsafe actions or unbounded growth. Publish methodology, fixture hashes and traces without personal content. Revise budgets explicitly if data warrants.

## 6 · Experiments required before commitment

| Experiment | Smallest useful build | Decision |
|---|---|---|
| A · Window and input | GPUI and native reference on each OS, identical text field, seven rows, shortcut and hide/show. Compare retained versus rebuilt surfaces | Require focus, first key, IME, accessibility and performance gates. If failures persist after one bounded fix cycle, keep Rust and use native views on the affected platform. Check shared Tauri alternative if both fail |
| B · Ranking | Same Rust fixtures through simple prefix/subsequence, nucleo-matcher and optionally a prefix index. Compare allocation, quality, latency and memory | Use the simplest passing strategy. Introduce index only for measured bottlenecks. Preserve a full-scan oracle |
| C · Extensions | Same bookmark list and cancelable mock request as recipe where possible, bundled JS and Wasm workers. Include large lists, endless work, worker exit, denied access and revocation | Require containment first. Prefer JS if it passes and gives faster author onboarding. Otherwise choose Wasm if viable, or recipes alone |
| D · Configuration | Theme, font, layout and global binding swaps during typing, invalid edits, external saves and forced persistence errors | Require live preview budget, no lost selection, reliable rollback and a reachable launcher |
| E · File providers | Compare OS indexes with a known tree, unindexed locations, moves, deletes, removable drives and offline placeholders | Report coverage and freshness per OS. Consider opt-in scoped indexing only if misses materially impair tasks and resource budgets survive |

For A, test after 1 second, 1 minute and 30 minutes hidden, including lock/unlock, full-screen foreground apps, rapid toggling, IME composition and screen reader navigation. A native reference should receive equivalent rendering and caching effort. If both candidates miss, trace OS delays before blaming the toolkit.

For C, require that a package denied a capability cannot perform the corresponding effect, including after update or revocation. Test malformed messages, cancellation during host calls, package integrity failure and offline recovery. Obtain independent security review before a public code marketplace.

For usability, recruit at least five keyboard-heavy users per OS for formative tests. Counterbalance order and time ten tasks from summon to correct dispatch. Include discovering a secondary action, undoing a bad preference and configuring a package. Record task completion, errors and confidence about permissions. A small study identifies friction and cannot establish market-wide superiority.

## 7 · Delivery sequence

Estimates are rough elapsed weeks for two experienced desktop engineers with part-time design and QA, access to both platforms and signing infrastructure. Re-estimate after the first gate. No development is authorized by this document.

| Phase | Estimate | Deliverable and exit criterion |
|---|---:|---|
| 0 · Research review | Current | Agree on launch scope, experimental budgets, hardware, runtime trade-off and privacy defaults |
| 1 · Decision prototypes | 2–3 weeks | Run A–D on both platforms, capture raw evidence and decide UI, ranking and runtime in written records. Short runs here are provisional. Stop before product build for review |
| 2 · Daily launcher | 3–5 weeks | Signed internal builds, hotkey, discovery, search, launch, action list, pins, aliases, offline use, crash recovery and accessibility. Run E. Both OSes pass common task suite |
| 3 · Personalization and recipes | 2–4 weeks | Live settings, themes, export, shortcut editor, quicklinks, safe calculator and recipe manager. Validate migrations, conflict handling and rollback |
| 4 · Developer preview | 4–6 weeks | Chosen worker, SDK, CLI, samples, sideload, grants, revocation and diagnostics. External authors build one offline and one network command without modifying host |
| 5 · Public beta | 3–5 weeks | Registry and update trust review, signed packaging, rollback, performance matrix, optional file search, accessibility study and support documentation. Gate executable distribution independently |

The sequential estimate is **14–23 weeks through beta**, excluding external review delays and significant framework changes. The first useful internal build is targeted after 5–8 weeks. These are planning ranges, not delivery commitments.

**Later, ordered by evidence** — scoped file indexing if justified, window positioning, opt-in clipboard history and snippets with exclusions and retention controls, visual workflows, optional profile sync and local or explicitly invoked AI providers. Each new persistent feature gets a separate wakeup, memory and privacy review. Keep an installable core without cloud features.

### Decisions for review

1. Prioritize a correct, responsive app and command launcher on both OSes over matching the full Raycast suite at launch.
2. Fund the comparative prototypes before locking in GPUI. Preserve the Rust core even if the view layer changes.
3. Favor permission-scoped packages, portable data and independent distribution over direct Node/Raycast compatibility.
4. Treat the proposed limits as testable targets. Review measurements, usability findings and unresolved platform risks before full development.
