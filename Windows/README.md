# Mikan for Windows · Prototype

[简体中文](README.zh-CN.md) · [Project home](../README.md)

Open `dist/Windows` in Windows. Use `Mikan-ARM64.exe` on Windows 11 Arm, including Parallels on Apple Silicon. Use `Mikan-x64.exe` on Intel or AMD PCs. These are unsigned, portable builds. Only run trusted builds. When running from a shared folder, keep the share mounted or copy the program and license files to Windows first. Running the app requires no Mac, VM, browser or network.

## Try it

- Approach slowly, move quickly, then stop. Watch the kitten back up, chase, turn, sit, nap and stretch awake.
- Left and right buttons swat with the corresponding paw. Middle clicks use both paws. Drag to grip, scroll to roll, shake to stumble. A kitten on an outing ignores the wheel.
- Left-click the cat icon in the notification area to pause or resume. Right-click for the Chinese menu. Check the hidden tray icons if necessary.
- Choose **换只猫咪 → 银杏** for the silver longhair, **动作预览 → 敲键盘** for a scripted typing animation, **下次打字时一起敲键盘** to invite the kitten to type along, or **退出蜜柑** to quit.
- Live typing uses input timestamps, mouse activity and the system caret when available. It falls back to the pointer. It never reads typed characters or records input. Touchpads, input methods and remote desktops can affect this estimate. The **互动** submenu disables typing assistance.

The prototype uses a click-through Win32 layered window and Direct3D 11. It shares [motion](../Sources/Core/Motion.swift), [foot placement](../Sources/Core/Footsteps.swift), [tail dynamics](../Sources/Core/TailDynamics.swift), [activities](../Sources/Core/Companion.swift) and the [rig](../Sources/Geometry/Rig.swift). The active cap is 60 fps on hardware and 30 with software rendering. Rest and sleep use the shared adaptive timing.

Settings are session-only. The system cursor stays visible. Real-letter capture, sound, login launch, a settings window and updates are outside this prototype. ARM64 and emulated x64 have been exercised in a Windows 11 Arm VM. Native Intel/AMD PCs, other GPUs and mixed-DPI monitors still need testing.

## Build on Apple Silicon

Use Swift 6.4.2, Python 3 and Parallels Desktop with a logged-in Windows 11 guest, Parallels Tools and a shared project directory. Run from the repository root.

```sh
python3 Windows/bootstrap.py
./Windows/build.sh
python3 Windows/guest.py test
python3 Windows/guest.py windows
```

Bootstrap verifies pinned Swift Wasm SDK, WABT and Zig downloads with SHA-256 and extracts them under `.build/windows/tools`. Override the default `Windows 11` VM with `MIKAN_VM`. Set `MIKAN_WINDOWS_ROOT` to the guest's project path when it cannot be derived from `\\Mac\Home`.

Only build copies of the Swift files have platform imports replaced. A small vector math shim fills the remaining gaps. Swift targets WASI, then wasm2c and Zig compile it ahead of time to machine code. The [shader converter](shader.py) translates [Metal](../Resources/Mikan.metal) into HLSL for the guest's built-in shader compiler. The executable embeds the bytecode. Edit sources, regenerate and check the 361-vector buffer contract after rig changes.

The `test` command uses synthetic input and the renderer's own pixels. On Windows, passing a new output path to `.build/windows/test-aarch64.exe` exports 12 premultiplied BGRA samples at 320 × 320. Close the prototype before running `windows`. This check launches each build, checks window behavior and tray callbacks, and verifies a clean exit. Neither test injects input into other apps.

Keep the [noncommercial license](../LICENSE) and `ThirdPartyNotices.txt` with redistributed copies. The macOS app build and release workflow are unchanged.
