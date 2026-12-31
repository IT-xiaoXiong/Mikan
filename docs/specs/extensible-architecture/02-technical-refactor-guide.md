# 蜜柑「高扩展架构重构 & 用户自定义短剧」技术重构与开发指南（Technical Refactor Guide）

> **关联设计**：[领域与架构设计文档](01-domain-architecture-design.md) · [特性联动同步清单](../../zh-CN/feature-sync-checklist.md) · [AI 协作守则](../../../AGENTS.md)
>
> **参考规范**：[架构说明](../../zh-CN/architecture.md) · [构建与测试指南](../../zh-CN/development.md) · [参与贡献规范](../../../CONTRIBUTING.zh-CN.md)

---

## 1. 硬约束与兼容性守则

1. **基线与像素零差异**：
   - 基线提交：`30b2021`（`v2.6.0` 构建 22，14 只官方猫 `0...13`，`CatParams` 68 头部 / 372 总向量 / 5,952 字节）；
   - **禁止改动 14 只官方猫的旧着色分支与渲染结果**：每个涉及骨架/着色器/打包的阶段必须通过 `MIKAN_PIXEL_REFERENCE=30b2021 ./test.sh`（14 只官方猫全量 0 帧差异）；
   - **不移动已有 `CatParams` 槽位 `0...67`**；若需要传递新的自定义外观参数（例如白下巴独立标志位），优先复用自定义槽位 `coatStyle`（例如将白袜/白下巴编码为 `coatStyle.y` 的位标志：`0` 无、`1` 仅白袜、`2` 仅白下巴、`3` 白袜+白下巴，旧值 `1.0` 映射为白袜+白下巴向后兼容，或明确核对不改动向量总数 372！若确实必须变动向量数，必须严格同步 5 端并更新 `architecture.md`）。
2. **分层与跨端边界**：
   - `Sources/Core/` 与 `Sources/Geometry/` 仅 `import Foundation` 和 `simd`；
   - 注意 Windows WASI 编译脚本会替换 `Foundation` 并移除 `simd`，Core 新增代码避免使用 WASI 不可用的 API（如平台专属类或反射）；
   - 注意 `Windows/shader.py` 的转译限制（`expressions` 与 `silverCoat` 中禁止 `for`/`while`/`switch`）。
3. **非目标约束**：不引入 Orca 专属适配；不改写 `Info.plist` 正式发行版本号或签署更新清单。

---

## 2. 四阶段详细技术拆解（M1 → M4）

### M1 · 拆雷、乐园四选一与双端边界固化

1. **乐园活动四选一**：
   - 在 `Sources/Core/Options.swift` 的 `TopPlayOptions` 上增加纯计算属性 `enum TopActivityFilter: Int, CaseIterable`（`.all`, `.dailyOnly`, `.playfulOnly`, `.roamOnly`），底层直接读写现有 `dailyLife` 与 `chaseAndToys`（旧 JSON 与 Windows `barOff` 的 8/16 位零变动）；
   - 新增辅助方法计算当前配置下实际可播放的静态场景数与提示文案（覆盖全 32 种区域×开关组合，包括仅边缘+只开玩耍提示「仅能炸毛」、自由关闭+双关显示「原地坐着」）；
   - Mac `Sources/Mac/Settings.swift` 与 Windows `Windows/settings.c` 替换为一行「乐园活动」选择器 + 动态说明，同步 `Resources/Interface.json` 双语文案；
   - 修复 Windows `Windows/desktop.c` 仅桌面模式下点播顶部动作时静默改写长期 `scope` 的行为（改为提示或明确意图分离）。
