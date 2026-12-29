# How a pointer event becomes a paw print

[Home](../../README.md) · **English** · [简体中文](../zh-CN/architecture.md) · [Development](development.md)

Mikan has one desktop cat. The settings preview and the offline exporter run their own simulations. None of them needs a screen recording to draw the cat.

The [Win32 shell](../../Windows/desktop.c) and [Direct3D renderer](../../Windows/renderer.c) use the same Swift rig. Both settings windows sample [PreviewCycle](../../Sources/Core/PreviewCycle.swift). The diagram shows the Mac platform adapters.

```mermaid
flowchart LR
    A[AppKit input] --> M[Motion]
    T[Scripted input] --> M
    M --> F[Footsteps and tail]
    F --> P[Pose]
    P --> R[Rig]
    R --> U[Packed geometry]
    U --> G[Metal renderer]
    G --> V[PetView]
    G --> S[Studio]
```

## Where a change belongs

| Layer | Responsibility | Dependency boundary |
| --- | --- | --- |
| [Core](../../Sources/Core/Motion.swift) | Turn input samples and elapsed time into motion, paw targets, posture and sound cues. | Foundation and simd. Owns no windows, display clock or GPU state. |
| [Geometry](../../Sources/Geometry/Rig.swift) | Solve joints, project shapes and pack a frame. | Adds Core. Runs on the CPU. |
| [Rendering](../../Sources/Rendering/Renderer.swift) | Encode the field, blur and compositing passes. | Adds Geometry and Metal. The caller supplies the texture and scratch space. |
| [Mac](../../Sources/Mac/Desktop.swift) | Manage the panel, input monitors, pointer, preferences, UI and audio. | Owns the display clock and calls the layers above. |
| [Tools](../../Tools/Studio.swift) | Draw stills and videos with the same renderer. | No desktop windows, login registration or saved preferences. |

These are source groups inside Swift builds. [The shared build script](../../scripts/swift.sh) assembles each target. The tests type-check the simulator and renderer without the app. The [project checks](../../scripts/verify.py) also check imports.

[Nicknames](../../Sources/Mac/CatNames.swift) live in per-user `UserDefaults` keyed by stable `Coat.rawValue`, separate from the animation settings and the application bundle. Preserve the bundle ID, coat IDs and nickname keys across updates. Catalog edits leave local names intact. Media exports use catalog names only.

[Cat Studio](../../Sources/Mac/CatStudioView.swift) renders a draft through the same Metal preview. On save, the [local library](../../Sources/Mac/CustomCatStore.swift) writes up to 24 [recipes](../../Sources/Core/CustomCat.swift) to `mikan.customCats.v1`. Preferences store only an optional `customCatID`. Launch resolves this ID. Deleting the active cat restores the last catalog selection. Five traits affect drives, activity weights and interaction thresholds. Catalog cats use 0.5 for each trait.

[Offline sharing](../../Sources/Core/RecipeShareCode.swift) compresses compact JSON using Foundation NSData zlib, appends a four-byte big-endian CRC32 of the compressed bytes and encodes the result as unpadded Base64URL. An imported draft gets a fresh ID. Editing preserves the target ID. Photos stay in memory on the Mac. On macOS 14 or later Vision isolates the foreground. If unavailable, the app tries the detected cat bounding box and then the center of the frame. [Coat analysis](../../Sources/Core/CatPhotoCoat.swift) uses brightness, color coverage and alternating bands to estimate the pattern, base color, two markings and socks. Users can correct the result or choose an external AI tool.

## Movement and contact

The desktop uses global points with positive Y up. `Motion.step` receives elapsed seconds, the pointer and the active display bounds. The desktop changes to screen-local coordinates only when placing the drawable. Crossing to a different display resets the motion origin.

[TopStage](../../Sources/Core/TopStage.swift) receives menu bar geometry, safe areas and the app’s status item position from the desktop host. Visits share the idle schedule with desktop outings. Menu-bar-only mode gives the stage control. Desktop-only mode and hosts without anchors use the original motion path. The bowl, litter box, bird, yarn, butterfly, fish, box and heart each have their own global coordinates. The [prop layer](../../Sources/Mac/WorldPropLayer.swift) updates in the same presentation transaction as the cat. Fitted mode bounds the projected height and clips shadows to the bar. The pointer layer still spans the display.

An optional preference controls the Dock icon and defaults to visible for older profiles. The app changes its activation policy immediately. A second launch asks the running instance to open settings. The QA build always uses accessory mode.

[Pet drives and interactions](../../Sources/Core/TopCompanionship.swift) track energy, fullness and playfulness on the simulation clock. Each scene starts at the current position. The action timer starts on arrival. The cat stretches after sleep and may groom or visit the litter box after eating. Pointer reversals trigger play below the notch. At the top, input sampling returns after counting key presses, before querying the editor or caret or registering a letter monitor.

