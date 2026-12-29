# 蜜柑 Windows 预览版

[English](README.md) · [返回项目](../README.zh-CN.md)

从[发行版](https://github.com/IT-xiaoXiong/Mikan/releases/latest)下载对应的 ZIP 并完整解压。本地构建的可执行文件位于 `dist/Windows`。免安装，运行时不依赖 Mac、Parallels、浏览器或网络。

| 设备 | 程序 |
| --- | --- |
| Windows 11 ARM，包括 Apple Silicon 上的 Parallels 虚拟机 | `Mikan-ARM64.exe` |
| Intel 或 AMD 的 64 位 Windows | `Mikan-x64.exe` |

程序没有签名。请只运行自己构建或来源可信的版本。通过共享目录启动时，退出前请保持目录连接。也可以先将程序及许可文件复制到 Windows 本地。

## 陪猫玩

下列互动对应 2.2 源码。旧的发行包可能只有其中一部分。

- 在「陪伴模式」选黏人、自由或安静。自由模式下小猫自己活动，安静模式会去角落休息。随时可以临时叫它过来。
- 从「逗一逗」选窗边、拜托啦、毛线球或哈气。窗口上方有空间时，小猫先背向你跳上去，再走几步，随机洗脸、翻身或撒娇。部分标准 Edit 和 RichEdit 控件也可以落脚，开启打字互动并停笔后才可用。识别不到时手动请求会改成从屏幕边缘探头。实际效果见[模拟窗口演示](../docs/media/ledge.mp4)。
- 指针到达时，猫咪和键盘会让出点击位置，停下时可能歪头观察。保留系统指针，光标装饰偏在一旁。

- 鼠标缓慢靠近时观察后退。加速移动触发奔跑，停下来后小猫会绕到一侧坐下，随后睡觉。
- 左右键拍爪，中键双爪，按住移动会抓握。滚轮打滚，快速来回晃动会晃晕。小猫独自玩耍时不会跟着滚轮打滚。
- 单击任务栏通知区域的猫咪图标可暂停或恢复。右键进入「蜜柑设置」。也可以叫回、换猫、调大小、切换互动、预览动作或退出。图标可能收在向上箭头里。
- 选「换只猫咪 → 银杏」看长毛银渐层。选「动作预览 → 敲键盘」看预设的爪子落点和气泡。选「下次打字时一起敲键盘」再连续输入一段文字可试跟打。
- 预览以外的打字互动只根据最近输入时间、鼠标活动和系统可提供的插入点位置估计节奏。无法取得插入点时以鼠标位置为参考。不会读取按键内容或保存输入记录。输入法、触控板及远程桌面可能影响判断，右键「互动」可关闭。

## 设置

![银杏的外观设置](../docs/media/windows-settings.png)

再次打开正在运行的程序也能进入设置。左侧可以预览 26 种动作。跟打预览下点「试按键」，在该控件内试按 Q、A、Z、P、空格与回车，按 Esc 或移开焦点结束。跨应用时只能显示节奏图案，也可以只敲键盘。右侧「外观」可改名、从九只猫中选择、为每只猫选性格、调大小与描边，或给系统光标加圆点和爪印。「动作与声音」可调活力、睡眠间隔、打滚、摔倒和音量。「小心思」可安排下一次跟打或叫回小猫。改名后回车保存，按 Esc 取消。音效默认关闭。

昵称和偏好写入当前用户的 `HKCU\Software\Mikan\Desktop`。首次升级可读取旧的 `Options1` 记录，新设置写入 `Options2`。退出后解压新版本即可升级，无需复制旧设置。关闭设置页会回到桌面，完全退出请使用托盘菜单。

## 范围

运行时使用 Win32 分层透明窗口和 Direct3D 11。复用 [动作](../Sources/Core/Motion.swift)、[脚步](../Sources/Core/Footsteps.swift)、[尾巴](../Sources/Core/TailDynamics.swift)、[自主行为](../Sources/Core/Companion.swift) 和 [骨架](../Sources/Geometry/Rig.swift)。硬件绘制时活动帧率上限为 60，静止与睡眠使用共享逻辑降频，软件绘制上限为 30。

目前使用简体中文界面。Windows 版保留系统光标，尚未移植跨应用实际字母、开机启动和自动更新。已在 Windows 11 ARM 虚拟机中测试 ARM64 和兼容运行的 x64。Intel/AMD 实机、不同显卡及多屏混合缩放仍待验证。

## 从源码构建

构建宿主使用 Apple Silicon Mac、Swift 6.4.2、Python 3 和 Parallels Desktop。Windows 11 需要已登录，装好 Parallels Tools 并能访问项目目录。在项目根目录运行以下命令。

```sh
python3 Windows/bootstrap.py
./Windows/build.sh
python3 Windows/guest.py test
python3 Windows/guest.py windows
```

初次准备会下载指定版本的 Swift Wasm SDK、WABT 和 Zig，校验 SHA-256，解压到 `.build/windows/tools`。默认虚拟机为 `Windows 11`，默认共享路径从 `\\Mac\Home` 推导。不同环境可设置 `MIKAN_VM` 和 `MIKAN_WINDOWS_ROOT`，后者是 Windows 中可见的项目根目录。

构建时只在临时副本中替换平台导入，补齐向量运算。Swift 先编译到 WASI，再通过 wasm2c 和 Zig 提前编译为原生机器码。[着色器转换器](shader.py) 从同一份 [Metal 源码](../Resources/Mikan.metal) 生成 HLSL，借用 Windows 自带编译器生成字节码并内嵌到程序。不要手改临时文件。更改骨架布局后要核对 366 个四维向量的约定和渲染测试。

`test` 使用合成输入及程序自身图层。可在 Windows 中给 `.build/windows/test-aarch64.exe` 传入一个新输出文件路径，导出 15 帧 320 × 320 的预乘 BGRA 样本。运行 `windows` 会在独立的测试实例中逐个检查两个程序的窗口、托盘回调、试按键和退出码。测试使用单独的窗口类和互斥量，不改日常实例的偏好。两个测试都不向其他应用注入鼠标或键盘事件。

分享时保留[非商业许可](../LICENSE)和程序旁的 `ThirdPartyNotices.txt`。Windows ZIP 与 Mac ZIP 分开发布。
