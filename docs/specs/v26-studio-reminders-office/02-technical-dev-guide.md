# 蜜柑 v2.6「捏猫基因 2.0、提醒协同 2.0 与办公护航」技术架构与开发任务文档（Technical & Dev Guide）

> **关联设计**：[v2.6 领域与功能设计文档](01-domain-feature-design.md) · [特性联动同步清单](../../zh-CN/feature-sync-checklist.md) · [AI 协作守则](../../../AGENTS.md)
>
> **参考规范**：[架构说明](../../zh-CN/architecture.md) · [构建与测试指南](../../zh-CN/development.md) · [参与贡献规范](../../../CONTRIBUTING.zh-CN.md)

---

## 1. 架构守则与 5 端同步约束

1. **分层边界不变**：`Sources/Core/` 与 `Sources/Geometry/` 仅允许 `import Foundation` 和 `simd`；`Sources/Rendering/` 额外允许 `Metal`；系统电源、会议进程、热键录制与面板 UI 全部位于 `Sources/Mac/`（与对应 `Windows/` 宿主）。
2. **`CatParams` 布局升级（370 → 371 向量，5 端同步）**：
   - 官方猫已有索引 `0...65` 位置零变动；在自定义头部末尾（索引 `66`）追加 1 个 `float4 eye2`（`rgb` = 自定义右眼色，`w` = `1.0` 表示启用异瞳、`0.0` 表示关闭）；
   - 头部由 `66` 增至 `67`，总向量由 `370` 增至 `371`（`5,936` 字节）；
   - 官方猫的 `eye2` 恒为 `(0,0,0,0)`，Metal 自定义分支由 `MIKAN_CUSTOM` 宏隔离，**保证 13 只官方猫逐像素零差异**；
   - 同步 5 处：`Sources/Geometry/RigPacking.swift`、`Resources/Mikan.metal`、`Tests/Contracts.swift`、`Windows/pet_host.h`、`Windows/shader.py`。
3. **设置焦点**　macOS 14 及以上通过 `focusEffectDisabled()` 关闭导航焦点环。macOS 13 保持兼容。打开设置及切换页面时仅清理设置窗口残留焦点，避开文本编辑和试按键。
4. **标准 MCP 接入**　Mac 通过 Bundle 定位脚本，Windows 使用程序旁的脚本。两端在 `mcpServers.mikan` 中填入 `python3` 与完整路径，复用中英文提示词。服务仅处理 stdio MCP 的五个工具并识别客户端来源，凭据由本机桥接自动管理。

---

## 2. 核心模块技术详设

### 2.1 捏猫基因 2.0 & 契约守门（S1）

1. **`Sources/Core/CustomCat.swift`**：
   - 新增枚举：`enum CatEarStyle: String, Codable, CaseIterable { case straight, folded }`、`enum CatLegStyle: String, Codable, CaseIterable { case standard, short }`、`enum CatBuild: String, Codable, CaseIterable { case slim, standard, chubby }`；
   - `CustomCatRecipe` 新增可选存储属性：`private(set) var ear: CatEarStyle?`、`private(set) var leg: CatLegStyle?`、`private(set) var build: CatBuild?`、`var eye2: RGBColor?`（附带便捷计算属性 `earStyle`、`legStyle`、`bodyBuild`），旧配方 JSON 缺省解码为 `.straight` / `.standard` / `.standard` / `nil`；
   - 同步更新 `aiPromptTemplate` 与 JSON 容错解析（支持别名如 `folded`/`fold`、`short`/`munchkin`、`chubby`/`slim`、`oddEye`/`eye2`）。
2. **`Sources/Core/RecipeShareCode.swift`**：
   - 扩展 `MIKAN1-` 负载编码与解析，兼容旧版无新字段的分享码（读取旧码时默认立耳、标准腿、标准体型、无异瞳）。
3. **`Sources/Core/Options.swift` + `Sources/Geometry/Rig.swift` + `Sources/Geometry/RigPacking.swift` + `Resources/Mikan.metal`**：
   - `Options.resolvedTraits: CatTraits`：官方猫返回 `coat.traits`（原路径不变）；自定义猫基于 `longHair`、`tailStyle`、`earStyle`（`fold = 1`）、`legStyle`（`legs = 0.70`）、`bodyBuild`（调整 `width` 和 `skull` 比例）合成 `CatTraits`；
   - `Rig.swift` 与 `RigPacking.swift` 读取 `o.resolvedTraits`（替代仅用 `o.rigCoat.traits`）；
   - `Mikan.metal` 在 `paintFace` 中：`if (MIKAN_CUSTOM && c.stripe2.w > 0.5 && c.eye2.w > 0.5 && s > 0) eyeCol = c.eye2.rgb;`。
4. **顶部 2.5.1 动作同步（`Sources/Core/SharedActions.swift` + `Sources/Core/TopStage.swift`）**：
   - 盘点 `Pastime.allCases`，将适合顶部栏的 2.5.1 动作（如 `sploot`、`startle`、`yawn` 等）新增 `TopScenario` 枚举值（在既有编号末尾追加，**绝不改变已有编号**）并接入 `TopScenario.activities`、`fit` 投影高度与 `TopStage.step`；
   - 明确定义 `static let desktopOnlyPastimes: Set<Pastime>`（登记仅限桌面的动作并附简短注释）。
