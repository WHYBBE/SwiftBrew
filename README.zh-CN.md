# SwiftBrew

macOS 上的 [Homebrew](https://brew.sh) 图形化管理工具，基于 SwiftUI。

> **说明：** 截至提交 [`40d8606`](https://github.com/WHYBBE/SwiftBrew/commit/40d8606590e64965bf199f7bacf8739de620100a) 的代码由 [GLM 5.1](https://zhipuai.cn/) 编写。

[English](README.md)

## 功能

- **包管理**：浏览已安装 Formulae / Casks，筛选可更新包，查看详情并安装 / 卸载 / 升级
- **搜索**：搜索 Homebrew 包并一键安装
- **运维操作**：更新 Homebrew、全部升级、Doctor、Cleanup 等，实时输出日志
- **依赖树**：可视化查看包依赖关系
- **设置**：中英文、明暗主题、HTTP/SOCKS 代理、列表快速 / 精确模式

## 要求

- macOS（Apple Silicon 默认路径 `/opt/homebrew/bin/brew`）
- 已安装 [Homebrew](https://brew.sh)
- Xcode（用于从源码构建）

> 应用关闭了 App Sandbox，以便调用本机 `brew` 命令。

## 构建与运行

```bash
open SwiftBrew.xcodeproj
```

在 Xcode 中选择目标 **SwiftBrew**，⌘R 运行。

或使用命令行：

```bash
xcodebuild -project SwiftBrew.xcodeproj -scheme SwiftBrew -configuration Debug
```

## 项目结构

```
SwiftBrew/
├── SwiftBrewApp.swift          # 应用入口
├── AppState.swift              # 全局状态（语言 / 主题 / 列表模式）
├── Models/                     # 数据模型与 L10n
├── Services/
│   ├── BrewService.swift       # 封装 brew 命令（含流式输出）
│   └── AppPermissionChecker.swift
├── ViewModels/                 # 列表 / 搜索 / 运维 / 依赖
└── Views/                      # 各 Tab 与设置界面
```

## 技术要点

- SwiftUI + MVVM（`ObservableObject` / `@StateObject`）
- `BrewService` 为 actor，通过 `Process` 调用 `brew`，支持流式日志
- 内置中英文文案（`L10n`），代理配置注入子进程环境变量
