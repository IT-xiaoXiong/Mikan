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

## 本地开发中的 2.6 系列

下表是拆分交付的建议，所有新增功能在同一份开发工作区联调。当前应用标识仍为 2.6.0（构建 22）。每批发布前要单独选取改动、匹配宿主和着色器，再做一次双端验收。单改版本号不会隔离后续功能。

| 建议批次 | 用户能看到的变化 | 验收重点 |
| --- | --- | --- |
| 2.6.1 | 兼容旧提醒，修正叫回光屏与短剧中断、计时 | 已存偏好、提醒和旧短剧可继续使用 |
| 2.6.2 | 单耳注意、注视、呼吸、收爪、窗沿下垂、按尾长追尾、几种醒法 | 捂眼、跟打和点播时不抢动作 |
| 2.6.3 | 纸箱伏击、木头猫、来回传球、扫纸团和羽毛棒拔河 | 桌面点击穿透，纸箱还可在顶部玩，教程示范真实手势 |
| 2.6.4 | 送鱼或叶子、晒太阳挪窝、纸箱吞球、深夜跟打犯困 | 有回应会变招，无人理会也有结尾 |
| 2.6.5 | 记得玩具和休息角落，短暂被打断后继续，隔夜重逢 | 主猫分别记忆，过期或换屏不找旧坐标 |
| 2.6.6 | AI 任务各自续期、审批和结束，多位搭档同屏 | 旧客户端仍按来源使用，审批只随对应任务变化 |
| 2.6.7 | 一只朋友的猫来桌面串门五分钟 | 内置猫、已保存的猫和一次性分享码都能邀请，不改变主猫 |

从「逗一逗 → 陪它玩」点一次邀玩。光标停住等小猫靠近，转向它再移开。球滚过来时朝它拨，纸团可以朝任意方向快速扫。羽毛被按住时慢慢拉开。看到纸箱边有小爪试探，可以从同一侧再划一次。全程无需按键。想看示范可打开「怎么逗猫」。自主片段不用逐项解锁，安静模式也能手动邀玩。

在「逗一逗 → 串门 5 分钟 → 用分享码邀请…」中粘贴 `MIKAN1-` 或 `MIKAN2-` 猫咪分享码。猫咪在桌面上打招呼、传球、追逐、洗脸、一起睡觉。菜单的「送客」可提早结束。仅顶部模式没有串门。用 [生活与访客测试](../../Tests/LifeTests.swift) 复查动作边界、时间和收尾。Mac 的 `--visit-run` 与 Windows 的 `guest.py windows --qa` 另外核验窗口归属、可见性、点击穿透和分享码邀请。

### 五批动作与玩法联调

五批改动共用当前开发版，不对应五个新版本号。[动作回归测试](../../Tests/NewMotionTests.swift)和原有动作、图鉴测试一起运行。

| 批次 | 怎么试 | 留意什么 |
| --- | --- | --- |
| 1. 追尾巴 | 切换长尾、标准尾、短尾点播追尾巴，再换一只短腿猫。 | 外侧爪步幅更大，尾尖不断开，短尾猫回头寻找。桌面长尾和标准尾可能轻咬、晃神、理毛、打喷嚏或抱尾。 |
| 2. 日常动作 | 看揣手逐渐趴低、窗沿侧躺、钻箱和长时间小睡，仰睡时试试叫回。 | 两只爪先后垂下，圆胖猫挤进纸箱时多扭两下，睡醒先收爪。空闲时还有短途折返和走神的小动作。 |
| 3. 自然互动 | 等猫坐稳，在耳朵上方左右来回两次，或在脸侧上下移动，或沿身体外侧画圈。轻扫尾尖，移开，再跟着移动后的尾尖扫。 | 先看眼神和耳朵，第三次逗尾的回应随尾型和性格而变。自主玩法中等它定住，或在球滚入、滚出箱口时扫过去接球。全程不用按键或拖拽。 |
| 4. 串门 | 让客猫留到第一轮追逐结束，再换短尾主猫试一次。 | 客猫跟着尾尖拍，短尾时停下来闻一闻。两只猫先后打哈欠，一起看向角落，挪出位置睡觉。 |
| 5. 可选 AI 陪伴 | 开启搭档后开始工作，加入另一任务，触发待确认和报错，甲虫还在时恢复同一任务，再从工作状态完成。 | 搭档拉耳朵后小猫才抬头。留意拍屏、收护目镜、庆祝和伸展，原来挂起的玩法仍有效时可以继续。 |

