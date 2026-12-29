# 构建、测试和媒体导出

[首页](../../README.zh-CN.md) · [English](../en/development.md) · **简体中文** · [架构说明](architecture.md)

在 Apple Silicon Mac 上进入项目根目录。部署目标为 macOS 13。图形测试需要带 macOS 14.4 或更新 SDK 的 Xcode。标准版首次构建下载固定版本的 Sparkle。执行 `./build.sh --offline` 会生成 `.build/offline/Mikan.app`，不下载或链接更新组件。详见[更新与签名](updates.md)。检查文档和打包使用 Python 3.9 以上版本的标准库。导出 GIF 和 MP4 还需要支持 GIF 和 libx264 编码的 FFmpeg。

## 本地检查

```sh
./test.sh
./build.sh
python3 scripts/verify.py
```

运动测试不需要图形会话。在 30、60 和 120 Hz 下模拟慢走、后退、转身和唤醒。脚掌支撑期间，光栅化前的投影偏移须小于 0.08 pt。[契约测试](../../Tests/Contracts.swift)覆盖旧偏好、头像条和着色器布局。[项目检查](../../scripts/verify.py)检查各层导入、文档本地链接、双语导航及公开文件清单。可以在被忽略的 `.local/exclude-terms.txt` 里每行写一个私人名称，检查公开文件名和文本是否包含这些词。截图和视频画面需另外检查。

想在启动时预览银杏，先退出正在运行的蜜柑，再执行 `open dist/public/Mikan.app --args --preview-ginkgo`。单次启动参数不会覆盖已保存的设置。手动选猫或编辑偏好时会保存当前选择。

## 本地图形测试

登录 Mac 桌面，在支持 Metal 的图形会话中执行。测试版有独立的应用标识，不写入偏好。每个进程在检查完成后自动退出。

```sh
./build.sh --qa
qa=.build/Mikan-QA.app/Contents/MacOS/Mikan
"$qa" --preview-ginkgo --input-run
"$qa" --preview-ginkgo --motion-run
"$qa" --preview-ginkgo --habits
"$qa" --hover-run
"$qa" --preview-ginkgo --top-run
"$qa" --hover-run --eraser
"$qa" --hover-run --outline
"$qa" --preview-ginkgo --outline --bird
"$qa" --guide --sulk
"$qa" --sulk-run
```

- 第一次仅向测试应用自身的事件队列发送左、右、中键和滚轮事件，确认对应动作并载入十九种合成音效。
- 第二次预热后回放约六秒鼠标轨迹。用同一块屏幕多次比较 `present` 显示间隔。`callback` 是显示回调间隔，`main work` 记录主线程在该次回调里的耗时。后台等候显示缓冲区的时间记在 `drawable wait`，后续编码耗时记在 `encode`。离线 MP4 帧率不能代表桌面实际表现。
- 第三次检查选猫、暂停和继续。macOS 14.4 以上还会把测试进程自己的窗口截图写到 `.build/`。先检查 `appearance.png`，确认内容后再更新[设置截图](../media/settings.png)。
- 第四次（macOS 14.4 以上）只检查测试浮层本身，比较模拟指针移入前、悬停时和移开后的像素透明度，不移动真实指针或截取其他应用。
- 第五次逐项检查两组共十五个顶部菜单动作、三档体型、点击穿透、叫回与禁用状态。macOS 14.4 以上可在 `.build/top-*.png` 检查六种预览和桌面猫图层。
- 分别加 `--eraser` 和 `--outline` 重测按钮中心、身体外缘和移开后的像素。组合 `--outline --bird` 查看同一个设置窗口里的细线稿选项与扑鸟预览。用 `--guide --sulk` 检查第八课，`--sulk-run` 回放一次完整的追逐、抗议、离开和恢复。
- [陪伴测试](../../Tests/Companion22Tests.swift)覆盖对角线限速、支撑脚漂移、模式、玩具和键位。[窗边测试](../../Tests/WindowPlayTests.swift)验证双向起跳、前后爪落地顺序、20 种随机窗边动作和停稳后指针避让。
- [互动回归](../../Tests/NextTests.swift)覆盖六种性格在 30、60、120 Hz 的追逐和恢复、提前召回、抚摸、传球、玩具、跨屏及暂停规则。还检查扑鸟时的落脚点、起跳与振翅的顺序、尾尖余量和悬停让位。
- [探索测试](../../Tests/ExplorationTests.swift)覆盖九组速度和步幅、手势、三种模式下各十二分钟的模拟、七种桌面偶遇、毛球反弹后的两种结果、捂眼和上下栏。

桌面相关的改动还需关注屏幕边缘、切换桌面空间和自定义光标下退出的表现。有条件时测试第二块显示器。模拟屏幕边界无法验证真实跨屏切换。

## 媒体

| 命令 | 输出 |
| --- | --- |
| `./studio.sh focus hover glance keys` | Metal 逐像素检查、浅色和深色背景的悬停对比图与视频、四种反应和键位对照 |
| `./studio.sh gestures finds rebound privacy` | 橙点手势、六种道具、惊跳近景和模拟拼音与捂眼 |
| `./studio.sh life practice pursuit` | 三只新猫动图、跟打和对角线追逐视频 |
| `./studio.sh ledge visits` | 窗口及输入框起跳、六段窗边动作与预览图 |
| `./studio.sh cover` | 经典拍爪与睡醒封面，会覆盖当前 README 封面 |
| `./studio.sh film` 或 `./studio.sh ginkgo` | 每秒 60 帧的中英双语字幕演示 |
| `./studio.sh cats` | 设置头像条和银杏静态图 |
| `./studio.sh art` | 应用图标和蜜柑静态图 |
| `./studio.sh activities` | 自主动作和模拟输入的打字避让演示，输出到 `Preview/Activities.mp4` |
| `./studio.sh together sulk bird` | 导出六段动作小样、连续追逐和扑鸟，60 帧视频保存在 `Preview/` |
| `./studio.sh sulk-loop bird-loop` | 重新生成 `docs/media/` 中的追逐和扑鸟动图和减少动态效果时使用的静帧 |
| `./studio.sh steps` | 本地 `Preview/` 目录中的半速落脚分镜 |
| `./studio.sh poses` 或 `./studio.sh bench` | 本地姿势图集或渲染耗时采样 |

[Studio](../../Tools/Studio.swift) 使用应用自身的 Metal 代码。[演示视频](../../Tools/Artwork.swift)缩短了等待入睡的时间。[经典封面](../../Tools/Cover.swift)里的两只猫分别运行自己的模拟。

2.2 起首页封面并排展示两段独立演示，左边是毛线球反弹，右边是模拟拼音和捂眼。两侧共用一条 9.4 秒的时间线。动图为 960 × 300、每秒 20 帧，静态版选取了腾空与捂眼重叠的一帧。要单独导出两段原速视频，请使用 `./studio.sh rebound privacy`。

## 生成本地分发包

```sh
python3 scripts/package.py
(cd dist/public && shasum -a 256 -c SHA256SUMS)
```

[打包脚本](../../scripts/package.py)把清单内的文件写入 `Mikan-source.zip`，解压后在新目录里运行测试、构建应用。随后解压 `Mikan-macOS-arm64.zip`，检查架构、签名和随包附带的[许可证](../../LICENSE)。两个压缩包及校验值放在 `dist/public/`。脚本不会上传或公证应用。更新清单由维护者在本机单独签名。[持续集成工作流](../../.github/workflows/check.yml)执行同样的打包检查并编译测试版，不打开窗口。
