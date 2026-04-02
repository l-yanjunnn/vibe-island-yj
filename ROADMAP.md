# Vibe Island YJ — 实践路径与执行日志

## 项目概述

从零构建一个 macOS Dynamic Island 风格的 AI 编程助手监控面板，核心功能对标 Vibe Island。

**技术栈：** Swift 5.9+ / SwiftUI + AppKit / macOS 14.0+

---

## 实践路径

### Phase 1：最小可用 — Notch UI + 假数据

**目标：** 把 UI 壳子跑起来，验证 Notch 面板的技术可行性

**实现清单：**
- [x] 项目骨架（Swift Package + build 脚本 + Info.plist）
- [x] AppDelegate — NSApplication 生命周期管理，LSUIElement 无 Dock 图标
- [x] NotchWindowController — NSPanel 悬浮窗口，固定在屏幕顶部刘海位置
- [x] NotchContentView — SwiftUI 视图，收起态（小胶囊）/ 展开态（会话面板）
- [x] NotchViewModel — 状态管理，hover 检测，展开/收起动画
- [x] SessionModel — 会话数据模型 + Mock 数据
- [x] SettingsMenu — 右键菜单（Quit / About）
- [x] build.sh — 编译 + 打包 .app bundle

**技术要点：**
- `NSPanel` + `.nonactivatingPanel` + `.fullSizeContentView` 实现悬浮不抢焦点
- `NSScreen.main.visibleFrame` 定位刘海区域
- `NSTrackingArea` 实现鼠标进出检测
- SwiftUI `withAnimation(.spring())` 实现展开/收起弹性动画

### Phase 2：接入真实数据 — Hook + Socket（待开始）

**目标：** 能监控真实 Claude Code 会话

**实现清单：**
- [ ] Unix Domain Socket Server
- [ ] Claude Code Hook 脚本（自动写入 ~/.claude/settings.json）
- [ ] Hook 事件解析（SessionStart / UserPromptSubmit / PreToolUse / PostToolUse / Stop）
- [ ] SessionStore 会话状态机（idle → running → waiting_approval → done → error）
- [ ] 实时 UI 刷新

**数据流：**
```
Claude Code → Hook 脚本 → Unix Socket → SocketServer → SessionStore → NotchViewModel → UI
```

### Phase 3：交互能力 — 跳转 + 审批 + 音效（待开始）

**目标：** 从"看"变成"用"

**实现清单：**
- [ ] 终端跳转（AppleScript 控制 iTerm2/Terminal.app）
- [ ] 权限审批 UI（Allow / Deny / Always Allow）
- [ ] AskUserQuestion 回答 UI
- [ ] 音效系统（7 类事件，AVAudioPlayer）
- [ ] 全局热键（展开/收起 Notch）

### Phase 4：打磨（按需）

- [ ] 完整设置面板
- [ ] Onboarding 引导流
- [ ] 多终端支持（Ghostty / Warp / Kitty）
- [ ] IDE Extension（VS Code / Cursor）
- [ ] 开机自启动（ServiceManagement）
- [ ] Confetti 庆祝动画

---

## 执行日志

### 2026-04-03 — Phase 1 启动

**做了什么：**
1. 分析 Vibe Island.app 的二进制结构，提取全部 Swift 类名、本地化字符串、依赖关系
2. 梳理出完整功能清单（Notch 面板、会话监控、权限审批、终端跳转、音效、Hook 通信）
3. 确定 4 阶段实施路径
4. 搭建 Phase 1 项目骨架，实现 Notch UI + Mock 数据

**架构决策：**
- 使用 Swift Package Manager 而非 Xcode 项目，保持轻量
- 通过 build.sh 脚本创建 .app bundle，避免 Xcode 依赖
- AppKit（NSPanel）+ SwiftUI（视图层）混合架构：NSPanel 提供窗口级控制，SwiftUI 负责 UI 渲染
- 会话模型使用 ObservableObject + @Published，为 Phase 2 的实时数据接入做准备