2. **拆除 3 处硬上限与错位雷**：
   - `Sources/Core/PreviewCycle.swift`：移除 `Demo.caress` 整数减法推算，改为显式 `switch` 配对，并在 `Tests/Contracts.swift` 锁定所有 `Demo` / `Pastime` / `TopScenario` 原始 `rawValue` 快照；
   - `Windows/desktop.c`：重排托盘命令 ID 区间（如将 `BAR_GAME` 扩至 100+ 连续槽位，把 `HELP_CATS` / `LURE_SELECT` / `CUSTOM_MENU` 后移并保留 `_Static_assert`）；
   - `Windows/studio.c` & `Windows/Workbench.swift`：将灵感模板 ID 与性格预设 ID 分离到不重叠区间（例如性格预设移至 `100+`），彻底消除新增灵感预设时的 ID 碰撞；
   - 在 `Tests/ActivityTests.swift` / `Tests/SharedActionTests.swift` 补齐 32 种区域×活动组合穷举测试。

### M2 · 外观统一求值（`ResolvedAppearance`）、白下巴拆分与存档/分享解限

1. **只读外观求值 `Sources/Core/Appearance.swift`（新增）**：
   - 定义 `enum CatMaterial: Equatable`（`.legacy(Marking)` / `.recipe(CatPattern, socks: Bool, whiteChin: Bool, hat: CatHat, neck: CatNeck, stripe2: V3, eye2: V3?)`）与 `struct ResolvedAppearance: Equatable`（含 `anatomy: CatTraits`, `palette: CoatPalette`, `material: CatMaterial`, `tailStyle: TailStyle`, `rigCoat: Coat`, `forearmBoost: Float`, `identityKey: String`）；
   - `Options.resolvedAppearance` 作为唯一求值入口，`Rig.init` 与 `Rig.pack` 消费同一份 `ResolvedAppearance`，移除 `RigPacking.swift` 中按 `profile.pattern == .lihua` 的散落分支（由 `anatomy` / `forearmBoost` 显式驱动）。
2. **白袜与白下巴拆分**：
   - `CustomCatRecipe` 新增可选存储属性 `private(set) var chin: Bool?` 与计算属性 `var whiteChin: Bool { get { chin ?? socks } set { chin = newValue == socks ? nil : newValue } }`（旧配方无损兼容：`chin == nil` 跟随 `socks`）；
   - `Mikan.metal` 与 `RigPacking.swift` 在 `coatStyle.y` 使用兼容编码（如 `0` 无、`1` 仅白袜、`2` 仅白下巴、`3` 白袜+白下巴，官方猫为 `0`），保持 372 向量不变且 14 只官方猫 0 差异；
   - 同步 `CustomCatRecipe.aiPromptTemplate`、Mac `CatStudioView.swift`、Windows `studio.c` 与 `Interface.json`。
3. **版本化分享码与 Windows 存档解限**：
   - `Sources/Core/RecipeShareCode.swift` & `Windows/codec.zig`：
     - 扩容 `WireFields` 键值容量（如 32 → 64），消除剩余 2 槽告警；
     - 保留 `MIKAN1-` 16/19 字节全量兼容：当配方未用到扩展字段（如 `whiteChin == socks`）时继续编码为 `MIKAN1-` 照顾老客户端；当用到新字段（如白袜与白下巴不同）时输出带扩展版本号的 `MIKAN2-`（压缩精简 JSON + CRC32 + Base64URL），解码端同时支持 `MIKAN1-` 与 `MIKAN2-`，并在遇到未知更高版本时返回清晰提示；
   - Windows `Windows/settings.h` / `Windows/settings.c`：冻结 `Options9` 定长结构体与旧解码路径，新增可扩展的附加偏好持久化（按官方猫 ID 存昵称/性格/尾长与自定义猫稳定 ID），使未来扩展超过 16 只官方猫不再撞破定长二进制布局。

### M3 · 单一动作静态清单与多实例身份隔离

1. **单一有序动作清单（`Sources/Core/SharedActions.swift`）**：
   - 新增 `struct TopActionSpec` 数组作为唯一静态事实源，包含：`scene: TopScenario`、`pastime: Pastime?`、`usesSharedPose: Bool`、`name: String`、`group: Group`（起居/玩耍）、`category: Category`（`daily` / `playful` / `roam`）、`zones: ZoneRequirement`、`fit: (floor: Float, height: Float)`、`headroom: (small: Float, large: Float)`、`isGame: Bool`；
   - `TopScenario.activities`、`groups`、`games`、`pastime`、`sharedPose`、`name`、`fit`、`TopPlayOptions.allows` 以及 `Windows/Sounds.swift` 导出均由该清单统一派生，不再手写 6 份平行 `switch`；
   - `Tests/Contracts.swift` 断言清单唯一性、完整性与既有顺序/随机种子回归不变。
