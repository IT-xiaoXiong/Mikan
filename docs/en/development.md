# Build, test and export

[Home](../../README.md) · **English** · [简体中文](../zh-CN/development.md) · [Architecture](architecture.md)

Work from the project root on an Apple Silicon Mac. The deployment target is macOS 13. Use Xcode with a macOS 14.4 or newer SDK for the graphical tests. The standard build fetches a pinned Sparkle archive on first use. `./build.sh --offline` creates `.build/offline/Mikan.app` without fetching or linking the updater. See [updates and signing](updates.md). Project verification and packaging use Python 3.9+ with its standard library. GIF and MP4 exports additionally use FFmpeg with the GIF and libx264 encoders.

## Local checks

```sh
./test.sh
./build.sh
python3 scripts/verify.py
```

The motion tests run without a window server. Simulations at 30, 60 and 120 Hz cover slow steps, retreat, turning and waking. During planted steps the allowed projected drift is below 0.08 pt before rasterization. [Contract tests](../../Tests/Contracts.swift) cover old preferences, the portrait strip and the shader layout. [Verification](../../scripts/verify.py) checks layer imports, local document links, bilingual navigation and the public file list. You can list private names, one per line, in the ignored `.local/exclude-terms.txt` to catch them in public filenames and text. Review screenshots and video frames separately.

To try Ginkgo on launch, quit any running copy of Mikan and run `open dist/public/Mikan.app --args --preview-ginkgo`. The launch override alone leaves saved settings unchanged. Choosing a cat or editing preferences saves the current selection.

## Local development in the 2.6 series

These are suggested delivery batches. All features currently run together in the development tree. The app still identifies itself as 2.6.0 (build 22). A separate release needs its own selected changes, matching host and shader, and checks on both platforms. Changing a version string alone will include later features.

| Suggested batch | User-visible changes | Checks |
| --- | --- | --- |
| 2.6.1 | Legacy reminders, recall during AI work, skit interruption and timing fixes | Keep old preferences, reminders and skits readable |
| 2.6.2 | One-ear attention, gaze, breathing, settling, ledge drape, tail-length responses and wake variants | Respect eye cover, typing and requested poses |
| 2.6.3 | Box ambush, Red Light, Green Cat, catch, paper flicks and feather tug | Pass clicks through, support box play at the bar and demonstrate real gestures |
| 2.6.4 | Fish and leaf gifts, following sunlight, a box swallowing yarn and late-night drowsiness | Let a gesture change the ending and finish gracefully without input |
| 2.6.5 | Favorite toy and corner, resuming after a break and overnight reunions | Separate residents and drop stale or relocated coordinates |
| 2.6.6 | Independent AI tasks, renewals, approvals and several helpers together | Preserve source-only clients and keep approvals tied to their task |
| 2.6.7 | A five-minute visit from a second cat | Invite a built-in, saved or one-off code guest without changing the resident |

Start from **Play → Play together**. Hold still as the cat sneaks closer. Turn towards it and then away. Nudge yarn back to the cat or flick paper in any direction. Pull gently after a paw catches a feather. Look for a paw at the box rim and try the same side again. All these gestures work with the mouse buttons up. **Play guide** demonstrates eleven gestures, including the box, paper and stalking games. Spontaneous scenes need no unlocks. Quiet mode still accepts manual invitations.

In **Play → Invite a cat for 5 minutes → Invite with a share code…**, paste a `MIKAN1-` or `MIKAN2-` cat code. The two cats greet each other, play catch, chase, wash and nap. Choose **End visit** to stop early. Visits require the desktop. The [life and visitor suite](../../Tests/LifeTests.swift) exercises transitions, timing and cleanup. The Mac `--visit-run` and Windows `guest.py windows --qa` checks additionally cover window ownership, visibility, click-through and code invitations.

### Five motion and play passes

These changes are in the same development build. The five passes do not assign version numbers. The [motion regression suite](../../Tests/NewMotionTests.swift) checks the transitions alongside the existing action and catalog tests.