鼠标互动可在开启自主玩耍的「黏人」模式或「自由」模式试用。使用普通箭头，等输入、菜单和其他玩具退出。单次缓慢靠近时仍应正常退让。没有回应的邀玩要能自行结束。

在转圈和尾巴贴到下巴时分别试一次召回和 AI 工作提醒。尾尖应留在画布内，前爪放下后才接管光屏。再从追尾切到羽毛棒，观察试探的一爪能否平稳收回，再蹲低起跳。

### 开发用动作调试台

在项目根目录运行 [Mac 启动脚本](../../motion-lab.sh) `./motion-lab.sh`。加 `--build` 只编译，加 `--check` 做 Metal 回放自检。也可以双击 `.build/Mikan-Lab.app` 单独打开。Windows 沿用项目工具链和虚拟机，依次运行 `bash Windows/build.sh --lab` 和 `python3 Windows/guest.py lab`。程序放在 `.build/windows/lab/`，与常规构建和安装包分开。

两端选同一只猫、性格、种子和帧号，可以并排比较三种尾型，也可单独查看。支持拖动时间轴、暂停、逐帧、循环和 0.25–2 倍速。可直接输入 0–9999 的种子。切换动作回到起点，更换猫型或性格保留帧号。固定镜头并开启骨架时，虚线标出桌宠实际画布，外侧留白方便排查被裁掉的尾尖。关闭固定镜头后对准骨盆。绿色为支撑，橙色为离地，黄色估算重心，薄荷色记录尾尖轨迹。保存参考帧后用粉色叠加对照。只在本地保存关节数据和标签，Mac 写入调试台应用旁边的 `motion-reference.json`，Windows 写入调试台同目录的 `motion-reference.dat`。调试台使用模拟输入，不保存桌面画面。真实窗沿、悬停与窗口归属另在应用中验收。

## 本地图形测试

在有 Metal 的 Mac 上，执行 `MIKAN_PIXEL_REFERENCE=41b4af6 ./test.sh` 可加跑[官方猫逐像素回归](../../Tests/CatalogPixels.swift)。测试会从本地 Git 导出指定版本，使用同一设备和优化选项分别渲染每只官方猫的预览，覆盖三档尺寸和三个时刻。十三只猫基准逐像素比较 6,435 帧 BGRA 数据，另检查新增的 873 帧是否有画面。执行 `MIKAN_PIXEL_REFERENCE=550660f ./test.sh` 对比开发前的十四只猫基准，会逐像素比较原 55 种预览的 6,930 帧，并检查三个新教程的 378 帧都有画面。基准也有 58 种预览时，逐像素比较全部 7,308 帧。

登录 Mac 桌面，在支持 Metal 的图形会话中执行。测试版有独立的应用标识，不写入偏好。每个进程在检查完成后自动退出。

```sh
./build.sh --qa
qa=.build/Mikan-QA.app/Contents/MacOS/Mikan
"$qa" --preview-ginkgo --input-run
"$qa" --preview-ginkgo --motion-run
"$qa" --preview-ginkgo --habits
"$qa" --hover-run
"$qa" --preview-ginkgo --top-run
"$qa" --preview-ginkgo --studio-run
"$qa" --preview-ginkgo --actions-run
"$qa" --preview-ginkgo --actions-run --english
"$qa" --preview-ginkgo --guide
"$qa" --preview-ginkgo
"$qa" --hover-run --eraser
"$qa" --hover-run --outline
"$qa" --preview-ginkgo --outline --bird
"$qa" --guide --sulk
"$qa" --sulk-run
"$qa" --preview-ginkgo --navigation-run
"$qa" --preview-ginkgo --navigation-run --english
```

短剧测试在空白导入弹窗使用独立粘贴板，发送 ⌘V、⌘A、⌘C、⌘X、⌘Z 和 ⇧⌘Z，检查错误提示、原稿保护与撤销后导入。导航测试拖动自定义顶部尺寸滑块，检查 `.build/top-custom-size.png`。提醒测试覆盖 32、64、120、184 pt 的气泡和面板净空。试演时检查追蝶、道具收势、拍球与说话。检查 `.build/skit-*.png`、`.build/filter-*.png` 和 `.build/studio-chin-on.png`。

