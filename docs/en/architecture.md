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

[Windows Cat Studio](../../Windows/studio.c) samples colors near the center of a photo. Both editors keep imported recipes in a draft. The optional `tailLength` field accepts `short`, `standard` or `long`. Absent means unspecified. The two spare bits at positions 2 and 3 in the recipe flags carry the choice across hosts. A zero value preserves older codes. Built-in tail preferences are stored by catalog ID, independently of custom cats.

Both hosts use bits 4 and 5 of the `MIKAN1-` flag byte for folded ears and short legs. Bits 6 and 7 encode the build. Only odd-eyed cats append three RGB bytes for the right eye to the original 16-byte style. Older recipes default to upright ears, regular legs and build, and matching eyes. `Options.resolvedTraits` adjusts anatomy only for custom cats.

[Appearance](../../Sources/Core/Appearance.swift) resolves anatomy, material and palette once per rig. Older recipes omit `chin` and follow the socks setting. Values 0 through 3 in `coatStyle.y` mean neither, both, socks alone and chin alone. Only the last two use `MIKAN2-`, appending an object with `v` and `whiteChin` to the original array. Windows keeps the 884-byte `Options9` layout and stores names, personalities and tails separately by stable catalog ID.

## Reminders and delivery

The host supplies wall time to the [scheduler and queue](../../Sources/Core/Reminder.swift). Intervals use elapsed minutes. Daily and weekly times use the local calendar with Sunday as day 1. Editing preserves deadlines for other rules. Each overdue rule fires at most once on wake. Urgent messages precede sticky reminders, followed by ordinary messages, with FIFO ordering within a priority. Ordinary cards last 15 seconds on screen. Sticky retries count from presentation. Snoozed cards leave the queue temporarily. Rules and placement use separate preference keys. Agent presence lasts only for the current process.

The [message director](../../Sources/Core/MessageDirector.swift) tracks expiry per source. Approval takes priority over errors, work, thinking, completion and idle, in that order. The most recent update wins ties. On Mac, `mikan.messageHistory.v1` keeps the latest 20 messages and their status. `mikan.deferredReminders.v1` stores snoozes and unconfirmed local sticky reminders. On restart or wake, ordinary snoozes overdue by up to a day return once. Sticky reminders wait for acknowledgement. History opens allowed links only on a click.

[Bubble layout](../../Sources/Core/BubbleLayout.swift) takes upward screen coordinates, the effective cat size and the full panel size including its tail. Desktop placement tries above, below, right and left. On the Mac menu bar, following cards stay at least 12 points below the bar and 8 points below the cat. Only when no side fits does the layout pick the corner with the least overlap.

The [focus timer](../../Sources/Core/FocusTimer.swift) counts down to work and break deadlines and preserves the remaining time on pause. The Mac scheduler continues during meeting privacy and shows cards on return. The card and its tail share a theme. An independent chime can play on first display and retries.

[Action scripts](../../Sources/Core/ActionScript.swift) decode five fixed data operations. [Delivery](../../Sources/Core/Delivery.swift) reuses poses, tiny keyboards, props and gait. Companion picks a desktop spot clear of the pointer and caret. TopStage routes the cat around the notch. Expiring presence returns control to the ordinary scheduler. The top bar reserves room for each performance. Typing includes all five rows, the keyboard base and outline. Puffs and jumps have extra headroom.

The [reminder center](../../Sources/Mac/ReminderCenter.swift) updates the queue on the desktop clock. A separate [sticker panel](../../Sources/Mac/BubblePanel.swift) accepts clicks and stays inside the current visible frame. An empty queue hides the panel immediately. Overlay remains click-through. The opt-in [local service](../../Sources/Mac/AgentBridge.swift) and URL handler share a [request parser](../../Sources/Mac/AgentProtocol.swift). HTTP requires a bearer token. Links carry no token, so other apps can invoke notifications, status and previews when enabled. A user click opens the callback. Imports create a Studio draft for review.

