# Feature Sync & Extension Development Guide (For Developers and AI Assistants)

[Home](../../README.md) · **English** · [简体中文](../zh-CN/feature-sync-checklist.md) · [Development](development.md) · [AI Agent Guide](../../AGENTS.md)

Mikan drives **official cats**, **Cat Studio (DIY)**, **desktop behaviors**, **Top Playground (menu bar / taskbar)**, **user custom skits**, **MCP tools**, and **macOS / Windows hosts** from one shared core. After the extensible architecture refactor, adding breeds, coats, actions, poses, and props converges on a small set of single sources of truth; follow this guide so every host and DIY surface stays in sync.

Automated checks in [Contracts.swift](../../Tests/Contracts.swift) and [verify.py](../../scripts/verify.py) guard against missed updates.

---

## 1. Adding a Cat Breed, Anatomy Trait, Coat Pattern, Heterochromia, Mask, or Accessory

When adding an official cat in [Cat.swift](../../Sources/Core/Cat.swift) or extending `CatTraits` in [Traits.swift](../../Sources/Core/Traits.swift) (such as folded ears `fold`, short legs `legs`, body/skull width `width`/`skull`, long hair `mane`, `TailStyle`, heterochromia `eye2`, independent `socks`/`whiteChin`, `Marking`, or hats/neckwear), sync every row below:

| Sync point | Target files | Required update |
| --- | --- | --- |
| **Single appearance evaluation** | [Appearance.swift](../../Sources/Core/Appearance.swift), [Options.swift](../../Sources/Core/Options.swift) | Resolve anatomy and material (`CatMaterial.legacy` / `.recipe`) once per frame via read-only `ResolvedAppearance`, passing the same snapshot to `Rig` and `RigPacking` without scattered breed checks |
| **Studio model & AI prompt** | [CustomCat.swift](../../Sources/Core/CustomCat.swift) | Add backward-compatible optional stored properties to `CustomCatRecipe`, update `aiPromptTemplate`, and add inspiration presets if appropriate |
| **Versioned share codes** | [RecipeShareCode.swift](../../Sources/Core/RecipeShareCode.swift), [codec.zig](../../Windows/codec.zig) | Keep legacy `MIKAN1-` (16/19-byte) codes 100% readable/writable when no extended fields are used; emit versioned `MIKAN2-` for extended genes and verify Swift ↔ Zig round trips |
| **Rig, shader & zero-diff** | [Rig.swift](../../Sources/Geometry/Rig.swift), [RigPacking.swift](../../Sources/Geometry/RigPacking.swift), [Mikan.metal](../../Resources/Mikan.metal) | Reuse existing custom uniform slots when possible. Keep the 373-vector contract in sync and verify zero pixel diff for all existing catalog previews |
| **Both UIs & frozen Windows layout** | [CatStudioView.swift](../../Sources/Mac/CatStudioView.swift), [studio.c](../../Windows/studio.c), [settings.h](../../Windows/settings.h), [Interface.json](../../Resources/Interface.json) | Add matching controls and bilingual strings; keep Windows inspiration template IDs separated from personality presets (`100+`); **never alter frozen `Options9` (884 bytes)**—store new per-cat or extended settings in the ID-indexed extension layer |
| **Contracts and tests** | [Contracts.swift](../../Tests/Contracts.swift), [CustomCatTests.swift](../../Tests/CustomCatTests.swift) | Keep official-trait coverage, AI prompt keys, legacy JSON decoding, share-code round trips, and pixel regression green |

---

## 2. Adding a Desktop Action or Top Playground Scene

When adding a new action in [Companion.swift](../../Sources/Core/Companion.swift) (`Pastime`), [ActivityPose.swift](../../Sources/Core/ActivityPose.swift), or [Repose.swift](../../Sources/Core/Repose.swift), follow the single-manifest workflow:

| Sync point | Target files | Required update |
| --- | --- | --- |
| **Single ordered action manifest** | [SharedActions.swift](../../Sources/Core/SharedActions.swift), [TopStage.swift](../../Sources/Core/TopStage.swift) | Append new `TopScenario` raw IDs at the end only (**never renumber existing IDs**) and add one entry to `TopActionSpec`, which derives `activities`, groups, zone/filter rules, `fit` headroom, `pastime`, and `sharedPose` |
| **Desktop-only exemption** | [SharedActions.swift](../../Sources/Core/SharedActions.swift) | If the action strictly requires desktop geometry (such as keyboard typing, window ledge perch, or pointer chase), register it in `TopScenario.desktopOnlyPastimes` with a short comment |
| **Explicit previews & Windows export** | [PreviewCycle.swift](../../Sources/Core/PreviewCycle.swift), [Sounds.swift](../../Windows/Sounds.swift), [Settings.swift](../../Sources/Mac/Settings.swift), [App.swift](../../Sources/Mac/App.swift), [desktop.c](../../Windows/desktop.c) | Use explicit `switch` cases for `Demo ↔ Pastime` (never integer-offset math); export Windows enums/menu order via `Windows/Sounds.swift` while checking `BAR_GAME` slot bounds; sync bilingual strings in `Interface.json` |
| **Contract & rotation tests** | [Contracts.swift](../../Tests/Contracts.swift), [SharedActionTests.swift](../../Tests/SharedActionTests.swift) | Keep raw ID snapshots, full action coverage (mapped or exempted), all 32 zone×filter combinations, and full rotation tests passing |

