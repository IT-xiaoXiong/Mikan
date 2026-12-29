# 蜜柑「DIY 捏猫工坊」技术架构与开发任务文档（Technical & Dev Guide）

> **关联设计**：[模块 1 领域与功能设计文档](01-domain-feature-design.md)
>
> **参考规范**：[架构说明](../../zh-CN/architecture.md) · [构建与测试指南](../../zh-CN/development.md) · [参与贡献规范](../../../CONTRIBUTING.zh-CN.md)

---

## 1. 架构守则与硬约束

1. **分层导入边界**（由 [verify.py](../../../scripts/verify.py) 强制检查）：
   - `Sources/Core/` 与 `Sources/Geometry/` 只允许导入 `Foundation` 和 `simd`。分享码通过 Foundation 的 `NSData.compressed(using: .zlib)` / `decompressed(using: .zlib)` 处理，禁止在 Core 中导入 Compression。
   - `Sources/Rendering/` 仅允许 `Foundation`、`simd`、`Metal`。
2. **着色器 370 向量五端强同步契约**：
   - `CatParams` 头部从 2.2 的 `63` 向量扩充至 **`66` 向量**（总计 **`370` 个 `float4`**，共 5,920 字节）。保留 `mood` 到 `notchClip` 的索引 57–62，在索引 63–65 顺序追加下列字段。
     - `float4 coatStyle;`（`patternID`, `socksFlag`, `hatID`, `neckID`）
     - `float4 stripe2;`（`pat2RGB`, `customFlag`）
     - `float4 neckAnchor;`（`chest.u`, `chest.v`, `chest.w`, `headRoll`）
   - 必须同步更新全部 5 处：
     1. [RigPacking.swift](../../../Sources/Geometry/RigPacking.swift)（`headerCount = 58 + KeyBubble.capacity + 3` = `66`）
     2. [Mikan.metal](../../../Resources/Mikan.metal)（`struct CatParams` + 花纹与配饰片元绘制）
     3. [Contracts.swift](../../../Tests/Contracts.swift)（`header` 字段数组 + `66` 计数校验）
     4. [pet_host.h](../../../Windows/pet_host.h)（`VECTORS = 370`）
     5. [shader.py](../../../Windows/shader.py)（确保 Metal → HLSL 自动转译无报错，尤其注意 FXC 对早返回和三元表达式的限制）
3. **旧版偏好兼容**：
   - `Options` 新增可选属性 `private(set) var customCatID: String?`，保留 2.2 的 `personalities`、`savedSpeed`、`savedStride` 和陪伴模式，保持 [Contracts.swift](../../../Tests/Contracts.swift) 的 v1 JSON 解码断言 100% 不变。

---

## 2. 核心模块详设

### 2.1 `Sources/Core/CustomCat.swift`（新增）

1. **核心值对象**：
   - `enum CatPattern: Int, Codable, CaseIterable`: `tabby = 0, solid = 1, bicolor = 2, calico = 3, colorpoint = 4, shaded = 5`
   - `enum CatHat: Int, Codable, CaseIterable`: `none = 0, orange = 1, bow = 2, crown = 3, headphones = 4`
   - `enum CatNeck: Int, Codable, CaseIterable`: `none = 0, bell = 1, bowtie = 2, scarf = 3`
   - `struct CatPersonality: Codable, Equatable`: `appetite`, `playfulness`, `laziness`, `affection`, `shyness`（均钳制在 `0...1`），并提供 8 套 `PersonalityPreset`。
   - `struct RGBColor: Codable, Equatable`: `r, g, b: Float`（`0...1`），支持 `#RRGGBB` 十六进制双向解析与导出；自动推导协调的 `rim`、`lid`、`mouth`、`innerEar` 与 `pupil` 颜色生成完整 `CoatPalette`。
   - `struct CustomCatRecipe: Codable, Equatable, Identifiable`:
     `id: String`, `name: String`, `pattern: CatPattern`, `fur: RGBColor`, `pat1: RGBColor`, `pat2: RGBColor`, `eye: RGBColor`, `longHair: Bool`, `socks: Bool`, `hat: CatHat`, `neck: CatNeck`, `personality: CatPersonality`。
2. **无服务器分享码编解码（纯 `Foundation`，不引入 `Compression`）**：
   - 编码：精简 JSON → `(data as NSData).compressed(using: .zlib)` → 追加 4 字节 CRC32 校验（纯 Swift 30 行实现）→ Base64URL 去 `=` → 加前缀 `MIKAN1-`。
   - 解码：
     - 若文本包含 `MIKAN1-[A-Za-z0-9_-]+`：自动提取并校验 CRC32 → `decompressed(using: .zlib)` → 解码 `CustomCatRecipe`；
     - 否则自动从粘贴文本中扫描最外层 `{ ... }` JSON 块（兼容 AI 输出的 Markdown 代码块与自然语言说明），宽松解析字段别名（如 `pattern` 支持中英文名称、颜色支持 `#RGB` / `#RRGGBB`、性格支持 `preset` 名或 5 维数值），缺省字段回退安全默认值并校验非 `NaN`。
