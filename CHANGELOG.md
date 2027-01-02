# Changelog

All notable changes to this project will be documented in this file.

## [2.1.0] - 2027-01-02

### Added
- **Library Export & Import (`.ink` Folder, `.inkiesbackup`, `.inkiesvault`)**: Export the entire story library either as an open plain-text `.ink` folder (with `manifest.json` for Git and `INCLUDE` workflows), a compressed single-file `.inkiesbackup` archive, or an encrypted `.inkiesvault` file. Supports Smart Merge (preserving local edits with conflict copies and `INCLUDE` reference notices), Import as Copies, and Replace All (with an automatic pre-replace safety backup).
- **Zero-Dependency AES-256-GCM Encryption**: End-to-end encryption for `.inkiesvault` exports, automatic backups, and synced story files using `CryptoKit` AES-256-GCM (with AAD-authenticated headers) and `PBKDF2-HMAC-SHA256` (600,000 iterations), plus optional macOS Keychain passphrase storage.
- **Automatic Rolling Local Backups & Time-Machine Restore**: Deduplicated local snapshots on quit and on hourly/daily schedules with configurable retention (`10 / 20 / 50`), custom backup directory support via Security-Scoped Bookmarks, and a two-pane Restore sheet for single-story copy restore or full-library rollback.
- **Folder-Based Per-Document Atomic Sync**: Multi-Mac bidirectional sync over any synced folder (iCloud Drive, Dropbox, Syncthing, or mounted NAS) using per-story atomic files, tombstone delete propagation, iCloud Drive `.icloud` placeholder download awareness, and deterministic three-way conflict resolution with preserved conflict copies.
- **Unified Library Settings Tab & Quick Entry Points**: Consolidated Export/Import, Automatic Backups, Encryption, and Folder Sync into a single macOS HIG **Library** tab in Settings (`⌘,`), paired with File menu shortcuts (`⇧⌘E` / `⇧⌘I`), toolbar Export menu integration, and a compact sidebar sync status footer when sync is enabled.

---

### Chinese
### 新增
- **文档库导出与导入（明文 `.ink` 文件夹 / `.inkiesbackup` / `.inkiesvault`）**：支持将整个文档库导出为开放可读的 `.ink` 文件夹（附带 `manifest.json`，便于 Git 管理与 `INCLUDE` 协作）、单文件压缩归档 `.inkiesbackup` 或加密归档 `.inkiesvault`；导入支持智能合并（保留本地修改、生成冲突副本并提示 `INCLUDE` 引用）、作为副本导入及全量替换（替换前强制自动生成安全备份）。
- **零依赖 AES-256-GCM 端到端加密**：基于原生 `CryptoKit` AES-256-GCM（Header 绑定 AAD 防篡改）与 `PBKDF2-HMAC-SHA256`（600,000 次迭代），覆盖 `.inkiesvault` 导出、自动加密备份与加密文件夹同步，支持将口令可选保存至 macOS 钥匙串。
- **自动滚动本地备份与时光机恢复**：退出应用及按小时/按天自动执行基于内容哈希去重的本地快照，支持自定义备份目录、`10 / 20 / 50` 份滚动保留，以及双栏备份恢复弹窗（支持单篇恢复为副本或整库回滚）。
- **文件夹单文档原子同步**：支持通过 iCloud 云盘、Dropbox、Syncthing 或 NAS 挂载目录实现多台 Mac 双向同步；每篇故事独立原子写入避免 SQLite 损库，支持删除墓碑同步、iCloud `.icloud` 占位文件按需下载检测及确定性冲突收敛（自动保留冲突副本不丢字）。
- **统一「文档库」设置页签与快捷入口**：将导出/导入、加密、自动备份与文件夹同步集中收口在设置（`⌘,`）的单个「文档库」选项卡内，同步补齐菜单栏快捷键（`⇧⌘E` / `⇧⌘I`）、工具栏导出菜单分区及开启同步时的侧边栏状态底栏。

## [2.0.3] - 2027-01-02

### Fixed
- **Editor & Preview Bottom Bar Clearance**: Replaced overlapping `.overlay` floating bars with non-overlapping `VStack` containers matching each canvas background so editor lines and story choices no longer sit behind the `Live` / issue counter / `Ln, Col` or `Start` / `# Tags` capsules. Also added `scroll-padding-bottom` to the preview and exported web CSS for comfortable end-of-story scroll clearance.
- **Initial Editor Caret Position**: Reset selection to the start of the document (`Ln 1, Col 1`) when opening a story in `InkTextView` instead of landing at the end of the file.