---

## 3. Adding Decoupled Skit Poses, Sticker Props, and Custom Skits

The Custom Skit editor, AI skit prompt, `MIKANACT1-` share codes, custom reminder actions, and `mikan-mcp` share one pose/prop registry:

| Sync point | Target files | Required update |
| --- | --- | --- |
| **Pose & prop registry** | [ActionScript.swift](../../Sources/Core/ActionScript.swift) | Add poses to `ScriptPoseSpec.catalog` (`key`, display name, linked `Pastime`, recommended `defaultDuration`, and `topFit`) or sticker props to `ScriptPropSpec.catalog` (`key`, name, `WorldActorKind`, offset, and scale). Never rename existing keys |
| **Fluid transitions, reactions & cues** | [Delivery.swift](../../Sources/Core/Delivery.swift) | Delegate linked `Pastime` poses to `p.activity.play` + `stagePosture`; maintain step fade-in/fade-out easing, cross-step damping, prop reveal/fade easing, prop-specific gaze/reactions, and `performance.cue(after:)` audio cues |
| **Sandbox, UI & cross-host sync** | [CustomAction.swift](../../Sources/Core/CustomAction.swift), [CustomActionSheet.swift](../../Sources/Mac/CustomActionSheet.swift), [mikan_mcp.py](../../scripts/mikan_mcp.py), [codec.zig](../../Windows/codec.zig), [Interface.json](../../Resources/Interface.json) | Editor pickers and AI prompts read directly from the registry; keep `MIKANACT1-` strictly sandboxed (1–16 steps, <= 30 s, no URLs/callbacks/approvals/raw key events); sync MCP tool docs, Windows parsing, and bilingual strings. Note: the visual Custom Skit library UI and `MIKANACT1-` share codes are currently macOS-only, while Windows shares the 28-pose / 10-prop `ActionScript` runtime and `codec_script` |

---

## 4. Multi-Instance Decoupling, macOS Native Text Inputs, and Typing Rules

### 4.1 Multi-Instance & Event Delivery Boundaries
- **Identity isolation**: per-cat runtime state (such as `Temper` in [Companion.swift](../../Sources/Core/Companion.swift)) must detect switches via `ResolvedAppearance.identityKey`, never bare `coatIndex`; local custom cats must persist stable unique IDs.
- **Clock vs. delivery split**: [MessageDirector.swift](../../Sources/Core/MessageDirector.swift) advances wall-clock state via `step(now:placement:) -> DirectorPulse` and delivers to a target `Motion` via `apply(_:to:)`, keeping multi-cat routing clean.

### 4.2 macOS Text Input & Clipboard Privacy Rules
- Any multiline JSON, AI reply, or share-code field must reuse the native `NSTextView` wrapper in [PlainTextEditor.swift](../../Sources/Mac/PlainTextEditor.swift) (smart quotes/dashes disabled, auto-focus on show, built-in `⌘A/⌘C/⌘X/⌘V/⌘Z/⇧⌘Z` handling, and `PlainTextEditor.Controller` for explicit Paste buttons so undo stays intact) together with the standard `Edit` menu in [App.swift](../../Sources/Mac/App.swift).
- Import controls must open an explicit editable text box for user input / `⌘V` rather than silently reading `NSPasteboard.general` on button tap.

### 4.3 Typing and Letter Bubbles
- Check [Mac options](../../Sources/Core/Options.swift) and [Windows preferences](../../Windows/settings.h). New installs default to **Hearts** with **Strict field detection** off. Keep strict detection on for **Letters** when upgrading from versions without a separate switch. Read `Options1`–`Options8` on Windows, preserve explicit choices, and write frozen `Options9` plus the extended preference layer.
- Test live typing separately from **Try keys**. Only **Letters** with the desktop keyboard open may show physical A–Z positions. Test Pinyin and Space (heart) without reading candidates or editor text. Check that the menu bar and taskbar use rhythm only.
- With strict detection on, check ordinary multiline editors, limited to native controls on Windows. With it off, also check single-line inputs, Mac search fields, and confirmed desktop focus. In a browser, [Windows UI Automation](../../Windows/typing_focus.c) must confirm a focused non-password Edit control. Unknown focus and timeouts give rhythm only. A detected password makes the cat cover its eyes.
- Check [Mac](../../Sources/Mac/Typing.swift) callbacks and the single held-key fallback with existing permissions. On [Windows](../../Windows/desktop.c), keep sampling hook-free. Test short and overlapping taps without guessing a letter when the sample is ambiguous.

---

## 5. Changing `CatParams` Uniform Layout

If appending a new header `float4` is unavoidable (append after custom fields; never shift existing official fields):

1. Sync all 5 files: `Sources/Geometry/RigPacking.swift`, `Resources/Mikan.metal`, `Tests/Contracts.swift`, `Windows/pet_host.h`, `Windows/shader.py`.
2. Update the vector counts in [architecture.md](architecture.md) and [zh-CN/architecture.md](../zh-CN/architecture.md).
3. Run `MIKAN_PIXEL_REFERENCE=<baseline> ./test.sh` to verify zero pixel diff across all official cats.

---

## 6. Required Verification Commands

```sh
./test.sh
./build.sh --offline
python3 Windows/shader.py
python3 scripts/verify.py
git diff --cached --check
```