The [Windows editor](../../Windows/rule_editor.c) and [bubble](../../Windows/bubble.c) share the same schedule and delivery decisions. When a reminder follows the cat, an unrestricted bar visit ends with a jump and landing before the bubble appears. Bar-only cats stay put. A pinned card has no travel requirement. The optional [Windows bridge](../../Windows/agent.c) binds to loopback and uses a separate opt-in for URL delivery.

## Movement and contact

[Scroll play](../../Sources/Core/Wheel.swift) uses its own random stream. A new burst picks a rake 72% of the time or a single roll 28% of the time. Raking alternates front paws, with at most one pending beat. The dominant axis stays stable through diagonal noise. On reversal the cat finishes its stroke, plants the paw and turns before reaching again. The [wheel rig](../../Sources/Geometry/WheelRig.swift) tilts the spine. The hind paws stay planted while the shoulders alternate, elbows in line with the wrists. The hips shift over the supporting side. The tail follows with a delay and an occasional double flick at the tip. Horizontal strokes stay in profile. Autonomy, dragging and protected input take priority.

The desktop uses global points with positive Y up. `Motion.step` receives elapsed seconds, the pointer and the active display bounds. The desktop changes to screen-local coordinates only when placing the drawable. Crossing to a different display resets the motion origin.

[TopStage](../../Sources/Core/TopStage.swift) receives menu bar geometry, safe areas and the app’s status item position from the desktop host. Visits share the idle schedule with desktop outings. Menu-bar-only mode gives the stage control. Desktop-only mode and hosts without anchors use the original motion path. The food and water bowls, litter box, bird, yarn, butterfly, fish, box and heart each have their own global coordinates. The [prop layer](../../Sources/Mac/WorldPropLayer.swift) updates in the same presentation transaction as the cat. Fitted mode bounds the projected height and clips shadows to the bar. The pointer layer still spans the display.

[Automatic visits](../../Sources/Core/BarTrip.swift) use the desktop foot solver for the approach, jump onto the bar, play there and jump back. Explicit scene requests, pinning and monitor changes place the cat directly. Windows derives a horizontal strip from the monitor work area and walks above the bottom taskbar. Missing strips fall back to the desktop. A [Swift atlas builder](../../Windows/PropAtlas.swift) draws prop frames at build time. The host selects frames on the cat’s simulation clock.

An optional preference controls the Dock icon and defaults to visible for older profiles. The app changes its activation policy immediately. A second launch asks the running instance to open settings. The QA build always uses accessory mode.

[Pet drives and interactions](../../Sources/Core/TopCompanionship.swift) track energy, fullness and playfulness on the simulation clock. Each scene starts at the current position. The action timer starts on arrival. The cat stretches after sleep and may groom or visit the litter box after eating. Pointer reversals trigger play below the notch. At the top, input sampling returns after counting key presses, before querying the editor or caret or registering a letter monitor.

The [shared action library](../../Sources/Core/SharedActions.swift) maps 29 desktop previews and walking to the menu bar or taskbar, with 35 scenes in total. Map each new activity or document its desktop geometry in `desktopOnlyPastimes`. Each tab previews its own setting. `Motion.onTop` routes shared requests to the current location, while `triggerTop` explicitly targets the bar. Both locations reuse pose curves, timing and audio thresholds. Typing and window visits stay on the desktop. Drives and scene transitions take priority over the rotation of unused actions.

The top menus, zone rules, preview periods and clearance come from `TopActionSpec.catalog`. A host advances the clock once with `MessageDirector.step` and applies the resulting `DirectorPulse` to selected motion instances. Mood follows the profile ID. Windows migrates the two older record sizes into `CatCatalog3` with persistent local IDs.

The cat lowers its tail while walking and running. Fitted mode starts at 3.02 model units, accounts for the height and foot position of each action and rounds the canvas down before computing the effective size. Peeking adds a 1.12× multiplier. The larger sizes align to the top edge only. Actions, props and sounds share the simulation clock. Yarn bounces off the notch and screen edges with a restitution coefficient of 0.84. The menu and scheduler both use `TopPlayOptions.allows` to filter scenes.