3. **内置 AI 识图提示词生成器**：
   - `CustomCatRecipe.aiPromptTemplate: String`：提供清晰中文提示词 + JSON Schema + 1 份完整示例，确保主流多模态 AI 输出高命中率。
4. **运行态外观抽象 `CatAppearance`**：
   - 在 `Options` 上增加非持久化/运行时解析的 `var customAppearance: CustomCatRecipe?`（或由 `Options` 携带 `activeCustomCat: CustomCatRecipe?` 并在编码 `Options` 时仅编码 `customCatID`，由 `Preferences` 同步解析写入 `activeCustomCat`！**注意**：如果把 `activeCustomCat` 排除在 `Options.CodingKeys` 之外，则 `Options` 旧版 JSON 编解码与 `Equatable` 依然干净无冗余！）。
   - 让 `Rig`、`RigPacking`、`Motion`、`Companion`、`TopStage` 统一读取 `options.resolvedPalette`、`options.isLongHair`、`options.resolvedPersonality` 与 `options.activeCustomCat`，使官方 9 猫和自定义猫走同一套干净接口。

### 2.2 性格权重真实接入行为引擎（[TopStage.swift](../../../Sources/Core/TopStage.swift) + [Companion.swift](../../../Sources/Core/Companion.swift)）

- 在 `TopStage` 中读取 `o.resolvedPersonality`（官方 9 猫默认为全 `0.5` 中性基准，保留 2.2 的官方猫性格、陪伴模式和确定性随机序列）：
  - `appetite` 调节 `fullness` 衰减速率与 `topEat` / `litter` 选取权重；
  - `playfulness` 调节 `playfulness` 恢复速率与 `butterfly` / `fish` / `bird` / `yarn` / `boxHide` / `topHunt` 选取权重；
  - `laziness` 调节 `energy` 衰减速率与 `topSleep` / `topStretch` 时长与权重；
  - `affection` 调节隔空逗猫灵敏度、打字停笔爱心频率与桌面 `nuzzle` 权重；
  - `shyness` 调节 `notchPeek` / `boxHide` / `topPuff` 权重。

### 2.3 着色器多花纹与 3D 配饰渲染（[RigPacking.swift](../../../Sources/Geometry/RigPacking.swift) + [Mikan.metal](../../../Resources/Mikan.metal)）

1. **官方 9 猫零退化**：保留 `Coat.rawValue` 的 0–8 编号和九张头像。官方猫新增的三个向量均为零。Metal 用 `MIKAN_CUSTOM` 分别编译两条合成管线，官方猫与 2.2 逐像素一致。自定义猫按毛长选择基础骨架，不继承上只官方猫的花纹或短尾。
2. **自定义 6 种程序化花纹（`customFlag > 0.5`）**：
   - `0 = tabby`：复用现有背部/四肢/尾巴/额头 M 纹算法，配色取自定义 `fur` / `stripe`；
   - `1 = solid`：纯色柔润毛皮（可选白手套/白嘴套）；
   - `2 = bicolor`（奶牛双色）：基于 `bodyU`、头骨局部 `h` 与耳朵位置使用平滑 SDF 斑块混合 `pat1`（经典黑帽/背斑/尾色）；
   - `3 = calico`（三花）：在白底/主毛上叠加错位的大块暖橘（`stripe`）与深灰黑（`stripe2`）有机斑块，左右耳异色；
   - `4 = colorpoint`（暹罗/布偶重点色）：在脸部中央面罩（`h.z > 0.25` 径向渐变）、双耳、四爪末端（`u > 0.65`）与尾巴末端（`f > 5`）柔和渐变叠加重点色 `stripe`；
   - `5 = shaded`（银/金渐层）：复用并参数化现有 `silverCoat` 渐层逻辑，让毛尖颜色使用自定义 `stripe`（银灰、暖金、奶油紫均可！）；
   - `socksFlag > 0.5`：统一控制白下巴与四只小白袜。
