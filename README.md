# Rayhoon

Rayhoon is a keyboard launcher for Apple Silicon Macs and Windows 11 x64. Both apps use a shared Rust ranking engine and the system file index.

## [Download the latest release](https://github.com/sajjadjln/rayhoon/releases/latest)

- **Windows 11 x64** — [Download the portable ZIP](https://github.com/sajjadjln/rayhoon/releases/latest/download/Rayhoon-Windows-x64.zip), extract all files together and run `Rayhoon.exe`.
- **macOS 14+ on Apple Silicon** — [Download the Mac ZIP](https://github.com/sajjadjln/rayhoon/releases/latest/download/Rayhoon-macOS-arm64.zip), unzip it and drag `Rayhoon.app` to Applications.

The Windows app is unsigned. Windows may warn you or block launch.

![Rayhoon file search with example results](macos/benchmarks/Files.png)

## Windows

Press **Alt + Space** to show or hide Rayhoon. Type an app name, press **Ctrl + F** to search files, or press **Tab** to see actions for a result.

Upgrading keeps your saved shortcut. To switch, right-click the Rayhoon tray icon and choose **Shortcut → Alt + Space**. See the [Windows guide](windows/README.md) for shortcut conflicts, updates and build instructions.

## macOS

Open Rayhoon from Applications. Press **Control + Option + Command + Y** to show or hide the launcher on a fresh install. To use **Command + Space**, first change Spotlight’s shortcut, then choose **Shortcut → ⌘Space** from the leaf menu. Rayhoon remembers your choice across upgrades.

Press **Command + F** to search files, **Return** to open a result or **Command + Return** to reveal it in Finder.

The app is ad-hoc signed and unnotarized, so macOS may block it on first launch. See the [Mac guide](macos/README.md) for setup and build instructions.

## Project guide

- [macOS app](macos/) and [shared search engine](core/)
- [File search measurements](macos/benchmarks/files.md) and [launcher benchmarks](macos/benchmarks/optimization.md)
- [Windows app](windows/) and [early prototypes and validation](phase1/)
- [Original plan](PLAN.md) and [research](RESEARCH.md)