- An approaching pointer can pass over the cat. Slow retreat holds the heading. Once the pointer stops, the simulator plans a return arc from the actual stopping point.
- [Footsteps](../../Sources/Core/Footsteps.swift) holds a supporting paw in desktop space until lift-off. The rig maps this anchor back into the moving body. A gallop can have an airborne phase. Chase speed sets a ceiling. Stride changes the stance distance and extension in flight. The default pair is brisk speed and an open stride.
- [TailDynamics](../../Sources/Core/TailDynamics.swift) advances twelve damped segments in steps no longer than 1/120 s. A reversal reaches the tip later than the shoulders.
- [Pose](../../Sources/Core/Pose.swift) carries the left and right paw ages. The projected impact and sound cue share the same contact time. During a wake-up the body stays in place through the stretch and then chases the latest pointer position.

## Pointer clearance and ledges

[Desktop hints](../../Sources/Mac/DesktopHints.swift) classify system cursors and sample the foreground window geometry near an outing or during a visit. Windows uses the same [desktop coordinates](../../Sources/Core/DesktopContext.swift). Prefer an available window top. Consider a focused edit field only after a typing pause, with typing assistance enabled and a known rectangle. There is no screen capture, OCR or arbitrary line detection in this path.

[Rest planning](../../Sources/Core/DesktopContext.swift) chooses one spot per stop from the available space, travel direction and previous spot. [Pointer clearance](../../Sources/Core/PointerSpace.swift) maps the pointer into cat coordinates. A solid coat and physical clearance are the default. A nearby button can prompt a seated cat to back up without spinning. Only a pointer that moves onto the cat can start an optional effect. The 0.25, 0.45 or 0.80 second delay is followed by a 0.13 second transition. Presses, drags and play cancel the pending effect. Walking under a stationary pointer cannot start one.

The shared shader uses the existing clearance vector. A negative fourth component draws the tutorial dot. With a positive fourth component, a negative third component selects an antialiased contour around the blurred body field. Its light and dark strokes taper at the pointer. Positive radii create a local cutout with a feathered edge. Both effects operate on the premultiplied composite before the bar clip and typing opacity. The overlay stays click-through and never needs a control name or click outcome.

[Window visits](../../Sources/Core/WindowVisit.swift) reuse the [gesture timing](../../Sources/Core/PlayMotion.swift) and [paw and tail targets](../../Sources/Geometry/PlayRig.swift). Face the landing before takeoff, anchor the front paws and wait for rear contact before turning. The walk stays level. Of 21 stationary activities, the lounge requires a long window rim and never uses an input field. If the window moves, vanishes or typing resumes on a field, finish the airborne phase before leaving from the original display. During an upright bow both hind paws stay anchored as the shoulders sway.

[Rest and recovery](../../Sources/Core/Repose.swift) time the chest, hips, head lift and tail separately. Each sustained run gets one chance to end in a sploot, using a separate random stream. A startled cat tucks its tail after both calls. The [resting rig](../../Sources/Geometry/ReposeRig.swift) guides each tail link around the hind paw and keeps a bobtail close to the hip.

During a belly roll the shoulders and hips turn at different times. Each leg keeps its socket, bend and paw in the same rotating frame. The [resting tail](../../Sources/Geometry/RestingTail.swift) follows the pelvis link by link. It curves around the hind foot on a flat surface and drops over the edge on a ledge. [Roll tests](../../Tests/RollTests.swift) cover the transition out of a side nap, including a request for a second gesture before the cat wakes up.

## Play, patience and interruptions

[Touch](../../Sources/Core/Affection.swift) distinguishes a slow stroke over a sleeping back from the follow-up touch on an exposed belly. [Passing](../../Sources/Core/YarnRally.swift) needs a stroke toward the rolling ball. [Lures](../../Sources/Core/PlayWand.swift) own a single committed landing once the hind paws leave the ground. [Wildlife](../../Sources/Core/Wildlife.swift) shares a moving target with the eyes and nose. [Temper](../../Sources/Core/Temper.swift) decays in simulation time and reweights the next draw.