3. **3D 跟随配饰（绘制在 `Mikan.metal` 合成阶段，与猫同享奶白贴纸边与自遮挡）**：
   - **头饰（`hatID` 1..4）**：锚定在 `headCenter.xy + headUp.xy * skull.y`，朝向跟随 `headRight` / `headUp`，自动随猫歪头、刘海偷看、打滚与睡觉旋转：
     - `1 = orange`（圆橘子 + 绿叶）、`2 = bow`（珊瑚红蝴蝶结，挂在耳旁）、`3 = crown`（三尖金色小皇冠）、`4 = headphones`（跨头顶弧形耳梁 + 两侧耳罩）。
   - **颈饰（`neckID` 1..3）**：锚定在 `neckAnchor.xy`（投影后的胸颈交界点），当猫侧睡/翻转/藏刘海时跟随裁剪：
     - `1 = bell`（红项圈 + 金色小铃铛）、`2 = bowtie`（经典红领结）、`3 = scarf`（青绿暖围巾 + 下垂围巾尾）。
   - **HLSL 转译验证**：新增 Shader 辅助函数务必遵循 `Windows/shader.py` 语法要求（避免使用 `line`/`point`/`linear` 变量名、不使用未支持特性、每步跑 `python3 Windows/shader.py` 验证）。

### 2.4 本地持久化与 Mac UI（`Sources/Mac/`）

1. **`Sources/Mac/CustomCatStore.swift`（新增）**：
   - 读写 `UserDefaults` 的 `mikan.customCats.v1` JSON 数组，支持 CRUD、校验上限（如最多 24 只），并缓存每个自定义猫的实时缩略图（通过 `Renderer` 离线渲染一张 72×72 圆形头像，供设置页列表与菜单栏「切换猫咪」即时显示！）。
   - 提供 `extractPalette(from imageURL: URL)`，支持拖放和点击选图。Mac 层使用 Vision 和 CoreImage 在本机提取主体，由 Core 分析色块与条带并匹配毛色、花纹和白袜。
2. **`Sources/Mac/CatStudioView.swift`（新增）**：
   - 独立可复用的 SwiftUI 捏猫工坊视图与弹窗控制器（也供模块 2 的 `mikan_preview_cat` 复用）；
   - 左侧嵌入真实 `PreviewPet`（Metal 3D 实时预览），右侧分 3 Tab（外观 / 性格 / AI 照片与分享），性格滑块拖动时只更新当前行和百分比，松手后按 1% 精度写回草稿。支持拖拽图片文件进窗口取色、一键复制 AI 提示词、粘贴解析 JSON 或 `MIKAN1-` 分享码、一键复制分享码。
3. **[Preferences.swift](../../../Sources/Mac/Preferences.swift)、[Settings.swift](../../../Sources/Mac/Settings.swift)、[App.swift](../../../Sources/Mac/App.swift)**：
   - `Preferences` 持有 `customCats: CustomCatStore` 并在 `options.customCatID` 变化时自动绑定 `options.activeCustomCat`；
   - 外观页与菜单栏「切换猫咪」无缝展示官方 9 猫 + 用户自定义猫咪，支持一键切回官方猫。

---

## 3. 模块 1 开发任务拆解

| 步骤 | 交付内容 | 验证要求 |
| --- | --- | --- |
| **C1 · 核心配方、分享码与性格模型** | 新增 `Sources/Core/CustomCat.swift`（配方、8 预设、5 维性格、AI 提示词、纯 `Foundation` `MIKAN1-` 编解码与容错 JSON 解析）；扩展 `Options.swift`（保持旧版 JSON 兼容）；在 `Tests/Contracts.swift` 与新测试中验证编解码、坏数据容错与旧版兼容性 | `./test.sh` |
| **C2 · 370 向量多花纹与配饰着色器** | 同步扩展 `RigPacking.swift`、`Mikan.metal`、`Contracts.swift`、`Windows/pet_host.h`、`Windows/shader.py`；实现 6 种花纹 + 白手套 + 4 头饰 + 3 颈饰；确保官方 9 猫零退化 | `MIKAN_PIXEL_REFERENCE=b6ca1b7 ./test.sh && python3 Windows/shader.py` |
| **C3 · 性格权重接入运动与顶部舞台** | 将 `CatPersonality` 5 维权重接入 `TopStage.swift` 与 `Companion.swift`（中性默认值保持现有测试确定性），补充性格倾向差异化单测 | `./test.sh` |
| **C4 · Mac 捏猫工坊 UI、拖图取色与菜单集成** | 新增 `CustomCatStore.swift`（含 Metal 缩略图与拖图取色）与 `CatStudioView.swift`；更新 `Preferences.swift`、`Settings.swift`、`App.swift`、`PreviewPet.swift`；同步更新双语文档与 QA 冒烟测试 | `./test.sh && ./build.sh --offline && ./build.sh --qa && python3 Windows/shader.py && python3 scripts/verify.py` |