- 第一次仅向测试应用自身的事件队列发送左、右、中键和滚轮事件，确认对应动作并载入二十种合成音效。
- 第二次预热后回放约六秒鼠标轨迹。用同一块屏幕多次比较 `present` 显示间隔。`callback` 是显示回调间隔，`main work` 记录主线程在该次回调里的耗时。后台等候显示缓冲区的时间记在 `drawable wait`，后续编码耗时记在 `encode`。离线 MP4 帧率不能代表桌面实际表现。
- 第三次检查选猫、暂停和继续。macOS 14.4 以上还会把测试进程自己的窗口截图写到 `.build/`。先检查 `appearance.png`，确认内容后再更新[设置截图](../media/settings.png)。
- 第四次（macOS 14.4 以上）只检查测试浮层本身，比较模拟指针移入前、悬停时和移开后的像素透明度，不移动真实指针或截取其他应用。
- 第五次逐项检查两组共三十五个顶部菜单动作、三档体型、点击穿透、叫回与禁用状态。macOS 14.4 以上可在 `.build/top-*.png` 检查各场景预览和桌面猫图层。
- 第六次在独立临时偏好域验证配方恢复和容量上限，测试文件和 PNG 拖放取色、回复框焦点、全选和多行粘贴导入、工坊四个 Metal 预览、头像更新、切猫和删除。重新编辑已保存的猫时，连续两次拖动懒度，再连续两次拖动粘人度，并交替切换。检查全部五条滑块在第一次移动时就有反馈，松手才更新草稿。鼠标松开后轨道上不应残留蓝圈，方向键操作时焦点提示应跟着滑块移动。关闭时保留原档案。macOS 14.4 以上可检查 `.build/studio-*.png`。
- 最后两次在中英文设置窗口内点击四个入口和两对页面切换按钮，验证切回时的选中页、试按键与偏好不变。macOS 14.4 以上可检查 `.build/navigation-*.png`。
- 第七次检查手势教学页，第八次检查普通动作与声音页。
- [共享动作测试](../../Tests/SharedActionTests.swift)检查两页动作映射、栏上点名、区域限制、喝水和追扑落点。
- 分别加 `--eraser` 和 `--outline` 重测按钮中心、身体外缘和移开后的像素。组合 `--outline --bird` 查看同一个设置窗口里的细线稿选项与扑鸟预览。用 `--guide --sulk` 检查第八课，`--sulk-run` 回放一次完整的追逐、抗议、离开和恢复。
- [陪伴测试](../../Tests/Companion22Tests.swift)覆盖对角线限速、支撑脚漂移、模式、玩具和键位。[窗边测试](../../Tests/WindowPlayTests.swift)验证双向起跳、前后爪落地顺序、21 种随机窗边动作和停稳后指针避让。[休息姿势测试](../../Tests/ReposeTests.swift)覆盖跑后抬头、窄窗沿回退、受惊落地顺序、尾长和足爪间距。
- [互动回归](../../Tests/NextTests.swift)覆盖六种性格在 30、60、120 Hz 的追逐和恢复、提前召回、抚摸、传球、玩具、跨屏及暂停规则。还检查扑鸟时的落脚点、起跳与振翅的顺序、尾尖余量和悬停让位。
- [探索测试](../../Tests/ExplorationTests.swift)覆盖九组速度和步幅、手势、三种模式下各十二分钟的模拟、七种桌面偶遇、毛球反弹后的两种结果、捂眼和上下栏。

桌面相关的改动还需关注屏幕边缘、切换桌面空间和自定义光标下退出的表现。有条件时测试第二块显示器。模拟屏幕边界无法验证真实跨屏切换。

## 本机协同协议与验收

先在「办公 → 提醒与协同」启用协同。URL 查询参数使用百分号编码，`MIKAN_SHARE_CODE` 为工坊导出的完整分享码。链接无需 Token，只支持以下三种入口。需要限制调用方时，请留意同机其他应用也可打开链接。

```sh
open 'mikan://notify?title=QA&text=Hello&action=water&sticky=1&placement=auto'
open 'mikan://status?state=working&source=Codex&ttl=60'
open "mikan://import-cat?code=$MIKAN_SHARE_CODE"
```