### Changed
- **Documentation & Screenshots**: Added desensitized v2.0.x Light/Dark workspace, Go to Anything, and Settings screenshots to `docs/screenshots/`, and updated `README.md`, `README.zh-CN.md`, and `CONTRIBUTING.md` to reflect the current app.

---

### Chinese
### 修复
- **编辑器与预览区底部浮动栏遮挡修复**：将 `EditorStatusBar` 与 `PreviewControlBar` 从 `.overlay` 叠层改为与各自画布同色的 `VStack` 无叠层布局，避免正文与剧情选项穿到 `Live` / 问题计数 / 行列号及 `Start` / `# Tags` 胶囊下方；同时为预览与导出网页补充 `scroll-padding-bottom`，滚动到底部留白更舒适。
- **打开文档初始光标位置修复**：在 `InkTextView` 载入高亮文本后将光标重置为文首（`Ln 1, Col 1`），避免默认落在文件末尾。

### 变更
- **文档与截图更新**：新增脱敏后的亮色/暗色工作区、快速跳转及设置界面实机截图（`docs/screenshots/`），并同步更新 `README.md`、`README.zh-CN.md` 与 `CONTRIBUTING.md`。

## [2.0.2] - 2026-12-30

### Fixed
- **Inspector Header Alignment**: Fixed the Issues / Outline / Variables segmented picker vertically centering in the middle of the right Inspector when tabs display an empty state; the segmented control now stays pinned to the top while empty states fill and center within the remaining area.

---

### Chinese
### 修复
- **右侧检查器顶部对齐修复**：修复检查器在空态时顶部「问题 / 大纲 / 变量」分段控制器被垂直居中到栏位中间的问题，现已固定在顶部并由内容区与空态视图自然撑满剩余空间。

## [2.0.1] - 2026-12-30

### Fixed
- **System Appearance Live Sync**: Replaced `.preferredColorScheme(nil)` with a unified `AppAppearanceController` driving `NSApplication.shared.appearance`, observing `effectiveAppearance` via KVO and `AppleInterfaceThemeChangedNotification` so switching macOS between Light and Dark mode refreshes the titlebar, sidebar, editor, line-number ruler, syntax highlighting, and preview WebView together without stale surfaces.

### Changed
- **Redesigned Multi-Tab Settings (`⌘,`)**: Upgraded Settings into a native Apple HIG two-tab window (**General** and **Compiler**), featuring macOS-style mini-window appearance cards (`Match System`, `Light Mode`, `Dark Mode`), live compilation & tag visibility toggles, and a refined card layout for built-in `ink-full.js` vs local `inklecate` configuration.
- **Cleaner Main Toolbar**: Moved appearance switching from the top-right toolbar into Settings (while keeping the View → Appearance menu shortcut).

---

### Chinese
### 修复
- **跟随系统外观动态切换同步**：新增 `AppAppearanceController` 统一驱动 `NSApplication.shared.appearance`，并结合 `effectiveAppearance` KVO 与 `AppleInterfaceThemeChangedNotification` 实时同步，彻底修复 macOS 在亮色与暗色之间切换时标题栏、侧边栏、编辑器、行号标尺、语法高亮与预览 WebView 刷新不完全的问题。

### 变更
- **重构原生多标签设置界面（`⌘,`）**：升级为符合 Apple HIG 的双页签设置窗口（**通用** / **编译器**），新增仿 macOS 系统设置的迷你三栏窗口外观卡片（跟随系统 / 明亮模式 / 暗黑模式）、实时编译与标签显示开关，以及更清晰的编译引擎与本机 `inklecate` 卡片排版。
- **精简主窗口右上角工具栏**：将主题切换移入设置界面（保留菜单栏「显示 → 外观」入口），使右上角工具栏更清爽聚焦。

## [2.0.0] - 2026-12-30