| Pass | What to try | What to check |
| --- | --- | --- |
| 1. Tail pursuit | Play the tail action with all three tail lengths. Repeat with a short-legged cat. | The outside feet take wider steps. The tip stays attached. A bobtail looks for it. The desktop can end with a nibble, a wobble, a wash, a sneeze or a cuddle. |
| 2. Daily movement | Watch a loaf settle, a window lounge, a box landing and a long nap. Interrupt a belly-up nap. | Paws drape in sequence, a broad cat wriggles into the box, the limbs fold back before waking. In free time watch for a brief dash and small distractions. |
| 3. Invitations | With the cat seated, sweep twice above the ears, move up and down beside a cheek, or trace a circle just outside the body. Stroke the moving tail tip and move away between passes. | Follow the eyes and ear first. The third touch depends on tail and temperament. In spontaneous play wait for a freeze or sweep the ball as it enters or leaves the box. No press or drag is needed. |
| 4. A visit | Watch a visit past the first chase. Try a bobtail resident as well. | The visitor follows the visible tip or sniffs. One yawn follows another. Both turn to a corner and make room to sleep. |
| 5. Optional AI | With a partner, start a job, add a second task, request approval, report an error and resume the same task while the beetle is visible. Finish from the working screen. | The helper tugs before the cat looks up. Watch the repair taps, visor, celebration and stretch. A still-valid parked game can then resume. |

For the pointer games choose **Follow** with autonomous play enabled or **Roam**, use an ordinary arrow and wait until the cat settles away from typing, menus and other toys. A single slow approach should still let the cat back up. An unanswered invitation should end on its own.

Recall the cat and start a job in separate runs. Try both mid-turn and with the tip tucked under the chin. The tail should stay in frame and the front paws should come down before the panel opens. Switch from pursuit to the feather and watch the cat retract the swatting paw as it crouches for the first pounce.

### Developer motion lab

Run the [Mac launcher](../../motion-lab.sh) from the project root with `./motion-lab.sh`. Use `--build` to compile only or `--check` for a Metal replay test. You can also open `.build/Mikan-Lab.app` directly in Finder. With the existing Windows tools and VM, run `bash Windows/build.sh --lab`, then `python3 Windows/guest.py lab`. The executables in `.build/windows/lab/` are independent of the normal build and installer.

Choose the same cat, temperament, seed and frame on both systems. Watch all three tails side by side, or inspect a single tail. Use the slider, pause, step, loop and 0.25–2× speeds. Enter any seed from 0 to 9999. Changing actions rewinds the timeline. Changing coats or temperaments preserves the frame. Enable fixed view and bones to see the desktop crop as a dashed outline. The extra margin reveals any clipped tail tips. Disabling fixed view centers the pelvis. Green and orange distinguish supporting and lifted pads, yellow estimates the center of mass, and mint tracks the tip. Save a reference frame to overlay the bones in pink. It stores joint data and a label locally in `motion-reference.json` beside the Mac lab app or `motion-reference.dat` beside the Windows lab. The lab uses synthetic input and never saves desktop images. Check actual ledges, hover behavior and window ownership separately in the app.

## Local graphical checks

On a Mac with Metal, run `MIKAN_PIXEL_REFERENCE=41b4af6 ./test.sh` to include the [catalog pixel regression](../../Tests/CatalogPixels.swift). It exports the specified local Git revision and uses the same GPU and optimization settings for both versions. With a thirteen-cat reference it compares 6,435 BGRA frames and checks 873 additions for visible output. Use `MIKAN_PIXEL_REFERENCE=550660f ./test.sh` for the pre-feature fourteen-cat baseline. That compares 6,930 frames across the original 55 previews, three sizes and three sample times, plus 378 visibility checks for the three new lessons. A full 58-preview reference compares all 7,308 frames.

Use a logged-in graphical session with Metal. The QA bundle has its own identifier and does not save preferences. Each process exits after its check.

```sh
./build.sh --qa
qa=.build/Mikan-QA.app/Contents/MacOS/Mikan
"$qa" --preview-ginkgo --input-run
"$qa" --preview-ginkgo --motion-run
"$qa" --preview-ginkgo --habits
"$qa" --hover-run
"$qa" --preview-ginkgo --top-run
"$qa" --preview-ginkgo --studio-run
"$qa" --preview-ginkgo --actions-run
"$qa" --preview-ginkgo --actions-run --english
"$qa" --preview-ginkgo --guide
"$qa" --preview-ginkgo
"$qa" --hover-run --eraser
"$qa" --hover-run --outline
"$qa" --preview-ginkgo --outline --bird
"$qa" --guide --sulk
"$qa" --sulk-run
"$qa" --preview-ginkgo --navigation-run
"$qa" --preview-ginkgo --navigation-run --english
```

Skits QA sends ⌘V, ⌘A, ⌘C, ⌘X, ⌘Z and ⇧⌘Z to the blank import sheet using a private pasteboard. Navigation QA drags the custom bar size slider and saves `.build/top-custom-size.png`. Reminder QA checks clearance at 32, 64, 120 and 184 pt. It checks errors, cancellation and draft creation, then verifies butterfly tracking, prop fade-out, paw taps and speech during playback. Inspect `.build/skit-*.png`, `.build/filter-*.png` and `.build/studio-chin-on.png`.

