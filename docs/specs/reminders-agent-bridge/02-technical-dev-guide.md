# 蜜柑「日程提醒中心 & Agent 消息协同」技术架构与开发任务文档（Technical & Dev Guide）

> **关联设计**：[模块 2 领域与功能设计文档](01-domain-feature-design.md)
>
> **参考规范**：[架构说明](../../zh-CN/architecture.md) · [构建与测试指南](../../zh-CN/development.md) · [参与贡献规范](../../../CONTRIBUTING.zh-CN.md)

---

## 1. 架构守则与安全约束

1. **分层边界**：
   - `Sources/Core/` 新增的 `Reminder.swift` 与 `ActionScript.swift` 仅允许 `import Foundation` 和 `simd`。
   - 网络监听（`Network.framework`）、弹窗面板（`AppKit` / `SwiftUI`）与 URL Scheme 处理全部落在 `Sources/Mac/`。
2. **本机安全防线**：
   - HTTP 服务仅绑定 `NWEndpoint.Host.ipv4(.loopback)`（`127.0.0.1`），默认关闭；
   - Token 使用 `SecRandomCopyBytes` 生成 32 字节十六进制串，保存在 `UserDefaults` 的本机键 `mikan.bridgeToken.v1`，同时写入 `~/.mikan/bridge.json`（权限 `0600`）供本地 `mikan_mcp.py` 自动发现端口与 Token（不纳入 Git 仓库）；
   - `callbackUrl` 严格校验 scheme 白名单（`https`, `http`, `orca`, `vscode`, `cursor`, `raycast`），拒绝 `file`、`javascript` 等高风险 scheme。
3. **着色器与测试零破坏**：
   - 模块 2 不再改动 `CatParams` 布局（沿用模块 1 冻结后的 370 向量）；
   - 新增的 `scripts/mikan_mcp.py` 需同步登记到 [verify.py](../../../scripts/verify.py) 的 `FILES` 清单中，且使用 Python 3.9+ 标准库零三方依赖。

---

## 2. 核心模块技术详设

### 2.1 `Sources/Core/Reminder.swift`（新增）

- **数据模型**：
  - `enum ReminderSchedule: Codable, Equatable`：`.interval(minutes: Int)` / `.daily(hour: Int, minute: Int)` / `.weekly(weekdays: [Int], hour: Int, minute: Int)`
  - `enum ReminderAction: String, Codable, CaseIterable`：`water`, `pill`, `report`, `weekly`, `stretch`, `celebrate`, `alert`, `typing`, `custom`
  - `struct ReminderRule: Codable, Equatable, Identifiable`：`id`, `title`, `body`, `schedule`, `action`, `sticky: Bool`, `retryMinutes: Int`, `enabled: Bool`, `script: ActionScript?`
  - `struct CompanionMessage: Codable, Equatable, Identifiable`：`id`, `source`, `title`, `body`, `action`, `sticky`, `approval: Bool?`, `retryMinutes`, `snoozeMinutes: Int?`, `placement`, `callbackURL`, `createdAt`, `expiresAt`
  - `enum AgentState: String, Codable, CaseIterable`：`idle`, `thinking`, `working`, `waitingApproval`, `error`, `done`
- **确定性调度引擎 `ReminderScheduler`**：
  - 纯函数时间推进 `tick(now: Date) -> [CompanionMessage]`，易于单元测试（覆盖每 N 分钟、每日、每周五、按消息时长推迟、强提醒未确认 5 分钟重试、跨午夜边界、暂停/息屏恢复不连环轰炸）。
- **消息队列 `MessageQueue`**：
  - 维护当前活跃消息 `active: CompanionMessage?` 与等待队列 `pending: [CompanionMessage]`；
  - `urgent` / `sticky` 优先入队，支持 `acknowledge(id)`、`snooze(id, minutes: message.effectiveSnoozeMinutes, now: now)`、`dismiss(id)`。

### 2.2 `Sources/Core/ActionScript.swift`（新增）

- **安全声明式原子指令**：
  - `enum ScriptStep: Codable, Equatable`：
    - `.move(side: String)`（`"left" | "right" | "notch" | "pointer"`）
    - `.pose(kind: String, duration: Float)`（`"peek" | "sit" | "hop" | "pat" | "roll" | "stretch" | "puff" | "wash" | "keyboard" | "sleep"`）
    - `.prop(kind: String, duration: Float)`（`"cup" | "pill" | "heart" | "bowl"`）
    - `.say(text: String, duration: Float)`
    - `.wait(seconds: Float)`
  - `struct ActionScript: Codable, Equatable`：解析校验最多 16 步、总时长不超过 30 秒，越界自动截断或返回解析错误；
  - `ActionScriptRunner` 在 `Motion` / `TopStage` 中按帧驱动当前步骤，支持随时被鼠标避让或用户「叫回来」优雅中断。

### 2.3 桌面与顶部双场景演出集成（[Motion.swift](../../../Sources/Core/Motion.swift) + [TopStage.swift](../../../Sources/Core/TopStage.swift) + [WorldPropLayer.swift](../../../Sources/Mac/WorldPropLayer.swift)）

- `Motion` 持有 `agentPresence: AgentPresence`（带 TTL 自动回退 `.idle`）与活跃演出指令：
  - 当 `onTop == true`：`TopStage` 优先响应 `AgentPresence` 与提醒演出（刘海侧边探头举牌、右上角敲键盘/举水杯/举药丸、审批态蹦跳/炸毛），并输出气泡锚点坐标；
  - 当 `onTop == false`（桌面模式）：`Companion` 接管一次轻量“传话小跑”——跑到光标附近安全空位坐下（避开打字插入点），执行水杯/药丸/键盘/炸毛/庆祝演出，输出猫头顶斜上方的气泡锚点坐标。