### Added
- **In-Process `ink-full.js` Compiler (JavaScriptCore)**: Replaced the 131 MB bundled `.NET` `inklecate` binary with offline `inkjs@2.4.1` (`ink-full.js`, 243 KB, `inkVersion 21`), cutting app bundle size by >130 MB and accelerating large-story compilation by 4x with zero disk I/O.
- **Optional Local `inklecate` Settings (`⌘,`)**: Added native macOS Settings allowing teams to point to a local `inklecate` binary with Security-Scoped Bookmarks, auto-detection (Homebrew / Inky.app / `~/.local/bin`), smoke-test validation, and one-click fallback to the built-in compiler.
- **Apple HIG & macOS 26 Native Liquid Glass**: Collapsible `NavigationSplitView` sidebar with native `.searchable`, `ContentUnavailableView` empty states, macOS 26 `GlassEffectContainer` / `.glassEffect` floating editor & preview capsules, and `ToolbarSpacer` grouped toolbars (with graceful `.regularMaterial` fallback on macOS 14.6–15).
- **Inky-Grade Inspector & Navigation (`⌥⌘I` / `⌘P`)**: Added a three-tab right Inspector (**Issues** for `ERROR`/`WARNING`/`TODO` + runtime diagnostics with click-to-jump, **Outline** for knots/stitches/functions with play-from-node, and live **Variables** watcher) plus a centered **Go to Anything** (`⌘P`) command sheet.
- **System / Light / Dark Appearance**: Added toolbar and menu appearance switcher (`Match System`, `Light Mode`, `Dark Mode`) with a unified WCAG AA+ palette (all 46 editor/syntax/preview color pairs verified >= 5.03:1) and flicker-free live WebView theme updates.
- **Full Ink 1.1+ Syntax & Engine Parity**: Upgraded `InkHighlighter` and `InkSnippets` for parameterized knots/functions, Unicode identifiers, space-separated nested choices/gathers, suppression brackets `[...]`, tunnels/threads/glue, built-in functions, list operators, escapes, and `TODO:` markers; enabled in-library `INCLUDE`, `EXTERNAL` preview stubs, `ChoosePathString` start-node selection, live tag visibility toggle, and official `GenerateStats()` document statistics.

### Changed
- **Redesigned Top-Right Toolbar**: Replaced 6 ambiguous icons with 3 semantic groups (`Step Back` + `Restart Story` | `Appearance` + `Export` | `Inspector`), moving live-compile controls into the editor's bottom Liquid Glass bar.
- **Incremental Preview Engine**: Loaded the preview WebView shell once and applied story updates, theme changes, tag visibility, and path jumps over the JS bridge without full-page reloads or losing playback progress.
- **Native Editor Find & Cursor Insertion**: Restored `⌘F` / `⌥⌘F` to `NSTextView`'s native find & replace bar, inserted snippets at the caret while preserving Undo history, and added issue tooltips on the line-number ruler.

### Fixed
- Fixed `LineNumberRulerView` painting over `NSTextView` on macOS 14+ where `NSView.clipsToBounds` defaults to `false`.
- Fixed menu items (`Export*`, `Next Issue`, `Tags visible`) that were previously disconnected or placeholder toggles.
- Fixed `updateStory` not syncing `storyContent` for `Restart`/`Undo` after edits.

---