5. **契约守门测试（`Tests/Contracts.swift`）**：
   - 校验 `Pastime.allCases` 中每一个动作都必须出现在 `TopScenario.activities.compactMap(\.pastime)` 或 `TopScenario.desktopOnlyPastimes` 之一；
   - 校验 `Coat.allCases` 中已有的解剖基因维度（`fold > 0`、`legs < 0.9`、`mane > 0`、`bobtail`、`pattern == .oddEye`、`width` 差异）在 `CustomCatRecipe` 与 `aiPromptTemplate` 中均有对应能力覆盖。
6. **Mac & Windows 工坊 UI**：
   - `Sources/Mac/CatStudioView.swift` 在外形页签增加耳朵、腿长、体型分段选择与异瞳色块开关；
   - 同步 `Windows/studio.c`、`Windows/MotionBridge.swift`、`Resources/Interface.json` 与 `Windows/shader.py`。

### 2.2 提醒与 Agent 协同 2.0 + 气泡防遮挡（S2）

1. **气泡零遮挡避让算法（`Sources/Core/BubbleLayout.swift` 或 `BubblePanel.swift` + `Motion.swift`）**：
   - 在 `Sources/Core/` 抽取纯函数几何布局计算（便于确定性单测！）：输入 `catCenter: V2`、`effectiveSize: Float`、`hasHat: Bool`、`onTop: Bool`、`pinned: Bool`、`cardSize: V2`、`visibleFrame: V4`、`topLimitY: Float`，输出最终卡片矩形 `cardOrigin`、气泡尖角位置与方向（`bottom` / `top` / `left` / `right` / `none`）；
   - 猫咪视觉包围盒 `catBounds` 充分留白（桌面上方留出耳尖与头饰 `0.92 * size`、下方 `0.72 * size`、左右 `0.78 * size`；顶部向下探出时准确计算 `catBottom = catCenter.y - 0.72 * size`）；
   - 顶部跟随：`y = min(topLimitY, catBounds.minY - cardSize.y - 10)`（确保大号/原尺寸顶部猫绝不被气泡遮挡）；
   - 桌面跟随：按「正上方 → 正下方 → 右侧 → 左侧」优先挑选与 `catBounds` 零交集且在 `visibleFrame` 内的位置；
   - `BubblePanel.swift` 直接使用该纯函数结果并绘制对应朝向的 `SpeechTail`（上下/隐藏）。
   - 两端提醒操作区要提供清晰的按钮边界。Mac 面板接收首击，悬停时冻结位置，桌面输入监听跳过面板事件。用 QA 鼠标事件分别验证桌面与顶部推迟及准时恢复。
2. **多 Agent 并发状态池（`Sources/Core/Reminder.swift` + `Sources/Core/MessageDirector.swift`）**：
   - 新增 `struct AgentPresencePool`：内部维护 `[String: (presence: AgentPresence, end: Date)]`；
   - `update(_ value: AgentPresence, now: Date)` 仅更新 `value.source` 槽位（`value.state == .idle` 时移除该槽位）；`prune(now: Date)` 清理各自到期条目；
   - `resolved: AgentPresence` 按固定优先级 `waitingApproval > error > working > thinking > done > idle`（同级取最近更新）聚合出驱动小猫的主状态；
   - 同步提供 `activeSources: [(source: String, state: AgentState)]` 供设置页展示。
3. **消息历史 & 推迟队列持久化（`Sources/Core/Reminder.swift` + `Sources/Core/MessageDirector.swift` + `Sources/Mac/ReminderCenter.swift`）**：
   - 新增 `struct MessageHistoryEntry: Codable, Equatable, Identifiable`（最多保留 20 条，最新在前），存入 `UserDefaults`（`mikan.messageHistory.v1`）；
   - 新增 `struct QueueSnapshot: Codable, Equatable` 持久化 `deferred` 推迟列表与未确认的本地 `sticky` 强提醒（`mikan.deferredReminders.v1`），重启时由 `MessageDirector` 无损恢复（过期项最多补发一次）。
4. **番茄钟 / 专注倒计时（`Sources/Core/FocusTimer.swift`）**：
   - 纯 Core 确定性状态机：`idle` / `focusing` / `breaking` / `paused`，支持预设（25+5 / 45+10 / 15+3）与自定义时长；
   - 到点自动向 `MessageDirector` 投递高优先级专注完成/休息结束 `CompanionMessage`（触发伸懒腰/喝水动作），并可在菜单栏与「办公 → 提醒与协同」控制开始/暂停/重置。