HTTP 仅监听 `127.0.0.1`，首选端口 `48291`，冲突时由系统分配。开启后 `~/.mikan/bridge.json` 以 `0600` 权限保存 `port`、`token`，正常关闭或退出时删除。Token 由 32 个随机字节编码为十六进制，保存在 `mikan.bridgeToken.v1`，重置后原值立即失效。所有请求包括健康检查均须发送 `Authorization: Bearer <token>`。每条连接处理一次 HTTP/1.1 请求，POST 使用带 Content-Length 的 UTF-8 JSON，正文上限 65,536 字节。鉴权失败返回 401，参数错误 400，超限 413，未知路由 404。

| 路由 | 请求正文示例 | MCP 工具 |
| --- | --- | --- |
| `GET /v1/health` | — | — |
| `POST /v1/notify` | `{"id":"demo","text":"Ready","action":"celebrate","callbackUrl":"https://example.com/session"}` | `mikan_say`, `mikan_remind` |
| `POST /v1/status` | `{"state":"working","source":"QA","ttl":60}` | `mikan_set_status` |
| `POST /v1/script` | `{"steps":[{"op":"move","side":"right"},{"op":"prop","kind":"cup","duration":2},{"op":"say","text":"Hi","duration":2}]}` | `mikan_run_script` |
| `POST /v1/cat/preview` | `{"recipe":{"name":"Mikan","fur":"#FFB062"}}` / `{"code":"MIKAN1-…"}` | `mikan_preview_cat` |
| `POST /v1/dismiss` | `{"id":"demo"}` | — |

- 健康检查返回版本、活动范围、当前是否在顶部和在线标记。通知返回可撤回的 `id`。自定义 ID 请避开 `local-`、`status-` 前缀和任务卡格式 `status@<task_id>/<source>`。其他旧 ID（如 `status@home`）仍然可用。通知可传 `title`、`text`、`source`、`action`、`sticky`、`urgent`、`retryMinutes`、`snoozeMinutes`（两者均为 1–1440 分钟，后者仅为旧客户端保留）和 `placement`（`auto`、`followCat`、`alwaysTopRight`）。`mikan_remind` 默认常驻并每五分钟重提，点「知道了」收起。点击跳转前检查 `callbackUrl`（链接也可用 `callback`），只打开通过 [CompanionMessage.allowedCallback](../../Sources/Core/Reminder.swift) 校验的地址。
- `state` 可为 `idle`、`thinking`、`working`、`waitingApproval`、`error`、`done`。状态默认 60 秒过期。可选 `ttl` 为 1–86400 秒，通知未指定时没有额外期限。审批卡与状态动画分别计时，未传 `ttl` 的 `waitingApproval` 卡片持续显示，按 `retryMinutes` 重新演出，直到手动收起、显式撤回或同一 `source` 和可选 `task_id` 发送新状态。预览也可直接提交工坊 JSON 或完整档案，用户点保存前不写入猫库。
- 剧本限 1–16 步、总时长最多 30 秒。`move` 的 `side` 可选 left、right、notch、pointer，计 1 秒。姿态与道具按[短剧注册表](../../Sources/Core/ActionScript.swift)匹配。`say` 使用最多 240 字的 `text`。这三种步骤用正数 `duration` 指定秒数，`wait` 用 `seconds`。指针避让或叫回可中断演出。
- [MCP 服务](../../scripts/mikan_mcp.py)只通过标准输入输出处理逐行 JSON-RPC。设置页将安装目录中的脚本绝对路径填入 `mcpServers.mikan`，同时支持复制提示词与纯 JSON。客户端负责合并配置。来源依次取显式 `source`、`MIKAN_SOURCE`、握手的客户端名称或标题，自动识别的名称最多 32 字。通过 `mikan_set_status` 上报 `waitingApproval`，同一任务上报后续状态可撤下对应审批卡。默认在握手和前三个工具说明中提供主动提醒建议。设为 `MIKAN_AUTO_NOTIFY=0` 并重新加载可关闭建议。

