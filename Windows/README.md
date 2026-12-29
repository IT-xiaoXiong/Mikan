# Mikan for Windows · Preview

[简体中文](README.zh-CN.md) · [Project home](../README.md)

Unzip the appropriate [release](https://github.com/IT-xiaoXiong/Mikan/releases/latest) or open `dist/Windows` after a local build. Use `Mikan-ARM64.exe` on Windows 11 Arm, including Parallels on Apple Silicon. Use `Mikan-x64.exe` on Intel or AMD PCs. These are unsigned, portable builds. Only run trusted builds. When running from a shared folder, keep the share mounted or copy the program and license files to Windows first. Running the app requires no Mac, VM, browser or network.

## Try it

These instructions cover the 2.2 source. Earlier downloads may have fewer features.

- Choose Follow, Roam or Quiet from **陪伴模式**. Follow includes occasional play breaks. In Roam the cat explores the current display, runs, rests and occasionally visits your pointer. Quiet mostly stays in a corner. You can call the cat over in any mode.
- In **逗一逗**, try **窗边** (window), **拜托啦** (bow), **毛线球** (yarn) or **哈气** (hiss). With room above a window, the cat faces it, jumps up and chooses an activity. Some Edit and RichEdit controls can also provide a ledge when typing assistance is on and input has paused. A request with no suitable surface becomes a peek from the side. See the [synthetic window demo](../docs/media/ledge.mp4).
- Quick passes and regular clicks keep the cat visible. A short hover at a target opens a small gap around the pointer tip. Clicks pass through the overlay at all times.
- Open **逗一逗 → 怎么逗猫** and follow the orange dot to practice four [pointer gestures](../docs/media/gestures.mp4) without holding a button.
- Independent play brings [a box, a fish toy, yarn, food, water and a litter tray](../docs/media/finds.mp4) to different places. Roam offers the most encounters and Quiet the fewest. Try **毛线球** manually to watch a catch or a [startled jump](../docs/media/rebound.mp4) after the ball bounces.
- **任务栏** lets you choose the desktop, the taskbar, or both. Use **任务栏乐园** in the tray menu to pick one of 30 activities. Shared actions in **逗一逗** play wherever the cat is and preserve taskbar-only mode. On a bottom taskbar the cat walks above the buttons. Without reserved horizontal space, for example on a vertical or auto-hidden taskbar, play returns to the desktop.
- Approach slowly, move quickly, then stop. Watch the kitten back up, chase, turn, sit, nap and stretch awake.
- Left and right buttons swat with the corresponding paw. Middle clicks use both paws. Drag to grip, scroll to roll, shake to stumble. A kitten on an outing ignores the wheel.
- Left-click the cat icon in the notification area to pause or resume. Right-click for the Chinese menu. Check the hidden tray icons if necessary.
- Choose **换只猫咪 → 银杏** for the silver longhair, **动作预览 → 敲键盘** for a scripted typing animation, **下次打字时一起敲键盘** to invite the kitten to type along, or **退出蜜柑** to quit.
- Live typing uses input timestamps, mouse activity and the system caret when available. It falls back to the pointer. It never reads typed characters or records input. With typing enabled, recognized native Windows password controls pause typing and make the desktop cat cover its eyes. Browser and custom fields may be undetectable. Touchpads, input methods and remote desktops can affect this estimate. The **互动** submenu disables typing assistance.

## Settings

![Ginkgo in the appearance panel](../docs/media/windows-settings.png)

Right-click the tray icon and select **蜜柑设置**, or open the program again. The left panel previews 30 desktop animations. Under the typing preview, click **试按键** and try Q, A, Z, P, Space and Return. Esc or moving focus ends this local test. Across applications you can choose rhythm symbols or just paw movements. **外观** offers nine cats, nicknames, temperament per cat, size, outline and pointer decorations. **动作与声音** controls chase speed, stride length, energy, sleep delay, rolling, stumbling and sound. The default pairing is **轻快** (brisk) and **舒展** (open stride). **小心思** controls independent activities, typing and recall. Enter saves a nickname and Esc cancels. Sound is off by default.

The app keeps preferences under `HKCU\Software\Mikan\Desktop`. Upgrades read `Options1` and `Options2`. New settings use `Options3`. Quit before extracting a newer build. The Windows ZIP is separate from the Mac app.

## Scope

The app uses a click-through Win32 layered window and Direct3D 11. It shares [motion](../Sources/Core/Motion.swift), [foot placement](../Sources/Core/Footsteps.swift), [tail dynamics](../Sources/Core/TailDynamics.swift), [activities](../Sources/Core/Companion.swift) and the [rig](../Sources/Geometry/Rig.swift). The active cap is 60 fps on hardware and 30 with software rendering. Rest and sleep use the shared adaptive timing.

The system cursor stays visible. This preview omits cross-app letter capture, login launch and automatic updates. ARM64 and emulated x64 have been exercised in a Windows 11 Arm VM. Native Intel/AMD PCs, other GPUs and mixed-DPI monitors still need testing.

## Build on Apple Silicon

Use Swift 6.4.2, Python 3 and Parallels Desktop with a logged-in Windows 11 guest, Parallels Tools and a shared project directory. Run from the repository root.

```sh
python3 Windows/bootstrap.py
./Windows/build.sh
python3 Windows/guest.py test
python3 Windows/guest.py windows
```

Bootstrap verifies pinned Swift Wasm SDK, WABT and Zig downloads with SHA-256 and extracts them under `.build/windows/tools`. Override the default `Windows 11` VM with `MIKAN_VM`. Set `MIKAN_WINDOWS_ROOT` to the guest's project path when it cannot be derived from `\\Mac\Home`.

Only build copies of the Swift files have platform imports replaced. A small vector math shim fills the remaining gaps. Swift targets WASI, then wasm2c and Zig compile it ahead of time to machine code. The [shader converter](shader.py) translates [Metal](../Resources/Mikan.metal) into HLSL for the guest's built-in shader compiler. The executable embeds the bytecode. Edit sources, regenerate and check the 370-vector buffer contract after rig changes.

The `test` command uses synthetic input and the renderer's own pixels. On Windows, passing a new output path to `.build/windows/test-aarch64.exe` exports 15 premultiplied BGRA samples at 320 × 320. The `windows` check runs each build with a dedicated QA window class and mutex. It checks the overlay, tray, practice control and clean exit without touching regular preferences. Neither test injects input into other apps.

Keep the [noncommercial license](../LICENSE) and `ThirdPartyNotices.txt` with redistributed copies.
