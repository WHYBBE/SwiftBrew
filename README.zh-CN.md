# SwiftBrew

macOS 上的 [Homebrew](https://brew.sh) 图形化管理工具，基于 SwiftUI。

> **说明：** 截至提交 [`40d8606`](https://github.com/WHYBBE/SwiftBrew/commit/40d8606590e64965bf199f7bacf8739de620100a) 的代码由 [GLM 5.1](https://zhipuai.cn/) 编写。

[English](README.md)

## 功能

- **包管理**：浏览已安装 Formulae / Casks，筛选可更新包，查看详情并安装 / 卸载 / 升级
- **搜索**：搜索 Homebrew 包并一键安装
- **运维操作**：更新、升级、Doctor、Cleanup、Leaves、Autoremove、Missing；pin/unpin，实时日志
- **服务**：列出 / 启动 / 停止 / 重启 Homebrew services
- **源 (Tap)**：浏览已安装 Tap，添加 / 移除第三方源
- **Brewfile**：导出清单 / 从 Brewfile 安装
- **包操作**：安装 / 卸载（反向依赖、cask --zap）/ 升级（cask greedy）/ 重装 / pin / link / unlink
- **列表**：可更新筛选与橙色标记；依赖树叶子包过滤
- **设置**：中英文、明暗主题、HTTP/SOCKS 代理、列表快速 / 精确模式

## 要求

- **仅支持 Apple Silicon Mac**（arm64），**不支持** Intel（x86_64）Mac
- macOS 14+
- [Homebrew](https://brew.sh) 路径为 `/opt/homebrew/bin/brew`
- Xcode（用于从源码构建）

> 应用关闭了 App Sandbox，以便调用本机 `brew` 命令。

## 构建与运行

### Swift Package Manager

```bash
swift build
swift run SwiftBrew
```

### Xcode

```bash
open Package.swift
# 或: open SwiftBrew.xcodeproj
```

选择目标 **SwiftBrew**，⌘R 运行。

## 项目结构

```
SwiftBrew/
├── SwiftBrewApp.swift          # 应用入口
├── AppState.swift              # 全局状态（语言 / 主题 / 列表模式）
├── Models/                     # 数据模型、JSON DTO、L10n
├── Services/
│   ├── BrewService.swift       # 进程执行、缓存、取消
│   ├── BrewService+Packages.swift
│   ├── BrewService+Operations.swift
│   ├── BrewService+Dependencies.swift
│   └── AppPermissionChecker.swift
├── ViewModels/                 # 列表 / 搜索 / 运维 / 依赖
└── Views/                      # 各 Tab 与设置界面
```

## 技术要点

- SwiftUI + MVVM（`ObservableObject` / `@StateObject`）
- `BrewService` 为 actor，通过 `Process` 调用 `brew`，支持流式日志
- 内置中英文文案（`L10n`），代理配置注入子进程环境变量