**关键发现（来自反编译分析）：**
- Vibe Island 使用 Unix Domain Socket 而非 TCP/WebSocket 做本地通信
- Hook 脚本嵌入在二进制中（strings 可见完整 JS 代码），自动写入 Claude Code 配置
- 终端跳转通过 AppleScript 实现（对 iTerm2/Terminal.app），IDE 跳转通过 VS Code Extension
- 权限审批通过 localhost HTTP 回调实现（`http://localhost:{port}/permission/{id}/reply`）
- Bridge 辅助进程负责环境变量采集和终端 Tab 标题管理

### 2026-04-03 — Phase 2 启动

**Phase 1 验收结果：** 用户反馈体验不错，Notch 面板展开/收起动画流畅，UI 信息密度合理。

**Phase 2 目标：** 将 Mock 数据替换为真实 Claude Code 会话数据

**实现思路：**
1. 在 app 内启动 Unix Domain Socket Server，监听 `/tmp/vibe-island-yj.sock`
2. 编写 Hook 脚本（shell），配置到 Claude Code 的 `~/.claude/settings.json`
3. Hook 脚本在每个事件（SessionStart, Stop, PreToolUse, PostToolUse, Notification 等）发生时，通过 `nc -U` 或 `socat` 向 socket 发送 JSON
4. SocketServer 解析 JSON，更新 SessionStore，UI 自动刷新

**做了什么：**
- 实现 SocketServer.swift — Unix Domain Socket 异步监听
- 实现 HookInstaller.swift — 自动配置 Claude Code hooks
- 编写 hook 脚本 — 采集事件信息并发送到 socket
- 改造 SessionStore — 从 mock 数据切换到实时数据驱动
- 改造 AppDelegate — 启动时自动安装 hooks + 启动 socket server

**验证结果：** 手动 nc 测试通过，新建 Claude Code 会话被实时监控到。

### 2026-04-03 — Phase 3 启动

**目标：** 终端跳转 + 权限审批 + 音效 + 全局热键

**实现思路：**
1. **权限审批**：PermissionRequest hook 改为阻塞式 — hook 脚本发送事件后轮询决策文件，
   app 写入决策后 hook 脚本读取并输出到 stdout，Claude Code 执行决策
2. **终端跳转**：通过 AppleScript 聚焦 iTerm2/Terminal.app 的匹配 session
3. **音效**：使用 macOS 系统音效 + AVAudioPlayer，7 个事件类别各分配音效
4. **全局热键**：Carbon RegisterEventHotKey，⌘⇧N 展开/收起

**做了什么：**
- 实现 ApprovalManager.swift — 管理待审批队列，写入决策文件
- 重构 hook 脚本 — PermissionRequest 阻塞等待决策，其他事件 fire-and-forget
- 实现 TerminalJumper.swift — AppleScript 控制 iTerm2/Terminal.app 聚焦
- 实现 SoundManager.swift — 事件音效播放
- 实现 HotKeyManager.swift — 全局快捷键
- 改造 NotchContentView — 审批按钮、点击跳转、音效状态
- 改造 AppDelegate — 串联所有新组件

**验证结果：** 音效播放正常，审批按钮展示正常，⌘⇧N 热键可用，终端跳转可用。

### 2026-04-03 — Phase 4 启动

**目标：** 完整设置面板、Onboarding 引导、多终端支持、开机自启动

**实现清单：**
- 完整 Settings 窗口（SwiftUI Sheet）：显示器选择、布局切换、音量滑块、Hook 管理
- Onboarding 首次启动引导（环境检测 → 功能介绍 → 开始）
- 多终端跳转支持（Ghostty / Warp / VS Code / Cursor 内置终端）
- 开机自启动（SMAppService / ServiceManagement）
- 会话自动清理（已结束会话 5 分钟后淡出）
- Confetti 庆祝动画（会话全部完成时触发）

**做了什么：**
- 实现 SettingsWindow.swift — 完整设置面板
- 实现 OnboardingWindow.swift — 首次启动引导流
- 扩展 TerminalJumper — 支持 6 种终端/IDE
- 实现 ConfettiView — 完成庆祝动画
- 添加开机自启动支持
- 改造 AppDelegate — 串联 Phase 4 组件
