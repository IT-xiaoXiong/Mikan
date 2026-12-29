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

## Local graphical checks

On a Mac with Metal, run `MIKAN_PIXEL_REFERENCE=b6ca1b7 ./test.sh` to include the [catalog pixel regression](../../Tests/CatalogPixels.swift). It exports the specified local Git revision and uses the same GPU and optimization settings for both versions. It compares 3,564 BGRA frames across nine cats, 44 previews, three sizes and three sample times.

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
"$qa" --preview-ginkgo --guide
"$qa" --preview-ginkgo
```

- The first run posts three clicks and a scroll only to the test app's event queue. It checks the matching actions and loads thirteen synthesized sounds.
- The second replays a pointer path for about six seconds after warm-up. Compare `present` intervals across runs on the same display. `callback` measures display callbacks, while `main work` ends at renderer submission. Offline MP4 frame rates do not measure desktop performance.
- The third run switches cats and exercises pause and resume. On macOS 14.4+ it also captures its own windows to `.build/`. Inspect `appearance.png` before using it as [the settings screenshot](../media/settings.png).
- The fourth run (macOS 14.4+) measures the alpha of the QA overlay alone before, during and after a synthetic hover. It leaves the physical pointer and other windows untouched.
- The fifth run checks 30 actions in two menu groups, three sizes, click-through, recall and disabled zones. Inspect the individual scene previews and the cat layer in `.build/top-*.png` on macOS 14.4+.
- The sixth run uses temporary preferences for recipe recovery and the library limit. It checks file and PNG drops, editor focus, Select All, multiline paste and import, four Metal previews, thumbnail updates, menu switching and deletion. It reopens a saved cat, drags laziness twice, then affection twice, and alternates between them. All five sliders must respond on the first movement, update the draft on release and leave the saved recipe unchanged on cancel. Check that mouse release leaves no focus ring on the track and that the keyboard focus indicator moves with the thumb. Inspect `.build/studio-*.png` on macOS 14.4+.
- The seventh run checks gesture lessons and the last one checks the motion and sound tab.
- [Shared action checks](../../Tests/SharedActionTests.swift) cover preview mappings, requests on both bars, zone filters, drinking and pounce landings.
- [Companion checks](../../Tests/Companion22Tests.swift) cover the diagonal speed cap, contact drift, modes, games and key positions. [Window checks](../../Tests/WindowPlayTests.swift) cover both approach directions, the order of paw contacts, 17 random activities on a rim and delayed hover clearance.
- [Exploration tests](../../Tests/ExplorationTests.swift) cover nine speed and stride pairs, gestures, twelve simulated minutes per mode, six props, both yarn outcomes, eye covering and bar visits.

For a desktop change, also try an edge of the screen, a second display when available, switching Spaces and quitting with the custom cursor enabled. Automated display bounds cannot verify a physical screen hand-off.

## Media

| Command | Output |
| --- | --- |
| `./studio.sh focus glance keys` | Metal pixel check, hover comparison, four-reaction video and key positions |
| `./studio.sh gestures finds rebound privacy` | Gesture lessons, six props, a rebound close-up and simulated typing with eye covering |
| `./studio.sh life practice pursuit` | New cat GIF, typing practice and diagonal sprint |
| `./studio.sh ledge visits` | Window and editor jumps, six window visits and a still |
| `./studio.sh cover` | Classic swat and stretch animation and still. Overwrites the current README cover. |
| `./studio.sh film` or `./studio.sh ginkgo` | A 60 fps demonstration with both caption languages |
| `./studio.sh cats` | The settings portrait strip and Ginkgo still |
| `./studio.sh art` | The application icon and Mikan still |
| `./studio.sh activities` | Independent actions and a simulated typing session in `Preview/Activities.mp4` |
| `./studio.sh steps` | A local half-speed contact study in `Preview/` |
| `./studio.sh poses` or `./studio.sh bench` | Local pose sheet or renderer timing samples |

[Studio](../../Tools/Studio.swift) uses the same Metal code as the app. [The demonstration](../../Tools/Artwork.swift) shortens the wait for sleep. The [classic cover](../../Tools/Cover.swift) frames two independent simulations.

The 2.2 README uses a separate 9.4-second loop. The yarn rebound on the left and simulated Pinyin and eye covering on the right share a timeline. The GIF runs at 20 fps at 960 × 300. The still captures the jump and covered eyes together. Use `./studio.sh rebound privacy` to export the two individual clips at normal speed.

## Prepare a local distribution

```sh
python3 scripts/package.py
(cd dist/public && shasum -a 256 -c SHA256SUMS)
```

[The packager](../../scripts/package.py) writes the reviewed files to `Mikan-source.zip`, extracts them, runs the tests and builds the app from that copy. It verifies the unpacked `Mikan-macOS-arm64.zip`, architecture, signature and bundled [license](../../LICENSE). Both archives and the checksums land in `dist/public/`. It never uploads or notarizes a build. Signing the update feed is a separate local step. The [CI workflow](../../.github/workflows/check.yml) runs the same packaging check and compiles the QA app without opening windows.