### Chinese
### 新增
- **进程内 `ink-full.js` 编译器（JavaScriptCore）**：用离线打包的 `inkjs@2.4.1`（`ink-full.js`，243 KB，`inkVersion 21`）替代 131 MB 的 `.NET` `inklecate` 二进制，安装包瘦身超过 130 MB，大型剧本热编译提速 4 倍且零磁盘临时文件 I/O。
- **可选本机 `inklecate` 设置界面（`⌘,`）**：新增原生 macOS 设置窗口，支持按需指向本机安装的 `inklecate`，提供 Security-Scoped Bookmark 持久化、标准路径自动探测（Homebrew / Inky.app / `~/.local/bin`）、选择即冒烟验证，以及故障时一键切回内置编译器。
- **Apple HIG 与 macOS 26 原生 Liquid Glass 界面**：可折叠 `NavigationSplitView` 侧边栏与原生 `.searchable` 筛选、`ContentUnavailableView` 空态引导、macOS 26 原生 `GlassEffectContainer` / `.glassEffect` 底部浮动胶囊与 `ToolbarSpacer` 分组工具栏（macOS 14.6–15 自动优雅回退）。
- **对标 Inky 的右侧检查器与快速跳转（`⌥⌘I` / `⌘P`）**：新增三页签检查器（**问题**支持 `ERROR`/`WARNING`/`TODO` 与运行时错误点击跳行、**大纲**支持节点/分支/函数导航与从指定节点直接试玩、**变量**实时监视 `VAR`/`LIST` 变化）以及 `⌘P` 快速跳转面板。
- **跟随系统 / 浅色 / 暗色模式与 WCAG AA+ 可读性**：右上角工具栏与菜单直达外观切换，统一编辑器、行号标尺、语法高亮与预览区语义调色板（全部 46 组配色对比度 ≥ 5.03:1），切换主题零闪烁、不丢试玩进度。
- **Ink 1.1+ 全语法与内核深度适配**：全面升级语法高亮与代码片段（带参 Knot/Function、中文等 Unicode 标识符、多级空格选择/汇合点、抑制括号 `[...]`、Tunnel/Thread/Glue、内置函数、列表运算符、转义符与 `TODO:` 高亮）；支持同库多文档 `INCLUDE`、未绑定 `EXTERNAL` 自动预览桩、起始节点选择、真实 `# tag` 显隐开关与官方精准结构统计。

### 变更
- **重塑右上角工具栏**：将原有 6 个指示不明的图标精简重构为 3 个清晰语义组（回退一步 + 重头试玩 | 外观切换 + 导出 | 检查器开关），实时编译开关移入编辑器底部 Liquid Glass 状态胶囊。
- **增量无重载预览引擎**：WebView 外壳仅加载一次，剧本热更、主题切换、标签开关与节点跳转全走 JS Bridge 增量同步，自动保留/重放试玩进度。
- **原生编辑器查找与光标插入**：`⌘F` / `⌥⌘F` 归还给编辑器原生查找替换栏；代码片段改为在光标处插入并保留 Undo 栈；行号区支持悬停查看问题详情 Tooltip。

### 修复
- 修复 macOS 14+ 中 `NSView.clipsToBounds` 默认为 `false` 导致行号标尺越界遮挡编辑正文的问题。
- 修复菜单栏中未接线或占位的导出、`Next Issue` 与 `Tags visible` 开关。
- 修复编辑剧本后 `Restart` / `Undo` 未同步最新编译内容导致回退到旧版剧本的缺陷。

## [1.1.4] - 2026-07-24

### Added
- **Official Inky Rendering Alignment**: Strictly aligned HTML preview renderer with official inkle Inky template specifications:
  - Supported official `# CLEAR` tag to clear story history container on demand.
  - Supported `# TITLE:` tag to render top-level article heading elements.
  - Supported official `# CLASS:` tags and helper classes (`.italic`, `.bold`, `.centered`, `.right`, `.large`, `.small`, `.hide`).
  - Enabled smooth auto-scrolling (`scrollIntoView`) upon story advancement and choice selection.

---

### Chinese
### 新增
- **官方 Inky 渲染规范完全对齐**: 严格按照 inkle 官方 Inky 渲染模板标准升级 HTML 渲染引擎：
  - 支持官方 `# CLEAR` 标签，按需擦除重置当前故事历史视图。
  - 支持官方 `# TITLE:` 标签，自动解析生成标准文章大标题。
  - 完整支持官方 `# CLASS:` 辅助类（`.italic`, `.bold`, `.centered`, `.right`, `.large`, `.small`, `.hide`）。
  - 新增故事推进与选项点击后的平滑自动滚动效果（`scrollIntoView`）。

## [1.1.3] - 2026-07-24

### Fixed
- **Compiler Process Race & UI Resilience**: Resolved process cancellation interference between main compiler and line-ruler syntax issue analyzer.
- **Preview Rendering Integrity**: Prevented temporary mid-typing compilation errors (e.g., incomplete symbols or missing variables) from clearing previously rendered story content in the WebView.
- **HTML String Escaping**: Wrapped preview string injections in safe JSON array serialization to eliminate JavaScript parsing exceptions caused by multiline error traces.

---

