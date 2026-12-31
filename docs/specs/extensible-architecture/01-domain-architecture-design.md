# 蜜柑「高扩展架构重构 & 用户自定义短剧」领域与架构设计文档（DDD Feature & Architecture Spec）

> **状态**：定稿（开发分支 `refactor/extensible-architecture`，基线 `v2.6.0` `30b2021`）
>
> **目标平台**：macOS 13+（全量实现与窗口回归），Windows 11（共享 Core、着色器、桥接、Zig 编解码、设置与编译校验同步）
>
> **关联文档**：[技术重构指南](02-technical-refactor-guide.md) · [特性联动同步清单](../../zh-CN/feature-sync-checklist.md) · [AI 协作守则](../../../AGENTS.md)

---

## 1. 背景与重构目标

截至 `v2.6.0`（14 只官方猫、7 种工坊花纹、37 种桌面预览、35 个顶部场景、三档 AI 搭档与独立工作光屏），功能已经非常丰满，但多个底层结构已逼近硬上限：
- Windows `Preferences`（`Options9`，884 字节）定长数组与 `uint32_t tails` 仅剩 2 只猫余量（`CAT_COUNT = 14 <= 16`）；
- Windows `studio.c` 灵感模板（9 个）与性格预设（ID 10 起）仅剩 1 个空位；
- Windows `desktop.c` 顶部菜单命令槽 `BAR_GAME`（`610..648` 共 39 格，已占 35 格）仅剩 4 个动作空位；
- `MIKAN1-` 分享码 8 个标志位全部用满，`Windows/codec.zig` 字段表占 30/32；
- `PreviewCycle.swift` 存在靠 `Demo.caress` 差值推算映射的隐式耦合；
- `Companion`（`Temper` 仅看 `coatIndex`）、Windows 固定 `"custom"` ID 与单 `Motion` 消费的 `MessageDirector` 存在单猫假设；
- 顶部乐园「生活起居 + 追逐玩耍」双开关易误导（关闭「生活起居」会一并关闭「刘海偷看」，仅开起居仍含如厕后奔跑）。

本次重构以 **「拆除硬上限 + 降低 70% 新增内容胶水代码 + 开放用户自定义动作短剧」** 为核心目标，同时为后续多猫同屏与可摆放小家具打好干净地基。

---

## 2. 核心设计不变式（Invariants）

1. **14 只官方猫零像素回归不变式**：现有 `Coat.rawValue 0...13` 的旧着色分支与浮点运算顺序保持原位，通过 `MIKAN_PIXEL_REFERENCE=30b2021 ./test.sh` 验证逐帧零差异。
2. **双端旧存档与旧分享码 100% 无损兼容**：Mac 旧 `Options` JSON、`mikan.customCats.v1`、`MIKAN1-` 16/19 字节分享码，以及 Windows `Options1`–`Options9`、`CatCatalog1/2` 全部无损可读。
3. **不牺牲活猫物理手感**：保留 CPU 端 3D 骨架、两段 IK、支撑期绝对脚印锁定（`Footsteps`）、12 段弹簧尾巴（`TailDynamics`）与双场地独立编排，**不把物理/休息动作批量改写为关键帧表**。
4. **安全沙箱与隐私边界**：用户自定义动作短剧严格复用白名单声明式积木（最多 16 步、总时长 ≤ 30 秒，禁止外部 URL、审批样式与真实键盘事件），保持点击穿透与纯本地运行。
5. **跨端约束守恒**：`Sources/Core/` 与 `Sources/Geometry/` 仅 `import Foundation` 和 `simd`；遵循 WASI 无反射约束与 `Windows/shader.py` / D3D `ps_5_0` 约束。

---

## 3. 核心领域重构设计

### 3.1 「乐园活动」四选一收敛（M1）

- 底层保留 `dailyLife` 与 `chaseAndToys`（以及 Windows `barOff` 第 8/16 位）100% 兼容，不破坏老用户已存偏好与 README 承诺的「只巡逻」；
- 界面将两个开关合并为一行清晰选择器 **「乐园活动」**：
  - **全部**（`dailyLife = true, chaseAndToys = true`）
  - **起居与陪伴**（`dailyLife = true, chaseAndToys = false`）
  - **玩具与惊喜**（`dailyLife = false, chaseAndToys = true`）
  - **只巡逻** / 当自由活动关闭时自动显示 **原地坐着**（`dailyLife = false, chaseAndToys = false`）
