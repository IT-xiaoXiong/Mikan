# Changelog · 更新记录

[English](README.md) · [简体中文](README.zh-CN.md)

## 1.7.0

- GitHub and Gitee now host identical builds. In the paw menu, choose automatic source selection or use either host exclusively. Scheduled checks remain off by default.
- This release also includes the companion activities, typing, caret avoidance and performance changes from the local 1.6.x builds below.
- GitHub 与 Gitee 同步分发相同的安装包。爪印菜单可选自动切换、仅 GitHub 或仅 Gitee。后台检查仍默认关闭。
- 本次发行包含下方 1.6.x 本地版本的自主活动、键盘跟打、输入避让和性能优化。

## 1.6.4

- Cats already clear of the text stay nearby. If the caret lingers under the tiny keyboard, the cat folds it away, moves and resumes typing. A quick line wrap only dims the cat.
- The cat looks toward each key and lifts its wrist before striking. On a focus change, cleared bubbles float away empty. The renderer allocates fewer temporary arrays per frame.
- 离输入位置足够远时，小猫会就地跟打。短暂挡字时先变淡，持续挡字才会收起键盘，走到一边继续敲。
- 猫咪跟打时会看向键位、抬腕再落爪。焦点变化清除字母后，空泡继续飘散。减少了每帧准备绘制数据时创建的临时数组。

## 1.6.3

- The five-row keyboard adds physical targets for the number row, punctuation, Return, Delete, Tab and arrows. The other paw can help with Shift. Bubbles still show only A–Z or hearts.
- 小键盘扩为五排，数字、标点、回车、退格、Tab 和方向键有各自的落点。按 Shift 组合时另一只爪会配合。气泡仍只显示 A–Z 或爱心。

## 1.6.2

- Turned the keyboard toward the cat. The space bar is closest to its paws, and the key highlights, wrist arcs and bubble origins match the new orientation.
- 小键盘转向猫咪，空格靠近肚子。落爪、键帽和气泡起点一起转向，气泡中的字母仍然正立。

## 1.6.1

- Paws reach for the matching QWERTY keys. Bubbles rise from the keycap and fade on the way up. The paw menu can invite the cat to type along once.
- Long naps can lead to a walk with a pause to sniff, even when the pointer stays still after typing.
- 猫爪按 QWERTY 键位跟打，气泡从键帽飘起，逐渐变淡。爪印菜单可指定下一轮一起打字。
- 久置时小猫偶尔醒来散步，停下嗅嗅再走。打完字后一直不动鼠标，也能等到它起身。

## 1.6.0

- Cats now sometimes wander, wash, hunt a sparkle, loaf, nuzzle or puff up and yowl. The mouse cannot interrupt play. Use the paw menu to call the cat back.
- Added typing avoidance, a tiny keyboard with floating bubbles, opt-in visible letters and a preview tab. Existing cat names and preferences carry over.
- 小猫偶尔会散步、洗脸、扑星、揣手、蹭光标，也会炸毛喊「老吴」再嚼两下。自主玩耍时忽略鼠标操作，爪印菜单可叫回。
- 新增打字避让、小键盘、漂浮气泡和「小心思」预览。真实字母需主动开启。沿用本机昵称和原有设置。

## 1.5.1

- Give each cat a local nickname from Settings. The menu, portrait and picker show it again after an app update.
- 在设置里点名字旁的铅笔，给每只猫单独取昵称。昵称只保存在本机，更新后菜单、预览和选猫列表会继续显示。

## 1.5.0

- Added manual checks, reminders, opt-in signed updates on quit, a GitHub download link and an offline build.
- 菜单栏增加手动检查、新版本提醒、可选的签名更新与 GitHub 下载入口。支持退出时替换应用，并保留离线构建。

## 1.4.1

- Separated motion, geometry, Metal encoding and the Mac interface. Added checks for saved settings, shader layout and a clean source build.
- Split the public package from local previews. Added bilingual guides, a motion banner and captioned demonstrations.
- 拆分动作、几何投影、Metal 渲染与 Mac 界面。新增旧设置、着色器布局和干净源码构建检查。
- 公开包与本地预览分开输出。增加中英双语指南、动态封面和字幕演示。

## 1.4

- Added the sixth cat, a long-haired silver coat with a fluffy tail and a side-sleeping pose. Added a menu bar picker with portraits.
- 加入第六只猫，长毛银渐层有蓬松尾巴和侧睡动作。菜单栏可以通过头像切换猫咪。

## 1.3

- Anchored supporting paws while backing up and turning. Added an in-place wake-up stretch and a smaller drawing surface.
- 后退和转身时固定支撑脚，醒来先在原地伸懒腰。缩小桌面渲染区域。

## 1.0 – 1.2

- Introduced the desktop companion and settings, then refined slow approaches, paw strikes, the running gait and tail movement.
- 完成桌面陪伴和设置功能，逐步调整缓慢靠近、拍爪、奔跑和甩尾。
