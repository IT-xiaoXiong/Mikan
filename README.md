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

## Choose a build

Download from [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases/latest) or [Gitee Releases](https://gitee.com/it-xiaoxiong/Mikan/releases/latest). Extract the archive, then run the app. Both interfaces are in Simplified Chinese.

| Computer | Archive | Open settings |
| --- | --- | --- |
| Apple Silicon Mac, macOS 13 or later | `Mikan-macOS-arm64.zip` | Paw menu → 蜜柑设置 |
| Windows 11 on Intel or AMD | `Mikan-Windows-x64.zip` | Right-click the tray cat → 蜜柑设置 |
| Windows 11 Arm, including Parallels on Apple Silicon | `Mikan-Windows-arm64.zip` | Right-click the tray cat → 蜜柑设置 |

The first Windows preview is portable and keeps your system pointer. Quit before replacing it with a newer build. Windows builds are unsigned. The Mac build uses an ad hoc signature without Apple notarization. Only run copies you trust. Both Windows programs were tested on Windows 11 Arm in Parallels, with x64 under emulation. Native Intel and AMD feedback is welcome.

## Meet Mikan on Windows

<p align="center"><a href="docs/media/windows.mp4"><img src="docs/media/windows.gif" width="576" alt="Windows rendering of the chase, paw swat and typing animation"></a></p>

[Watch the silent 19-second clip](docs/media/windows.mp4) · [Windows guide and build instructions](Windows/README.md)

| ![Ginkgo’s appearance settings](docs/media/windows-settings.png) | ![Mikan typing on the miniature keyboard](docs/media/windows-habits.png) |
| --- | --- |
| Click the name to edit it. Preview running, swatting, rolling and napping. | Try typing, washing, pouncing, calling out, loafing and nuzzling in 小心思. |

Opening the app again also brings up settings. Windows remembers nicknames, size, outline, pointer decorations, motion and sound locally. Live typing uses timing and the available caret position, and shows hearts. The video uses a scripted pointer path. Letters in the screenshots and video are scripted too. Windows does not read typed letters.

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

Look for the **paw in the menu bar**. The interface is currently in Simplified Chinese. Choose **切换猫咪** to switch between six catalog cats and your saved cats, **蜜柑设置** for settings, **暂停陪伴** to pause, **继续陪伴** to resume or **退出蜜柑** to quit.

Open **蜜柑设置 → 顶部乐园** to choose desktop only, both places (the default), or the menu bar only. With **贴合刘海**, the cat lowers its tail to fill the menu bar. **舒适大号** is around 60 pt. **保持原大小** keeps the desktop size. Both larger modes let paws extend below the bar. When you point at its side of the bar, the cat switches sides. Chase it twice and it hides behind the notch. You can switch to fading in place or turn avoidance off. Disabling all three zones pauses visits.

Open **paw → 顶部乐园** and choose from routines or toys and surprises. The cat walks to a corner for a nap and stretches on waking. A butterfly can land on its nose. It jumps for a hanging fish, hides in a box with its ears sticking out and occasionally puffs up with a yowl.

When the cat peeks around the notch, wiggle the pointer from side to side below it to prompt two playful swipes. With **打字时让路** enabled, a catalog cat nods along to typing and sends up a heart after six or more keystrokes followed by a 1.8-second pause. At the top it samples only key counts, even if letter bubbles are enabled.

For patrols alone, leave **自由活动** on and switch off **生活起居** and **追逐玩耍**. On displays without a notch, the cat peeks in from the screen edge. **叫回来** brings the cat back to the desktop and switches menu-bar-only mode back to both places.

Click the pencil beside a cat’s name in **蜜柑设置** to give it a nickname. Each cat keeps its own name in your local Mac user account across switches, restarts and updates. **恢复默认名** restores the selected cat’s default name.

<details>
<summary><strong>Settings, cursor styles and login</strong></summary>

<p align="center"><img src="docs/media/settings.png" width="590" alt="Mikan settings with Ginkgo selected and the system pointer enabled"></p>

Under **外观**, choose a cat, size, outline and cursor. **系统** keeps the system pointer. **圆点** and **爪印** add a dot or paw at the click location. macOS may keep its own pointer visible too. Under **动作与声音**, adjust energy, sleep delay, rolling, dizzy spells and sound. Try **打盹** to preview a nap.

Sound and launch at login are off by default. Move the app to Applications before enabling **登录时启动**. To remove it, turn off that option, quit and delete the app.

</details>

## Cat Studio on Mac

Go to **蜜柑设置 → 外观 → 我的自定义猫咪** and click **＋ 捏一只新猫**. Start with five looks, then pick from six patterns, fur and eye colors, long hair, white paws and chin, four hats and three neck accessories. Watch the 3D preview run, nap, peek and chase a butterfly. Choose one of eight personalities and fine-tune appetite, playfulness, laziness, affection and shyness.

- Under **AI 照片与分享**, drag in a photo or click the dashed box to choose one. Mikan estimates a pattern, three coat colors and white socks locally on your Mac. For best results use one cat in even light. Shadows or multiple animals can affect the estimate. Correct the pattern under **当前花纹** and fine-tune colors in **外观**.
- To include eye color, hair length or accessories, copy the prompt, send it with your photo to an AI tool of your choice, paste the reply with ⌘V or **粘贴**, then click **解析导入**.
- **复制分享码** creates an offline `MIKAN1-` code containing the name, appearance and personality. Paste it in the same box to preview. Importing while editing replaces the current draft.
- Click **保存并换上这只猫** to save and switch. Store up to 24 cats locally. Click a portrait under Appearance to switch or use the adjacent **…** menu to edit or delete. The menu bar paw also lists saved cats.

## A mind of their own on Mac

<p align="center"><img src="docs/media/activities.png" width="590" alt="Ginkgo taps a tiny keyboard as bubbles with letters float up"></p>

Open **蜜柑设置 → 小心思** to preview typing, face washing, star chasing, a startled puff and yowl, loafing and nuzzling. The preview uses sample letters. Turn off **让猫咪自己玩** to keep the original pointer interactions.

- **While you type**, the cat makes room, then takes a nap, explores or brings out a little keyboard. If the cat is already clear, it can type in place. A passing caret briefly dims the cat. If you keep typing under the keyboard, the cat moves aside and resumes. After typing, move the pointer a little farther to invite the cat back. To try the keyboard once, choose **下次一起打字** in the paw menu. Type a few keys in a multiline editor, then keep typing once the cat has settled.
- **Paws** reach for their own side of a staggered QWERTY keyboard, with the space bar nearest the cat. With letter input enabled and authorized, the cat can also reach the number row, punctuation, Return, Delete, Tab and arrow keys. The other paw helps with Shift combinations. Spaces produce hearts. Numbers and punctuation light up keys without displaying text. A bubble rises from the key on contact and fades as it floats. Fast bursts may skip bubbles. Up to five are visible at once.
- **During long breaks**, the cat sometimes wakes up, stretches, walks over to sniff something and heads off to another spot before returning.
- **During play**, the cat ignores scrolling, clicks, drags and shakes. Those inputs never queue up. Choose **叫回来** in the paw menu to call the cat back early.
- **Bubbles** show hearts by default. Enable **气泡显示实际字母** and grant Accessibility access for A–Z in recognized multiline editors. Single-line fields and unknown contexts use hearts. When focus changes and letters are cleared, the empty bubbles keep floating. Other people can see these letters, so turn this off before screen sharing or entering anything sensitive.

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