- The two navigation runs click through all four sections and both pairs of linked pages. They check that preferences stay unchanged, preview practice still works and each section remembers its last page. Screenshots are saved as `.build/navigation-*.png` on macOS 14.4 and later.
- The first run posts three clicks and a scroll only to the test app's event queue. It checks the matching actions and loads twenty synthesized sounds.
- The second replays a pointer path for about six seconds after warm-up. Compare `present` intervals across runs on the same display. `callback` measures display intervals and `main work` measures the work within each main-thread callback. The separate `drawable wait` and `encode` measurements cover background acquisition and subsequent encoding. Offline MP4 frame rates do not measure desktop performance.
- The third run switches cats and exercises pause and resume. On macOS 14.4+ it also captures its own windows to `.build/`. Inspect `appearance.png` before using it as [the settings screenshot](../media/settings.png).
- The fourth run (macOS 14.4+) measures the alpha of the QA overlay alone before, during and after a synthetic hover. It leaves the physical pointer and other windows untouched.
- The fifth run checks 35 actions in two menu groups, three sizes, click-through, recall and disabled zones. Inspect the individual scene previews and the cat layer in `.build/top-*.png` on macOS 14.4+.
- The sixth run uses temporary preferences for recipe recovery and the library limit. It checks file and PNG drops, editor focus, Select All, multiline paste and import, four Metal previews, thumbnail updates, menu switching and deletion. It reopens a saved cat, drags laziness twice, then affection twice, and alternates between them. All five sliders must respond on the first movement, update the draft on release and leave the saved recipe unchanged on cancel. Check that mouse release leaves no focus ring on the track and that the keyboard focus indicator moves with the thumb. Inspect `.build/studio-*.png` on macOS 14.4+.
- The seventh run checks gesture lessons and the eighth one checks the motion and sound tab.
- [Shared action checks](../../Tests/SharedActionTests.swift) cover preview mappings, requests on both bars, zone filters, drinking and pounce landings.
- Repeat the hover test with `--eraser` and `--outline` to check the target, outer silhouette and recovery. Use `--outline --bird` to inspect the hover settings and bird rehearsal together. Use `--guide --sulk` for lesson eight and `--sulk-run` for one complete chase, protest, walk away and return.
- [Companion checks](../../Tests/Companion22Tests.swift) cover the diagonal speed cap, contact drift, modes, games and key positions. [Window checks](../../Tests/WindowPlayTests.swift) cover both approach directions, the order of paw contacts, 21 random activities on a rim and delayed hover clearance. [Resting pose checks](../../Tests/ReposeTests.swift) cover looking up after a run, short ledges, landing before tucking, tail length and paw clearance.
- [Interaction tests](../../Tests/NextTests.swift) cover six temperaments at 30/60/120 Hz, the full chase and return, early recall, touch, ball passes, toys, shared edges and pause rules. They also check bird takeoff order, contact points, tail clearance and physical yielding on hover.
- [Exploration tests](../../Tests/ExplorationTests.swift) cover nine speed and stride pairs, gestures, twelve simulated minutes per mode, seven encounters, both yarn outcomes, eye covering and bar visits.

For a desktop change, also try an edge of the screen, a second display when available, switching Spaces and quitting with the custom cursor enabled. Automated display bounds cannot verify a physical screen hand-off.

## Local agent protocol and checks

Enable integration in **Work → Alerts & Agent**. Percent-encode query values. Set `MIKAN_SHARE_CODE` to a complete Studio share code. Other apps can also open these three links while the bridge is enabled. Links require no token.

```sh
open 'mikan://notify?title=QA&text=Hello&action=water&sticky=1&placement=auto'
open 'mikan://status?state=working&source=Codex&ttl=60'
open "mikan://import-cat?code=$MIKAN_SHARE_CODE"
```

HTTP binds only to `127.0.0.1`. The preferred port is `48291`, with a system-assigned fallback. While running, `~/.mikan/bridge.json` holds `port` and `token` with mode `0600`. Disabling or quitting normally removes it. The 32 random token bytes are stored as hex under `mikan.bridgeToken.v1`. Reset invalidates the previous token immediately. Every endpoint including health requires `Authorization: Bearer <token>`. Send one HTTP/1.1 request per connection. POST uses UTF-8 JSON with Content-Length and a 65,536-byte limit. Authentication failures return 401, invalid payloads 400, oversized bodies 413 and unknown routes 404.

