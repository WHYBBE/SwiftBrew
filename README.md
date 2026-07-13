# SwiftBrew

A native macOS GUI for [Homebrew](https://brew.sh), built with SwiftUI.

> **Note:** Code up to commit [`40d8606`](https://github.com/WHYBBE/SwiftBrew/commit/40d8606590e64965bf199f7bacf8739de620100a) was written with [GLM 5.1](https://zhipuai.cn/).

[中文说明](README.zh-CN.md)

## Features

- **Packages**: Browse installed formulae and casks, filter outdated packages, inspect details, and install / uninstall / upgrade
- **Search**: Search Homebrew packages and install with one click
- **Operations**: Update, upgrade, Doctor, Cleanup, Leaves, Autoremove, Missing; pin/unpin — with live command output
- **Services**: List / start / stop / restart Homebrew services
- **Taps**: Browse installed taps; add / remove third-party taps
- **Brewfile**: Dump installed state / install from Brewfile
- **Package actions**: Install / uninstall (+ reverse deps, cask --zap) / upgrade (cask greedy) / reinstall / pin / unlink / link
- **Lists**: Outdated filter + orange markers; dependency tree leaves filter
- **Settings**: English / 简体中文, light / dark theme, HTTP / SOCKS proxy, fast / precise list modes

## Requirements

- **Apple Silicon Mac only** (arm64). Intel (x86_64) Macs are **not** supported.
- macOS 14+
- [Homebrew](https://brew.sh) at `/opt/homebrew/bin/brew`
- Xcode (to build from source)

> App Sandbox is disabled so the app can invoke the local `brew` binary.

## Build & Run

### Swift Package Manager

```bash
swift build
swift run SwiftBrew
```

### Xcode

```bash
open Package.swift
# or: open SwiftBrew.xcodeproj
```

Select the **SwiftBrew** scheme and press ⌘R.

## Project Layout

```
SwiftBrew/
├── SwiftBrewApp.swift          # App entry
├── AppState.swift              # Global state (language / theme / list mode)
├── Models/                     # Data models, JSON DTOs, L10n
├── Services/
│   ├── BrewService.swift       # Process runner, cache, cancel
│   ├── BrewService+Packages.swift
│   ├── BrewService+Operations.swift
│   ├── BrewService+Dependencies.swift
│   └── AppPermissionChecker.swift
├── ViewModels/                 # List / search / operations / dependencies
└── Views/                      # Tabs and settings UI
```

## Technical Notes

- SwiftUI + MVVM (`ObservableObject` / `@StateObject`)
- `BrewService` is an actor that runs `brew` via `Process`, with streaming logs
- Built-in English / Chinese strings (`L10n`); proxy settings are injected into the subprocess environment
