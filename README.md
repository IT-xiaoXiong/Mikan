<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/cover.png">
    <img src="docs/media/cover.gif" width="100%" alt="Mikan bats at the pointer while Ginkgo wakes up and stretches">
  </picture>
</p>

<h1 align="center">Mikan · A desktop cat that follows your cursor</h1>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  macOS 13+ &nbsp; · &nbsp; Apple Silicon &nbsp; · &nbsp; Swift + Metal &nbsp; · &nbsp;
  <a href="LICENSE">Noncommercial use</a>
</p>

Mikan is a native **macOS desktop pet** inspired by [Cat Cursor](https://www.catcursor.space/). A tiny cat follows your mouse across apps while you work.

Move the pointer slowly towards Mikan. The cat watches, takes a few steps back and waits. Leave the pointer still and Mikan walks around it, sits down and eventually falls asleep. On waking, there's time for one big stretch before the chase resumes.

The cat lives in a transparent, click-through window. Your clicks still reach the app underneath. The pet runs locally without an account or a downloaded model. Background update checks are off by default.

## Meet the cats

| [![Mikan sitting, chasing, swatting and sleeping](docs/media/mikan.png)](docs/media/mikan.mp4) | [![Ginkgo with a silver coat, fluffy tail and one hind paw in the air](docs/media/ginkgo.png)](docs/media/ginkgo.mp4) |
| --- | --- |
| **[▶ Mikan · Watch the chase](docs/media/mikan.mp4)**<br>Watch the paws at 0:05 and the roll at 0:10. | **[▶ Ginkgo · Watch the nap](docs/media/ginkgo.mp4)**<br>Jump to 0:20 for the longhair's sleeping pose. |

Both clips are silent, 25-second MP4s with English and Chinese captions. They replay simulated input through the app's own animation and rendering code. Open the raw file if your viewer only shows a download link.

## Get started

Download `Mikan-macOS-arm64.zip` from the [latest release](https://github.com/IT-xiaoXiong/Mikan/releases/latest), unzip it and open `Mikan.app`. The app uses an ad hoc signature and has no Apple notarization. If macOS blocks a downloaded copy, review the source and build it locally.

With the source folder open in Terminal on an Apple Silicon Mac, use Xcode's Swift toolchain to build and run the app.

```sh
./build.sh
open dist/public/Mikan.app
```

The standard build downloads a checksum-pinned copy of [Sparkle](https://sparkle-project.org/) on its first build. For an entirely offline build without the updater, run `./build.sh --offline` and open `.build/offline/Mikan.app`.

Look for the **paw in the menu bar**. The interface is currently in Simplified Chinese. Choose **切换猫咪** to switch between six cats, **蜜柑设置** for settings, **暂停陪伴** to pause, **继续陪伴** to resume or **退出蜜柑** to quit.

Click the pencil beside a cat’s name in **蜜柑设置** to give it a nickname. Each cat keeps its own name in your local Mac user account across switches, restarts and updates. **恢复默认名** restores the selected cat’s default name.

<details>
<summary><strong>Settings, cursor styles and login</strong></summary>

<p align="center"><img src="docs/media/settings.png" width="590" alt="Mikan settings with Ginkgo selected and the system pointer enabled"></p>

Under **外观**, choose a cat, size, outline and cursor. **系统** keeps the system pointer. **圆点** and **爪印** add a dot or paw at the click location. macOS may keep its own pointer visible too. Under **动作与声音**, adjust energy, sleep delay, rolling, dizzy spells and sound. Try **打盹** to preview a nap.

Sound and launch at login are off by default. Move the app to Applications before enabling **登录时启动**. To remove it, turn off that option, quit and delete the app.

</details>

## Updates

Open the paw menu and choose **版本与更新**. Choose **检查更新…** to check once or **前往 GitHub 下载…** to open [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases).

| Mode | Behavior |
| --- | --- |
| 关闭自动更新 | Default. No scheduled checks. |
| 仅提醒新版本 | Check daily. The menu bar paw turns orange when an update is waiting for review. |
| 自动下载，退出时安装 | Download a signed update and let Sparkle replace the app on quit. macOS may request authorization. |

Checks contact GitHub without account credentials. The app verifies both the feed and the archive. Automatic updates need a publicly readable signed release. With a private repository or no release, use the source build or download an available asset in a browser signed in to GitHub. See [how updates work](docs/en/updates.md).

## Play

| Try this | Watch for |
| --- | --- |
| Move, then stop | A walk turns into a run. The shoulders turn before the hips and the tail follows. |
| Left, right or middle click | A left or right swat, or a two-paw pounce. |
| Drag, then release | Both paws grip and let go. |
| Scroll or shake the pointer quickly | A roll in the scroll direction, or a dizzy tumble and recovery. |
| Leave the pointer alone | A seat near the pointer, then a nap after 10 seconds by default. |

**Privacy.** The app observes pointer motion, button, drag and scroll events to animate the cat. It does not record pointer history, monitor the keyboard or capture the screen. Pausing removes the event monitors. Preferences stay on the Mac. Only the separate window test can capture its own test windows.

## Inside Mikan

The simulator places each supporting paw in desktop coordinates. A joint rig solves the legs, shoulders and tail, then a Metal shader draws the silhouette, coat and face. The two-dimensional look comes from the way those moving shapes blend.

[Architecture](docs/en/architecture.md) · [Tests and media](docs/en/development.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

Mikan is an independent project with original code, cat artwork and synthesized effects. No assets from the reference app are included.

## License

Source available under the [Mikan Noncommercial License 1.0](LICENSE). You may study, modify and share the project for noncommercial purposes. Keep the copyright notice and complete license with copies and modified versions. Commercial use requires separate permission. Bundled third-party components retain their own licenses.