2. **四层身份与多实例状态隔离**：
   - `Sources/Core/Companion.swift`：`Temper` 改按 `appearanceIdentity: String`（官方为 `"official-\(coat.rawValue)"`，自定义为 `"custom-\(cat.id)"`）检测切换，修复切换不同 DIY 猫时情绪不重置；
   - `Windows/Workbench.swift` & `Windows/studio.c`：为每份本地自定义配方分配并持久化独立稳定 ID（替换硬编码 `"custom"`）；
   - `Sources/Core/MessageDirector.swift`：新增无副作用的 `struct DirectorPulse`（聚合后的 `AgentPresence` + 本帧待播动作/剧本事件），拆出 `step(now:placement:) -> DirectorPulse` 与 `apply(_ pulse: DirectorPulse, to motion: inout Motion)` 两步（保留原 `advance` 便捷方法），解除单 `Motion` 强绑定；
   - 补齐多实例隔离与双相同外观 DIY 猫切换回归单测。

### M4 · 用户自定义动作短剧（DIY ActionScript 库）与全量验收

1. **Core 层模型与离线分享（`Sources/Core/CustomAction.swift`，新增）**：
   - `struct CustomActionPreset: Codable, Equatable, Identifiable`：`id`、`name`（1–16 字符校验）、`script: ActionScript`；
   - 安全沙箱校验复用 `ActionScript` 现有白名单（1–16 步、总时长 ≤ 30 秒、仅允许 `move/pose/prop/say/wait`，拒绝空文案或非法参数）；
   - 内置 3–4 个开箱即用的趣味短剧模板（如「下班撒花」「喝水督促」「刘海卖萌三连」）；
   - `MIKANACT1-` 离线分享码编解码（NSData zlib + CRC32 + Base64URL，与 `MIKAN1-` 严格隔离，不支持/伪造前缀清晰报错）；
   - 提供精简中文/英文 `aiActionPromptTemplate`，用户可复制发给任意 AI 生成合法短剧 JSON 直接导入。
2. **Mac 宿主存储与界面（`Sources/Mac/CustomActionStore.swift` + `Sources/Mac/CustomActionSheet.swift`，新增）**：
   - 持久化最多 24 条短剧到 `UserDefaults`（`mikan.customActions.v1`）；
   - 在「互动 → 小心思」与爪印菜单「逗一逗」提供「自定义短剧…」入口（并在提醒编辑器「演出动作 → 自定义」中支持一键选用已保存的自定义短剧！）；
   - 轻量编辑器 Sheet：名称输入、可视化步骤列表（添加/上移/下移/删除每一步的类型与参数）、实时点击「立即试演」（在猫咪当前桌面或顶部位置播放）、AI 提示词复制、JSON / `MIKANACT1-` 导入与分享码复制。
3. **全量验证清单（必须全部实测通过并写入 `.build/refactor-report.md`）**：
   - `./test.sh`
   - `MIKAN_PIXEL_REFERENCE=30b2021 ./test.sh`（14 只官方猫 0 帧像素差异）
   - `./build.sh --offline`（最新 `.build/offline/Mikan.app`）
   - `./build.sh --qa`
   - Mac 全套 QA 冒烟（`--navigation-run`、`--top-run`、`--studio-run`、`--reminders-run`、`--office-run`、`--habits`，含乐园活动四选一、白下巴开关、自定义动作短剧创建/试演/导入分享截图）
   - `python3 Tests/test_mikan_mcp.py` 及 `--live`
   - `python3 Windows/shader.py`、Windows Swift 桥接类型检查、`zig test Windows/codec.zig -I Windows -lc` 与双架构 C/Zig 编译
   - `python3 scripts/verify.py`（所有新增文档与非 Swift 文件同步登记，双语链接对称）与 `git diff --check`
