# SwiftBrew

A native macOS GUI for [Homebrew](https://brew.sh), built with SwiftUI.

> **Note:** Code up to commit [`40d8606`](https://github.com/WHYBBE/SwiftBrew/commit/40d8606590e64965bf199f7bacf8739de620100a) was written with [GLM 5.1](https://zhipuai.cn/).

[中文说明](README.zh-CN.md)

## Features

- **Packages**: Browse installed formulae and casks, filter outdated packages, inspect details, and install / uninstall / upgrade
- **Search**: Search Homebrew packages and install with one click
- **Operations**: Update Homebrew, upgrade all, Doctor, Cleanup, and more — with live command output
- **Dependency tree**: Visualize package dependency relationships
- **Settings**: English / 简体中文, light / dark theme, HTTP / SOCKS proxy, fast / precise list modes

## Requirements

- macOS (default brew path: `/opt/homebrew/bin/brew` for Apple Silicon)
- [Homebrew](https://brew.sh) installed
- Xcode (to build from source)

> App Sandbox is disabled so the app can invoke the local `brew` binary.

## Build & Run

```bash
open SwiftBrew.xcodeproj
```

Select the **SwiftBrew** scheme in Xcode and press ⌘R.

Or from the command line:

```bash
xcodebuild -project SwiftBrew.xcodeproj -scheme SwiftBrew -configuration Debug
```

## Project Layout

```
SwiftBrew/
├── SwiftBrewApp.swift          # App entry
├── AppState.swift              # Global state (language / theme / list mode)
├── Models/                     # Data models and L10n
├── Services/
│   ├── BrewService.swift       # brew command wrapper (streaming output)
│   └── AppPermissionChecker.swift
├── ViewModels/                 # List / search / operations / dependencies
└── Views/                      # Tabs and settings UI
```

## Technical Notes

- SwiftUI + MVVM (`ObservableObject` / `@StateObject`)
- `BrewService` is an actor that runs `brew` via `Process`, with streaming logs
- Built-in English / Chinese strings (`L10n`); proxy settings are injected into the subprocess environment
