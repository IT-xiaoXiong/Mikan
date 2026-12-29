# Mikan for Windows · Preview

[简体中文](README.zh-CN.md) · [Project home](../README.md)

Unzip the appropriate [release](https://github.com/IT-xiaoXiong/Mikan/releases/latest) or open `dist/Windows` after a local build. Use `Mikan-ARM64.exe` on Windows 11 Arm, including Parallels on Apple Silicon. Use `Mikan-x64.exe` on Intel or AMD PCs. These are unsigned, portable builds. Only run trusted builds. When running from a shared folder, keep the share mounted or copy the program and license files to Windows first. Running the app requires no Mac, VM, browser or network.

## Try it

These instructions cover the 2.5 development source. Earlier downloads may have fewer features.

- Choose Close, Roam or Quiet from **Companion mode**. Close includes occasional play breaks. In Roam the cat explores the current display, runs, rests and occasionally visits your pointer. Quiet favors both ends of the bottom edge. You can call the cat over in any mode.
- In **Play**, try **Window** (window), **Please!** (bow), **Yarn** (yarn) or **Hiss** (hiss). With room above a window, the cat faces it, jumps up and chooses an activity. Some Edit and RichEdit controls can also provide a ledge when typing assistance is on and input has paused. A request with no suitable surface becomes a peek from the side. See the [synthetic window demo](../docs/media/ledge.mp4).
- **Interact → Motion & sound → Hover** defaults to **Step aside**. Choose **Cutout** or **Outline** and a delay of 0.25, 0.45 or 0.80 seconds to see through the cat. Quick passes, strokes, clicks, dragging and walking under a parked pointer keep the cat solid. Clicks always pass through.
- A bird sometimes lands on the desktop. Watch the cat dash, freeze low, dash again, wiggle its haunches and pounce. The bird escapes and the cat inspects its empty paws. To try it now, choose **Play → Play & explore → Stalk a bird**.
- Open **Play → Play guide** and follow the orange dot for eight lessons. Start with the four [pointer gestures](../docs/media/gestures.mp4), then try a belly rub, a sleepy stroke or returning a yarn ball. Keep the cat chasing for 5–8 seconds without letting it catch up and it may huff, walk off and come back after a short break. No clicks needed.
- Try **Play → Play together** for the laser, feather or fish. Clicking, typing or holding still for about nine seconds puts it away.
- Independent play brings [a box, a fish toy, yarn, food, water and a litter tray](../docs/media/finds.mp4) to different places. Roam offers the most encounters and Quiet the fewest. Try **Yarn** manually to watch a catch or a [startled jump](../docs/media/rebound.mp4) after the ball bounces.
- **Play** lets you choose the desktop, the taskbar, or both. Use **Taskbar** in the tray menu to pick from 30 activities. The 25 shared actions play where the cat is and preserve taskbar-only mode. On a bottom taskbar the cat walks above the buttons. Without reserved horizontal space, for example on a vertical or auto-hidden taskbar, play returns to the desktop.
- Approach slowly, move quickly, then stop. Watch the kitten back up, chase, turn, sit, nap and stretch awake.
- Left and right buttons swat with the corresponding paw. Middle clicks use both paws. Drag to grip, scroll to roll, shake to stumble. A kitten on an outing ignores the wheel.
- Left-click the cat icon in the notification area to pause or resume. Right-click for the menu. Check the hidden tray icons if necessary.
- Choose **Switch cat → Ginkgo** for the silver longhair, **Preview → Type** for a scripted typing animation, **Type with me next time** to invite the kitten to type along, or **Quit Mikan** to quit.
- Live typing uses input timestamps, mouse activity and the system caret when available. It falls back to the pointer. It never reads typed characters or records input. With typing enabled, recognized native Windows password controls pause typing and make the desktop cat cover its eyes. Browser and custom fields may be undetectable. Touchpads, input methods and remote desktops can affect this estimate. The **Interaction** submenu disables typing assistance.

## Settings

![Ginkgo in the appearance panel](../docs/media/windows-settings.png)

Right-click the tray icon and select **Mikan settings**, or open the program again. The left panel previews 34 desktop animations. Under the typing preview, click **Try keys** and try Q, A, Z, P, Space and Return. Esc or moving focus ends this local test. Across applications you can choose rhythm symbols or just paw movements. **Cat** offers thirteen cats, two accessories, nicknames, temperament per cat, size, outline and pointer decorations. **Interact → Motion & sound** controls chase speed, stride length, energy, sleep delay, rolling, stumbling and sound. The default pairing is **Brisk** (brisk) and **Easy** (open stride). **Interact → Habits** controls independent activities, typing and recall. Enter saves a nickname and Esc cancels. Sound is off by default.

The app keeps preferences under `HKCU\Software\Mikan\Desktop`. Upgrades read `Options1` through `Options4`. New settings use `Options5`. Quit before extracting a newer build. The Windows ZIP is separate from the Mac app.

### Focus and updates

Choose the system language, Simplified Chinese or English under **Work**. Fullscreen hiding, an app list, the `Ctrl + Alt + M` pause shortcut and startup at login are opt-in. If you move the executable, turn login launch off first and re-enable it from its new location.

Update reminders are also opt-in. A check runs on enabling, at launch and every 24 hours while open. It asks GitHub for the latest release and falls back to Gitee if the reply is unavailable or unusable. Mikan checks the version tag and exact archive name for this architecture. Choose a release page to download the ZIP, quit and extract it manually. The app never runs a downloaded installer.

## Scope

The app uses a click-through Win32 layered window and Direct3D 11. It shares [motion](../Sources/Core/Motion.swift), [foot placement](../Sources/Core/Footsteps.swift), [tail dynamics](../Sources/Core/TailDynamics.swift), [activities](../Sources/Core/Companion.swift) and the [rig](../Sources/Geometry/Rig.swift). The active rate follows the display up to 120 fps on hardware and 30 with software rendering. Rest and sleep use the shared adaptive timing.

The system cursor stays visible. Only the focused practice box responds to letters. ARM64 and emulated x64 have been exercised in a Windows 11 Arm VM. Native Intel/AMD PCs, other GPUs and mixed-DPI monitors still need testing.

## Build on Apple Silicon

Use Swift 6.4.2, Python 3 and Parallels Desktop with a logged-in Windows 11 guest, Parallels Tools and a shared project directory. Run from the repository root.

```sh
python3 Windows/bootstrap.py
./Windows/build.sh
python3 Windows/guest.py test
python3 Windows/guest.py windows
```

For an isolated build use `./Windows/build.sh --qa`, then `python3 Windows/guest.py test` and `python3 Windows/guest.py windows --qa`. QA output goes to `.build/windows/qa/`.

Bootstrap verifies pinned Swift Wasm SDK, WABT and Zig downloads with SHA-256 and extracts them under `.build/windows/tools`. Override the default `Windows 11` VM with `MIKAN_VM`. Set `MIKAN_WINDOWS_ROOT` to the guest's project path when it cannot be derived from `\\Mac\Home`.

Only build copies of the Swift files have platform imports replaced. A small vector math shim fills the remaining gaps. Swift targets WASI, then wasm2c and Zig compile it ahead of time to machine code. The [shader converter](shader.py) translates [Metal](../Resources/Mikan.metal) into HLSL for the guest's built-in shader compiler. The executable embeds the bytecode. Edit sources, regenerate and check the 370-vector buffer contract after rig changes.

The `test` command uses synthetic input and the renderer's own pixels. On Windows, passing a new output path to `.build/windows/test-aarch64.exe` exports 15 premultiplied BGRA samples at 320 × 320. The `windows` check runs each build with a dedicated QA window class and mutex. It checks the overlay, tray, practice control and clean exit without touching regular preferences. Neither test injects input into other apps.

Keep the [noncommercial license](../LICENSE) and `ThirdPartyNotices.txt` with redistributed copies.