### Chinese
### 修复
- **编译器进程死锁与渲染鲁棒性**: 修复主编译任务与语法分析任务并发执行时的进程抢占打断问题。
- **预览渲染稳定性**: 修复在输入编辑未完成代码（如未闭合变量/跨文件引用）导致临时编译报错时预览画面被抹白重置的问题；渲染器现会保持原有故事界面，并将报错精细定位展示于左侧行号标尺。
- **HTML 字符串安全转义**: 采用安全的 JSON 数组序列化转义，杜绝带换行符的错误栈破坏 WebView JS 脚本语法。

## [1.1.2] - 2026-07-23

### Fixed
- **WhatsNew Sheet Localization**: Configured `WhatsNewSheetView` to strictly resolve user-facing release notes from `Localizable.xcstrings` according to system/app language settings.

---

### Chinese
### 修复
- **WhatsNew 弹窗多语言适配**: 修复 `WhatsNewSheetView` 的多语言显示，确保新特性更新弹窗严格依据系统/应用语言设置从 `Localizable.xcstrings` 动态加载对应语种。

## [1.1.1] - 2026-07-23

### Changed
- **WhatsNew Migration**: Replaced third-party `WhatsNewKit` dependency with a clean native SwiftUI `WhatsNewSheetView`.
- **Codebase Optimization**: Audited and removed legacy debug logging, unneeded cache strings, dead state properties (`isExporting`, `tagsVisible`), and unused placeholder menu items/alerts (`Add watch expression`).
- **File System Resolution**: Streamlined example snippet resource resolution paths.

---

### Chinese
### 变更
- **WhatsNew 原生化迁移**: 移除第三方 `WhatsNewKit` 依赖，替换为零依赖的原生 SwiftUI `WhatsNewSheetView` 弹窗。
- **代码库重构优化**: 审计并清理了遗留调试日志、冗余编译缓存文本、死状态属性（`isExporting`、`tagsVisible`）及未实现的菜单项/弹窗（`Add watch expression`）。
- **资源查找优化**: 简化内置 Ink 示例代码文件的加载路径逻辑。

## [1.1.0] - 2026-05-30

### Added
- **Preview Autorender Controls**: Added play/pause toggle (`pause.circle` / `play.circle`) to the preview toolbar to enable or disable automatic live compilation.
- **Manual Refresh**: Added a refresh button (`arrow.clockwise`) to allow manual recompilation when automatic rendering is disabled.

### Fixed
- **Live Preview Updating**: Resolved an issue where the preview rendering window failed to update in real-time when editing or deleting content in the editor.

---

### Chinese
### 新功能
- **预览自动渲染控制**: 在预览工具栏中增加了播放/暂停开关（`pause.circle` / `play.circle`），用于开启或关闭自动实时编译。
- **手动刷新**: 增加了刷新按钮（`arrow.clockwise`），允许在自动渲染关闭时进行手动编译更新。

### 修复
- **实时预览更新**: 修复了在左侧编辑器中修改或删除内容时，右侧预览渲染窗口无法实时跟随变动的问题。

## [1.0.3] - 2026-05-30

### Fixed
- **Compiler Exec Format Error**: Resolved the `Exec format error` (POSIX error 8, `ENOEXEC`) on Apple Silicon by copying the `inklecate` compiler and DLL dependencies to the standard macOS `Contents/MacOS/` bundle directory and programmatically stripping Gatekeeper quarantine attributes.

---

### Chinese
### 修复
- **编译器执行格式错误**: 修复了 Apple Silicon 平台下的“执行格式错误”（Exec format error），通过将 `inklecate` 编译器及 DLL 依赖迁移至标准 `Contents/MacOS/` 目录，并在运行时自动清除系统 Quarantine 检疫标记以防止被 Gatekeeper 拦截。

## [1.0.2] - 2026-05-23

### Fixed
- **Compiler Stability**: Resolved a pipe-buffer deadlock in the Ink compilation pipeline that could hang large story compilations.
- **Compilation Cache**: Replaced full-text base64 keys with SHA-256 digests to roughly halve cache memory usage.

### Changed
- **Syntax Highlighter**: Rewrote the rule engine — comments and strings are now applied last so embedded `->`, `"..."` and `#` no longer get mis-colored. Added support for stitches (`= name`), tunnel returns (`->->`), text interpolation `{...}`, glue `<>`, choice labels `(name)` and additional keywords (`INCLUDE`, `EXTERNAL`, `END`, `DONE`, `START`, `true`, `false`, `not`, `and`, `or`, `mod`, `ref`, `return`).
- **Editor Performance**: Pre-compiled all highlighter regexes as static constants; debounced re-highlighting on text change (150 ms) for smoother large-document editing.
- **Line Number Ruler**: Cached newline offsets and switched to binary search for the starting line number, removing the per-frame O(N) scan during scroll.