- 选择器下方动态提示当前开放区域下实际可播放的场景数（如仅刘海区且选玩具与惊喜时明确提示「当前仅能炸毛」）；
- 统一双端「去乐园播放」点播意图：仅桌面模式下不再静默篡改用户的长期活动范围偏好。

### 3.2 「猫」的四层解耦抽象与外观统一求值（M2）

将一只猫解耦为四层独立模型：
1. **身份档案（`CatIdentity`）**：稳定宠物 ID、本地昵称、未来里程碑归属；
2. **只读外观快照（`ResolvedAppearance`）**：由官方目录或工坊配方一次性求值，包含 `anatomy: CatTraits` 与 `material: CatMaterial`（区分 `.legacy(Marking)` 与 `.recipe(...)`）；同一帧内交给 `Rig` 与 `Rig.pack`，消除重复查表与 `RigPacking` 中按品种散落的硬编码特判；
3. **行为配置（`BehaviorProfile`）**：陪伴模式、性格权重、活动范围；
4. **运行实例（`CatRuntime`）**：独立 `Motion` 实例、坐标、脚步、尾巴、临时情绪与轮播历史。

同时通过两项真实能力验证外观扩展链路：
- **拆分「白袜（`socks`）」与「白下巴（`whiteChin`）」**：旧配方缺省时 `whiteChin` 自动跟随 `socks` 保持 100% 兼容，用户可在工坊与 AI 提示词中独立控制白袜与白下巴；
- **解除分享与 Windows 存档上限**：保留 `MIKAN1-` 旧格式输出与双向解码，新增版本化可扩展分享载荷（仅含旧字段时继续发 `MIKAN1-` 以照顾旧版），扩容 `Windows/codec.zig` 字段槽位，并冻结 Windows `Options9`、新增按稳定 ID 索引的扩展偏好持久化层。

### 3.3 单一动作静态元数据清单与多实例隔离（M3）

- 在 `Sources/Core/SharedActions.swift` 建立唯一有序的静态动作清单 `TopActionSpec`（统一产出 `activities`、分组、区域/类别条件、`fit` 净空、预览与正式时长语义、名称、桌面映射与豁免列表），消除多处手工同步的 `switch`；
- 在 `Sources/Core/PreviewCycle.swift` 移除 `Demo.caress` 隐式偏移量推导，改为显式配对并建立原始 ID 契约测试；
- 扩容 Windows `BAR_GAME` 命令槽（≥ 100）与隔离灵感/性格模板 ID 区间；
- 修复三处单猫状态耦合：
  - `Companion` 的 `Temper` 改按显式外观/宠物身份标识判定切换（切两只不同 DIY 猫正确重置心情）；
  - Windows 自定义猫持久化赋予稳定独立 ID（告别固定 `"custom"`）；
  - `MessageDirector` 拆分为「推进时钟并产出只读状态/一次性事件」与「投递给指定 `Motion` 实例」两步，为后续多猫同屏做好无侵入接口。

### 3.4 面向用户的「自定义动作短剧」DIY（M4）

把双端已打通的 `ActionScript` 白名单积木正式开放给普通用户：
- **本地自定义短剧库（`CustomActionStore`，最多 24 条）**：每条包含 `id`、`name`、`script: ActionScript`（1–16 步、总时长 ≤ 30 秒，白名单步骤：`move` / `pose` / `prop` / `say` / `wait`）；
- **三种创作方式**：
  1. **可视化搭积木**：在设置页「互动 → 小心思」或独立 Sheet 中添加/排序/删除步骤、实时在当前猫咪（桌面或顶部）一键试演；
  2. **AI 帮编导入**：内置一键复制「AI 编排短剧提示词」，粘贴 AI 返回的 JSON 直接校验导入草稿；
  3. **离线分享码（`MIKANACT1-`）**：与猫咪分享码 `MIKAN1-` 严格隔离，使用 zlib + CRC32 + Base64URL 离线分享，导入时执行严格白名单与时长/步数沙箱校验（禁止任何回调 URL、审批态、键盘事件或越界步骤）；
- **便捷触发**：保存的自定义短剧既可在菜单/设置里一键点播，也可直接在定时提醒编辑器的「演出动作」中选择，让小猫到点按你编的剧情提醒你。
