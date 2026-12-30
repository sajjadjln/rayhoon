# Rayhoon for macOS · 0.4.0

Requires Apple Silicon and macOS 14 or later. Tested on macOS 15.6.1. Ad-hoc signed for local testing, without Developer ID or notarization.

## Install or update

[Download the Mac ZIP](https://github.com/sajjadjln/rayhoon/releases/latest/download/Rayhoon-macOS-arm64.zip) and unzip it. Quit any running copy from the leaf menu, drag `Rayhoon.app` to Applications and open it from Finder. If macOS blocks the first launch, verify the ZIP against the SHA-256 on the [release page](https://github.com/sajjadjln/rayhoon/releases/latest). If you trust the download, look for **Open Anyway** in **System Settings → Privacy & Security**.

Rayhoon stays in the menu bar until you quit it. Login startup is disabled.

## Shortcuts

To use **Command + Space**, open **System Settings → Keyboard → Keyboard Shortcuts → Spotlight** and change or disable **Show Spotlight search**. Then click the Rayhoon leaf in the menu bar and choose **Shortcut → ⌘Space**. Upgrades keep your saved shortcut.

| Key | Action |
| --- | --- |
| Control + Option + Command + Y | Show or hide the panel (default) |
| Command + Space | Optional global shortcut in the leaf menu. Free it in Spotlight or other launchers first. |
| Command + F | Switch between apps and files, keeping the search text |
| Up / Down | Select a result or action |
| Return | Open the selection or perform the selected action |
| Command + Return | Show the selected file or folder in Finder |
| Option + Command + C | Copy the selected file or folder path |
| Tab | Switch between results and actions |
| Escape | Return from actions, leave file search or close the panel |

Use the leaf menu to switch shortcuts, reopen the launcher, refresh applications, clear recents, or quit. A conflicting shortcut leaves the previous binding in place. Click a row once to activate it. To assign a shortcut word, select an app, press Tab and choose Edit Alias. Save a blank alias to remove it. Pins appear above recent applications in the empty search view.

## File search

Open Rayhoon and press Command + F, click Files, or type `/files` followed by a space and a name. The leaf menu also has a Search Files command. Try `invoice .pdf` or `notes design`. All terms must occur in the name, in any order. Matching ignores case and accents. Each row shows its parent folder. Hover for the full path.

Search uses Spotlight's filename index for visible folders in your home directory, including indexed iCloud Drive and CloudStorage locations. It skips dot paths, app bundles and the rest of Library. It searches names only. Files outside these locations, excluded from Spotlight or still being indexed may be missing.

Rayhoon ranks up to 256 Spotlight candidates and shows up to 32. Exact names, names without extensions and prefixes come first, with more recently modified items preferred within each tier. Narrow broad searches with another word or an extension. Opening a cloud file may download it.

File search runs only on demand. Up to six result sets can be reused for five seconds while searching. Clearing the query, leaving Files or dismissing the panel clears the cache. File results and searches are never written to Rayhoon's app catalog, preferences or recents.

## Uninstalling applications

Select an app, press Tab, search for Uninstall and press Return. Review the full path and explicitly choose Move to Trash. Cancel is the default. Quit the target app first. Only third-party apps directly under /Applications or ~/Applications are eligible. Rayhoon leaves settings and support files in place. Use the vendor’s uninstaller for apps with drivers or background services.

## Pulse

Click the CPU graph to reveal estimated physical memory use and battery charge. The CPU percentage measures busy ticks across the Mac. The graph uses square-root scaling to show changes at low loads. It samples roughly once a second while visible, pauses when hidden or entirely covered and respects Reduce Motion. Battery data comes from the internal power source when available. Memory estimates combine wired, compressed and non-purgeable internal pages. Activity Monitor can report different values.

Search for Deep work, focus or timer and press Return for a local 25-minute countdown. The timer uses a deadline and resumes when the panel reopens. It does not change macOS Focus, post notifications or survive quitting. Select End focus to cancel. Enter a two-number expression such as 128 * 4 and press Return to move the result into search. Division by zero returns no calculation.

## Catalog

The index includes Finder, standard Applications directories and nested folders up to three levels deep. Apps in other locations need to be moved to a scanned directory to appear. Discovery runs on startup, on the next open after a hidden wake or volume change, on manual refresh and on reopening after two minutes. Changes that could move a selected target are deferred until reopening. Local preferences hold cached app metadata, pins, aliases, a shortcut choice and up to 12 recent app IDs. Search queries are not persisted. No telemetry, online service, login item or extension runtime.

## Build and test

Use Apple Silicon, Apple command line tools and Rust with the 2024 edition. The build also recognizes the workspace-local Phase 1 Rust installation. From this directory run

```sh
bash build.sh
dist/Rayhoon.app/Contents/MacOS/Rayhoon --self-test
dist/Rayhoon.app/Contents/MacOS/Rayhoon --self-test --spotlight
dist/Rayhoon.app/Contents/MacOS/Rayhoon --file-bench
bash installer/package.sh
```

The smoke test expects Calendar and several other standard macOS apps. It opens the panel, registers the default shortcut temporarily, tests against the local catalog and intercepts launches before NSWorkspace dispatch. It does not update saved preferences. The optional `--spotlight` test requires an indexed copy of tests/FileSearchTests.swift in a visible folder under your home directory. The [file benchmark](benchmarks/files.md) reports counts and durations without logging paths. Run cargo test in ../core for the ranking tests. The UI uses native AppKit controls and calls the shared Rust library through ../core/ray.h. Phase 1 evidence remains in ../phase1 and describes different binaries.


To repeat the short performance run, quit other copies, create the .build folder and run the test executable with --self-test --bench. The test briefly shows and hides the panel 100 times. Measurements cover local work through layout and key-window checks. They exclude hardware input and compositor presentation. The optional --preview flag uses temporary example pins, waits for real readings and captures only the launcher.

To measure the installed copy, leave Rayhoon running in the menu bar with the panel dismissed. Run the following from the macos directory with the Mac awake. The external helper verifies the executable path and samples process counters once a second for a minute. It stops if it detects a Rayhoon window larger than 100 points in both dimensions. With multiple copies running, supply the PID of the installed copy directly.

```sh
mkdir -p .build
clang tests/InstalledCPU.c -framework CoreGraphics -framework CoreFoundation -o .build/live
.build/live "$(pgrep -x Rayhoon)"
```

The last row gives average CPU over the interval as a percentage of one core. Memory columns are point samples in MiB. Physical footprint includes memory macOS charges to the app even when compressed. Resident size varies with paging and system load. Wakeup counts are cumulative since the first sample. See the [installed measurements](benchmarks/background.md).

[Performance results and reproduction steps](benchmarks/optimization.md) cover the AppKit panel and the Rust search engine at several catalog sizes. Leave keyboard focus in the test window while it runs. The test stops if the initial search view changes before the first check.