[Chase patience](../../Sources/Core/ChaseBreak.swift) uses distance in body units, elapsed running time and actual pointer travel. Only active pursuit counts. Sustained contact or a stationary pointer resets effort. The cat finishes the last bound, gives two uneven tail sweeps and walks to a reachable place before grooming. The original companion mode stays intact. Recall, a new game, typing or protected input can end the break. The eight [guide scenes](../../Sources/Core/PlayLesson.swift) run a separate motion instance with synthetic input.

[Stalking a bird](../../Sources/Core/BirdHunt.swift) uses separate clocks for the bird's arrival and the cat's launch. The first dash brakes by distance. The elbows fold and the cat watches from the ground for about 0.78 seconds. After a second low dash, the forepaws hold their desktop anchors while the hips rock and coil. The leap starts at the actual stop position. The bird lifts off 95 ms after the start of the leap. The paws still aim for the original spot. Recall during flight waits for rear contact. The same sequence drives the desktop and both settings previews. Birdwatching on a ledge remains a separate encounter.

[Display crossing](../../Sources/Core/DisplayCrossing.swift) transfers the same simulation and planted feet at a shared edge. [Focus rules](../../Sources/Mac/DeskRules.swift) and the [Win32 host](../../Windows/office.c) keep automatic hiding separate from a manual pause. App matching uses the foreground app identity and fullscreen detection uses geometry. The two interfaces share a [translation table](../../Resources/Interface.json). Nicknames are user data and never go through this table.

The Mac [shortcut recorder](../../Sources/Mac/ShortcutRecorder.swift) listens in the current window only during recording. [DeskGuard](../../Sources/Mac/DeskGuard.swift) registers one Carbon shortcut and matches running meeting or recording apps by exact bundle ID. Either manual or automatic meeting privacy hides the cat and bubbles and silences sound. [PowerMonitor](../../Sources/Mac/PowerMonitor.swift) listens for IOKit power source changes and system Low Power Mode notifications. The optional 30 fps cap preserves lower idle rates.

## Frame layout and presentation

[The Swift packer](../../Sources/Geometry/RigPacking.swift) and [Metal shader](../../Resources/Mikan.metal) agree on a header of 68 `float4` values, room for 56 capsules and 20 ellipsoids, four vectors per shape. The allocation is 372 vectors, or 5,952 bytes. Counts in the header tell the shader how many entries are live. [Contract tests](../../Tests/Contracts.swift) check field order, sizes and capacities. `notchClip` stays at index 62 and holds the local UV rectangle. The next three vectors are `coatStyle` for pattern and accessory IDs, `stripe2` for the second color and custom flag, and `neckAnchor` for the projected chest and head roll. `eye2` at index 66 stores the right eye RGB and enable flag. All four are zero for catalog cats. Slot 67, `workPanel`, carries the display reveal, the tap index and progress packed into one number, and the projected focus coordinates. The shader scrolls 40 rows of colored strips over sixteen taps. The [Metal renderer](../../Sources/Rendering/Renderer.swift) uses the base composite pipeline for ordinary catalog cats. That shader compiles without custom coat logic or atlas sampling. A custom cat or a visible AI display (`workPanel.reveal > 0.001`) selects `extendedComposite`, compiled with `MIKAN_CUSTOM`. Only this pipeline binds texture slot 2. Update the [Windows host](../../Windows/pet_host.h) and [translator](../../Windows/shader.py) alongside these three files.

[PetView](../../Sources/Mac/PetView.swift) renders a small transparent layer inside a panel covering the current display. A single background request waits for a drawable. While waiting, the main thread keeps only the newest pose, window position and prop as one sample. Three scratch buffers return to the pool on command completion. A pause or display change discards pending samples and invalidates old submissions. Keep waits for completed GPU work in the offline exporter. On macOS 14 and later a display link requests up to 120 Hz, with lower targets at rest. macOS 13 uses a timer. Presentation timing depends on the display and system load.

