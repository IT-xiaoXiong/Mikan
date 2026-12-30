# 特性联动同步清单（面向开发者与 AI 助手）

[首页](../../README.zh-CN.md) · [English](../en/feature-sync-checklist.md) · **简体中文** · [开发指南](development.md) · [AI 协作守则](../../AGENTS.md)

蜜柑同时维护 **官方猫咪**、**DIY 捏猫工坊**、**桌面互动**、**顶部/任务栏乐园** 与 **Mac / Windows 双端**。每当新增猫型、毛色、配饰或动作时，请按本清单一次性同步，避免“官方有了、工坊捏不出来”或“桌面有了、顶部看不到”。

仓库内置的 [契约测试](../../Tests/Contracts.swift) 与 [项目检查脚本](../../scripts/verify.py) 会自动拦截遗漏项。

---

## 1. 新增猫型、体型、毛色、异瞳或配饰时

当你在 [Cat.swift](../../Sources/Core/Cat.swift) 或 [Traits.swift](../../Sources/Core/Traits.swift) 中新增官方猫，或扩展 `CatTraits`（如折耳 `fold`、短腿 `legs`、脸宽/体型 `width`/`skull`、长毛 `mane`、尾长 `TailStyle`、异瞳、花纹 `Marking`、头饰/颈饰）时，请逐项同步：

| 同步点 | 目标文件 | 必须完成的内容 |
| --- | --- | --- |
| **工坊数据模型** | [CustomCat.swift](../../Sources/Core/CustomCat.swift) | 为 `CustomCatRecipe` 增加可选存储属性（确保旧存档无损解码），补充预设灵感示例 |
| **AI 识图提示词** | [CustomCat.swift](../../Sources/Core/CustomCat.swift) | 在 `aiPromptTemplate` 中说明新字段的合法取值与示例，让外部 AI 能直接输出该特征 |
| **离线分享码** | [RecipeShareCode.swift](../../Sources/Core/RecipeShareCode.swift) | 编解码新字段，保持旧版 `MIKAN1-` 分享码 100% 向后兼容 |
| **骨架与着色器** | [Options.swift](../../Sources/Core/Options.swift)、[Rig.swift](../../Sources/Geometry/Rig.swift)、[RigPacking.swift](../../Sources/Geometry/RigPacking.swift)、[Mikan.metal](../../Resources/Mikan.metal) | 通过 `Options.resolvedTraits` / `CatParams` 将自定义基因接入同一套 3D 骨架与着色器；官方猫分支保持零像素差异 |
| **双端工坊界面** | [CatStudioView.swift](../../Sources/Mac/CatStudioView.swift)、[studio.c](../../Windows/studio.c)、[Interface.json](../../Resources/Interface.json) | 补齐对应控件、实时预览与中英文文案 |
| **契约与单测** | [Contracts.swift](../../Tests/Contracts.swift)、[CustomCatTests.swift](../../Tests/CustomCatTests.swift) | 确保官方猫解剖特征覆盖校验、旧 JSON 兼容、分享码往返与提示词字段校验全部通过 |

---

## 2. 新增桌面动作或场景时

当你在 [Companion.swift](../../Sources/Core/Companion.swift)（`Pastime`）、[ActivityPose.swift](../../Sources/Core/ActivityPose.swift) 或 [Repose.swift](../../Sources/Core/Repose.swift) 中新增动作时，请逐项同步：

| 同步点 | 目标文件 | 必须完成的内容 |
| --- | --- | --- |
| **顶部共享映射** | [SharedActions.swift](../../Sources/Core/SharedActions.swift)、[TopStage.swift](../../Sources/Core/TopStage.swift) | 若动作可在菜单栏/任务栏表演，加入 `TopScenario`、`TopScenario.activities`、`sharedPose`（或独立场景分支）、`fit` 投影高度与时长 |
| **桌面专属豁免** | [SharedActions.swift](../../Sources/Core/SharedActions.swift) | 若动作强依赖桌面几何（如跟打键盘、跳窗沿、追指针闹别扭），显式登记到 `TopScenario.desktopOnlyPastimes` 并写明原因 |
| **预览与菜单** | [PreviewCycle.swift](../../Sources/Core/PreviewCycle.swift)、[Settings.swift](../../Sources/Mac/Settings.swift)、[App.swift](../../Sources/Mac/App.swift)、[desktop.c](../../Windows/desktop.c) | 同步预览入口、菜单分组、音效阈值与中英文文案 |
| **契约与轮播测试** | [Contracts.swift](../../Tests/Contracts.swift)、[SharedActionTests.swift](../../Tests/SharedActionTests.swift) | 确保每个 `Pastime` 要么已映射顶部，要么已显式登记豁免；验证顶部轮播可覆盖全部启用场景 |

---

### 2.1. 跟打与字母气泡

- 检查 [Mac 选项](../../Sources/Core/Options.swift)和 [Windows 偏好](../../Windows/settings.h)。新装默认「可爱气泡」，「严格识别输入框」默认关闭。从没有独立开关的旧版升级时，已选「实际字母」的用户保留严格识别。Windows 兼容读取 `Options1` 至 `Options8`，保留已明确设置的开关，写入 `Options9`。
- 分开验证跨应用跟打和「试按键」。只有选「实际字母」且桌面小键盘展开时，才可按实体键位显示 A–Z。验证拼音和空格爱心，不读取候选词或编辑框正文。菜单栏和任务栏只跟节奏。
- 开启严格识别时验证普通多行编辑区，Windows 限原生控件。关闭后再检查普通单行框、Mac 搜索框和焦点明确的桌面空打。网页输入框须经 [Windows UI Automation](../../Windows/typing_focus.c) 确认是获得焦点的非密码 Edit 控件。焦点不明或超时只跟节奏，识别到密码框时捂眼。
- 在现有权限下验证 [Mac](../../Sources/Mac/Typing.swift) 的短时回调与单键补采。[Windows](../../Windows/desktop.c) 保持无钩子采样，验证短按和重叠按键，无法确认唯一键位时不猜字母。

---

## 3. 改动 `CatParams` 着色器向量布局时

若确实需要追加 `CatParams` 头部向量（必须追加在自定义段末尾，不移动官方猫已有索引）：

1. 同步 5 处：`Sources/Geometry/RigPacking.swift`、`Resources/Mikan.metal`、`Tests/Contracts.swift`、`Windows/pet_host.h`、`Windows/shader.py`；
2. 更新 [architecture.md](architecture.md) 与 [en/architecture.md](../en/architecture.md) 中的向量计数；
3. 运行 `MIKAN_PIXEL_REFERENCE=<基线提交> ./test.sh` 验证所有官方猫逐像素零差异。

---

## 4. 提交前必跑验收

```sh
./test.sh
./build.sh --offline
python3 Windows/shader.py
python3 scripts/verify.py
git diff --cached --check
```