5. **气泡暗黑主题 & 独立轻提示音（`Sources/Mac/BubblePanel.swift` + `Sources/Mac/Foley.swift` + `Sources/Mac/ReminderCenter.swift`）**：
   - `enum BubbleTheme: String, Codable, CaseIterable { case system, light, dark }` 持久化在 `ReminderCenter`（或 `Options` 可选字段）；
   - `BubbleCard` 与 `SpeechTail` 根据 `effectiveAppearance` 切换暖纸浅色 / 夜猫深色配色（深炭底 `rgb(0.145, 0.142, 0.158)` + 暖白字 + 柔和描边）；
   - `Foley.swift` 新增 `Cue.chime`（纯程序合成轻柔双音铃声，无外部音频文件依赖），由独立开关 `reminderSound` 控制，会议隐身时自动静音。

### 2.3 办公护航升级（S3）

1. **自定义暂停快捷键（`Sources/Core/DeskRules.swift` + `Sources/Mac/DeskGuard.swift` + `Sources/Mac/Settings.swift`）**：
   - 在 `DeskRules` 新增可选字段 `var shortcutKey: ShortcutBinding?`（含 `keyCode: UInt32`, `modifiers: UInt32`, `label: String`；`nil` 时回退默认 `⌃⌥M`，兼容旧偏好）；
   - `HideShortcut` 动态注册用户配置的 `keyCode` 与 Carbon modifiers；
   - 设置页「办公」提供轻量按键录制控件（要求至少包含 1 个修饰键 `⌃/⌥/⇧/⌘`，按 `Esc` 取消，支持一键「恢复默认」）。
2. **会议 / 共享屏幕隐身（`Sources/Core/DeskRules.swift` + `Sources/Mac/DeskGuard.swift` + `Sources/Mac/Desktop.swift` + `Sources/Mac/App.swift`）**：
   - `DeskRules` 新增可选字段 `var autoHideInMeeting: Bool?`（默认 `false`）与内置常见会议/录屏 Bundle ID 预设（Zoom `us.zoom.xos`、腾讯会议 `com.tencent.meeting`、飞书 `com.electron.lark`、Teams `com.microsoft.teams2`、OBS `com.obsproject.obs-studio`、Loom 等）；
   - `PauseState` 增加 `var meetingManual = false` 与 `var meetingAuto = false`，`var suppressesBubbles: Bool { meetingManual || meetingAuto }`；
   - 激活会议隐身时：`Desktop` 同时隐藏猫咪覆盖窗、立即 `panel.hide()` 隐藏贴纸气泡、并静音提醒音；菜单栏新增一键「会议隐身」开关项。
3. **低电量 / 电池 30 fps 省电模式（`Sources/Core/DeskRules.swift` + `Sources/Mac/Desktop.swift` + `Sources/Mac/PowerMonitor.swift`）**：
   - `DeskRules` 新增可选字段 `var lowPowerCap30: Bool?`（默认 `false`）；
   - 新增轻量 `Sources/Mac/PowerMonitor.swift`：通过 `ProcessInfo.processInfo.isLowPowerModeEnabled`、`NSProcessInfoPowerStateDidChange` 与 `IOKit.ps`（`IOPSCopyPowerSourcesInfo`）监听电池/低电量态；
   - `Desktop` 驱动刷新率时，当 `lowPowerCap30 && powerMonitor.conserving` 生效，将动态目标帧率上限钳制为 `min(fps, 30)`。

---

## 3. 开发阶段拆解与验收标准

| 阶段 | 交付内容 | 必须通过的验证 |
| --- | --- | --- |
| **S1 · 捏猫基因 2.0 + 顶部 2.5.1 动作 + 契约守门** | `CustomCat.swift`、`RecipeShareCode.swift`、`Options.swift`、`Rig.swift`、`RigPacking.swift`、`Mikan.metal`、`SharedActions.swift`、`TopStage.swift`、`CatStudioView.swift`、`Windows/` 同步、`Tests/Contracts.swift` 守门测试 | `./test.sh`、`MIKAN_PIXEL_REFERENCE=41b4af6 ./test.sh`（13 猫 0 差异）、`python3 Windows/shader.py` |
| **S2 · 提醒协同 2.0 + 气泡零遮挡** | 纯函数气泡避让布局、`AgentPresencePool`、20 条历史持久化、推迟持久化、`FocusTimer` 番茄钟、暗黑/浅色/跟随系统气泡、独立 `Cue.chime` 提醒音、`ReminderSettings.swift` UI | `./test.sh`（覆盖零重叠边界、多 Agent 状态池、持久化恢复、番茄钟） |
| **S3 · 办公护航升级** | 自定义暂停快捷键录制、会议/共享屏幕手动与自动隐身（含气泡隐藏与静音）、电池/低电量 30 fps 省电、`DeskRules` / `DeskGuard` / `PowerMonitor` / `Settings` / `App` | `./test.sh`、`./build.sh --offline` |
| **S4 · 全量 QA、文档同步与最终验收** | 双语 `README` / `architecture.md` / `Interface.json` / `verify.py` 同步；Mac 全套 QA 冒烟与视觉截图（工坊新基因、暗黑气泡、顶部/桌面不遮挡猫咪、历史面板、办公护航） | `./test.sh`、`./build.sh --offline`、`./build.sh --qa`、Mac QA 冒烟、`python3 Tests/test_mikan_mcp.py`、`python3 Windows/shader.py`、Windows Swift 类型检查、`python3 scripts/verify.py`、`git diff --check` |
