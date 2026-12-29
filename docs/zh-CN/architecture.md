# 从鼠标事件到一次落爪

[首页](../../README.zh-CN.md) · [English](../en/architecture.md) · **简体中文** · [开发指南](development.md)

桌面上只运行一只猫。设置预览和离线导出工具各自运行一份模拟，三者共用同一套骨架和渲染代码。绘制小猫不需要录制桌面。

Windows 的 [Win32 窗口](../../Windows/desktop.c)和 [Direct3D 渲染器](../../Windows/renderer.c)也使用这套 Swift 骨架。两端的设置页都从 [PreviewCycle](../../Sources/Core/PreviewCycle.swift) 取样。下图展示 Mac 的平台接口。

```mermaid
flowchart LR
    A[AppKit 鼠标事件] --> M[Motion]
    T[模拟鼠标轨迹] --> M
    M --> F[脚步与尾巴]
    F --> P[Pose]
    P --> R[骨架]
    R --> U[投影与参数打包]
    U --> G[Metal 渲染]
    G --> V[桌面和设置预览]
    G --> S[离线导出]
```

## 改动应该放在哪一层

| 层次 | 职责 | 依赖边界 |
| --- | --- | --- |
| [Core](../../Sources/Core/Motion.swift) | 根据输入样本和时间差计算运动、落脚点、姿势和音效时机。 | 只用 Foundation 和 simd，不持有窗口、显示时钟或 GPU 状态。 |
| [Geometry](../../Sources/Geometry/Rig.swift) | 求解关节、投影几何形状、打包一帧参数。 | 在 Core 上用 CPU 完成计算。 |
| [Rendering](../../Sources/Rendering/Renderer.swift) | 编排距离场、模糊和合成过程。 | 引入 Geometry 和 Metal，目标纹理和临时缓冲区由调用方提供。 |
| [Mac](../../Sources/Mac/Desktop.swift) | 管理桌面窗口、输入监听、光标、设置、界面和声音。 | 持有显示时钟，调用上面三层。 |
| [Tools](../../Tools/Studio.swift) | 复用渲染器导出图片和视频。 | 不创建桌面窗口，不注册登录项，不读写用户偏好。 |

这些目录是 Swift 编译时的源码分组。[共享构建脚本](../../scripts/swift.sh) 组合各目标的源文件。测试会脱离应用单独检查模拟和渲染代码，[项目检查脚本](../../scripts/verify.py) 还会检查导入的框架。

[昵称](../../Sources/Mac/CatNames.swift)按固定的 `Coat.rawValue` 保存在当前账号的 `UserDefaults`，与动作设置和应用包分开。后续版本要保留应用标识、猫咪编号及昵称键，改默认名时不覆盖本地昵称。素材导出只使用目录里的默认名。

## 移动和落脚

桌面使用全局点坐标，Y 轴向上。`Motion.step` 接收经过的秒数、指针位置和当前屏幕范围。只有放置小猫图层时才转为屏幕局部坐标。跨屏后重新确定运动起点。

[顶部舞台](../../Sources/Core/TopStage.swift)从桌面宿主接收菜单栏可见高度、安全区域与自身爪印位置。桌面与顶部共用空闲出游时机。仅顶部时由舞台独占调度，未提供锚点或仅桌面时沿用原运动路径。猫碗使用独立的全局坐标，[物件图层](../../Sources/Mac/WorldPropLayer.swift)与小猫在同一次显示提交中更新。贴合模式限制投影高度并裁掉越过菜单栏的阴影，光标图层仍覆盖整屏。

- 指针可以从猫身上经过。缓慢后退时保持朝向，等指针停稳后，从实际停下的位置规划回身弧线。
- [Footsteps](../../Sources/Core/Footsteps.swift) 在支撑期固定脚掌的桌面坐标，直到抬脚。骨架再把这个落点反算到运动中的身体上。奔跑时允许腾空。
- [TailDynamics](../../Sources/Core/TailDynamics.swift) 用十二段阻尼弹簧模拟尾巴，每个积分步长最多 1/120 秒。折返时，尾尖比肩背晚一步改变方向。
- [Pose](../../Sources/Core/Pose.swift) 分别记录左右爪的动作时间，拍击位置和声音共用接触时刻。醒来时先在原地伸展，再追向最新的鼠标位置。

