# Mikan for Windows

[简体中文](README.zh-CN.md) · [Project home](../README.md)

Choose the build for your processor on [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases/latest) or [Gitee](https://gitee.com/it-xiaoxiong/Mikan/releases/latest) or open `dist/Windows` after a local build. Running Mikan requires no Mac, VM, browser or network.

| Computer | Install or update | Portable app after extraction |
| --- | --- | --- |
| Windows 11 Arm, including Parallels on Apple Silicon | `Mikan-Windows-arm64-Setup.exe` | `Mikan-ARM64.exe` |
| Intel or AMD PC | `Mikan-Windows-x64-Setup.exe` | `Mikan-x64.exe` |

Setup installs to `%LOCALAPPDATA%\Programs\Mikan` for the current user and adds a Start shortcut. No elevation is needed. Quit from the tray before updating. Removing Mikan through Installed apps keeps your cats, reminders and preferences. For the portable build, extract the whole ZIP. Keep the share mounted if using a shared folder. Both types of build are unsigned. Only run trusted copies.

## Try it

In desktop mode, choose **Play → Invite a cat for 5 minutes**. Pick a built-in or saved cat, or use **Invite with a share code…** to bring a friend’s cat over without saving it or switching your cat. Watch them greet each other, play catch and curl up for a nap. Choose **End visit** to say goodbye early.

Since 2.5.1, you can try **Play → Food & rest → Sploot** or **Window lounge**. If the rim is too short, the cat lounges on the desktop. You can also choose **Play → Expressions → Tail tuck**.

- Choose Close, Roam or Quiet from **Companion mode**. Close includes occasional play breaks. In Roam the cat explores the current display, runs, rests and occasionally visits your pointer. Quiet favors both ends of the bottom edge. You can call the cat over in any mode.
- In **Play**, try **Window** (window), **Please!** (bow), **Yarn** (yarn) or **Hiss** (hiss). With room above a window, the cat faces it, jumps up and chooses an activity. Some Edit and RichEdit controls can also provide a ledge when typing assistance is on and input has paused. A request with no suitable surface becomes a peek from the side. See the [synthetic window demo](../docs/media/ledge.mp4).
- **Interact → Motion & sound → Hover** defaults to **Step aside**. Choose **Cutout** or **Outline** and a delay of 0.25, 0.45 or 0.80 seconds to see through the cat. Quick passes, strokes, clicks, dragging and walking under a parked pointer keep the cat solid. Clicks always pass through.
- A bird sometimes lands on the desktop. Watch the cat dash, freeze low, dash again, wiggle its haunches and pounce. The bird escapes and the cat inspects its empty paws. To try it now, choose **Play → Play & explore → Stalk a bird**.
- Open **Play → Play guide** and follow the orange dot for eleven lessons, including Box ambush, Red Light, Green Cat and Flick a paper ball. Start with the four [pointer gestures](../docs/media/gestures.mp4), then try a belly rub, a sleepy stroke or returning a yarn ball. Keep the cat chasing for 5–8 seconds without letting it catch up and it may huff, walk off and come back after a short break. No clicks needed.
- Try **Play → Play together** for the laser, feather or fish. Clicking, typing or holding still for about nine seconds puts it away.
- Independent play brings [a box, a fish toy, yarn, food, water and a litter tray](../docs/media/finds.mp4) to different places. Roam offers the most encounters and Quiet the fewest. Try **Yarn** manually to watch a catch or a [startled jump](../docs/media/rebound.mp4) after the ball bounces.
- **Play** lets you choose the desktop, the taskbar, or both. Use **Taskbar** in the tray menu to pick from 35 activities. The 30 shared actions play where the cat is and preserve taskbar-only mode. On a bottom taskbar the cat walks above the buttons. Without reserved horizontal space, for example on a vertical or auto-hidden taskbar, play returns to the desktop.
- Approach slowly, move quickly, then stop. Watch the kitten back up, chase, turn, sit, nap and stretch awake.
- Left and right clicks swat with the corresponding paw. Middle clicks use both. Drag to grip or shake to make the cat dizzy. [Scroll up to see the cat climb away, down to see it reach toward you, or sideways for a profile view](../docs/media/wheel.gif). On vertical scrolls the cat braces its back paws and scratches straight ahead, with a little tail flick. Occasionally it rolls once. Each gesture keeps one action. Dragging, typing along and independent play take priority.
- Left-click the cat icon in the notification area to pause or resume. Right-click for the menu. Check the hidden tray icons if necessary.
- Choose **Switch cat → Ginkgo** for the silver longhair, **Preview → Type** for a scripted typing animation, **Type with me next time** to invite the kitten to type along, or **Quit Mikan** to quit.
- Live typing uses the caret or pointer to stay clear of your text. **Interact → Habits** defaults to **Hearts**. Choose **Letters** to show A–Z by physical key position while the cat’s desktop keyboard is open. Space gives a heart, including when you select a Pinyin candidate.
- **Strict field detection** is off on fresh installs. Try ordinary single-line and multiline editors or type with the desktop itself in focus. For native Edit and RichEdit controls Mikan checks the window style. For web inputs it checks focus properties in the background using UI Automation. A web field must identify itself as a non-password Edit control. Turn strict detection on for letters only in supported native multiline editors. Upgrades keep it on if you already used **Letters**.
- Mikan checks for one key still held down, without a keyboard hook. Brief or overlapping taps may be missed. It never reads editor or input method text or saves keystrokes. Unknown focus or a timeout means rhythm only. A recognized password field makes the cat cover its eyes. Some custom fields omit the password flag. Switch to **Hearts** before screen sharing.

## Settings

![Ginkgo in the appearance panel](../docs/media/windows-settings.png)

Right-click the tray icon and select **Mikan settings**, or open the program again. The left panel previews 37 desktop animations. Under the typing preview, click **Try keys** and try Q, A, Z, P, Space and Return. Esc or moving focus ends this local test. Live typing supports symbols, letters or just paw movements. **Cat** offers fourteen cats including Chestnut, the Chinese Li Hua, two accessories, nicknames, temperament and tail length per cat, size, outline and pointer decorations. **Interact → Motion & sound** controls chase speed, stride length, energy, sleep delay, scroll play, stumbling and sound. The default pairing is **Brisk** (brisk) and **Easy** (open stride). **Interact → Habits** controls independent activities, typing and recall. Enter saves a nickname and Esc cancels. Sound is off by default.

Open **Cat → Cat Studio** to create a cat or import a recipe. Choose ears, leg length and build, or enable odd eyes to set the right eye separately. Photo sampling uses colors from the center and leaves the tail alone. Keep the length unspecified or select short, standard or long. Preview imported JSON or a `MIKAN1-` or `MIKAN2-` share code before saving.

Preferences live in `HKCU\Software\Mikan\Desktop`. Upgrades read `Options1` through `Options8`. `Options9` adds room for Chestnut and preserves nicknames, temperaments, tail lengths and the strict detection preference. Closing settings leaves the cat running. Quit from the tray.

### Focus and updates

Go to **Work → Alerts & Agent** to edit an interval, daily or weekly reminder. Preview the speech bubble on the left. A cat on the taskbar hops down before speaking unless limited to the taskbar. Pinned reminders stay in the top right. Confirm or snooze in the bubble.

Local agents are off by default. Under **Work → Alerts & Agent → Agent link**, enable local agents and send **Copy MCP prompt** to your assistant. **Copy MCP JSON** gives you the standard configuration. Keep `mikan_mcp.py` beside the app and make Python 3.9+ available as python3 to your client. Local reminders work independently.

When an agent reports `working`, the cat on your desktop or taskbar puts on a translucent visor and taps a floating display. Choose **AI helpers** under **Work → Alerts & Agent → Agent link**. Clean is the default and shows just the cat and display. Partner brings in one helper for quick peeks, ear tugs and high-fives. Unknown sources get a random helper. Party keeps all four passing lights around the display. The animation never reads your editor or keystrokes. A `done` update brings a heart and 3–5 hops, then the cat returns to its routine.

Choose the system language, Simplified Chinese or English under **Work**. Fullscreen hiding, an app list, the `Ctrl + Alt + M` pause shortcut and startup at login are opt-in. If you move the executable, turn login launch off first and re-enable it from its new location.

Update reminders are also opt-in. A check runs on enabling, at launch and every 24 hours while open. It asks GitHub for the latest release and falls back to Gitee if the reply is unavailable or unusable. Mikan checks the version tag and exact installer or portable archive name for this architecture. Choose a release page, download the file and quit before running Setup or replacing the portable files. The app never runs a downloaded installer.

## Scope

The app uses a click-through Win32 layered window and Direct3D 11. It shares [motion](../Sources/Core/Motion.swift), [foot placement](../Sources/Core/Footsteps.swift), [tail dynamics](../Sources/Core/TailDynamics.swift), [activities](../Sources/Core/Companion.swift) and the [rig](../Sources/Geometry/Rig.swift). The active rate follows the display up to 120 fps on hardware and 30 with software rendering. Rest and sleep use the shared adaptive timing.

The system cursor stays visible. ARM64 and emulated x64 have been exercised in a Windows 11 Arm VM. Native Intel/AMD PCs, other GPUs and mixed-DPI monitors still need testing.

## Build on Apple Silicon

Use Swift 6.4.2, Python 3 and Parallels Desktop with a logged-in Windows 11 guest, Parallels Tools and a shared project directory. Run from the repository root.

```sh
python3 Windows/bootstrap.py
./Windows/build.sh
python3 Windows/guest.py test
python3 Windows/guest.py windows
python3 Windows/guest.py setup-test
```

For an isolated build use `./Windows/build.sh --qa`, then `python3 Windows/guest.py test`, `python3 Windows/guest.py windows --qa` and `python3 Windows/guest.py setup-test --qa`. QA output goes to `.build/windows/qa/`.

Bootstrap verifies pinned Swift Wasm SDK, WABT, Zig and NSIS downloads with SHA-256 and extracts them under `.build/windows/tools`. Override the default `Windows 11` VM with `MIKAN_VM`. Set `MIKAN_WINDOWS_ROOT` to the guest's project path when it cannot be derived from `\\Mac\Home`.

Only build copies of the Swift files have platform imports replaced. A small vector math shim fills the remaining gaps. Swift targets WASI, then wasm2c and Zig compile it ahead of time to machine code. The [shader converter](shader.py) translates [Metal](../Resources/Mikan.metal) into HLSL for the guest's built-in shader compiler. The executable embeds the bytecode. Edit sources, regenerate and check the 373-vector buffer contract after rig changes.

The `test` command uses synthetic input and the renderer's own pixels. On Windows, passing a new output path to `.build/windows/test-aarch64.exe` exports 15 premultiplied BGRA samples at 320 × 320. The `windows` check runs each build with a dedicated QA window class and mutex. It checks the overlay, tray, practice control and clean exit without touching regular preferences. The `setup-test` command recompiles the wizard with unique test paths and registry keys. It checks fresh installs, upgrades, removal and preservation of unrelated files. Tests send events only to their own windows.

Keep the [noncommercial license](../LICENSE) and `ThirdPartyNotices.txt` with redistributed copies.
