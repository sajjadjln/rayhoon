# Rayhoon

Rayhoon is a keyboard launcher for Apple Silicon Macs. It uses AppKit for the panel, Rust for application ranking, and Spotlight for on-demand file and folder search.

![Rayhoon file search with example results](macos/benchmarks/Files.png)

## Build and run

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
- [Early prototypes and validation](phase1/) and [Windows status](windows/README.md)
- [Original plan](PLAN.md) and [research](RESEARCH.md)