## Optional updates

[Updates](../../Sources/Mac/Updates.swift) lives in the Mac layer. Only the standard bundle imports Sparkle. The simulation, renderer, settings preview and QA app never depend on an update server. Sparkle owns the schedule and preferences. See the [trust and distribution model](updates.md).

## Identity and privacy

[Cat profiles](../../Sources/Core/Cat.swift) own names, palette and stable integer IDs. The same ID indexes saved preferences, the settings portrait strip and the shader. Append new IDs in order and regenerate the portraits. Test an old preferences record before changing [Options](../../Sources/Core/Options.swift).

The desktop observes mouse events, lets them pass through and removes monitors on pause. It balances its cursor hide requests on stop. Window capture is confined to a separately compiled test target.

## Independent motion and input boundaries

[RoamSleep](../../Sources/Core/Exploration.swift) times desktop sleep in Roam. Brief stops remain seated. A planned nap starts with 4.8 seconds of kneading and settling. The cat then sleeps for 20–45, 60–180 or 180–300 seconds with probabilities of 70%, 25% and 5%. Scheduled visits, discoveries and games pause and retain their spacing. Direct clicks, recall, play requests and reminders can wake the cat. Short visits to the menu bar or taskbar reserve time to walk to a spot and stretch before scheduling a nap.

The [workmate atlas](../../Resources/Workmates.rgba) has four quadrants in reading order for the white dragon, orange flower, star cat and blue whale. Five tightly packed, top-left origin premultiplied RGBA8 levels measure 256, 128, 64, 32 and 16 pixels square. Each quadrant is downsampled independently. Metal uses texture slot 2. D3D11 loads the embedded resource at t1. The characters and lights follow the simulation clock. Each `done` samples one hop count and starts the celebration on arrival. Status expiry remains independent.

`WorkmateMode` defaults to Clean. Mac uses the optional `savedWorkmates` preference. Windows stores `WorkmateMode` separately and passes it in bits 27–28 of `pet_config`. The presence pool chooses one visitor per active source, picking at random for unknown clients. Renewals and priority changes preserve the choice. Idle, expiry or the start of a new task after completion allow a fresh pick. Desktop and bar use the same `Delivery` arrival clock. Vector 46 keeps positive grid pitch whenever the keyboard is visible. Without keys, −1 selects the group and −2 through −5 select one atlas tile. The other components carry gesture, visibility and contact strength.

[Companion](../../Sources/Core/Companion.swift) uses a repeatable random seed to choose one activity per typing or idle interval. It supplies a destination and heading to the existing paw solver. Clicks, scrolling and shaking never queue up during play. The cat returns to the latest pointer or waits clear of the typing area. After a long pause, either resting state can lead to a stroll with a sniff between waypoints. A one-time typing invitation overrides the next random choice without enabling letter input. [Activity weights](../../Sources/Core/ActivityPose.swift) drive the skeleton and keyboard. [KeyLayout](../../Sources/Core/KeyLayout.swift) shares the row offsets, pitch and perspective with Metal. The layout faces the cat. Both axes turn together so the space bar is near the paws and Q is on the viewer’s right. The rig projects each paw onto its key before emitting a bubble. The bubble shader receives 1–26 for letters, 0 for an anonymous symbol and −1 for a cleared, empty bubble. Editing keys and numbers only move the paws. Command, Control and Option shortcuts are excluded. At most five bubbles share the screen. Their letters are temporary rendering data. Scripted previews use fixed examples. The focused practice button accepts key positions locally and clears its state on Esc or focus loss.

[Exploration](../../Sources/Core/Exploration.swift) schedules pointer visits, walks, rests and encounters at mode-specific intervals. All seven encounters appear before a reshuffle, with no repeat across batches. [DesktopFind](../../Sources/Core/DesktopFind.swift) keeps props in display coordinates. Quiet mode picks its own resting spots along the lower edge, favoring the sides. A passing pointer leaves a resting cat in place. In open space, the cat catches up to one or two short rolls before the final shot. Each new roll starts at paw contact. The last shot uses the current monitor edge to calculate impact time. Only the returning ball can trigger the vertical jump. The feet tuck, extend and land before the yowl. The cat can also catch the ball.