- `WorldActorKind` 与 `WorldPropLayer.swift` 新增 `.cup`（贴纸水杯 + 水波）与 `.pill`（双色贴纸小药丸 + 提醒闪光），沿用现有统一奶白描边风格。

### 2.4 `Sources/Mac/BubblePanel.swift`（新增）

- 独立的轻量无边框 `NSPanel`（`ignoresMouseEvents = false`，`nonactivatingPanel`，`level = .statusBar + 3`，`collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]`）；
- 卡片显示来源、标题、正文和队列余量。普通播报提供右上角关闭按钮，默认显示 15 秒。本地提醒保留「✓ 已完成」和「N 分钟后」。外部 Agent 的常驻提醒只显示「知道了」，保留定期重提能力。有合法回调时可「跳转会话 ↗」。
- 审批卡显示「等待审批」徽章和「知道了」，仅在回调合法时展示「去审批 ↗」。未显式指定 `ttl` 的审批卡默认常驻，按 `retryMinutes` 重播直到手动收起、撤回或收到同一来源的新状态。
- 按钮和队列共用 `effectiveSnoozeMinutes`。本地间隔提醒取周期分钟数，其他强提醒取重试分钟数，均限制在 1–10 分钟。其余本地提醒和未指定推迟时长的旧消息默认 10 分钟。
- 消息指定的位置优先于设置页偏好。面板限制在当前屏幕 `visibleFrame` 内，留出 12 pt 边距并避开刘海。
  - `alwaysTopRight` 固定在菜单栏下方的右上角。
  - `followCat` 且 `motion.onTop` 时，水平中心对齐猫咪当前的 X 坐标，两侧钳制防止出屏，垂直方向紧贴菜单栏下方。
  - `followCat` 且在桌面时，锚定在猫头顶斜上方。

### 2.5 `Sources/Mac/AgentBridge.swift` 与 `scripts/mikan_mcp.py`（新增）

1. **URL Scheme 注册**：
   - 在 [Info.plist](../../../Resources/Info.plist) 注册 `CFBundleURLTypes`（`CFBundleURLSchemes: ["mikan"]`）；
   - 在 [App.swift](../../../Sources/Mac/App.swift) 实现 `application(_:open:)` 分发到 `AgentBridge.handle(url:)`（支持 `notify`、`status`、`import-cat`）。
2. **本机 HTTP 回环服务（`AgentBridge.swift`）**：
   - 使用系统原生 `Network.framework`（`NWListener`）监听 `127.0.0.1`（默认端口 `48291`，冲突时自动回退空闲端口），零第三方依赖；
   - 解析精简 HTTP/1.1 请求（限制 body <= 64 KB），严格校验 `Authorization: Bearer <token>`，路由至 `/v1/health`、`/v1/notify`、`/v1/status`、`/v1/script`、`/v1/cat/preview`、`/v1/dismiss`；
   - 收到 `/v1/cat/preview` 时，通过模块 1 的 `CustomCatStore.importDraft` 解析并直接呼出 `CatStudioView` 3D 预览弹窗供用户确认领养！
3. **`scripts/mikan_mcp.py`（零依赖 stdio MCP Server）**：
   - 仅使用 Python 标准库（`json`, `sys`, `urllib.request`, `pathlib`, `os`），实现标准 JSON-RPC 2.0 MCP `initialize` / `tools/list` / `tools/call`；
   - 自动读取 `~/.mikan/bridge.json` 中的 `port` 与 `token`，向本机 Mikan 转发 5 个工具调用（`mikan_say`, `mikan_remind`, `mikan_set_status`, `mikan_run_script`, `mikan_preview_cat`）。

---

## 3. 模块 2 开发任务拆解

| 步骤 | 交付内容 | 验证要求 |
| --- | --- | --- |
| **R1 · 提醒调度、消息队列与动作剧本 Core** | 新增 `Sources/Core/Reminder.swift`、`Sources/Core/ActionScript.swift`；在 `Tests/` 覆盖周期调度、强提醒重试、推迟、跨午夜、剧本越界截断与安全校验单测 | `./test.sh` |
| **R2 · 桌面 + 顶部双场景演出与提醒道具** | 接入 `Motion.swift`、`Companion.swift`、`TopStage.swift`、`WorldPropLayer.swift`（水杯/药丸道具），支持桌面跑至光标旁传话与顶部刘海/右上角传话 + Agent 6 种状态演出 | `./test.sh` |
| **R3 · 独立可点击贴纸气泡与设置 UI** | 新增 `Sources/Mac/BubblePanel.swift`；`Settings.swift` 新增「提醒与协同」页（预设模板 CRUD、定位策略、协同开关与配置复制） | `./build.sh --offline` |
| **R4 · URL Scheme、本机 HTTP 桥接与 `mikan-mcp`** | 更新 `Resources/Info.plist`、`App.swift`；新增 `Sources/Mac/AgentBridge.swift`、`scripts/mikan_mcp.py`；补充 Python 集成自测脚本验证 Token 鉴权、通知/状态/剧本/预览猫接口及 MCP JSON-RPC 协议；更新 `scripts/verify.py` 清单与双语文档 | `./test.sh && ./build.sh --offline && ./build.sh --qa && python3 Windows/shader.py && python3 scripts/verify.py` |
