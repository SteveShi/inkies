<p align="center">
  <img src="inkies/Assets.xcassets/AppIcon.appiconset/mac_512@2x.png" alt="Inkies 图标" width="128" />
</p>

<h1 align="center">Inkies</h1>

<p align="center">
  <a href="README.md">English</a> | <strong>简体中文</strong>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.1-red.svg" alt="许可证：MITNC-1.1" /></a>
  <a href="project.yml"><img src="https://img.shields.io/badge/macOS-14.6%2B-blue.svg" alt="macOS 14.6+" /></a>
  <a href="project.yml"><img src="https://img.shields.io/badge/Swift-6.0-orange.svg" alt="Swift 6.0" /></a>
  <a href="https://github.com/SteveShi/inkies/releases"><img src="https://img.shields.io/github/v/release/SteveShi/inkies" alt="GitHub Release" /></a>
</p>

**Inkies** 是一款原生 macOS 编辑器与实时预览工具，面向 [inkle](https://www.inklestudios.com/) 推出的 [Ink](https://www.inklestudios.com/ink/) 叙事脚本语言。应用基于 SwiftUI、AppKit 与离线进程内 `ink-full.js` 编译器（`inkjs@2.4.1`，`inkVersion 21`）构建，零外部依赖，开箱即可编写与试玩。

## 界面预览

<p align="center">
  <img src="docs/screenshots/workspace-light.png" alt="Inkies 亮色模式主界面：侧边栏、语法高亮编辑器、实时预览与大纲检查器" width="100%" />
  <br />
  <sub>亮色模式工作区：侧边栏、编辑器、实时预览、Liquid Glass 浮动控制条与顶部固定的<strong>大纲</strong>检查器</sub>
</p>

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/workspace-dark.png" alt="Inkies 暗色模式与实时变量监视器" />
      <br />
      <sub>暗色模式：实时<strong>变量</strong>监视器与 <code>#</code> 标签胶囊</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/goto-anything.png" alt="快速跳转面板（⌘P）" />
      <br />
      <sub><strong>快速跳转</strong>（<code>⌘P</code>）：直达节点、函数与剧本</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/settings-general.png" alt="设置 - 通用页签：迷你窗口外观卡片与预览开关" />
      <br />
      <sub><strong>设置 → 通用</strong>（<code>⌘,</code>）：外观卡片与预览选项</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/settings-compiler.png" alt="设置 - 编译器页签：内置 ink-full.js 与可选本机 inklecate" />
      <br />
      <sub><strong>设置 → 编译器</strong>（<code>⌘,</code>）：编译引擎切换</sub>
    </td>
  </tr>
</table>

## 功能特性

- **进程内编译器（零依赖开箱即用）**：通过 JavaScriptCore 直接调用内置 `ink-full.js`（`inkjs@2.4.1`，`inkVersion 21`）进行实时编译，无临时文件磁盘 I/O。如需对齐特定版本的本机 `inklecate`，可在**设置（`⌘,`）→ 编译器**中切换外部可执行文件，支持自动探测（Homebrew、`Inky.app`、`~/.local/bin`）、Security-Scoped Bookmark 持久化、选择即冒烟验证与一键回退内置引擎。
- **增量无重载实时预览**：WebView 外壳仅加载一次，剧本编辑、外观切换、标签显隐与节点跳转均通过 JS Bridge 增量同步，自动保留试玩进度。支持回退一步（`⌥⌘←`）、重头试玩（`⌘R`）、底部浮动控制条起播节点选择与 `# Tags` 显隐切换、暂停实时编译与手动编译，以及官方 Inky 标签（`# CLEAR`、`# TITLE:`、`# CLASS:`）。
- **对标 Inky 的检查器与快速跳转**：右侧三页签检查器（`⌥⌘I`）顶部固定分段控制器，集成**问题**（`ERROR`、`WARNING`、`TODO` 与运行时错误，支持点击跳行和 `⌘.` 下一个问题）、**大纲**（Knot、Stitch 与 Function 导航及直达试玩）和**变量**（实时监视 `VAR` / `LIST` 变化），并配备居中式**快速跳转**面板（`⌘P`）。
- **完整的 Ink 1.1+ 编辑体验**：基于原生 `NSTextView`，完整高亮带参 Knot/Function、中文等 Unicode 标识符、多级选择与汇合点、抑制括号 `[...]`、Tunnel/Thread/Glue、列表运算符、内置函数、转义符与 `TODO:` 标记。配备带问题指示与悬停提示的行号标尺、底部浮动状态条（`Live` / `Paused`、错误/警告/TODO 计数与光标行列号）、原生查找替换（`⌘F` / `⌥⌘F`）、保留撤销栈的 Ink 代码片段菜单、同库 `INCLUDE` 解析、`EXTERNAL` 自动预览桩、内置示例剧本及官方 `GenerateStats()` 文档统计（`⇧⌘C`）。
- **原生 macOS 与 Liquid Glass 界面**：可折叠 `NavigationSplitView` 侧边栏与搜索过滤、精简的三组工具栏（回退与重头试玩 | 导出 | 检查器）、macOS 26 原生 Liquid Glass 底部浮动胶囊与分组工具栏（macOS 14.6 至 15 自动回退为 `.regularMaterial`）、由 `AppAppearanceController` 驱动的跟随系统 / 浅色 / 暗色外观实时同步（可在**设置（`⌘,`）→ 通用**或菜单栏**显示 → 外观**中切换）、全套 WCAG AA+ 配色，以及原生双页签设置窗口（**通用**与**编译器**）。
- **多格式导出与系统集成**：支持导出 Ink 源码（`.ink`，`⌘E`）、编译产物（`.json`，`⌘J`）及独立可试玩网页（`.html`，`⌘B`）；支持从访达直接打开 `.ink` 文件，帮助菜单内置版本更新说明，并集成 Sparkle 2 自动更新。
- **双语本地化**：基于 `Localizable.xcstrings` 提供完整的**英文**与**简体中文（`zh-Hans`）**界面。

## 安装方式

### 系统要求

- **macOS 14.6 (Sonoma) 或更高版本**（Universal 通用安装包，同时支持 Apple Silicon 与 Intel；在 macOS 26 Tahoe 上启用原生 Liquid Glass 视觉效果）。
- **无需安装外部编译器。**如确需使用本机 `inklecate`，可先安装（例如 `brew install inkle/inkle/inklecate`），再于**设置（`⌘,`）-> 编译器**中指定路径。

### Homebrew 安装

```bash
brew tap SteveShi/tap
brew install --cask inkies
```

### 直接下载

前往 [GitHub Releases](https://github.com/SteveShi/inkies/releases) 下载最新的 Universal 或 Apple Silicon 版本 DMG/ZIP。后续可通过菜单栏**Inkies -> 检查更新…**（Sparkle 2）自动升级。

## 常用快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘N` | 新建 Ink 文件 |
| `⌘S` | 保存项目 |
| `⌘W` | 关闭窗口 |
| `⌘P` | 快速跳转 |
| `⌥⌘I` | 开关右侧检查器 |
| `⌘.` | 跳转到下一个问题 |
| `⌘F` / `⌥⌘F` | 查找 / 查找与替换 |
| `⌥⌘←` | 故事回退一步 |
| `⌘R` | 重头试玩 |
| `⇧⌘C` | 字数与文档统计 |
| `⌘E` / `⌘J` / `⌘B` | 导出 `.ink` / `.json` / `.html` |
| `⌘,` | 打开设置 |

## 从源码构建

`inkies.xcodeproj` 由 [project.yml](project.yml) 本地生成，不纳入 Git 追踪。

### 环境要求

- macOS 14.6+
- Xcode 16+（Swift 6.0）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）

### 构建步骤

```bash
git clone https://github.com/SteveShi/inkies.git
cd inkies
sh scripts/generate_project.sh
open inkies.xcodeproj
```

在 Xcode 中按 **⌘R** 运行，或通过命令行构建：

```bash
xcodebuild -project inkies.xcodeproj -scheme inkies -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

## 技术栈

- **Swift 6.0、SwiftUI 与 AppKit**：原生 macOS 界面、设置窗口与 `NSTextView` 编辑器
- **SwiftData**：本地剧本库持久化存储
- **JavaScriptCore 与 InkJS**：离线进程内 `ink-full.js` 编译器与运行时
- **WebKit（`WKWebView`）**：增量交互式故事预览
- **Sparkle 2**：应用内自动更新
- **XcodeGen**：基于 `project.yml` 的声明式工程生成

## 许可证

本项目采用 **MIT + No Capture License (MITNC-1.1)**（`SPDX-License-Identifier: LicenseRef-MITNC-1.1`，源码可用许可证）发布。完整条款请参阅 [LICENSE](LICENSE)。

## 致谢

- 感谢 [inkle](https://github.com/inkle) 打造 Ink 叙事脚本语言与 Inky 渲染规范。
- 感谢 [inkjs](https://github.com/y-less/inkjs) 维护者提供 JavaScript 编译器与运行时。
- 感谢 [Sparkle](https://github.com/sparkle-project/Sparkle) 提供 macOS 自动更新框架。