### Added
- **Syntax Smoke Test**: Bundled `Examples/syntax_smoke_test.ink` covering every supported Ink syntax element for visual regression checks.

---

### Chinese
### 修复
- **编译器稳定性**: 修复 Ink 编译流程中管道缓冲区死锁问题,避免大型剧本编译时挂起。
- **编译缓存**: 将基于全文 base64 的缓存键替换为 SHA-256 摘要,缓存内存占用约减半。

### 变更
- **语法高亮**: 重写规则引擎——注释与字符串现在最后应用,内部的 `->`、`"..."`、`#` 不再被错误着色。新增对 stitch(`= name`)、tunnel 返回(`->->`)、文本插值 `{...}`、glue `<>`、选项标签 `(name)` 以及更多关键字(`INCLUDE`、`EXTERNAL`、`END`、`DONE`、`START`、`true`、`false`、`not`、`and`、`or`、`mod`、`ref`、`return`)的支持。
- **编辑器性能**: 所有高亮正则预编译为静态常量;文本变更后的重新高亮加入 150 ms 防抖,大文档编辑更流畅。
- **行号标尺**: 缓存换行符偏移并改为二分查找起始行号,移除滚动时每帧 O(N) 扫描。

### 新功能
- **语法回归样例**: 内置 `Examples/syntax_smoke_test.ink`,覆盖所有受支持的 Ink 语法元素,便于人眼回归。

## [1.0.1] - 2026-05-05

### Changed
- **Compiler Update**: Updated the internal `inklecate` compiler to the latest version for improved stability and performance.
- **Git LFS Integration**: Migrated large binary assets to Git LFS to optimize repository performance.

---

### Chinese
### 变更
- **编译器更新**: 将内置的 `inklecate` 编译器更新至最新版本，提升了稳定性和性能。
- **Git LFS 集成**: 将大型二进制资产迁移至 Git LFS 管理，优化了代码仓库性能。

## [1.0.0] - 2026-03-29

### Added
- **Sparkle Support**: Integrated Sparkle for automated, secure in-app updates.
- **Version 1.0**: Officially reaching the stable release milestone.
- **Improved UX**: Added "Check for Updates..." to the application menu and updated the onboarding experience.

---

### Chinese
### 新功能
- **Sparkle 支持**: 集成了 Sparkle 框架，支持安全且自动的应用内更新。
- **1.0 版本**: 正式达到稳定发布里程碑。
- **用户体验优化**: 在应用菜单中增加了“检查更新...”选项，并更新了新版本特性展示。

## [0.7.3] - 2026-03-10

### 🛠 macOS UI & Logic Restoration
- **Native 3-Column Layout**: Fully restored the macOS three-column architecture (Sidebar | Editor | Preview).
- **Titlebar Separators**: Fixed an issue where titlebar separators would disappear by correctly positioning toolbars and removing conflicting modifiers.
- **Improved Button Layout**: Consolidated all primary actions (Undo, Restart, Search, Export) to the right-most preview column for a cleaner user experience.
- **Undo Logic Fix**: Resolved a critical bug where the "Undo" action in the preview functioned identical to "Restart". It now correctly re-renders the previous story state.
- **Symmetric Layout**: Balanced the default width of the editor and preview columns.

## [0.7.2] - 2026-03-10

### 🆕 New Features
- **HTML Formatting Support**: The story preview now correctly renders standard HTML tags like `<i>` and `<b>` for italicized and bold text.

### 🛠 Refined UI & Fixes
- **Project Structure**: Resolved a spec validation error where `InkIcon.png` was missing by updating the reference to `InkIcon.icns`.

## [0.7.1] - 2026-03-10

### 🛠 Refined UI & Experience
- **Window State Recovery**: The application now remembers its window size and position across launches.
- **Improved Preview Navigation**: Disabled auto-scroll to the bottom in the rendering window during content editing to prevent interference with reading/editing.

## [0.7.0] - 2026-03-09

