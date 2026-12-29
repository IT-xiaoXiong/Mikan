<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/cover.png">
    <img src="docs/media/cover.gif" width="100%" alt="蜜柑伸爪拍光标，银杏睡醒伸了个懒腰">
  </picture>
</p>

<h1 align="center">蜜柑 · 跟着光标跑的 macOS 与 Windows 桌面宠物</h1>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="https://github.com/IT-xiaoXiong/Mikan">GitHub</a> · <a href="https://gitee.com/it-xiaoxiong/Mikan">Gitee</a>
</p>

<p align="center">
  macOS 13+ &nbsp; · &nbsp; Windows 11 &nbsp; · &nbsp; Swift + Metal / Direct3D 11 &nbsp; · &nbsp;
  <a href="LICENSE">限非商业使用</a>
</p>

蜜柑是一款**macOS 与 Windows 猫咪鼠标伴侣**，交互灵感来自 [Cat Cursor](https://www.catcursor.space/)。切换应用时，小猫也会跟着你的鼠标一起走。

把光标慢慢靠近蜜柑。它先盯着看，往后退几小步，等你停下来，再绕到光标旁边坐下。安静一会儿，它就睡着了。下次动鼠标时，得先等它伸完一个大大的懒腰。

小猫住在透明的桌面窗口里，鼠标点击会穿透到下方的应用。小猫的动作都在本机生成，无需登录或下载模型。后台检查更新默认关闭。

## 选一个版本

从 [Gitee 发行版](https://gitee.com/it-xiaoxiong/Mikan/releases/latest) 或 [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases/latest) 下载。解压后打开对应程序，界面为简体中文。

| 你的电脑 | 下载文件 | 打开设置 |
| --- | --- | --- |
| Apple Silicon Mac，macOS 13 或更新版本 | `Mikan-macOS-arm64.zip` | 菜单栏爪印 → 蜜柑设置 |
| Intel 或 AMD 的 Windows 11 电脑 | `Mikan-Windows-x64.zip` | 右键托盘猫咪 → 蜜柑设置 |
| Windows 11 Arm，含 Apple Silicon 上的 Parallels | `Mikan-Windows-arm64.zip` | 右键托盘猫咪 → 蜜柑设置 |

Windows 首个预览版免安装，保留系统指针，退出后手动替换程序即可更新。Windows 包尚未签名，Mac 包使用临时签名且未公证。请只使用可信来源的文件。两个 Windows 版本均在 Windows 11 Arm 虚拟机中验证，x64 在兼容模式下运行，仍需 Intel / AMD 实机反馈。

## 在 Windows 上遇见蜜柑

<p align="center"><a href="docs/media/windows.mp4"><img src="docs/media/windows.gif" width="576" alt="Windows 实际绘制的小猫追光标、拍爪和跟打"></a></p>

[观看 19 秒无声视频](docs/media/windows.mp4) · [Windows 使用与构建说明](Windows/README.zh-CN.md)

| ![调整银杏的外观](docs/media/windows-settings.png) | ![蜜柑敲小键盘](docs/media/windows-habits.png) |
| --- | --- |
| 点名字即可改名，左侧能预览追跑、拍爪、打滚和打盹。 | 「小心思」里试试跟打、洗脸、扑星、老吴、揣手和蹭蹭。 |

再次打开程序也能进入设置。昵称、大小、描边、光标装饰、动作和声音偏好在本机保存。跟打使用输入节奏和可用的插入点位置，气泡显示爱心。图中和视频里的字母来自预设演示，鼠标轨迹为模拟输入。Windows 不读取实际字母。

## 认识两只猫

| [![蜜柑坐下、跑动、拍爪和趴睡](docs/media/mikan.png)](docs/media/mikan.mp4) | [![长毛银渐层银杏，睡着时翘起一只后脚](docs/media/ginkgo.png)](docs/media/ginkgo.mp4) |
| --- | --- |
| **[▶ 蜜柑 · 看它追光标](docs/media/mikan.mp4)**<br>第 5 秒开始拍爪，第 10 秒打滚。 | **[▶ 银杏 · 看它翻身睡觉](docs/media/ginkgo.mp4)**<br>从第 20 秒开始看，留意那只翘起来的后脚。 |

两段视频各约 25 秒，均为中英双语字幕、无声 MP4。它们用模拟鼠标轨迹驱动应用里的动画和渲染代码生成。若页面无法直接播放，可以下载原文件观看。

## macOS 快速开始

可以从 [Gitee 发行版](https://gitee.com/it-xiaoxiong/Mikan/releases/latest) 或 [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases/latest) 下载 `Mikan-macOS-arm64.zip`，解压后双击 `Mikan.app`。当前安装包使用临时签名，未经 Apple 公证。若系统拦截下载的副本，可以先检查源码，再在本机编译。

在 Apple Silicon Mac 上用终端进入源码目录，使用 Xcode 的 Swift 工具链构建并运行。

```sh
./build.sh
open dist/public/Mikan.app
```

标准版首次构建会下载指定版本的 [Sparkle](https://sparkle-project.org/) 并校验文件摘要。想完全离线编译，可以执行 `./build.sh --offline`，再打开 `.build/offline/Mikan.app`。离线版不含自动更新组件。

点菜单栏的**爪印**就能找到蜜柑。应用界面目前为简体中文。在「切换猫咪」里任选六只猫之一，通过「蜜柑设置」调整外观、动作和声音。菜单里还可以暂停、继续陪伴或退出。

在 **蜜柑设置 → 顶部乐园** 选择「仅桌面」「桌面+顶部」或「仅顶部」。默认在桌面和顶部往返。贴合刘海高度时，猫和猫碗都留在菜单栏内。鼠标靠近时小猫会换边，连追两次会暂时躲进刘海。也可以改为原地淡出或关闭避让。关闭三个活动区域会暂停顶部活动。

点 **爪印 → 顶部乐园** 可以直接让它偷看、干饭、打盹或巡逻。无刘海屏幕上，它从屏幕边缘探头。「叫回来」会让小猫返回桌面，若原先选中「仅顶部」，会切回「桌面+顶部」。

在「蜜柑设置」里点猫咪名字旁的铅笔，可以为每只猫单独取昵称。昵称只存在这台 Mac 的当前用户下，切换猫咪、重启或更新应用后都会保留。点「恢复默认名」只会重置当前这只猫。

<details>
<summary><strong>查看设置截图、光标样式和登录启动说明</strong></summary>

<p align="center"><img src="docs/media/settings.png" width="590" alt="蜜柑设置窗口，已选择长毛银渐层银杏，保留系统光标"></p>

「外观」里可以选猫咪、大小、描边和光标。默认保留系统光标。选「圆点」或「爪印」后，橘色中心就是点击位置。部分应用中系统指针可能同时可见。「动作与声音」里可以调整活跃度、睡眠等待时间、打滚、摔倒和音效，点「打盹」可以预览睡醒全过程。

声音和登录启动默认关闭。建议先把应用放入「应用程序」再打开「登录时启动」。卸载前关闭登录启动，退出后移除应用即可。

</details>

## Mac 上的猫咪小心思

<p align="center"><img src="docs/media/activities.png" width="590" alt="银杏两只爪子敲着小键盘，字母气泡飘了起来"></p>

在「蜜柑设置 → 小心思」里试试跟打、洗脸、扑星、炸毛喊「老吴」、揣手和蹭蹭。预览里的字母是演示用的。想只保留鼠标跟随和原来的互动，关掉「让猫咪自己玩」即可。

- **忙着打字**时，小猫会淡出让路，退到一边，偶尔睡觉、散步或拿出小键盘。离输入位置足够远时，它会就地跟打。插入点短暂经过时，小猫只会变淡。持续挡字时，它会收起键盘，走到一边继续敲。停笔后移动鼠标可以叫它回来。想试一次跟打，从爪印菜单勾选「下次一起打字」，切回多行编辑区连续打几个字，等小猫坐好再输入。这个选择只生效一次。
- **跟打**时，键盘朝向小猫，空格靠近肚子。两只爪按 QWERTY 的分区和行距移到对应的键上。同侧的字母会连敲。开启实际字母并授权后，数字排、常用标点、回车、退格、Tab 和方向键都有落点，按 Shift 组合时另一只爪会配合。空格冒爱心，数字和标点只按键，不显示内容。字母气泡从落爪处升起，边飘边淡。快速输入时会略过部分气泡，最多同时显示五个。
- **自己玩**时，它会忽略滚轮、点击、拖拽和晃动，不会在玩完后补做这些动作。想提前结束就点爪印菜单里的「叫回来」。
- **气泡**默认是爱心。打开「气泡显示实际字母」并在 macOS 中授权辅助功能后，跟打时可以显示 A–Z。只在能识别的多行编辑区显示，单行输入和无法确认的区域使用爱心。切换应用时，已有字母会立即清除，留下的空泡会继续飘散。真实字母会出现在屏幕上，共享屏幕或输入敏感信息前请关闭。

## macOS 更新方式

点 **菜单栏爪印 → 版本与更新**。选择「检查更新…」可以单次查询。默认先查 GitHub，遇到网络故障或未发现新版本时再查 Gitee。访问 GitHub 困难时，可以在「更新来源」选择「仅 Gitee」。两个下载入口都能直接在浏览器里打开。

| 模式 | 行为 |
| --- | --- |
| 关闭自动更新 | 默认选项，不在后台定时检查。 |
| 仅提醒新版本 | 每天检查一次，有待查看的新版本时菜单栏爪印变成橙色。 |
| 自动下载，退出时安装 | 下载签名更新包，退出时由 Sparkle 替换应用。部分安装位置可能要求系统授权。 |

同一版本在两站的安装包完全相同。更新请求不携带账号凭据。清单与安装包均须通过签名校验。1.7.0 之前的版本只使用 GitHub 检查更新，无法访问时可先从 Gitee 手动安装一次。详见[更新说明](docs/zh-CN/updates.md)。

## 陪它玩一会儿

| 你的动作 | 小猫的反应 |
| --- | --- |
| 移动鼠标，再停下来 | 从走路过渡到奔跑。肩膀先转，后腿跟上，尾巴最后摆过来。 |
| 点左键、右键或中键 | 分别用左爪、右爪拍地，或双爪一起扑。 |
| 按住拖动，再松开 | 两只前爪抓紧再松开。 |
| 滚动或快速左右晃动 | 顺着滚动方向打滚，或晃晕后摔倒再爬起来。 |
| 静置鼠标 | 绕到光标旁坐下。默认空闲 10 秒后睡觉。久置时偶尔醒来散步，停下闻一闻再往前走。 |

**macOS 隐私**　应用读取鼠标事件。默认通过按键次数变化识别连续输入。有辅助功能权限时可用插入点位置估算避让范围，无法定位时参考鼠标。只有开启实际字母并出现小键盘时才临时监听按键，遇到系统安全输入时停止。应用不读取编辑区正文，不保存或上传输入记录。暂停时移除监听。只有单独编译的测试程序会截取自己的窗口。

## 它是怎么动起来的

慢走时，每只支撑脚在桌面上都有自己的落点。骨架根据落点计算关节，再带动肩背与尾巴。macOS 上的 Metal 和 Windows 上的 Direct3D 11 把投影后的轮廓柔和地连在一起，画出毛色、眼睛和表情。

[架构说明](docs/zh-CN/architecture.md) · [测试和媒体导出](docs/zh-CN/development.md) · [参与贡献](CONTRIBUTING.zh-CN.md) · [更新记录](CHANGELOG.md)

蜜柑为独立项目，使用自研代码、原创猫咪造型和合成音效，未包含参考应用的素材。

## 使用许可

项目按 [Mikan 非商业许可证 1.0](LICENSE) 公开源码。允许非商业学习、修改和分享。分发原版或修改版时，须保留版权声明和完整许可文本。商业使用须另获授权。随包分发的第三方组件沿用各自的许可证。
