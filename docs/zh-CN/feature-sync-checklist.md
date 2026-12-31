# 特性联动与扩展开发规范（面向开发者与 AI 助手）

[首页](../../README.zh-CN.md) · [English](../en/feature-sync-checklist.md) · **简体中文** · [开发指南](development.md) · [AI 协作守则](../../AGENTS.md)

蜜柑从同一套纯 Core 驱动 **官方猫咪**、**DIY 捏猫工坊**、**桌面互动**、**顶部/任务栏乐园**、**用户自定义短剧**、**MCP 工具** 与 **Mac / Windows 双端**。架构重构完成后，新增猫型、花色、动作、姿态与道具已收拢为少量单一事实源；请按本规范同步，避免两端或工坊脱节。

仓库内置的 [契约测试](../../Tests/Contracts.swift) 与 [项目检查脚本](../../scripts/verify.py) 会自动拦截遗漏项。

---

## 1. 新增猫型、体型、毛色、异瞳、遮罩或配饰

当你在 [Cat.swift](../../Sources/Core/Cat.swift) 或 [Traits.swift](../../Sources/Core/Traits.swift) 中新增官方猫，或扩展 `CatTraits`（如折耳 `fold`、短腿 `legs`、体型 `width`/`skull`、长毛 `mane`、尾长 `TailStyle`、异瞳 `eye2`、独立白袜/白下巴、花纹 `Marking`、头饰/颈饰）时，请按以下顺序同步：

| 同步点 | 目标文件 | 必须完成的内容 |
| --- | --- | --- |
| **单一外观求值** | [Appearance.swift](../../Sources/Core/Appearance.swift)、[Options.swift](../../Sources/Core/Options.swift) | 通过只读 `ResolvedAppearance` 与 `CatMaterial`（`.legacy` / `.recipe`）一次性产出形体与材质快照，同帧交给骨架与打包器，避免在 `RigPacking` 中按品种散落特判 |
| **工坊模型与提示词** | [CustomCat.swift](../../Sources/Core/CustomCat.swift) | 为 `CustomCatRecipe` 增加可选存储属性（确保旧存档无损解码），更新 `aiPromptTemplate` 与灵感预设 |
| **版本化分享码** | [RecipeShareCode.swift](../../Sources/Core/RecipeShareCode.swift)、[codec.zig](../../Windows/codec.zig) | 保留旧版 `MIKAN1-`（16/19 字节）无损读写（未用到扩展字段时继续输出 `MIKAN1-`）；新增扩展基因走版本化 `MIKAN2-` 并保证 Swift ↔ Zig 双向互读 |
| **骨架、着色器与零回归** | [Rig.swift](../../Sources/Geometry/Rig.swift)、[RigPacking.swift](../../Sources/Geometry/RigPacking.swift)、[Mikan.metal](../../Resources/Mikan.metal) | 优先复用已有自定义参数槽，同步 373 向量契约，官方猫既有预览保持逐像素 0 差异 |
| **双端 UI 与冻结旧存档** | [CatStudioView.swift](../../Sources/Mac/CatStudioView.swift)、[studio.c](../../Windows/studio.c)、[settings.h](../../Windows/settings.h)、[Interface.json](../../Resources/Interface.json) | 补齐双端控件与翻译；Windows 灵感模板 ID 与性格预设（`100+`）隔离；**绝不修改已冻结的 `Options9`（884 字节）布局**，新增每猫/扩展偏好写入按 ID 索引的扩展存储 |
| **契约与单测** | [Contracts.swift](../../Tests/Contracts.swift)、[CustomCatTests.swift](../../Tests/CustomCatTests.swift) | 通过官方基因覆盖、AI 提示词字段、旧 JSON 兼容、分享码往返与像素回归校验 |

---

## 2. 新增桌面动作或顶部场景