`pose.kind` 的 28 个选项为 peek、sit、hop、pat、roll、stretch、puff、wash、keyboard、sleep、console、dazed、loaf、nuzzle、caress、knead、belly、beg、pray、shake、scratch、tail、blep、sneeze、hiss、sploot、yawn、startle。`prop.kind` 的 10 个选项为 cup、pill、heart、bowl、water、fish、yarn、box、butterfly、bird。键盘只演示敲击，不发送按键。新增选项后运行 `./test.sh`。若契约提示 MCP 列表有变，将自动生成的 `.build/mikan_mcp.py` 同步到 `scripts/mikan_mcp.py` 并复测。

### 并行任务上报

同一来源内，每个任务固定使用一个 `task_id`，限 1–64 位 ASCII 字母、数字、点、下划线或短横线。省略时保留旧的按来源状态及卡片 ID。心跳只延长同一任务、同一状态且尚未过期的 `working` 或 `thinking`，不要附标题、消息或回调。迟到的心跳无法复活任务或收起审批。跳转仍由用户点击受支持的链接触发，不搜索本机窗口，也不会代替用户审批。

下面每行分别调用一次 `POST /v1/status` 或 `mikan_set_status`。第四次上报只结束构建，审核卡到第五次才会撤下。

```jsonl
{"source":"Codex","task_id":"build.1","state":"working","ttl":120}
{"source":"Codex","task_id":"review.2","state":"waitingApproval","title":"Review"}
{"source":"Codex","task_id":"build.1","state":"working","heartbeat":true,"ttl":120}
{"source":"Codex","task_id":"build.1","state":"done"}
{"source":"Codex","task_id":"review.2","state":"idle"}
```

```sh
./test.sh
python3 Tests/test_mikan_mcp.py
./build.sh --offline
./build.sh --qa
.build/Mikan-QA.app/Contents/MacOS/Mikan --visit-run
.build/Mikan-QA.app/Contents/MacOS/Mikan --preview-ginkgo --reminders-run
.build/Mikan-QA.app/Contents/MacOS/Mikan --preview-ginkgo --office-run
python3 Tests/test_mikan_mcp.py --live
swiftc -swift-version 5 -whole-module-optimization -typecheck -I Windows/Bridge Sources/Core/*.swift Sources/Geometry/*.swift Windows/MotionBridge.swift Windows/Workbench.swift Windows/PropFrames.swift
python3 Windows/shader.py
python3 scripts/verify.py
git diff --check
```

[调度与演出测试](../../Tests/ReminderTests.swift)和[协议测试](../../Tests/AgentBridgeTests.swift)由 test.sh 运行。[集成测试](../../Tests/test_mikan_mcp.py)默认用本机模拟服务检查握手、五个工具、来源识别和发现文件。加 `--live` 后，临时 QA 实例验证状态驱动的审批卡、端口回退、凭据轮换及清理。若 48291 空闲，测试会短暂占用它。若已有服务，则保留原进程，仅连接 QA 声明的备用端口。测试使用临时偏好域和发现目录。检查 `.build/reminders-*.png` 的卡片、道具、设置和工坊截图。主猫咪窗口始终穿透点击，QA 仅向自己的卡片、设置页和编辑器投递交互事件。

[Windows 构建与测试](../../Windows/README.zh-CN.md)覆盖两种架构、Direct3D 前爪和阴影、设置四入口及隔离安装向导。请用虚拟机的普通用户运行。[共享回归](../../Tests/MotionTests.swift)在 30、60 和 120 Hz 下核验连续滚动、换向、支撑爪和收爪。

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

[打包脚本](../../scripts/package.py)先检查仓库里的完整清单和双语文档。发行附件 `Mikan-source.zip` 仅省去 `docs/media/` 下的演示素材，保留两端源码、构建资源、测试和[许可证](../../LICENSE)。压缩包内的文档通过当前版本标签在线加载动图、视频和截图。要离线查看这些素材，请克隆完整仓库。仓库里的 README 仍使用相对链接。

脚本解压源码包，在新目录里检查文档、运行测试并构建应用。随后解压 `Mikan-macOS-arm64.zip`，检查架构、签名和随包附带的许可证。两个压缩包及校验值放在 `dist/public/`。脚本不会上传或公证应用。更新清单由维护者在本机单独签名。[持续集成工作流](../../.github/workflows/check.yml)执行同样的打包检查并编译测试版，不打开窗口。
