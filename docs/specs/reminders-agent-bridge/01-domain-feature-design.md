# 蜜柑「日程提醒中心 & Agent 消息协同」领域与功能设计文档（DDD Domain & Feature Spec）

> **状态**：定稿（模块 2 · 规划分支 `feat/reminders-agent-bridge`，依赖模块 1 完成后推进）
>
> **目标平台**：macOS 13+（完整实现），Windows 11（保持共享 Core 与测试兼容）
>
> **关联文档**：[模块 2 技术开发文档](02-technical-dev-guide.md) · [模块 1 捏猫工坊设计](../custom-cat-studio/01-domain-feature-design.md) · [项目架构说明](../../zh-CN/architecture.md)

---

## 1. 背景与产品目标

传统系统通知容易被勿扰忽略或随手划掉；而当你同时运行多个 AI Agent（如 Orca / Codex / Claude）或需要按时喝水、吃药、写日报、交周报时，让桌面上活生生的小猫来当**「有温度的提醒员 & AI Agent 桌面分身」**，既提升了触达率又极大增强了实用可玩性：

1. **桌面与顶部全场景支持**：无论是 `仅顶部`、`仅桌面` 还是 `桌面+顶部` 模式，小猫都能以最贴合当前位置的方式演戏播报，并支持设置「跟随猫咪当前位置」或「始终在右上角弹出」；
2. **不破坏鼠标穿透的独立贴纸气泡**：小猫本体继续 100% 穿透点击；提醒与 Agent 消息通过独立的小型可点击奶白贴纸气泡展示（支持「已完成」「N 分钟后」「跳转会话」），多条消息自动排队；
3. **开箱即用的本地生活/工作提醒**：内置喝水、吃药（强提醒）、写日报、写周报、久坐伸懒腰等预设，支持自定义周期与文案；
4. **三层开放本机 Agent 协同协议（零外网、默认关闭、Token 鉴权）**：
   - `mikan://` URL Scheme（一行命令触发通知、状态或导入自定义猫）；
   - `127.0.0.1` 本机 HTTP 回环 API（`notify` / `status` / `script` / `cat/preview` / `dismiss`）；
   - 独立零依赖本地 MCP Server（`scripts/mikan_mcp.py`），让 Orca / Codex / Claude 等 Agent 直接把蜜柑当作桌面化身，甚至实现**「发猫照片给 Agent → Agent 直接推送 3D 预览弹窗领养」**的一步到位联动！

---

## 2. 统一语言（Ubiquitous Language）

| 中文术语 | 代码命名 | 说明 |
| --- | --- | --- |
| 提醒规则 | `ReminderRule` | 本地定时或周期触发的提醒定义（类型、文案、周期、强提醒重试间隔、演出动作、启停状态） |
| 提醒气泡消息 | `CompanionMessage` | 统一下发给小猫展示的一条通知（来自本地定时提醒或外部 Agent，含来源标签、紧急度、是否常驻待确认、`callbackUrl`） |
| Agent 实时状态 | `AgentPresence` | 外部 Agent 同步给小猫的工作态：`idle` / `thinking` / `working` / `waitingApproval` / `error` / `done` |
| 声明式动作剧本 | `ActionScript` | 纯数据 JSON 原子动作序列（如 `peek` → `puff` → `keyboard` → `say`），安全驱动自定义演出 |
| 气泡定位策略 | `BubblePlacement` | `followCat`（跟随猫当前在桌面或顶部的位置）/ `alwaysTopRight`（始终收束在右上角菜单栏下方） |

---

## 3. 核心领域不变式（Invariants）

1. **点击穿透隔离不变式**：桌面猫咪主覆盖窗（`Overlay`）始终保持 `ignoresMouseEvents = true`；只有独立的轻量 `BubblePanel` 在有活跃消息时接收鼠标点击，消息关闭后立刻 `orderOut`。
2. **本机安全与隐私不变式**：
   - 本机 HTTP 桥接默认关闭，由用户在「提醒与协同」页主动开启；
   - 严格只绑定 `127.0.0.1`（绝不监听 `0.0.0.0`），每次开启校验本地生成的随机 Bearer Token；
   - `callbackUrl` 跳转仅放行安全白名单协议（如 `https://`、`orca://`、`vscode://`、`cursor://`），严禁执行任意 shell 命令或危险协议。
3. **动作剧本沙箱不变式**：`ActionScript` 只接受白名单内的纯数据原子动作，单次剧本步数上限 16 步、总时长上限 30 秒，绝不执行任意脚本代码。
4. **多消息不叠死不变式**：同一时刻屏幕上最多显示 1 张主气泡卡片（卡片角标提示“还有 N 条消息”），用户点「已完成 / 推迟」或自动超时后顺序播放下一条；`urgent` / 吃药强提醒优先插队。

---

## 4. 功能规格详设

### 4.1 本地生活与工作提醒中心

