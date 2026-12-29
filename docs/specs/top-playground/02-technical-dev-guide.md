# 蜜柑「顶部乐园」技术架构与开发任务文档（v3 · 自然睡姿、Dock 可达与活物编排）

> **关联设计**：[领域与功能设计文档](01-domain-feature-design.md)
>
> **参考规范**：[架构说明](../../zh-CN/architecture.md) · [构建与测试指南](../../zh-CN/development.md) · [参与贡献规范](../../../CONTRIBUTING.zh-CN.md)

---

## 1. 架构守则与不变契约（必须遵守）

1. **分层导入红线**（由 [verify.py](../../../scripts/verify.py) 强制检查）：
   - `Sources/Core/`、`Sources/Geometry/` 仅允许 `import Foundation` 和 `import simd`。
   - `Sources/Rendering/` 仅允许 `import Foundation`、`import simd`、`import Metal`。
2. **与 2.2 共用的着色器数据**
   - `CatParams` 保留 2.2 前 63 个头部向量的桌面动作、指针避让和刘海裁切布局。工坊追加 3 个向量后，头部共 66 个，整个缓冲区共 370 个向量。顶部道具使用 `WorldPropLayer` 独立图层。
3. **旧版 `Options` JSON 兼容**：
   - 新增程序坞图标开关必须在 [Options.swift](../../../Sources/Core/Options.swift) 中使用**可选存储属性**（避免破坏 [Contracts.swift](../../../Tests/Contracts.swift) 的 v1 JSON 解码等值断言）：
     ```swift
     private(set) var dockIcon: Bool?
     var showDockIcon: Bool {
         get { dockIcon ?? true }
         set { dockIcon = newValue }
     }
     ```
4. **Windows 编译与测试兼容**：
   - 双端共用 13 个 `Cue`。顶部沿用原有的前九个编号，桌面呼噜、键盘、玩具和哈气使用 10 到 13。新增音效时同时检查 `Windows/Sounds.swift`、`Windows/assets.py` 与 `Windows/settings.c`。

---

## 2. 六大技术改造详设

### 2.1 修复一：还原原版自然睡姿（[Rig.swift](../../../Sources/Geometry/Rig.swift) + [TopStage.swift](../../../Sources/Core/TopStage.swift)）