## 一帧数据怎样显示出来

[Swift 打包代码](../../Sources/Geometry/RigPacking.swift) 和 [Metal 着色器](../../Resources/Mikan.metal) 约定头部有 58 个 `float4`，后面为 56 个胶囊体和 20 个椭球体预留空间，每个形状占 4 个向量。总计 362 个向量，即 5,792 字节。头部记录实际使用的形状数量。[契约测试](../../Tests/Contracts.swift) 检查字段顺序、大小与容量。末尾的 `notchClip` 表示局部 UV 裁切框。修改布局时还要同步 [Windows 宿主](../../Windows/pet_host.h)和[转译器](../../Windows/shader.py)。

[PetView](../../Sources/Mac/PetView.swift) 在覆盖当前显示器的透明窗口里，只渲染小猫所在的小图层。它轮换使用三组缓冲区，在暂停或切屏后丢弃过期位置。只有离线导出工具需要等待 GPU 完成一帧。macOS 14 起通过显示链接最高请求 120 Hz，静止时降低频率。macOS 13 使用定时器。实际显示间隔会受到屏幕和系统负载影响。

## 可选更新

[更新菜单](../../Sources/Mac/Updates.swift)位于 Mac 层。只有标准包引入 Sparkle。运动模拟、渲染、设置预览和图形测试版都不依赖更新服务。检查周期与偏好由 Sparkle 管理。详见[更新与签名](updates.md)。

## 身份和隐私

[猫咪档案](../../Sources/Core/Cat.swift) 集中定义名字、配色和固定编号。偏好记录、头像顺序和着色器都用这个编号。新增猫咪时按顺序追加编号并重新生成头像。修改 [Options](../../Sources/Core/Options.swift) 前，用旧版偏好记录做兼容测试。

桌面窗口允许鼠标穿透，暂停时移除监听，停止时恢复程序隐藏的光标。窗口截图只用于单独编译的测试程序。

## 自主行为和输入边界

[自主行为](../../Sources/Core/Companion.swift)使用可复现的随机种子，按连续输入或空闲时段决定下一次动作。行动中，移动目标和朝向交给现有的脚步求解器。鼠标点击、滚轮和晃动不进入动作队列。结束时走回最新指针位置，或留在输入区域之外。两种休息状态久置后都可以外出探索，途中会停下来嗅闻。爪印菜单的跟打邀请只替代下一次随机选择，不改变字母授权。[动作权重](../../Sources/Core/ActivityPose.swift)驱动骨架和键盘。[KeyLayout](../../Sources/Core/KeyLayout.swift) 与 Metal 共用行距、错位和透视参数。键盘面向小猫，空格键最近，Q 在画面右侧。骨架通过逆投影把爪子对准键帽，落爪时才出现气泡。着色器用 1–26 表示字母、0 表示爱心、−1 表示已清除内容的空泡。数字、标点与编辑键只改变落爪和键帽，不向气泡传递内容，跳过 Command、Control 和 Option 快捷键。气泡最多同时存在五个，字母只用于绘制，预览使用固定数据。

[打字检测](../../Sources/Mac/Typing.swift)默认采样按键计数。最近 1.24 秒内三次按键触发连续输入。挡字时立即变淡，持续重叠才会挪动键盘，挪动不会重新计时。有辅助功能权限时可按选区的几何位置估算插入点，失败时用鼠标位置。只有用户开启实际字母、通过系统授权、猫咪拿出键盘时才临时观察按键。必须先检查安全输入、前台应用和多行编辑区，再提取单个拉丁字母。不得请求正文、选中文本、写入按键日志或传输键入内容。切换应用、暂停、进入安全输入或关闭选项时清除字母。