当你在 [Companion.swift](../../Sources/Core/Companion.swift)（`Pastime`）、[ActivityPose.swift](../../Sources/Core/ActivityPose.swift) 或 [Repose.swift](../../Sources/Core/Repose.swift) 中新增动作时，按单一清单规范同步：

| 同步点 | 目标文件 | 必须完成的内容 |
| --- | --- | --- |
| **单一有序动作清单** | [SharedActions.swift](../../Sources/Core/SharedActions.swift)、[TopStage.swift](../../Sources/Core/TopStage.swift) | 在 `TopScenario` 枚举末尾追加新编号（**不改已有编号**），在 `TopActionSpec` 清单增加 1 条元数据，统一派生 `activities`、分组、区域/活动过滤条件、`fit` 投影高度、`headroom`、`pastime` 与 `sharedPose` |
| **桌面专属豁免** | [SharedActions.swift](../../Sources/Core/SharedActions.swift) | 若动作强依赖桌面几何（如键盘跟打、跳窗沿、追指针闹别扭），显式登记到 `TopScenario.desktopOnlyPastimes` 并附原因 |
| **显式预览与双端导出** | [PreviewCycle.swift](../../Sources/Core/PreviewCycle.swift)、[Sounds.swift](../../Windows/Sounds.swift)、[Settings.swift](../../Sources/Mac/Settings.swift)、[App.swift](../../Sources/Mac/App.swift)、[desktop.c](../../Windows/desktop.c) | `Demo ↔ Pastime` 一律写显式 `switch`（禁止整数差值推算）；由 `Windows/Sounds.swift` 导出 Windows 枚举/菜单顺序并留意 `BAR_GAME` 命令槽上限；同步 `Interface.json` 双语标签 |
| **契约与轮播测试** | [Contracts.swift](../../Tests/Contracts.swift)、[SharedActionTests.swift](../../Tests/SharedActionTests.swift) | 保持原始 ID 快照、全动作覆盖（映射或豁免）、32 种区域×活动组合与完整轮播测试通过 |

---

## 3. 新增解耦后的短剧姿态、贴纸道具与自定义短剧

自定义短剧编辑器、AI 短剧提示词、`MIKANACT1-` 分享码、提醒自定义动作与 `mikan-mcp` 共用同一套姿态/道具注册表，扩展时只需按表登记：

| 同步点 | 目标文件 | 必须完成的内容 |
| --- | --- | --- |
| **姿态与道具注册表** | [ActionScript.swift](../../Sources/Core/ActionScript.swift) | 在 `ScriptPoseSpec.catalog` 新增姿态（声明 `key`、名称、关联 `Pastime`、推荐默认时长 `defaultDuration`、顶部 `topFit`）；或在 `ScriptPropSpec.catalog` 新增贴纸道具（声明 `key`、名称、`WorldActorKind`、偏移与缩放）。保留既有 `key` 永不改名 |
| **流畅过渡、微互动与音效** | [Delivery.swift](../../Sources/Core/Delivery.swift) | 复用 `p.activity.play` + `stagePosture` 驱动关联 `Pastime`，保持每步平滑淡入/淡出收势、跨步通道阻尼、道具平滑显隐与专属视线/动作回应，并接通 `performance.cue(after:)` 音效触点 |
| **短剧沙箱、UI 与跨端同步** | [CustomAction.swift](../../Sources/Core/CustomAction.swift)、[CustomActionSheet.swift](../../Sources/Mac/CustomActionSheet.swift)、[mikan_mcp.py](../../scripts/mikan_mcp.py)、[codec.zig](../../Windows/codec.zig)、[Interface.json](../../Resources/Interface.json) | 编辑器下拉框与 AI 提示词自动读取注册表；保持 `MIKANACT1-` 1–16 步 / ≤ 30 秒白名单沙箱（严禁 URL、回调、审批样式与键盘事件）；同步更新 MCP 工具说明、Windows 解析与双语翻译。注：可视化短剧库 UI 与 `MIKANACT1-` 分享码目前仅在 macOS 端开放，Windows 端共享 28 姿态 / 10 道具的 `ActionScript` 运行时与 `codec_script` |