[LitterVisit](../../Sources/Core/LitterVisit.swift) times the dig, squat and cover separately from the footwork after the cat walks out. Once the feet settle, both back paws take turns flicking twice. The tray disappears on takeoff. Two or three round trips across the available area lead to a cheek rub at the pointer and a return to ordinary scheduling. A bar-only cat runs along the bar. Meals and drinks reuse the paw-licking and face-washing sequence.

Both platforms default to **Hearts** with **Strict field detection** off on fresh installs. Only an explicit **Letters** choice and a visible desktop keyboard allow A–Z by physical key position. Space gives a heart. The app never reads Pinyin candidates or composed text. Strict mode accepts only ordinary multiline editors, limited to native controls on Windows. With it off, ordinary single-line fields and confirmed desktop focus can also qualify. An explicit focus on a button, checkbox, radio button, static text or image can also animate the keys without a text field. The desktop check needs a windowless Finder surface on Mac or the shell icon view on Windows. Unknown focus, unrecognized controls and timeouts fall back to rhythm. A control that incorrectly identifies itself as ordinary could expose sensitive letters. Bar scenes use rhythm only. A detected password field stops typing and makes the desktop cat cover its eyes.

Upgrades preserve the multiline restriction for users who previously chose **Letters**. On Mac, [CompanionOptions](../../Sources/Core/Options.swift) falls back to the existing `letters` value if `strictInputChoice` is missing and preserves that choice before changing bubbles. Windows [preferences](../../Windows/settings.h) derive the initial strict setting from `letters` for `Options1` through `Options7` and read `strictTyping` directly from `Options8` onward. `Options9` extends the nickname and temperament arrays with ID 13 for Chestnut.

Mac [typing detection](../../Sources/Mac/Typing.swift) samples a keypress counter by default. Three beats in 1.24 seconds can start a session. Sustained overlap can move the keyboard without restarting the timer. Letters still require Accessibility access, which also lets caret geometry guide the move. The temporary callback rechecks the foreground app, secure input and focus. Strict detection accepts `AXTextArea`. With it off, ordinary `AXTextField` controls, including search fields, can also qualify. Secure Event Input and standard secure fields take precedence.

In letter mode a serial background queue checks focus and control roles with a 90 ms timeout per call. The main thread holds at most the active paw target and the next one. A confirmation space cannot displace a pending letter. Each strike needs a fresh focus check. Only a transport timeout gets one retry within the original 150 ms budget. Expired requests, focus changes and replies from older sessions cannot display letters. Normal callbacks cancel a pending beat. Equal event timestamps count only once. If the count increases by exactly one and the event is missing, recheck the same foreground app and eligible focus after 16 ms and before 95 ms. Only with existing OS permissions and secure input off may the app check once for a single letter still down. Discard ambiguous samples, focus changes and timeouts. Switching apps, pausing, secure input or disabling letters clears the glyphs. Status reports only a reason. Never read editor text, record keys or send them elsewhere.

The [Windows host](../../Windows/desktop.c) checks native Edit and RichEdit styles, giving `ES_PASSWORD` priority. Desktop typing requires a confirmed desktop icon view. For some web inputs a [background UI Automation query](../../Windows/typing_focus.c) checks only the focused element’s process, control type, keyboard focus and password flag. Web inputs qualify only with strict detection off and a confirmed non-password Edit control. A missing flag means rhythm only. Windows uses `GetAsyncKeyState` to check for a single key still down, without a keyboard hook. Brief or overlapping taps can be missed.

[Teasing gestures](../../Sources/Core/Curiosity.swift) use the path around the head and paws to tell a stroke from a pounce or a pair of quick passes. [Temperament](../../Sources/Core/Traits.swift) weights choices while keeping all tricks available to every cat.
