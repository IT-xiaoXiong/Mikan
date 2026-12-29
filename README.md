<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/cover.png">
    <img src="docs/media/cover.gif" width="100%" alt="Mikan bats at the pointer while Ginkgo wakes up and stretches">
  </picture>
</p>

<h1 align="center">Mikan · A cursor cat for macOS and Windows</h1>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="https://github.com/IT-xiaoXiong/Mikan">GitHub</a> · <a href="https://gitee.com/it-xiaoxiong/Mikan">Gitee</a>
</p>

<p align="center">
  macOS 13+ &nbsp; · &nbsp; Windows 11 &nbsp; · &nbsp; Swift + Metal / Direct3D 11 &nbsp; · &nbsp;
  <a href="LICENSE">Noncommercial use</a>
</p>

Mikan is a **desktop pet for macOS and Windows** inspired by [Cat Cursor](https://www.catcursor.space/). A tiny cat follows your mouse across apps while you work.

Move the pointer slowly towards Mikan. The cat watches, takes a few steps back and waits. Leave the pointer still and Mikan walks around it, sits down and eventually falls asleep. On waking, there's time for one big stretch before the chase resumes.

The cat lives in a transparent, click-through window. Your clicks still reach the app underneath. The pet runs locally without an account or a downloaded model. Background update checks are off by default.

## Try 2.2

**Development build** · The clips below show this branch. Release downloads may still point to an earlier build. Build from this branch to try the new behaviors.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/visits.png">
    <img src="docs/media/life.gif" width="860" alt="Cloud hides in a box, Sesame begs and Hanami chases a ball of yarn">
  </picture>
</p>

All nine cats share the same tricks. Try Cloud the blue bicolor Ragdoll, Sesame the tuxedo, Hanami the short-tailed calico or Ginkgo the silver longhair. Under **外观**, choose a nickname and one of six temperaments per cat. Temperament changes which games come up more often.

| Companion mode | What to expect |
| --- | --- |
| 黏人 · Follow | Mostly follows you, with occasional outings. Tiny corrections leave the cat seated. |
| 自由 · Roam | Walks, sprints and naps all over the display. The cat sometimes follows you briefly. Scrolling leaves play uninterrupted. |
| 安静 · Quiet | Usually rests in a corner. Occasional walks, snacks and visits are still possible, along with optional typing avoidance. |

Switch from the menu or **蜜柑设置 → 小心思**. In Roam or Quiet, choose **叫来陪我一会儿** for a brief visit. In Follow you can disable independent play with **空闲时自己玩**. Under **动作与声音**, adjust speed and stride separately. The defaults are **轻快** and **舒展**. Try **飞奔** and **大步** for longer bounds.

### Play with the pointer

[![Follow the orange dot to pet the cat, invite a stretch, tease or surprise it](docs/media/gestures.gif)](docs/media/gestures.mp4)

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

The silent clips use Mikan’s motion and rendering code with synthetic window frames, key positions and pointer paths.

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

Look for the **paw in the menu bar**. The interface is currently in Simplified Chinese. Choose **切换猫咪** to switch between nine cats, **蜜柑设置** for settings, **暂停陪伴** to pause, **继续陪伴** to resume or **退出蜜柑** to quit.

Open **蜜柑设置 → 顶部乐园** to choose desktop only, both places (the default), or the menu bar only. With **贴合刘海**, the cat lowers its tail to fill the menu bar. **舒适大号** is around 60 pt. **保持原大小** keeps the desktop size. Both larger modes let paws extend below the bar. When you point at its side of the bar, the cat switches sides. Chase it twice and it hides behind the notch. You can switch to fading in place or turn avoidance off. Disabling all three zones pauses visits.

Open **paw → 顶部乐园** and choose from routines or toys and surprises. The cat walks to a corner for a nap and stretches on waking. A butterfly can land on its nose. It jumps for a hanging fish, hides in a box with its ears sticking out and occasionally puffs up with a yowl.

When the cat peeks around the notch, wiggle the pointer from side to side below it to prompt two playful swipes. With **打字时让路** enabled, the cat nods along to typing and sends up a heart after six or more keystrokes followed by a 1.8-second pause. At the top it samples only key counts, even if letter bubbles are enabled.

For patrols alone, leave **自由活动** on and switch off **生活起居** and **追逐玩耍**. On displays without a notch, the cat peeks in from the screen edge. **叫回来** brings the cat back to the desktop and switches menu-bar-only mode back to both places.

Click the pencil beside a cat’s name in **蜜柑设置** to give it a nickname. Each cat keeps its own name in your local Mac user account across switches, restarts and updates. **恢复默认名** restores the selected cat’s default name.

<details>
<summary><strong>Settings, cursor styles and login</strong></summary>

<p align="center"><img src="docs/media/settings.png" width="590" alt="Mikan settings with Ginkgo selected and the system pointer enabled"></p>

Under **外观**, choose a cat, size, outline and cursor. **系统** keeps the system pointer. **圆环** and **爪印** place a hollow ring around the click location. Recognized text and resize cursors keep their system shape. macOS may keep its own pointer visible too. Under **动作与声音**, adjust energy, sleep delay, rolling, dizzy spells and sound. Try **打盹** to preview a nap.

Sound and launch at login are off by default. Move the app to Applications before enabling **登录时启动**. To remove it, turn off that option, quit and delete the app.

</details>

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