| 预设模板 | 默认周期 | 演出动作与道具 | 强提醒支持 |
| --- | --- | --- | --- |
| 💧 **喝水提醒** | 每 50 分钟（工作时段可配） | 小猫举出贴纸小水杯 + 开心眨眼 | 可选 |
| 💊 **吃药提醒** | 每天固定时间（支持多时刻） | 小猫亮出小药丸 + 严肃举牌 + 轻柔提示音 | **默认强提醒**（不点已完成则 5 分钟后再次蹭你） |
| 📝 **写日报** | 工作日 18:00 | 桌面掏五排小键盘 / 顶部敲键盘举牌 | 可选 |
| 📊 **写周报** | 每周五 16:30 | 敲键盘 + 举牌督促交周报 | 推荐开启 |
| 🧘 **久坐护眼** | 每 60 分钟 | 原地伸大懒腰催你起身活动 | 可选 |
| ✨ **自定义提醒** | 每 N 分钟 / 每日 / 每周几 | 任选内置动作或粘贴自定义动作剧本 | 可选 |

### 4.2 桌面 + 顶部全场景演出规则

1. **猫咪在顶部时**（`topOnly` 或 `both` 且正在顶部）：
   - 提醒/消息触发 → 小猫迅速就位到刘海侧边或右上角，展示水杯/药丸/小键盘/爱心或对应动作，奶白贴纸气泡紧贴菜单栏下方（右上角或刘海旁）弹出；
   - `AgentPresence` 实时驱动：
     - `thinking`：刘海侧边歪头缓慢眨眼；
     - `working`：刘海/右上角轻快敲小键盘陪跑；
     - `waitingApproval`：审批卡默认常驻，按重试间隔重播提醒。点击「知道了」只收起卡片，有合法回调时可点「去审批 ↗」返回会话。
     - `error`：晃晕摔倒或喊一声「老吴」引起注意；
     - `done`：欢呼跳起 + 冒爱心庆祝。
2. **猫咪在桌面时**（`desktopOnly` 或 `both` 且正在桌面）：
   - 小猫小跑到光标附近的空闲桌面（避开正在打字的插入点，绝不压在指针上），表演对应动作，贴纸气泡自动锚定在小猫头顶斜上方（自动钳制在当前屏幕可视范围内，防止裁出屏外）；
   - 若用户选择了 `BubblePlacement.alwaysTopRight`，则气泡统一固定在右上角菜单栏下方弹出。

### 4.3 三层 Agent 协同协议（含模块 1 梦幻联动）

1. **URL Scheme（`mikan://`）**：
   - `mikan://notify?title=...&text=...&action=...&source=...&sticky=1&placement=auto&callback=...`
   - `mikan://status?state=working&source=Codex&text=...`
   - `mikan://import-cat?code=MIKAN1-...`（直接弹出模块 1 的捏猫工坊 3D 预览窗等待领养！）
2. **本机 HTTP 回环 API（`http://127.0.0.1:<port>/v1/...`，带 `Authorization: Bearer <token>`）**：
   - `GET /v1/health`：返回版本、当前模式与在线状态；
   - `POST /v1/notify`：推送一条 `CompanionMessage`；
   - `POST /v1/status`：更新 `AgentPresence` 状态（带自动过期 TTL，防止 Agent 崩溃后小猫永久卡在忙碌态）；
   - `POST /v1/script`：执行一段声明式 `ActionScript` 演出；
   - `POST /v1/cat/preview`：接收 `CustomCatRecipe` JSON 或 `MIKAN1-` 分享码，立即弹出捏猫工坊 3D 预览供用户确认领养；
   - `POST /v1/dismiss`：按 `id` 撤回已过期或已处理的提醒气泡。
3. **本地 MCP Server（`scripts/mikan_mcp.py`）**：
   - 纯 Python 标准库实现（零第三方依赖），通过 stdio MCP 协议接入 Orca / Codex / Claude，自动读取本机端口与 Token（或环境变量），暴露 5 个工具：
     - `mikan_say`（普通气泡播报）
     - `mikan_remind`（常驻提醒，默认每五分钟重提，点「知道了」收起）
     - `mikan_set_status`（同步 Agent 思考/干活/等待审批/报错/完成状态）
     - `mikan_run_script`（下发声明式动作剧本）
     - `mikan_preview_cat`（识图后直接把自定义猫咪配方推送到 Mikan 弹出 3D 预览领养！）

### 4.4 设置页「提醒与协同」UI 规格
- **上半区（本地定时提醒）**：提醒规则列表（开关 + 时间/周期摘要 + 一键试演按钮 + 新建/编辑/删除）+ `提醒出现位置`（跟随猫咪 / 始终右上角）；
- **下半区（Agent 消息协同）**：
  - 开关「启用本机 Agent 协同（仅 127.0.0.1）」、监听端口展示、一键复制 Token、一键重置 Token；
  - 快捷按钮：「复制 `mikan://` 示例」「复制 MCP 配置 JSON」「发送测试消息」。