| Route | Example body | MCP tool |
| --- | --- | --- |
| `GET /v1/health` | — | — |
| `POST /v1/notify` | `{"id":"demo","text":"Ready","action":"celebrate","callbackUrl":"https://example.com/session"}` | `mikan_say`, `mikan_remind` |
| `POST /v1/status` | `{"state":"working","source":"QA","ttl":60}` | `mikan_set_status` |
| `POST /v1/script` | `{"steps":[{"op":"move","side":"right"},{"op":"prop","kind":"cup","duration":2},{"op":"say","text":"Hi","duration":2}]}` | `mikan_run_script` |
| `POST /v1/cat/preview` | `{"recipe":{"name":"Mikan","fur":"#FFB062"}}` / `{"code":"MIKAN1-…"}` | `mikan_preview_cat` |
| `POST /v1/dismiss` | `{"id":"demo"}` | — |

- Health returns the version, activity scope, current top placement and online flag. Notifications return an `id` for dismissal. Avoid the `local-` and `status-` prefixes and the task card format `status@<task_id>/<source>`. Other existing IDs such as `status@home` remain valid. Supported fields include `title`, `text`, `source`, `action`, `sticky`, `urgent`, `retryMinutes`, `snoozeMinutes` (both accept 1–1440 minutes, the latter is retained for backward compatibility) and `placement` (`auto`, `followCat`, `alwaysTopRight`). `mikan_remind` defaults to a sticky card with five-minute retries until dismissed with **知道了**. A user click can open a `callbackUrl` (or `callback` in links) only if [CompanionMessage.allowedCallback](../../Sources/Core/Reminder.swift) accepts the address.
- The `state` values are `idle`, `thinking`, `working`, `waitingApproval`, `error` and `done`. Presence lasts 60 seconds by default. Optional `ttl` is 1–86400 seconds. Notifications have no additional deadline by default. The approval card has its own lifetime. Without an explicit `ttl`, it replays at `retryMinutes` intervals until acknowledged, dismissed or replaced by another status with the same `source` and optional `task_id`. Preview also accepts a Studio JSON object or complete recipe directly. Saving requires user confirmation.
- Scripts take 1–16 steps and up to 30 seconds. A `move` takes one second and accepts `side` left, right, notch or pointer. Poses and props use the [script catalog](../../Sources/Core/ActionScript.swift). A `say` takes up to 240 characters of `text`. These last three steps use positive `duration` in seconds. A `wait` uses `seconds`. Pointer avoidance or recall interrupts playback.
- The [MCP server](../../scripts/mikan_mcp.py) handles newline-delimited JSON-RPC over stdio. Settings inserts the installed script path in `mcpServers.mikan` for both the prompt and plain JSON. The client merges its configuration. An explicit source overrides `MIKAN_SOURCE`, followed by the client name or title. Inferred names are limited to 32 characters. Use `mikan_set_status` with `waitingApproval` and send the next status for that same task to clear its card. Initialization and the first three tool descriptions include proactive suggestions by default. Set `MIKAN_AUTO_NOTIFY=0` and reload to disable them.

The 28 `pose.kind` choices are peek, sit, hop, pat, roll, stretch, puff, wash, keyboard, sleep, console, dazed, loaf, nuzzle, caress, knead, belly, beg, pray, shake, scratch, tail, blep, sneeze, hiss, sploot, yawn, startle. The 10 `prop.kind` choices are cup, pill, heart, bowl, water, fish, yarn, box, butterfly, bird. The keyboard only animates taps. After adding options, run `./test.sh`. If the MCP catalog check detects changes, copy the generated `.build/mikan_mcp.py` over `scripts/mikan_mcp.py` and rerun the checks.

### Parallel status updates

Use a stable `task_id` of 1–64 ASCII letters, digits, `.`, `_` or `-` for a task within one source. Without an ID, the existing source-only status and its card ID stay intact. A heartbeat may only extend a matching, unexpired `working` or `thinking` state. Omit the title, message and callback. A late heartbeat cannot bring a task back or dismiss its approval. A status callback still needs a user click and an allowed URL. No window search or automatic approval takes place.

Send the following as five separate requests to `POST /v1/status` or five calls to `mikan_set_status`. The fourth update leaves the review card alone. Only the fifth clears it.

```jsonl
{"source":"Codex","task_id":"build.1","state":"working","ttl":120}
{"source":"Codex","task_id":"review.2","state":"waitingApproval","title":"Review"}
{"source":"Codex","task_id":"build.1","state":"working","heartbeat":true,"ttl":120}
{"source":"Codex","task_id":"build.1","state":"done"}
{"source":"Codex","task_id":"review.2","state":"idle"}
```

