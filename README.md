<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/cover.png">
    <img src="docs/media/cover.gif" width="100%" alt="Mikan leaps straight up when the yarn bounces back. Ginkgo types along, then covers both eyes when a password field appears.">
  </picture>
</p>

<h1 align="center">Mikan · A cat that chases your cursor</h1>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="https://github.com/IT-xiaoXiong/Mikan">GitHub</a> · <a href="https://gitee.com/it-xiaoxiong/Mikan">Gitee</a>
</p>

<p align="center">
  macOS 13+ &nbsp; · &nbsp; Windows 11 &nbsp; · &nbsp; Runs locally &nbsp; · &nbsp; <a href="LICENSE">Noncommercial use</a>
</p>

**Mikan started it.** One swat sends the yarn rolling. When it bounces back, all four paws fly off the ground. Only after landing does Mikan let out a startled yowl. Ginkgo taps along while you type and covers both eyes when the app detects a password field.

<p align="center">
  <a href="docs/media/rebound.mp4"><strong>The rebound · 9s</strong></a> &nbsp; · &nbsp;
  <a href="docs/media/privacy.mp4"><strong>Ginkgo covers both eyes · 7s</strong></a> &nbsp; · &nbsp;
  <a href="docs/media/finds.mp4"><strong>Six little discoveries · 12s</strong></a>
</p>

