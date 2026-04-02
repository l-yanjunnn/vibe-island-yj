# Vibe Island YJ

macOS Dynamic Island 风格的 AI 编程助手监控面板。实时监控 Claude Code 会话状态，直接在刘海区域审批权限、跳转终端。

## 功能

- **Notch 动态岛** — 屏幕顶部刘海区域悬浮面板，hover 展开/收起
- **实时会话监控** — 通过 Hook 自动追踪所有 Claude Code 会话
- **权限审批** — 直接在面板中 Allow / Deny，不用切窗口
- **终端跳转** — 点击会话行跳到 iTerm2 / Terminal.app 对应 tab
- **音效反馈** — 7 类事件音效（可开关）
- **全局热键** — ⌘⇧N 切换面板
- **自动行为** — 需审批时自动展开，审批后自动收起，完成时 Confetti 庆祝

## 系统要求

- macOS 14.0 (Sonoma) 或更高
- Xcode Command Line Tools（安装脚本会自动检测）
- Claude Code CLI

## 安装

### 方式 A：源码安装（推荐）

```bash
# 1. 获取项目文件夹（复制、git clone、或 AirDrop）
# 2. 运行安装脚本
cd "Swift Package_YJ"
bash install.sh
```

安装脚本会自动：编译 → 打包 .app → 安装到 /Applications → 启动 → 配置 Claude Code hooks

### 方式 B：直接复制 .app

如果有人已经编译好了：

```bash
# 1. 把 "Vibe Island YJ.app" 拖到 /Applications
# 2. 移除 macOS 隔离标记（未签名 app 必须）
xattr -dr com.apple.quarantine "/Applications/Vibe Island YJ.app"
# 3. 双击打开
```

## 首次启动

1. **辅助功能权限** — 系统弹窗 → "打开系统设置" → 隐私与安全性 → 辅助功能 → 打开 Vibe Island YJ
2. **自动化权限** — 首次点击跳转时系统会询问是否允许控制 iTerm2 → 允许
3. **Onboarding** — 4 页引导（环境检测 → 功能介绍 → 开始）
4. 完成后 Notch 面板出现在屏幕顶部

## 使用

| 操作 | 方法 |
|------|------|
| 展开面板 | 鼠标 hover 到屏幕顶部刘海区域 |
| 收起面板 | 鼠标移开（400ms 后自动收起） |
| 切换面板 | ⌘⇧N |
| 审批权限 | 面板展开时点 Allow / Deny / Always |
| 跳转终端 | 点击会话行 |
| 设置 | 菜单栏 ✦ 图标 → Settings |
| 开关音效 | 菜单栏 ✦ 图标 → Sound: On/Off |

## 卸载

```bash
bash uninstall.sh
```

会清理：app、hook 脚本、socket 文件、Claude Code settings 中的 hook 条目。不影响 Claude Code 其他配置。

## 项目结构

```
Swift Package_YJ/
├── install.sh / uninstall.sh  — 安装/卸载
├── build.sh                   — 编译打包
├── Package.swift              — Swift Package 配置
├── Resources/Info.plist       — App 元数据
├── Sources/VibeIslandYJ/
│   ├── main.swift              — 入口
│   ├── AppDelegate.swift       — 生命周期 + 权限 + 组件串联
│   ├── SessionModel.swift      — 会话数据模型 + 事件状态机
│   ├── HookEvent.swift         — Hook 事件 JSON 解码
│   ├── SocketServer.swift      — Unix Domain Socket 监听
│   ├── HookInstaller.swift     — Claude Code Hook 自动安装
│   ├── ApprovalManager.swift   — 权限审批决策管理
│   ├── NotchViewModel.swift    — 面板状态 + 自动展开/收起
│   ├── NotchContentView.swift  — SwiftUI 视图
│   ├── NotchWindowController.swift — NSPanel 悬浮窗
│   ├── TerminalJumper.swift    — AppleScript 终端跳转
│   ├── SoundManager.swift      — 7 类事件音效
│   ├── HotKeyManager.swift     — ⌘⇧N 全局热键
│   ├── SettingsWindow.swift    — 设置面板
│   ├── OnboardingWindow.swift  — 首次引导
│   └── ConfettiView.swift      — 完成庆祝动画
└── ROADMAP.md                  — 开发路线图 + 执行日志
```

## 工作原理

```
Claude Code ──hook──→ hook.sh ──socket──→ SocketServer ──→ SessionStore ──→ NotchUI
                         ↑                                       │
                    polls file                              writes file
                         ↑                                       │
                    decision.json ←── ApprovalManager ←── Button click
```

1. App 启动时将 hook 脚本写入 `~/.vibe-island-yj/hook.sh`，并注册到 `~/.claude/settings.json`
2. Claude Code 每个事件（SessionStart、ToolUse、PermissionRequest 等）触发 hook
3. Hook 脚本通过 Unix Socket 发送事件 JSON 到 app
4. App 更新 UI；对于 PermissionRequest，hook 脚本阻塞等待决策文件
5. 用户点击 Allow/Deny → app 写入决策文件 → hook 脚本读取并返回给 Claude Code