- **移除硬卷尾魔改**：删除 [Rig.swift](../../../Sources/Geometry/Rig.swift#L428-L432) 中 `if p.renderSize > 0 && nap > 0` 的强制 `tucked` 尾巴覆盖，让顶部睡觉直接使用原版桌面睡觉的柔和绕身尾（以及长毛银杏的 `sprawl` 舒展大尾与后脚粉肉垫）。
- **完整睡姿参数**：在 [TopStage.swift](../../../Sources/Core/TopStage.swift) 的 `.topSleep` 中：
  - 将银杏 `p.sprawl` 从 `0.72` 还原为完整 **`1.0 * smooth(0.42, 1.35, age)`**；
  - 移除强制 `p.tailCurl = p.sleep` / `p.tailRise = 1 - p.sleep`（仅让原版 `p.sleep` 驱动自然睡姿）；
  - 睡眠中增加微弱自然耳动/呼吸节奏，睡满后不凭空淡出，而是直接衔接 `.topStretch`（原地伸大懒腰再起身）。
- **高度检查微调**：若 `fitNotch` 下银杏原版睡姿的投影包围盒微触边缘，仅轻微调整 `TopCorridor` 的 `sleepOffset` 或 `fitNotch` 睡姿微缩（不超过 5%），**不得再扭曲睡姿本身**。

### 2.2 修复二：偷看只露一颗头（[TopStage.swift](../../../Sources/Core/TopStage.swift)）

- 修改 `TopCorridor.peekX(side:extend:)`:
  - 将完全探出偏移由 `-0.45` 收回到 **`-0.08`**（即 `return edge - side * lerp(2.2, -0.08, extend) * unit`），实测核验：
    - 叠加 `Rig` 中 `head.x += 0.69 * peekSide` 后，猫头中心位于刘海外侧 `~0.77 * unit`；
    - 整颗歪着的圆脑袋（双眼、双耳、腮红/嘴套）+ 一只扒住刘海侧边的小肉爪完整露在刘海外侧；
    - 颈部和肩背完全留在刘海裁切线内，彻底消除“身子露太多”的问题。
- 同步核对 [PreviewPet.swift](../../../Sources/Mac/PreviewPet.swift) 的 `.topPeek` 居中位置与 [ActivityTests.swift](../../../Tests/ActivityTests.swift) 中对应的 `notchClip` 坐标断言。

### 2.3 修复三：程序坞（Dock）图标默认开启 + 永不失联（[Options.swift](../../../Sources/Core/Options.swift) + [App.swift](../../../Sources/Mac/App.swift) + [Settings.swift](../../../Sources/Mac/Settings.swift)）

1. **激活策略实时联动（[App.swift](../../../Sources/Mac/App.swift)）**：
   - 在 `applicationDidFinishLaunching` 加载 `prefs` 后，若 `!smoke`，立即执行：
     `applyDockPolicy(prefs.options.showDockIcon)`，即 `NSApp.setActivationPolicy(show ? .regular : .accessory)`；
   - 在 `prefs.changed` 回调中同步调用 `applyDockPolicy($0.showDockIcon)`，用户切换开关时 Dock 图标与 `⌘⌥Esc` 列表立即实时更新，无需重启。
   - **重要**：`#if MIKAN_QA`（`smoke == true`）保持 `.accessory` 以免 QA 自动化测试干扰宿主焦点。
2. **重复打开应用必弹设置窗**：
   - 单实例检测处：当检测到已有运行中实例 `existing` 时，除了 `existing.activate(options: .activateIgnoringOtherApps)`，同时通过 `DistributedNotificationCenter.default().postNotificationName(.init("local.mikan.reopen"), object: nil, userInfo: nil, deliverImmediately: true)` 通知主实例；
   - 主实例监听该通知并直接调用 `showSettings()`（配合已有的 `applicationShouldHandleReopen`），确保任何时候双击 `Mikan.app` 或点击 Dock 图标都能立刻弹出设置窗口。
3. **设置页开关与退出按钮（[Settings.swift](../../../Sources/Mac/Settings.swift)）**：
   - 在「外观」页增加 `Toggle("在程序坞显示图标", isOn: $prefs.options.showDockIcon)`（默认开启）；
   - 在设置窗底部提示条右侧增加紧凑按钮 `Button("退出蜜柑") { NSApp.terminate(nil) }`（`buttonStyle(.borderless)` / 小号次级样式，不破坏整体简洁美感）。

### 2.4 改造四：无缝连续编排引擎 + 隐式生物钟（[TopStage.swift](../../../Sources/Core/TopStage.swift)）

1. **彻底移除场景结束时的凭空淡出与瞬移**：
   - 删除 [TopStage.swift](../../../Sources/Core/TopStage.swift#L488-L490) 中按 `sceneDuration` 把 `p.opacity` 淡出到 `0` 的代码！
   - 仅保留两种合法淡出：
     - `scene == .notchHide`（连追躲进刘海黑区）；
     - 全屏隐藏菜单栏暂停（`paused == true`）及 `avoidance == .fade`（淡至 `0.18`）。
   - 场景切入（`begin(_:in:)`）时**保留小猫当前真实 `center.x`**，绝不瞬间传送到 `lane.right` 或 `lane.left`：
     - 进入 `.topSleep` / `.topWash` / `.topHunt` / `.boxHide` 时，若不在目标位置则先真实走/跑（含必要时跨刘海）抵达目标点再执行动作；
     - 进入 `.notchPeek` 时，若小猫当前不在刘海旁，先走到最近的刘海边缘（`lane.landing(side)`）再顺滑钻进刘海探头（或者通过短途走近刘海侧边无缝衔接）；
     - 从 `.notchPeek` 切到玩耍/干饭场景时，小猫从当前偷看的刘海侧边直接探身出来起跑！
2. **隐式生物钟与剧情链（`PetDrives`）**：
   - 在 `TopStage` 内维护轻量结构：
     ```swift
     struct PetDrives {
         var energy: Float = 0.78      // 精力：睡觉恢复，奔跑/玩耍消耗
         var fullness: Float = 0.72    // 饱腹：随时间缓慢下降，干饭补满
         var playfulness: Float = 0.65 // 玩心：睡醒与吃饱后高涨
     }
     ```
   - 自动上楼和场景结束都由 `choose(_:)` 排定顺序。它按区域和开关过滤 `TopScenario.activities` 的 30 个动作，只从本轮还没演过的动作里选。所有允许动作都出场后开启下一轮，有其他选择时避免连续演同一个动作。手动点名可随时播放，连追躲藏后仍恢复探头。
   - `begin(_:in:)` 记录出场动作。跨越和穿刘海只算移动阶段。`reset()` 收起道具并清除当前场景，保留 `played` 和 `drives`，下次上楼继续这一轮。两者都只在内存中保存。
   - 生物钟优先安排本轮尚未出场的动作。精力低于 0.28 时优先打盹，如厕疯跑后阈值提高到 0.35。饱腹度低于 0.35 时优先干饭。能打盹时把伸懒腰留给睡醒，之后可接洗脸。
   - 干饭结束时补满饱腹度，玩心增加 0.3，最高为 1。若如厕或洗脸仍可选，约 25% 的机会直接衔接其中一项，食欲影响两者的相对权重。其余情况与喝水、追鸟、追蝴蝶、拍图标结束时一样，回到统一轮播。
   - 普通抽签让所有剩余动作同时参与。`TopStage.weight` 的中性性格权重为 1。玩心超过 0.5 时，玩具动作最多额外加权 25%。
3. **停留与预览**：
   - 偷看从抵达后计时 7.5 秒，巡逻持续 10 秒。「桌面+顶部」单次访问窗口为 45 秒，临近下楼时按性格预留 `2.2 × restScale` 秒伸懒腰。抵达、跨越、避让和伸展等过渡完成后再下楼。「仅顶部」持续轮播。
   - Mac 的「小心思」和「顶部乐园」可以用「换一个」随机预览。两页分别记录本轮看过的动作，顶部六个精选快捷键仍沿用 `Demo.top` 的顺序。预览不会改变真实猫咪的轮播进度。

### 2.5 改造五：隔空逗猫 & 顶部打字节奏陪伴（[TopStage.swift](../../../Sources/Core/TopStage.swift) + [Motion.swift](../../../Sources/Core/Motion.swift) + [Desktop.swift](../../../Sources/Mac/Desktop.swift)）

1. **隔空晃光标逗猫（`notchPeek` 专属）**：
   - 当 `scene == .notchPeek && peekExtend > 0.85` 且鼠标在下方工作区（`mouse.y < z.barMinY - 22`、`abs(mouse.x - center.x) < 280`）时，记录最近 0.8s 内光标水平方向反转次数；
   - 反转 ≥ 3 次且总横向摆幅 `> 90 pt` → 触发 1.6s 的 **兴奋逗猫反应**：`p.attention = 1`、`p.happy = 0.8`、扒边爪子按 `PawBeat` 兴奋虚抓 2 次（触发 `.pat` 轻拍），头部更大幅度随光标急转！
2. **顶部打字节奏陪伴**：
   - 修改 [Desktop.swift](../../../Sources/Mac/Desktop.swift#L337)：当 `motion.onTop` 且 `options.habits.typing` 开启时，**仍然以 `letters: false` 轻量采样按键节拍**（绝不开启实际字母监听，零隐私风险！）；
   - `Motion.key(caret:glyph:shifted:)` 在 `onTop` 时将节拍时间戳传递给 `topStage.onKeyBeat()`；
   - 连续打字不会打断其他动作。轮换时可优先选择本轮还没演过的偷看。正在偷看时，打字陪伴最多多留 7 秒，持续打字也会正常轮换或下楼。
   - 偷看或静坐时用 `typingCheer` 按节拍点头。中性性格连续敲键至少 6 下、停笔满 1.8 秒后，空闲的道具图层会显示上浮的小爱心。粘人度会调整所需的击键次数。

### 2.6 改造六：4 大新场景实现与 `WorldPropLayer` 扩展

扩展 `TopScenario` 与 `WorldActorKind`：
- `TopScenario` 新增：`.butterfly`, `.fish`, `.boxHide`, `.topStretch`, `.topPuff`
- `WorldActorKind` 新增：`.butterfly`, `.fish`, `.box`, `.heart`

各新场景状态机与绘制规范：
1. **`.butterfly`（追小蝴蝶 + 停鼻尖呆萌）**：
   - 阶段 0（波浪飞近，~2.0s）：暖黄贴纸蝴蝶沿正弦波浪飞向小猫眼前；猫抬头专注追踪（`p.attention = 1`）。
   - 阶段 1（停鼻尖发呆，~1.1s）：蝴蝶落到猫鼻尖正前方微微合翅轻颤；小猫坐定不动、双眼微微向中间聚（`p.look = 0`, `p.drowsy = 0.2`, `p.attention = 1`），可爱呆萌！
   - 阶段 2（起飞跨刘海追扑，~2.4s）：蝴蝶振翅沿弧线飞向刘海另一侧；小猫跨刘海追击并轻扑一次（`.pat`），蝴蝶翩翩飞离出屏。
   - `WorldPropLayer.drawButterfly`：奶白贴纸描边 + 暖金/浅橙对称双翅（随 `sin(phase * 18)` 开合缩放）+ 小触角。
2. **`.fish`（吊钩小鱼干）**：
   - 阶段 0（跑向吊点）：在顶部空位顶边垂下细线与晃动的蓝白小鱼干（`progress` 表示垂绳长度与摇摆角度）；猫跑到位仰头蓄力。
   - 阶段 1（两次蹦跳抓鱼，~2.0s）：猫连续起跳两次（`p.hop` + 双前爪上举 + `.hop`），第二次成功咬住鱼干扯断细线落地；
   - 阶段 2（美滋滋啃掉，~2.0s）：低头快速咀嚼（`p.activity.eat` + `.munch`），小鱼干逐步缩小消失 + `p.happy = 1`！
   - `WorldPropLayer.drawFish`：顶部细垂线 + 奶白描边蓝白小鱼干（鱼尾、背鳍、小圆眼、摆动倾角）。
3. **`.boxHide`（钻迷你猫纸箱）**：
   - 阶段 0（出箱靠近，~1.0s）：空位弹出暖牛皮纸瓦楞猫箱；小猫走近嗅一下（`p.activity.sniff`）。
   - 阶段 1（一头扎进纸箱藏身，~1.6s）：猫跳入箱中压低身体（`p.sit = 1`, `p.squash = 0.72`），纸箱图层盖在猫下半身前面（或者 `progress` 控制箱口露耳/探头深度），猫在箱内悄悄晃动耳朵；
   - 阶段 2（突然探头吓你，~1.3s）：猛地高高弹起（`p.hop = 0.85`, `p.mouthOpen = 0.6`, `p.happy = 1`, `.hop`），随后跳出箱子，纸箱淡出收起。
   - `WorldPropLayer.drawBox`：奶白描边暖棕色纸箱 + 两侧微翘纸箱翻盖 + 正面小爪印印章。
4. **`.topStretch`（顶部大懒腰） & `.topPuff`（顶部炸毛喊老吴）**：
   - `.topStretch`（~2.2s）：复用 `p.stretch = window(age, 0.15, 0.55, 1.45, 2.05)` + 起始触发 `.wake`；
   - `.topPuff`（~4.4s）：复用 `p.activity.play(.puff, ...)` + `.yowl` 叫声，让顶部也能突然炸毛喊「老吴」！
5. **`WorldActorKind.heart`（顶部鼓励小爱心）**：
   - `WorldPropLayer.drawHeart`：奶白描边珊瑚粉小爱心，伴随 `reveal` 缓缓上浮渐隐，供顶部打字停笔与隔空逗猫彩蛋使用。

---

## 3. v3 迭代任务拆解

建议按以下 4 个原子提交推进（保持 `CONTRIBUTING.zh-CN.md` 提交规范）：

| 步骤 | 改动范围 | 自检要点 |
| --- | --- | --- |
| **V3-1 · 睡姿还原、偷看只露头与 Dock 可达** | `Rig.swift`（移除硬卷尾）、`TopStage.swift`（完整睡姿 + `peekX` 收回 `-0.08`）、`Options.swift`（`dockIcon: Bool?` / `showDockIcon` 默认 `true`）、`App.swift`（Dock 激活策略切换 + 双击必弹设置窗）、`Settings.swift`（外观加「在程序坞显示图标」+ 底部「退出蜜柑」） | `./test.sh` 通过（验证 v1 JSON 兼容、`showDockIcon` 默认 `true`、偷看只露头不露肩背） |
| **V3-2 · 无缝编排引擎 + 生物钟 + 隔空逗猫/打字陪跑** | `TopStage.swift`（移除场景切换淡出瞬移、`PetDrives` 剧情链、隔空晃光标逗猫、打字节奏点头与鼓励爱心）、`Motion.swift`、`Desktop.swift`（顶部轻量打字节奏采样） | `./test.sh` 通过（验证连续两轮、跨访问轮换、睡醒伸懒腰、饭后收碗、逗猫反应与打字停笔出爱心） |
| **V3-3 · 4 大新场景与全道具绘制** | `TopStage.swift`（`.butterfly`, `.fish`, `.boxHide`, `.topStretch`, `.topPuff`）、`WorldPropLayer.swift`（蝴蝶/吊钩鱼干/猫纸箱/爱心贴纸绘制）、`PreviewCycle.swift`、`PreviewPet.swift`、`Settings.swift`、`App.swift`（分组子菜单与 QA 冒烟更新） | `./build.sh --offline` 与 `./build.sh --qa` 编译通过 |
| **V3-4 · 回归测试、冒烟截图与全量验收** | 更新 `Tests/ActivityTests.swift`、`Tests/Contracts.swift`、`README*.md` / `docs/*/architecture.md`（同步最新功能说明），核对 `scripts/verify.py` 清单 | `./test.sh && ./build.sh --offline && ./build.sh --qa && python3 Windows/shader.py && python3 scripts/verify.py` 全部通过 |

---

## 4. 验收标准（Definition of Done）

1. **视觉与交互验收**：
   - 顶部睡觉与原桌面睡姿一致（银杏完整侧睡舒展），不再硬卷尾；
   - 刘海侧边偷看**只露一颗歪着的圆脑袋 + 一只扒边小爪**，不露身子肩膀；
   - 默认在下方 Dock 显示蜜柑图标且 `⌘⌥Esc` 强制退出列表可见；关闭开关后即时隐藏，再次打开应用必弹设置窗，设置窗底部可直接退出；
   - 场景切换连贯自然，全部区域和动作开关开启时，每轮自动演完 30 个不同动作。双模式多次上楼接续同一轮，打字不打断其他动作。
   - 下方晃光标能隔空逗刘海偷看的猫，打字停笔冒小爱心，蝴蝶/吊小鱼干/迷你纸箱/炸毛喊老吴全部可自动轮换与菜单手动触发。
2. **全量自动化验收**：
   - `./test.sh` 全量通过；
   - `./build.sh --offline`、`./build.sh --qa` 及 Mac QA 冒烟截图通过；
   - `python3 Windows/shader.py` 与 Windows Swift 桥接类型检查通过；
   - `python3 scripts/verify.py` 退出码 `0`。