---

## 4. 多实例解耦、macOS 原生输入与跟打规范

### 4.1 多实例与事件投递边界
- **身份隔离**：任何每猫运行态（如 [Companion.swift](../../Sources/Core/Companion.swift) 的 `Temper`）必须按 `ResolvedAppearance.identityKey` 判定切换，禁止仅靠 `coatIndex`；本机自定义猫须持久化独立稳定 ID。
- **消息与演出分离**：[MessageDirector.swift](../../Sources/Core/MessageDirector.swift) 先通过 `step(now:placement:) -> DirectorPulse` 推进墙钟并产出只读状态与一次性事件，再通过 `apply(_:to:)` 投递给目标 `Motion` 实例，保持多猫可扩展性。

### 4.2 macOS 文本输入与剪贴板隐私规范
- 任何多行 JSON、AI 回复或分享码输入框必须复用 [PlainTextEditor.swift](../../Sources/Mac/PlainTextEditor.swift) 的原生 `NSTextView` 封装（关闭智能弯引号/破折号/自动替换、打开自动聚焦、内置处理 `⌘A/⌘C/⌘X/⌘V/⌘Z/⇧⌘Z`，显式粘贴按钮通过 `PlainTextEditor.Controller` 走原生撤销栈），并保持 [App.swift](../../Sources/Mac/App.swift) 的标准 `Edit` 主菜单；
- 导入功能必须先展示可编辑文本框由用户主动输入或 `⌘V` 粘贴，**禁止点击导入按钮直接静默读取系统剪贴板**。

### 4.3 跟打与字母气泡
- 检查 [Mac 选项](../../Sources/Core/Options.swift)和 [Windows 偏好](../../Windows/settings.h)。新装默认「可爱气泡」，「严格识别输入框」默认关闭。从没有独立开关的旧版升级时，已选「实际字母」的用户保留严格识别。Windows 兼容读取 `Options1` 至 `Options8`，保留已明确设置的开关，写入冻结的 `Options9` 与扩展偏好层。
- 分开验证跨应用跟打和「试按键」。只有选「实际字母」且桌面小键盘展开时，才可按实体键位显示 A–Z。验证拼音和空格爱心，不读取候选词或编辑框正文。菜单栏和任务栏只跟节奏。
- 开启严格识别时验证普通多行编辑区，Windows 限原生控件。关闭后再检查普通单行框、Mac 搜索框和焦点明确的桌面空打。网页输入框须经 [Windows UI Automation](../../Windows/typing_focus.c) 确认是获得焦点的非密码 Edit 控件。焦点不明或超时只跟节奏，识别到密码框时捂眼。
- 在现有权限下验证 [Mac](../../Sources/Mac/Typing.swift) 的短时回调与单键补采。[Windows](../../Windows/desktop.c) 保持无钩子采样，验证短按和重叠按键，无法确认唯一键位时不猜字母。

---

## 5. 改动 `CatParams` 着色器向量布局时

若确实需要追加 `CatParams` 头部向量（必须追加在自定义段末尾，不移动官方猫已有索引）：

1. 同步 5 处：`Sources/Geometry/RigPacking.swift`、`Resources/Mikan.metal`、`Tests/Contracts.swift`、`Windows/pet_host.h`、`Windows/shader.py`；
2. 更新 [architecture.md](architecture.md) 与 [en/architecture.md](../en/architecture.md) 中的向量计数；
3. 运行 `MIKAN_PIXEL_REFERENCE=<基线提交> ./test.sh` 验证所有官方猫逐像素零差异。

---

## 6. 提交前必跑验收

```sh
./test.sh
./build.sh --offline
python3 Windows/shader.py
python3 scripts/verify.py
git diff --cached --check
```
