# Rayhoon

Rayhoon is a keyboard launcher for Apple Silicon Macs and Windows 11 x64. Both apps use a shared Rust ranking engine and the system file index.

## [Download the latest release](https://github.com/sajjadjln/rayhoon/releases/latest)

- **Windows 11 x64** — Extract the entire `Rayhoon-Windows-x64.zip` folder, run `Rayhoon.exe` and press **Alt + Space**.
- **macOS 14+ on Apple Silicon** — Extract `Rayhoon-macOS-arm64.zip`, move `Rayhoon.app` to Applications and open it. Press **Control + Option + Command + Y**.

The Windows app is unsigned. The Mac app is ad-hoc signed and has not been notarized by Apple. Your system may warn you or block launch.

![Rayhoon file search with example results](macos/benchmarks/Files.png)

## Windows

Download **Rayhoon-Windows-x64** from the latest successful [Windows build](https://github.com/sajjadjln/rayhoon/actions/workflows/windows.yml). Extract the artifact and run the installer or unpack the portable ZIP. Press **Alt + Space** to open Rayhoon and **Ctrl + F** to search files. See the [Windows guide](windows/README.md) for setup, shortcuts and build instructions.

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
