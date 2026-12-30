# Rayhoon

Rayhoon is a keyboard launcher for Apple Silicon Macs and Windows 11 x64. Both apps use a shared Rust ranking engine and the system file index.

## [Download the latest release](https://github.com/sajjadjln/rayhoon/releases/latest)

- **Windows 11 x64** — [Download the portable ZIP](https://github.com/sajjadjln/rayhoon/releases/latest/download/Rayhoon-Windows-x64.zip), extract all files together and run `Rayhoon.exe`.
- **macOS 14+ on Apple Silicon** — See the [Mac build instructions](macos/README.md#build-and-test).

The Windows app is unsigned. Windows may warn you or block launch.

![Rayhoon file search with example results](macos/benchmarks/Files.png)

## Windows

Press **Alt + Space** to show or hide Rayhoon. Type an app name, press **Ctrl + F** to search files, or press **Tab** to see actions for a result.

Upgrading keeps your saved shortcut. To switch, right-click the Rayhoon tray icon and choose **Shortcut → Alt + Space**. See the [Windows guide](windows/README.md) for shortcut conflicts, updates and build instructions.

## macOS

Use macOS 14 or later, the Apple command line tools, and a Rust toolchain supporting the 2024 edition.

```sh
cd macos
bash build.sh
open dist/Rayhoon.app
```

Open the launcher with **Control + Option + Command + Y**. Change the shortcut in the leaf menu. Press **Command + F** to switch to file search, or type `/files invoice .pdf`. Return opens a result, Command + Return reveals a file in Finder, and Tab shows actions.

See the [macOS guide](macos/README.md) for aliases, pins, focus sessions, testing and local packaging. The build is ad-hoc signed for local use.

## Project guide

- [macOS app](macos/) and [shared search engine](core/)
- [File search measurements](macos/benchmarks/files.md) and [launcher benchmarks](macos/benchmarks/optimization.md)
- [Windows app](windows/) and [early prototypes and validation](phase1/)
- [Original plan](PLAN.md) and [research](RESEARCH.md)