Mikan is a free **desktop pet for macOS and Windows** inspired by [Cat Cursor](https://www.catcursor.space/). Approach slowly and the cat backs up, eyes on the pointer. Pause and it walks around you to find a seat. After a nap, the chase has to wait for one long stretch.

The cat follows you across apps. Your clicks pass through to the app underneath. No account or model download is needed. Background update checks are off by default.

> **You’re looking at the 2.2 development build.** To try the new tricks, build from source on [macOS](#get-started-on-macos) or follow the [Windows build guide](Windows/README.md). For ready-to-run builds, see [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases/latest) or [Gitee Releases](https://gitee.com/it-xiaoxiong/Mikan/releases/latest). The release notes list what’s in each download.

## Nine cats, three ways to keep you company

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/visits.png">
    <img src="docs/media/life.gif" width="860" alt="Cloud hides in a box, Sesame begs and Hanami chases a ball of yarn">
  </picture>
</p>

Cloud, a blue bicolor Ragdoll, hides in a box. Sesame, the tuxedo cat, reaches up for a hug. Hanami, a short-tailed calico, chases yarn. **All nine cats know these tricks.** Give each one a nickname and choose from six temperaments in **外观** to change how often they pick each game.

| Companion mode | What to expect |
| --- | --- |
| 黏人 · Follow | Mostly follows you, with occasional outings. Tiny corrections leave the cat seated. |
| 自由 · Roam | Walks, sprints and naps all over the display. The cat sometimes follows you briefly. Scrolling leaves play uninterrupted. |
| 安静 · Quiet | Usually rests in a corner. Occasional walks, snacks and visits are still possible, along with optional typing avoidance. |

Switch from the menu or **蜜柑设置 → 小心思**. In Roam or Quiet, choose **叫来陪我一会儿** for a brief visit. In Follow you can disable independent play with **空闲时自己玩**.

For [longer bounds across the screen](docs/media/pursuit.mp4), try **飞奔** and **大步** under **动作与声音**. Chase speed and stride length have separate controls. The defaults are **轻快** and **舒展**.

The cat can run to the edge of the screen and hop up to the Mac menu bar or the top edge of the Windows taskbar. It might stroll, wash its face or nap before jumping back down. Set the play area in **顶部乐园** on Mac or **任务栏** on Windows.

### Play with the pointer

[![Follow the orange dot to pet the cat, ask for a hug, coax a pounce or get a startled yowl](docs/media/gestures.gif)](docs/media/gestures.mp4)

Open **逗一逗 → 怎么逗猫** in the paw menu or use the button at the bottom of Settings. Follow the orange dot **without clicking**. For a first try, select Follow, enable independent play and wait until the cat is awake and still. Gently stroke the forehead back and forth twice with an ordinary arrow, or hover above the ears for about 0.7 seconds. Give the cat a little time between games.

### Things to discover

[![A box, toy fish, yarn, food bowl, water and litter tray](docs/media/finds.png)](docs/media/finds.mp4)

The cat walks or runs to each new object to hide in a box, bat a fish, eat, drink or dig. Yarn bounces off the display edge. The cat may catch it or [spring straight up, land and yowl in surprise](docs/media/rebound.mp4). Discoveries are most frequent in Roam and rare in Quiet. Choose **逗一逗** for an immediate game or explore the 30 desktop previews in Settings.

### Passing, hovering and clicking

![The cat stays visible on a passing pointer, reveals a simulated close button after a pause and steps aside](docs/media/focus.png)

[Watch all four reactions at normal speed](docs/media/glance.mp4)

A quick pass, stroke, normal click or drag leaves the cat opaque. Hold the pointer still over the cat for about a quarter of a second to uncover the target. The cat may step aside, tilt its head, peek, blink or sniff. Lingering text and precision cursors still get extra space. Clicks always pass through. An ordinary click will never trigger a hiss.

### Find a windowsill

[![Six cats on window edges rolling over in their sleep, washing, bowing, calling out, showing their bellies and hissing](docs/media/visits.png)](docs/media/visits.mp4)

Choose **逗一逗 → 窗边**. The cat faces the top of the foreground window, lowers its shoulders, raises its hips and jumps. Front paws catch the rim, hind feet land, then the cat turns and takes a few steps. Let it pick an activity or ask for a two-paw bow (**拜托啦**) or a belly roll (**翻肚皮**). Moving or closing the window sends it back down.

When there is no room above a window and typing assistance is enabled, a focused edit field can serve as a perch after a pause. This requires existing Accessibility access on Mac. Windows recognizes a subset of standard text controls. Typing sends the cat off the field. Without a suitable surface, a manual request becomes a peek from the side of the screen. Mikan uses system geometry. It never scans screenshots for words or lines.

[Six window visits](docs/media/visits.mp4) · [Jump and clear the editor](docs/media/ledge.mp4) · [Diagonal sprint](docs/media/pursuit.mp4) · [Keyboard practice](docs/media/practice.mp4)

**About the clips**　Mikan’s own renderer draws the silent demos using simulated window frames, keys and pointer paths. A simulated focus flag triggers the eye-covering scene. If a GitHub MP4 page only shows **View raw**, use that link or the download icon to save the video.

## Choose a build

Download from [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases/latest) or [Gitee Releases](https://gitee.com/it-xiaoxiong/Mikan/releases/latest). Extract the archive, then run the app. Both interfaces are in Simplified Chinese.

| Computer | Archive | Open settings |
| --- | --- | --- |
| Apple Silicon Mac, macOS 13 or later | `Mikan-macOS-arm64.zip` | Paw menu → 蜜柑设置 |
| Windows 11 on Intel or AMD | `Mikan-Windows-x64.zip` | Right-click the tray cat → 蜜柑设置 |
| Windows 11 Arm, including Parallels on Apple Silicon | `Mikan-Windows-arm64.zip` | Right-click the tray cat → 蜜柑设置 |

The Windows preview is portable and keeps your system pointer. Quit before replacing it with a newer build. Windows builds are unsigned. The Mac build uses an ad hoc signature without Apple notarization. Only run copies you trust. Both Windows programs were tested on Windows 11 Arm in Parallels, with x64 under emulation. Native Intel and AMD feedback is welcome.

## Meet Mikan on Windows

<p align="center"><a href="docs/media/windows.mp4"><img src="docs/media/windows.gif" width="576" alt="Windows rendering of the chase, paw swat and typing animation"></a></p>

[Watch the silent 19-second clip](docs/media/windows.mp4) · [Windows guide and build instructions](Windows/README.md)

| ![Ginkgo’s appearance settings](docs/media/windows-settings.png) | ![Cloud typing on the miniature keyboard](docs/media/windows-habits.png) |
| --- | --- |
| Click the name to edit it. Preview running, swatting, rolling and napping. | Use 小心思 to adjust companion mode, typing assistance and bubbles. |

Open **任务栏** in Settings to choose the desktop, both areas or just the taskbar. The cat walks, plays and naps along the edge of a horizontal taskbar. It returns to the desktop if no usable strip is reserved, including vertical or hidden taskbars. The cat can cover its eyes for standard Windows password boxes. Web and custom controls may not expose the flag.

Opening the app again also brings up settings. Windows remembers nicknames, size, outline, pointer decorations, motion and sound locally. Live typing uses timing and the available caret position. Choose symbols or just paw movements. The video uses scripted letters and a simulated pointer path. Only the focused **试按键** control in Settings responds to actual keys on Windows.

## Meet the cats

| [![Mikan sitting, chasing, swatting and sleeping](docs/media/mikan.png)](docs/media/mikan.mp4) | [![Ginkgo with a silver coat, fluffy tail and one hind paw in the air](docs/media/ginkgo.png)](docs/media/ginkgo.mp4) |
| --- | --- |
| **[▶ Mikan · Watch the chase](docs/media/mikan.mp4)**<br>Watch the paws at 0:05 and the roll at 0:10. | **[▶ Ginkgo · Watch the nap](docs/media/ginkgo.mp4)**<br>Jump to 0:20 for the longhair's sleeping pose. |

Both clips are silent, 25-second MP4s with English and Chinese captions. They replay simulated input through the app's own animation and rendering code. Open the raw file if your viewer only shows a download link.

## Get started on macOS

Download `Mikan-macOS-arm64.zip` from [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases/latest) or [Gitee Releases](https://gitee.com/it-xiaoxiong/Mikan/releases/latest), unzip it and open `Mikan.app`. The app uses an ad hoc signature and has no Apple notarization. If macOS blocks a downloaded copy, review the source and build it locally.

With the source folder open in Terminal on an Apple Silicon Mac, use Xcode's Swift toolchain to build and run the app.

```sh
./build.sh
open dist/public/Mikan.app
```

The standard build downloads a checksum-pinned copy of [Sparkle](https://sparkle-project.org/) on its first build. For an entirely offline build without the updater, run `./build.sh --offline` and open `.build/offline/Mikan.app`.

Mikan appears in the Dock by default. Click its icon or reopen the app to bring up settings. You can hide the icon under **外观**. If the paw is crowded out of the menu bar, reopen the app and use **退出蜜柑** at the bottom of the window to quit.

Look for the **paw in the menu bar**. The interface is currently in Simplified Chinese. Choose **切换猫咪** to switch between nine catalog cats and your saved cats, **蜜柑设置** for settings, **暂停陪伴** to pause, **继续陪伴** to resume or **退出蜜柑** to quit.

Open **蜜柑设置 → 顶部乐园** to choose desktop only, both places (the default), or the menu bar only. With **贴合刘海**, the cat lowers its tail to fill the menu bar. **舒适大号** is around 60 pt. **保持原大小** keeps the desktop size. Both larger modes let paws extend below the bar. When you point at its side of the bar, the cat switches sides. Chase it twice and it hides behind the notch. You can switch to fading in place or turn avoidance off. Disabling all three zones pauses visits.

**小心思** and **顶部乐园** share 24 action previews. Open **预览** to pick an action or click **换一个** to shuffle through the ones you haven't seen this round. Choose kneading, a belly roll or a hug, then switch tabs to see the same action in the other setting. The play button and **逗一逗** in the paw menu follow the cat’s current location. Typing and window visits stay on the desktop. The menu bar receives only anonymous typing beats.

Open **paw → 顶部乐园** and choose from 30 menu bar activities grouped into routines and play. The cat cycles through the enabled activities and picks up where it left off on its next visit. It keeps playing while you type and nods to the rhythm when seated or peeking out. A butterfly can land on its nose. It jumps for a hanging fish, hides in a box with its ears sticking out and occasionally puffs up with a yowl.

When the cat peeks around the notch, wiggle the pointer from side to side below it to prompt two playful swipes. With **打字时让路** enabled, a catalog cat nods along to typing and sends up a heart after six or more keystrokes followed by a 1.8-second pause. At the top it samples only key counts, even if letter bubbles are enabled.

For patrols alone, leave **自由活动** on and switch off **生活起居** and **追逐玩耍**. On displays without a notch, the cat peeks in from the screen edge. **叫回来** brings the cat back to the desktop and switches menu-bar-only mode back to both places.

Click the pencil beside a cat’s name in **蜜柑设置** to give it a nickname. Each cat keeps its own name in your local Mac user account across switches, restarts and updates. **恢复默认名** restores the selected cat’s default name.

<details>
<summary><strong>Settings, cursor styles and login</strong></summary>

<p align="center"><img src="docs/media/settings.png" width="590" alt="Mikan settings with Ginkgo selected and the system pointer enabled"></p>

Under **外观**, choose a cat, size, outline and cursor. **系统** keeps the system pointer. **圆环** and **爪印** place a hollow ring around the click location. Recognized text and resize cursors keep their system shape. macOS may keep its own pointer visible too. Under **动作与声音**, adjust energy, sleep delay, rolling, dizzy spells and sound. Try **打盹** to preview a nap.

Sound and launch at login are off by default. Move the app to Applications before enabling **登录时启动**. To remove it, turn off that option, quit and delete the app.

</details>

## Cat Studio on Mac

Go to **蜜柑设置 → 外观 → 我的自定义猫咪** and click **＋ 捏一只新猫**. Start with five looks, then pick from six patterns, fur and eye colors, long hair, white paws and chin, four hats and three neck accessories. Watch the 3D preview run, nap, peek and chase a butterfly. Choose one of eight personalities and fine-tune appetite, playfulness, laziness, affection and shyness.

- Under **AI 照片与分享**, drag in a photo or click the dashed box to choose one. Mikan estimates a pattern, three coat colors and white socks locally on your Mac. For best results use one cat in even light. Shadows or multiple animals can affect the estimate. Correct the pattern under **当前花纹** and fine-tune colors in **外观**.
- To include eye color, hair length or accessories, copy the prompt, send it with your photo to an AI tool of your choice, paste the reply with ⌘V or **粘贴**, then click **解析导入**.
- **复制分享码** creates an offline `MIKAN1-` code containing the name, appearance and personality. Paste it in the same box to preview. Importing while editing replaces the current draft.
- Click **保存并换上这只猫** to save and switch. Store up to 24 cats locally. Click a portrait under Appearance to switch or use the adjacent **…** menu to edit or delete. The menu bar paw also lists saved cats.

## Reminders and agents on Mac

Open **蜜柑设置 → 提醒与协同**. Enable the rules you want. The five presets cover water every 50 minutes, medication at 09:00, a weekday report at 18:00, a Friday summary at 16:30 and a stretch every hour. All start off. Use the pencil to change the copy, schedule, hours and action, or the play icon to try a reminder. Type interval and retry values from 1 to 1440 minutes. Enter whole hours from 0 to 24 with the start before the end. The medication template repeats every five minutes until acknowledged. Set the times to fit your schedule.

Cards can follow the cat above its head on the desktop or directly beneath it along the menu bar. Select **始终右上角** to pin cards at the top right. Choose **✓ 已完成** to acknowledge or snooze for the number of minutes shown. Interval reminders use the interval. Sticky daily and weekly reminders use the retry delay. Both are capped at ten minutes. Other local reminders snooze for ten minutes. Keep Mikan running to receive local reminders, even with the bridge off.

### Recommended setup for agents

With Python 3.9+ installed, enable local integration in **提醒与协同**, choose **接入指引 → 复制一键配置命令**, then paste the command into Terminal and run it. Restart the client or open a new session to load all five tools. For an app in Applications, the command looks like this.

```sh
python3 '/Applications/Mikan.app/Contents/Resources/mikan_mcp.py' --setup
```

Setup detects existing configuration directories for Antigravity, Codex, Claude Desktop, Claude Code and Cursor. It merges the Mikan MCP server, adds approval notification hooks for Codex and Claude Code, and skips missing clients. It keeps one `.mikan.bak` backup beside each existing file it changes. After moving the app, copy and run the command again from the new location to refresh the paths.

- Append `--dry-run` to preview the changes.
- Replace `--setup` with `--uninstall` to remove only Mikan’s server and hooks. You can preview this with `--dry-run` too.
- For Orca or more control over individual clients, follow the manual steps below.

### Manual setup and notifications

1. **Enable local agent integration**. It starts off. Once enabled, Mikan listens only on `127.0.0.1` and writes the port and token to `~/.mikan/bridge.json` with mode `0600`. The bundled [mikan-mcp](scripts/mikan_mcp.py) requires Python 3.9+ and reads the token automatically.
2. **Copy the configuration and start a new session**. Merge the JSON from **复制 MCP 配置 JSON** into Orca’s MCP settings, [Antigravity](https://antigravity.google/docs/mcp/) at `~/.gemini/config/mcp_config.json`, or [Claude Desktop](https://modelcontextprotocol.io/docs/develop/connect-local-servers) under Settings → Developer → Edit Config. For [Codex](https://developers.openai.com/codex/mcp/), choose **复制 Codex 配置 TOML** and paste into `~/.codex/config.toml`. Save and start a new session to load the five `mikan_*` tools. Restart Claude Desktop first. If you move `Mikan.app`, copy the configuration again to update its path.
3. **Receive task updates**. The server provides [built-in instructions](https://modelcontextprotocol.io/specification/2025-11-25/schema#initializeresult) in new sessions. They suggest updates when longer tasks start, need approval, finish or hit a blocker, and skip short chats. The client and agent decide whether to call the tools. If your client ignores the instructions or you prefer an update every turn, choose **复制 Agent 协作提示词** and paste the stronger prompt into `GEMINI.md`, `AGENTS.md` or your system prompt. You can also say “Notify me through Mikan when you finish.” Set `MIKAN_AUTO_NOTIFY=0` in the MCP server’s `env` to disable built-in suggestions and keep manual calls available.

Mikan identifies the MCP client automatically. Set `MIKAN_SOURCE` in the server environment to override it. Announcements disappear after 15 seconds or when you click ×. By default, `mikan_remind` repeats every five minutes until you choose **知道了**. Only local reminders offer completion and snooze controls. Approval cards stay visible by default until you dismiss them with **知道了** or the same source sends another status. Make the permission decision in the original session.

**Manual approval notifications**. The setup command already installs these hooks. For manual setup, add them in [Codex](https://developers.openai.com/codex/hooks/) or [Claude Code](https://code.claude.com/docs/en/hooks). Replace the script path with the first entry in your MCP configuration’s `args` and use the same `--source` for both events in each client.

| Event | Command |
| --- | --- |
| `PermissionRequest` | `python3 "/Applications/Mikan.app/Contents/Resources/mikan_mcp.py" --hook approval --source Codex` |
| `PostToolUse` | `python3 "/Applications/Mikan.app/Contents/Resources/mikan_mcp.py" --hook clear --source Codex` |

The hook can show a short command or filename on the desktop. It never grants or denies permission. If the tool never runs, `PostToolUse` may not fire, so dismiss the card manually. The hook exits silently when Mikan is offline.

Try a link with **复制 mikan:// 示例**, run a limited action sequence or open a cat recipe in Studio for your approval. See [protocol and testing](docs/en/development.md#local-agent-protocol-and-checks).

## Typing and staying out of the way on Mac

<p align="center"><img src="docs/media/activities.png" width="590" alt="Ginkgo typing with heart and star bubbles"></p>

1. Go to **蜜柑设置 → 小心思 → 跟打 → 试按键**. Try Q, A, Z, P, Space and Return. The paws reach across rows and the key lights on contact. The space bar faces the cat. Esc or moving focus ends practice. No global permission is required for this test.
2. Enable **打字时让路或跟打** and choose **下次一起打字** from the paw menu for a one-time invitation. Type in a multiline editor, wait for the cat to sit down and keep typing. Left to itself, the cat may step away, nap, wander or fetch its keyboard. A passing caret dims the cat. If the caret stays close, the cat packs up, walks clear and resumes typing.
3. **可爱气泡** follows the rhythm with hearts, stars and fish. **只敲键盘** hides the bubbles. **实际字母** requires macOS Accessibility access and shows A–Z only in recognized multiline editors. Mikan maps physical US QWERTY positions, including Pinyin keystrokes. Space produces a heart. When only rhythm is available or a multiline editor cannot be verified, the cat can only show symbols. Digits, punctuation, Return, Delete, Tab and arrows have paw targets without displaying their contents. Up to five bubbles rise from the keys and fade.

[Watch a simulated Pinyin and eye-covering example](docs/media/privacy.mp4)

Settings receives practice keys directly. For live typing, check **小心思 → 上次检测**. If one event is missing, Mikan can check once for a single letter still held down. This requires existing permission, the same verified multiline editor, a visible cat keyboard and no secure input. Released keys, ambiguous input and focus changes cannot supply a letter.

Recognized password fields and Secure Event Input suspend typing and clear the bubbles. The desktop cat closes its eyes and raises both paws. Custom controls may omit the password flag. Actual letters are visible on screen. Switch to symbols or paws before entering sensitive information or sharing your screen. Switching apps clears any letters. An ad hoc signature change may require granting access again.

## macOS updates

Open the paw menu and choose **版本与更新**. Choose **检查更新…** for a single check. Mikan tries GitHub first, then Gitee on a network error or when GitHub has no newer version. Choose **更新来源 → 仅 Gitee** to skip GitHub. Both download links open in your browser.

| Mode | Behavior |
| --- | --- |
| 关闭自动更新 | Default. No scheduled checks. |
| 仅提醒新版本 | Check daily. The menu bar paw turns orange when an update is waiting for review. |
| 自动下载，退出时安装 | Download a signed update and let Sparkle replace the app on quit. macOS may request authorization. |

Both hosts serve the same application ZIP. Checks use no account credentials. The app verifies both the feed and the archive. Builds before 1.7.0 only check GitHub. If it is unreachable, install the latest Gitee release manually once. See [how updates work](docs/en/updates.md).

## Play

| Try this | Watch for |
| --- | --- |
| Move, then stop | A walk turns into a run. The shoulders turn before the hips and the tail follows. |
| Stroke the forehead a few times or pause just overhead | A nuzzle or a two-paw reach. |
| Sweep across the front paws, then pull away | A crouch, a wiggle and a pounce. |
| Make two quick passes close by and pause | A puff, an “老吴” call and a little jaw chatter. Teasing again later may get a hiss. Continuous shaking triggers a tumble. |
| Left, right or middle click | A left or right swat, or a two-paw pounce. |
| Drag, then release | Both paws grip and let go. |
| Scroll or shake the pointer quickly | A roll in the scroll direction, or a dizzy tumble and recovery. |
| Leave the pointer alone | A seat near the pointer, then a nap after 10 seconds by default. |

**macOS privacy**　Mikan observes pointer events and detects typing by sampling a keypress counter. With Accessibility access it can use the insertion point for positioning. Otherwise it uses the pointer. The optional letter monitor runs only while the tiny keyboard is out and stops during system secure input. Mikan never reads editor contents, saves an input history or uploads keystrokes. Pausing removes the monitors. Only the separate test app captures its own windows.

## Inside Mikan

The simulator places each supporting paw in desktop coordinates. A joint rig solves the legs, shoulders and tail, then Metal on macOS or Direct3D 11 on Windows draws the silhouette, coat and face. The two-dimensional look comes from the way those moving shapes blend.

[Architecture](docs/en/architecture.md) · [Tests and media](docs/en/development.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

Mikan is an independent project with original code, cat artwork and synthesized effects. No assets from the reference app are included.

## License

Source available under the [Mikan Noncommercial License 1.0](LICENSE). You may study, modify and share the project for noncommercial purposes. Keep the copyright notice and complete license with copies and modified versions. Commercial use requires separate permission. Bundled third-party components retain their own licenses.