The cat lowers its tail while walking and running. Fitted mode budgets 3.02 model units for the bar height and rounds the canvas down before computing the effective size. Peeking adds a 1.12× multiplier. The larger sizes align to the top edge only. Actions, props and sounds share the simulation clock. Yarn bounces off the notch and screen edges with a restitution coefficient of 0.84. The menu and scheduler both use `TopPlayOptions.allows` to filter scenes.

- An approaching pointer can pass over the cat. Slow retreat holds the heading. Once the pointer stops, the simulator plans a return arc from the actual stopping point.
- [Footsteps](../../Sources/Core/Footsteps.swift) holds a supporting paw in desktop space until lift-off. The rig maps this anchor back into the moving body. A gallop can have an airborne phase.
- [TailDynamics](../../Sources/Core/TailDynamics.swift) advances twelve damped segments in steps no longer than 1/120 s. A reversal reaches the tip later than the shoulders.
- [Pose](../../Sources/Core/Pose.swift) carries the left and right paw ages. The projected impact and sound cue share the same contact time. During a wake-up the body stays in place through the stretch and then chases the latest pointer position.

## Frame layout and presentation

[The Swift packer](../../Sources/Geometry/RigPacking.swift) and [Metal shader](../../Resources/Mikan.metal) agree on a header of 61 `float4` values, room for 56 capsules and 20 ellipsoids, four vectors per shape. The allocation is 365 vectors, or 5,840 bytes. Counts in the header tell the shader how many entries are live. [Contract tests](../../Tests/Contracts.swift) check field order, sizes and capacities. `notchClip` stays at index 57 and holds the local UV rectangle. The next three vectors are `coatStyle` for pattern and accessory IDs, `stripe2` for the second color and custom flag, and `neckAnchor` for the projected chest and head roll. All three are zero for catalog cats. A Metal function constant removes the custom path when compiling their pipeline. Update the [Windows host](../../Windows/pet_host.h) and [translator](../../Windows/shader.py) alongside these three files.

[PetView](../../Sources/Mac/PetView.swift) renders a small transparent layer inside a panel covering the current display. It rotates through three scratch buffers and discards outdated positions after a pause or display change. Keep waits for completed GPU work in the offline exporter. On macOS 14 and later a display link requests up to 120 Hz, with lower targets at rest. macOS 13 uses a timer. Presentation timing depends on the display and system load.

## Optional updates

[Updates](../../Sources/Mac/Updates.swift) lives in the Mac layer. Only the standard bundle imports Sparkle. The simulation, renderer, settings preview and QA app never depend on an update server. Sparkle owns the schedule and preferences. See the [trust and distribution model](updates.md).

## Identity and privacy

[Cat profiles](../../Sources/Core/Cat.swift) own names, palette and stable integer IDs. The same ID indexes saved preferences, the settings portrait strip and the shader. Append new IDs in order and regenerate the portraits. Test an old preferences record before changing [Options](../../Sources/Core/Options.swift).

The desktop observes mouse events, lets them pass through and removes monitors on pause. It balances its cursor hide requests on stop. Window capture is confined to a separately compiled test target.

## Independent motion and input boundaries

[Companion](../../Sources/Core/Companion.swift) uses a repeatable random seed to choose one activity per typing or idle interval. It supplies a destination and heading to the existing paw solver. Clicks, scrolling and shaking never queue up during play. The cat returns to the latest pointer or waits clear of the typing area. After a long pause, either resting state can lead to a stroll with a sniff between waypoints. A one-time typing invitation overrides the next random choice without enabling letter input. [Activity weights](../../Sources/Core/ActivityPose.swift) drive the skeleton and keyboard. [KeyLayout](../../Sources/Core/KeyLayout.swift) shares the row offsets, pitch and perspective with Metal. The layout faces the cat. Both axes turn together so the space bar is near the paws and Q is on the viewer’s right. The rig projects each paw onto its key before emitting a bubble. The bubble shader receives 1–26 for letters, 0 for hearts and −1 for a cleared, empty bubble. Editing keys and numbers only move the paws. Command, Control and Option shortcuts are excluded. At most five bubbles share the screen. Their letters are temporary rendering data. Previews use fixed examples.

[Typing detection](../../Sources/Mac/Typing.swift) samples a keypress counter by default. Three beats in a sliding 1.24-second window start a typing session. The cat dims immediately on overlap. A sustained overlap during typing can move the keyboard without restarting the session timer. With Accessibility access, selection geometry can inform the caret estimate. Otherwise Mikan uses the pointer. Key events are observed only after opt-in, OS authorization and the cat bringing out its keyboard. Check secure input, frontmost app and multiline editor role before extracting one Latin letter. Never request editor contents or selected text, log keystrokes or transmit typed data. Clear visible letters when switching apps, pausing, entering secure input or disabling the option.