### 🆕 New Features
- **Ink Syntax Checking**: Integrated real-time syntax validation. Errors and warnings are now visually marked with red and yellow indicators in the line number ruler.
- **Improved Line Number Ruler**: Refined the ruler with a clean, minimalist design as per user feedback, providing better spacing and readability.

### 🛠 Stability & Refined UI
- **Enhanced Rendering**: Fixed a critical issue where the editor text would sometimes disappear due to background rendering interference.
- **Empty State Logic**: Improved navigation behavior to properly clear the editor and selection when all documents are deleted.
- **Project Structure**: Resolved file scope issues and regenerated the Xcode project to ensure all new models (like `InkIssue`) are correctly included.

## [0.6.2] - 2026-02-12

### 🐞 Bug Fixes
- **Persistence**: Fixed data loss after application inactive period by implementing explicit saves and lifecycle-based triggers.
- **Storage Unification**: Moved data storage to `~/Library/Application Support/inkies/` to support non-paid developer accounts and avoid sandbox issues.
- **Cleanup**: Removed remaining debug logs and refined project configuration.

## [0.6.1] - 2026-02-11

### 🐞 Bug Fixes
- **UI Glitches**: Fixed toolbar background disappearing on resize and preview content persistence issues.
- **Localization**: Added missing Chinese translations for "Continue" button and "What's New" content.

## [0.6.0] - 2026-02-11

### 🆕 New Features
- **Real-time Syntax Highlighting**: Added a professional native editor with live highlighting for Ink keywords, choices, tags, and logic.
- **Preview Controls**: Relocated "Undo" and "Restart" functionality to the main toolbar for easier story navigation and testing.
- **What's New Gallery**: Updated the onboarding experience to showcase the latest features.

### 🚀 Performance & UI
- **Flicker-free Rendering**: Implemented a native bridge for incremental WebView updates, ensuring the story state persists during editing.
- **Improved Responsiveness**: Reduced compilation latency and optimized the background build process.
- **Clean Interface**: Removed the debug console and unified the background colors for a premium appearance.

## [0.5.1] - 2026-02-11

### 🚀 Performance Optimizations
- **Faster Rendering**: Implemented compilation caching and optimized WebView updates to significantly improve preview rendering speed.
- **Debounce Optimization**: Reduced debounce time from 600ms to 400ms for more responsive editing experience.

### 🛠 Infrastructure Improvements
- **Included Compiler**: Integrated `inklecate` compiler directly into the app bundle, eliminating the need for users to manually install it.
- **Build System Enhancement**: Updated project configuration to properly include required resources in the application bundle.

### 📦 Repository Cleanup
- **Improved .gitignore**: Updated to exclude unnecessary files and folders, including IDE-specific files, temporary files, and Windows-specific DLLs.

## [0.5.0] - 2026-01-18

### 🚀 Performance & Infrastructure
- **Swift 6.2 Update**: Upgraded the project to Swift 6.2 to leverage the latest language features and performance improvements.
- **Concurrency Safety**: Refactored `InkCompiler` into an `actor` to ensure strict concurrency safety in line with Swift 6 standards.
- **Dependency Optimization**: Evaluated JSON parsing libraries and optimized for performance by maintaining lightweight native string handling.

### 🆕 New Features
- **What's New Gallery**: Integrated `WhatsNewKit` to provide a visually rich overview of new features when users open the app after an update.

## [0.4.0]

### 🎨 Simplified Theme System
- **Cleaner Menu**: The theme selection has been moved up one level for faster access. "Theme" is now a direct picker in the menu bar.
- **Focused Options**: We've removed the "Follow System" option to provide a more predictable manual control over the app's appearance. Choose between **Light Mode** and **Dark Mode**.

### 🛠 Stability and Fixes
- **Build Success**: Resolved critical compilation errors that were affecting the project build pipeline.
- **Improved Reliability**: Fixed issues with HTML generation during web export to ensure consistent output across different themes.

## [0.3.0]

### 🎨 Theme Customization
- **Theme Switching**: Introduced the choice between Follow System, Light Mode, and Dark Mode.
- **Dynamic Preview**: The game preview (WebView) adapts its styling to match the selected theme.

### 🚀 CI/CD Automation
- **Automated Releases**: Basic GitHub Actions setup for Universal App builds and DMG packaging.