```sh
./test.sh
python3 Tests/test_mikan_mcp.py
./build.sh --offline
./build.sh --qa
.build/Mikan-QA.app/Contents/MacOS/Mikan --visit-run
.build/Mikan-QA.app/Contents/MacOS/Mikan --preview-ginkgo --reminders-run
.build/Mikan-QA.app/Contents/MacOS/Mikan --preview-ginkgo --office-run
python3 Tests/test_mikan_mcp.py --live
swiftc -swift-version 5 -whole-module-optimization -typecheck -I Windows/Bridge Sources/Core/*.swift Sources/Geometry/*.swift Windows/MotionBridge.swift Windows/Workbench.swift Windows/PropFrames.swift
python3 Windows/shader.py
python3 scripts/verify.py
git diff --check
```

The shell suite runs the [scheduler and performance tests](../../Tests/ReminderTests.swift) and [protocol tests](../../Tests/AgentBridgeTests.swift). The [integration test](../../Tests/test_mikan_mcp.py) checks initialization, all five tools, source detection and local discovery with a mock. The `--live` option checks status-driven approvals, port fallback, credential rotation and cleanup with isolated QA preferences. It temporarily occupies port 48291 if free. Otherwise it leaves the existing listener alone and uses only the port announced by QA. Inspect the card, prop, settings and Studio captures in `.build/reminders-*.png`. The overlay stays click-through. QA interacts only with its own cards, settings and editor.

The [Windows build and test guide](../../Windows/README.md) covers both target architectures, the Direct3D paw and shadow checks, the four settings sections and isolated wizard tests. The [shared tests](../../Tests/MotionTests.swift) exercise continuous scrolling, reversal, fixed support and release at 30, 60 and 120 Hz. Use the regular user account in the guest.

## Media

| Command | Output |
| --- | --- |
| `./studio.sh focus hover glance keys` | Metal pixel check, light and dark hover comparison still and video, four reactions and key positions |
| `./studio.sh gestures finds rebound privacy` | Gesture lessons, six props, a rebound close-up and simulated typing with eye covering |
| `./studio.sh life practice pursuit` | New cat GIF, typing practice and diagonal sprint |
| `./studio.sh ledge visits` | Window and editor jumps, six window visits and a still |
| `./studio.sh cover` | Classic swat and stretch animation and still. Overwrites the current README cover. |
| `./studio.sh film` or `./studio.sh ginkgo` | A 60 fps demonstration with both caption languages |
| `./studio.sh cats` | The settings portrait strip and Ginkgo still |
| `./studio.sh art` | The application icon and Mikan still |
| `./studio.sh activities` | Independent actions and a simulated typing session in `Preview/Activities.mp4` |
| `./studio.sh together sulk bird` | Render six short scenes, a long chase and a bird encounter at 60 fps in `Preview/` |
| `./studio.sh sulk-loop bird-loop` | Rebuild the silent chase and bird loops and their reduced-motion stills in `docs/media/` |
| `./studio.sh steps` | A local half-speed contact study in `Preview/` |
| `./studio.sh poses` or `./studio.sh bench` | Local pose sheet or renderer timing samples |

[Studio](../../Tools/Studio.swift) uses the same Metal code as the app. [The demonstration](../../Tools/Artwork.swift) shortens the wait for sleep. The [classic cover](../../Tools/Cover.swift) frames two independent simulations.

The cover introduced in 2.2 uses a separate 9.4-second loop. The yarn rebound on the left and simulated Pinyin and eye covering on the right share a timeline. The GIF runs at 20 fps at 960 × 300. The still captures the jump and covered eyes together. Use `./studio.sh rebound privacy` to export the two individual clips at normal speed.

## Prepare a local distribution

```sh
python3 scripts/package.py
(cd dist/public && shasum -a 256 -c SHA256SUMS)
```

[The packager](../../scripts/package.py) checks the full repository manifest and bilingual documentation. The release asset `Mikan-source.zip` omits only the demos in `docs/media/`. It includes the source, build resources, tests and [license](../../LICENSE) for both platforms. Documents in the ZIP load GIFs, videos and screenshots online from the matching release tag. Clone the repository to view these offline. The repository READMEs keep their relative links.

The script extracts the source ZIP, checks the documentation, runs the tests and builds the app from that copy. It verifies the unpacked `Mikan-macOS-arm64.zip`, architecture, signature and bundled license. Both archives and the checksums land in `dist/public/`. It never uploads or notarizes a build. Signing the update feed is a separate local step. The [CI workflow](../../.github/workflows/check.yml) runs the same packaging check and compiles the QA app without opening windows.
