<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/cover.png">
    <img src="docs/media/cover.gif" width="100%" alt="蜜柑伸爪拍光标，银杏睡醒伸了个懒腰">
  </picture>
</p>

<h1 align="center">蜜柑 · 跟着光标跑的 macOS 桌面宠物</h1>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  macOS 13+ &nbsp; · &nbsp; Apple Silicon &nbsp; · &nbsp; Swift + Metal &nbsp; · &nbsp;
  <a href="LICENSE">限非商业使用</a>
</p>

蜜柑是一款原生 **macOS 猫咪鼠标伴侣**，交互灵感来自 [Cat Cursor](https://www.catcursor.space/)。切换应用时，小猫也会跟着你的鼠标一起走。

把光标慢慢靠近蜜柑。它先盯着看，往后退几小步，等你停下来，再绕到光标旁边坐下。安静一会儿，它就睡着了。下次动鼠标时，得先等它伸完一个大大的懒腰。

小猫住在透明的桌面窗口里，鼠标点击会穿透到下方的应用。小猫的动作都在本机生成，无需登录或下载模型。后台检查更新默认关闭。

## 认识两只猫

| [![蜜柑坐下、跑动、拍爪和趴睡](docs/media/mikan.png)](docs/media/mikan.mp4) | [![长毛银渐层银杏，睡着时翘起一只后脚](docs/media/ginkgo.png)](docs/media/ginkgo.mp4) |
| --- | --- |
| **[▶ 蜜柑 · 看它追光标](docs/media/mikan.mp4)**<br>第 5 秒开始拍爪，第 10 秒打滚。 | **[▶ 银杏 · 看它翻身睡觉](docs/media/ginkgo.mp4)**<br>从第 20 秒开始看，留意那只翘起来的后脚。 |

两段视频各约 25 秒，均为中英双语字幕、无声 MP4。它们用模拟鼠标轨迹驱动应用里的动画和渲染代码生成。若页面无法直接播放，可以下载原文件观看。

## 快速开始

可以从[最新版本](https://github.com/IT-xiaoXiong/Mikan/releases/latest)下载 `Mikan-macOS-arm64.zip`，解压后双击 `Mikan.app`。当前安装包使用临时签名，未经 Apple 公证。若系统拦截下载的副本，可以先检查源码，再在本机编译。

在 Apple Silicon Mac 上用终端进入源码目录，使用 Xcode 的 Swift 工具链构建并运行。

```sh
./build.sh
open dist/public/Mikan.app
```

标准版首次构建会下载指定版本的 [Sparkle](https://sparkle-project.org/) 并校验文件摘要。想完全离线编译，可以执行 `./build.sh --offline`，再打开 `.build/offline/Mikan.app`。离线版不含自动更新组件。

点菜单栏的**爪印**就能找到蜜柑。应用界面目前为简体中文。在「切换猫咪」里任选六只猫之一，通过「蜜柑设置」调整外观、动作和声音。菜单里还可以暂停、继续陪伴或退出。

在「蜜柑设置」里点猫咪名字旁的铅笔，可以为每只猫单独取昵称。昵称只存在这台 Mac 的当前用户下，切换猫咪、重启或更新应用后都会保留。点「恢复默认名」只会重置当前这只猫。

<details>
<summary><strong>查看设置截图、光标样式和登录启动说明</strong></summary>

<p align="center"><img src="docs/media/settings.png" width="590" alt="蜜柑设置窗口，已选择长毛银渐层银杏，保留系统光标"></p>

「外观」里可以选猫咪、大小、描边和光标。默认保留系统光标。选「圆点」或「爪印」后，橘色中心就是点击位置。部分应用中系统指针可能同时可见。「动作与声音」里可以调整活跃度、睡眠等待时间、打滚、摔倒和音效，点「打盹」可以预览睡醒全过程。

声音和登录启动默认关闭。建议先把应用放入「应用程序」再打开「登录时启动」。卸载前关闭登录启动，退出后移除应用即可。

</details>

## 更新方式

点 **菜单栏爪印 → 版本与更新**。选择「检查更新…」可以单次查询，选择「前往 GitHub 下载…」会打开 [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases)。

| 模式 | 行为 |
| --- | --- |
| 关闭自动更新 | 默认选项，不在后台定时检查。 |
| 仅提醒新版本 | 每天检查一次，有待查看的新版本时菜单栏爪印变成橙色。 |
| 自动下载，退出时安装 | 下载签名更新包，退出时由 Sparkle 替换应用。部分安装位置可能要求系统授权。 |

检查更新时会访问 GitHub，不携带账号凭据。应用校验更新清单和安装包的签名。自动更新需要能公开读取的签名版本。仓库私有或尚未发版时，可以自行编译，或登录有权限的 GitHub 账号下载已有版本。详见[更新说明](docs/zh-CN/updates.md)。

## 陪它玩一会儿

| 你的动作 | 小猫的反应 |
| --- | --- |
| 移动鼠标，再停下来 | 从走路过渡到奔跑。肩膀先转，后腿跟上，尾巴最后摆过来。 |
| 点左键、右键或中键 | 分别用左爪、右爪拍地，或双爪一起扑。 |
| 按住拖动，再松开 | 两只前爪抓紧再松开。 |
| 滚动或快速左右晃动 | 顺着滚动方向打滚，或晃晕后摔倒再爬起来。 |
| 静置鼠标 | 绕到光标旁坐下。默认空闲 10 秒后睡觉。 |

**隐私。** 应用读取鼠标移动、按键、拖拽和滚动事件来驱动动画，不记录轨迹、不监听键盘、不截屏。暂停时移除鼠标监听，偏好只保存在本机。只有单独编译的窗口测试程序会截取自己的测试窗口。

## 它是怎么动起来的

慢走时，每只支撑脚在桌面上都有自己的落点。骨架根据落点计算关节，再带动肩背与尾巴。Metal 把投影后的轮廓柔和地连在一起，画出毛色、眼睛和表情。

[架构说明](docs/zh-CN/architecture.md) · [测试和媒体导出](docs/zh-CN/development.md) · [参与贡献](CONTRIBUTING.zh-CN.md) · [更新记录](CHANGELOG.md)

蜜柑为独立项目，使用自研代码、原创猫咪造型和合成音效，未包含参考应用的素材。

## 使用许可

项目按 [Mikan 非商业许可证 1.0](LICENSE) 公开源码。允许非商业学习、修改和分享。分发原版或修改版时，须保留版权声明和完整许可文本。商业使用须另获授权。随包分发的第三方组件沿用各自的许可证。
