# Rayhoon for Windows

The x64 build targets Windows 11. It uses WPF, the shared Rust ranking engine and the Windows Search index. Both packages include their own .NET runtime. The builds are unsigned.

## Install

Open the latest successful [Windows run](https://github.com/sajjadjln/rayhoon/actions/workflows/windows.yml), download **Rayhoon-Windows-x64** under Artifacts and extract it.

- Run `Rayhoon-Setup-x64.exe` for a per-user installation and a Start menu entry.
- For a portable copy, extract all of `Rayhoon-Portable-x64.zip` together and run `Rayhoon.exe` inside the extracted folder.

Quit a running copy from the tray before replacing it. Launching another copy reopens the existing panel. The tray menu also lets you switch shortcuts, open file search, refresh the app list, and clear recent apps.

| Keyboard | Action |
| --- | --- |
| Ctrl + Alt + Shift + Y | Show or hide the launcher |
| Ctrl + F | Switch between applications and files, keeping the query |
| Up / Down | Select a result |
| Enter | Open the result or run the selected action |
| Tab | Search actions for the selected item or return to results |
| Ctrl + Enter | Reveal a file in Explorer |
| Ctrl + Alt + C | Copy a file or folder path |
| Esc | Back out of the editor, actions, or file search, then dismiss |

Use **Tab** to pin an app, set an alias, find its Start menu shortcut, or copy its path. For packaged Windows apps, the corresponding actions open the applications folder and copy the shell launch ID. Uninstall opens Windows Settings after confirmation. Pick the application there and let Windows handle removal.

The app catalog includes Start menu shortcuts, packaged apps available through the Windows shell and File Explorer. The app scans at startup, on manual refresh and on reopening after two minutes or a device change. Changes that could move a selection are deferred until reopening. Local preferences and cached app metadata live in `%LOCALAPPDATA%\Rayhoon` for both packages. Rayhoon remembers up to twelve recent apps. It does not save file results or search text there.

Click the CPU graph to expand the system meters. Sampling stops on dismissal. Search for `focus` to start or end a 25-minute countdown. The deadline survives hiding the panel until you quit. Enter a calculation such as `128 * 4` and press Enter to use the result.

## Files

Press Ctrl + F or type `/files invoice .pdf`. Words can occur in any order in the file or folder name. Windows Search looks under the user profile and common folders. Coverage depends on indexing. Hidden, system, dot paths and AppData are filtered. The app ranks up to 256 candidates and presents up to 32. Exact names and stems precede prefixes and partial matches. Narrow a broad search to find other results.

If the provider is unavailable, the panel labels a limited fallback search of Desktop, Downloads, Documents, Pictures, Music and Videos. It skips hidden entries, junctions and network shares and stops after 30,000 entries, 256 matches or roughly 800 ms between filesystem calls. A slow filesystem call can take longer. The fallback runs in the background only during file search. Up to six recent result sets can be reused for five seconds. Clearing the query or leaving file search clears the cache.

## Build and validate

Use PowerShell 7.4+, .NET 10 SDK, stable Rust for x86_64-pc-windows-msvc, MSVC Build Tools and the Windows SDK. Packaging requires Inno Setup 6. From the repository root run

```powershell
pwsh -File windows/build.ps1 -Package
```

Omit `-Package` to just build and test. Outputs are under `windows/.build/publish`, `windows/.build/report` and `windows/dist`. The [workflow](../.github/workflows/windows.yml) tests the Rust library, published app, installed app and unpacked portable copy. Changes to the Windows code, shared core or workflow trigger a build on main and on pull requests. You can also use **Run workflow**. The download includes SHA-256 checksums. The separate Windows-checks artifact includes test timings and panel previews with synthetic filenames.

The test harness intercepts launch, clipboard and uninstall actions. It measures ranking independently of rendering and provider latency. Runner availability of the Windows Search service varies. Check the provider line in the test report. Validate global keyboard delivery, real indexed files, sleep and multiple displays on a Windows 11 desktop before wider distribution.
