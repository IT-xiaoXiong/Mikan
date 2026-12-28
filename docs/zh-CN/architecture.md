# 从鼠标事件到一次落爪

[首页](../../README.zh-CN.md) · [English](../en/architecture.md) · **简体中文** · [开发指南](development.md)

桌面上只运行一只猫。设置预览和离线导出工具各自运行一份模拟，三者共用同一套骨架和渲染代码。绘制小猫不需要录制桌面。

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

- 指针可以从猫身上经过。缓慢后退时保持朝向，等指针停稳后，从实际停下的位置规划回身弧线。
- [Footsteps](../../Sources/Core/Footsteps.swift) 在支撑期固定脚掌的桌面坐标，直到抬脚。骨架再把这个落点反算到运动中的身体上。奔跑时允许腾空。
- [TailDynamics](../../Sources/Core/TailDynamics.swift) 用十二段阻尼弹簧模拟尾巴，每个积分步长最多 1/120 秒。折返时，尾尖比肩背晚一步改变方向。
- [Pose](../../Sources/Core/Pose.swift) 分别记录左右爪的动作时间，拍击位置和声音共用接触时刻。醒来时先在原地伸展，再追向最新的鼠标位置。

## 一帧数据怎样显示出来

[Swift 打包代码](../../Sources/Geometry/RigPacking.swift) 和 [Metal 着色器](../../Resources/Mikan.metal) 约定头部有 45 个 `float4`，后面为 56 个胶囊体和 20 个椭球体预留空间，每个形状占 4 个向量。总计 349 个向量，即 5,584 字节。头部记录实际使用的形状数量。[契约测试](../../Tests/Contracts.swift) 检查字段顺序、大小与容量。修改布局时三处需要同步。

[PetView](../../Sources/Mac/PetView.swift) 在覆盖当前显示器的透明窗口里，只渲染小猫所在的小图层。它轮换使用三组缓冲区，在暂停或切屏后丢弃过期位置。只有离线导出工具需要等待 GPU 完成一帧。macOS 14 起通过显示链接最高请求 120 Hz，静止时降低频率。macOS 13 使用定时器。实际显示间隔会受到屏幕和系统负载影响。

## 可选更新

[更新菜单](../../Sources/Mac/Updates.swift)位于 Mac 层。只有标准包引入 Sparkle。运动模拟、渲染、设置预览和图形测试版都不依赖更新服务。检查周期与偏好由 Sparkle 管理。详见[更新与签名](updates.md)。

## 身份和隐私

[猫咪档案](../../Sources/Core/Cat.swift) 集中定义名字、配色和固定编号。偏好记录、头像顺序和着色器都用这个编号。新增猫咪时按顺序追加编号并重新生成头像。修改 [Options](../../Sources/Core/Options.swift) 前，用旧版偏好记录做兼容测试。

桌面窗口允许鼠标穿透，暂停时移除监听，停止时恢复程序隐藏的光标。正式版不监听键盘、不截取屏幕、不记录输入轨迹。窗口截图只用于单独编译的测试程序。
