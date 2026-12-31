# Mikan AI Coding Agent Guide

When modifying this repository as an AI coding assistant, follow these mandatory synchronization rules so official features, Cat Studio (DIY), Top Playground (menu bar / taskbar), Custom Skits, MCP tools, and Windows stay in lockstep automatically.

See the full bilingual checklists in [Feature Sync Checklist (EN)](docs/en/feature-sync-checklist.md) and [特性联动同步清单 (ZH-CN)](docs/zh-CN/feature-sync-checklist.md).

## 1. Adding or Changing Cat Breeds, Coats, Traits, or Accessories

Whenever you add or modify any official cat (`Coat`), anatomy trait (`CatTraits`: `fold`, `legs`, `width`, `skull`, `ears`, `mane`, `bobtail`, `TailStyle`), marking (`Marking`), heterochromia (`eye2`), local white mask (`socks`, `whiteChin`), or accessory (`CatHat`, `CatNeck`):

1. **Single Appearance Evaluation (`Sources/Core/Appearance.swift`)**: resolve anatomy and material (`CatMaterial.legacy` vs `CatMaterial.recipe`) through `Options.resolvedAppearance` so `Rig` and `RigPacking` consume one snapshot per frame without scattering breed-specific checks.
2. **Sync Cat Studio Core & Share Codes (`Sources/Core/CustomCat.swift`, `Sources/Core/RecipeShareCode.swift`, `Windows/codec.zig`)**: expose new fields on `CustomCatRecipe` as backward-compatible optional stored properties, update `CustomCatRecipe.aiPromptTemplate`, keep `MIKAN1-` 16/19-byte codes 100% readable/writable when no extended fields are used, and emit versioned `MIKAN2-` for extended genes.
3. **Preserve Official Zero-Diff & Frozen Windows `Options9` (`Sources/Geometry/RigPacking.swift`, `Resources/Mikan.metal`, `Windows/settings.h`, `Windows/settings.c`)**: never alter rendered pixels of existing official cats; never change frozen Windows `Options9` (884-byte) layout—store additional per-cat or extended settings in the ID-indexed extension layer.
4. **Sync Both Host UIs (`Sources/Mac/CatStudioView.swift`, `Windows/studio.c`, `Resources/Interface.json`)**: add matching controls and bilingual labels. Keep Windows inspiration template IDs separated from personality preset IDs (`100+`).
5. **Pass Contract Guards (`Tests/Contracts.swift`, `Tests/CustomCatTests.swift`)**: verify official breed trait coverage, AI prompt keys, legacy JSON decoding, and `MIKAN1-` / `MIKAN2-` cross-codec round trips.

## 2. Adding or Changing Actions, Poses, Props, or Custom Skits

Whenever you add or modify a desktop action (`Pastime`, `Demo`, `ActivityPose`, `Repose`), a top-bar scene (`TopScenario`), or a skit pose/prop (`ScriptPoseSpec`, `ScriptPropSpec`):

1. **Single Top Action Manifest (`Sources/Core/SharedActions.swift`)**: register playable top-bar actions in the ordered `TopActionSpec` manifest (which derives `TopScenario.activities`, `groups`, `games`, `pastime`, `sharedPose`, `name`, `fit`, `headroom`, `allows`, and `Windows/Sounds.swift` exports). Append new `TopScenario` raw values at the end only—never renumber existing IDs.
2. **Explicit Desktop-Only Exemptions (`Sources/Core/SharedActions.swift`)**: if an action physically requires desktop geometry (such as keyboard typing, window ledge perch, or pointer chase), register it in `TopScenario.desktopOnlyPastimes` with a short comment.
3. **Explicit Preview Mapping (`Sources/Core/PreviewCycle.swift`)**: use explicit `switch` cases for `Demo ↔ Pastime` (never integer-offset arithmetic) and keep `Tests/Contracts.swift` raw ID snapshots passing.
4. **Single Skit Pose & Prop Registry (`Sources/Core/ActionScript.swift`, `Sources/Core/Delivery.swift`, `Sources/Core/CustomAction.swift`)**:
   - Register reusable in-place poses in `ScriptPoseSpec.catalog` (with `key`, `name`, linked `Pastime`, `defaultDuration`, and `topFit`) and sticker props in `ScriptPropSpec.catalog` (with `key`, `name`, `WorldActorKind`, offset, scale, and reaction).
   - Keep `Delivery.perform` smooth: preserve step fade-in/fade-out easing, prop reveal/fade easing, living `say`/`wait` expressions, prop reactions, and `performance.cue(after:)` sound cues.
   - Sync `scripts/mikan_mcp.py`, `Windows/codec.zig`, `Resources/Interface.json`, and `MIKANACT1-` strict sandbox validation (1–16 steps, <= 30 s, no links/callbacks/approvals/raw key events).
5. **Preserve Multi-Instance Decoupling (`Sources/Core/Companion.swift`, `Sources/Core/MessageDirector.swift`, `Windows/Workbench.swift`)**: key per-cat runtime mood (`Temper`) by explicit `appearanceIdentity` (never bare `coatIndex`), give every custom cat a stable unique ID, and keep `MessageDirector.step(...) -> DirectorPulse` decoupled from target `Motion` delivery.

## 3. UI Input, Architecture & Verification Guardrails

- **macOS Text Inputs & Clipboard Privacy**: never use bare SwiftUI `TextEditor` for JSON/code/share-code input and never silently read `NSPasteboard.general` on button tap. Reuse the native `NSTextView` wrapper (`Sources/Mac/PlainTextEditor.swift`, with `PlainTextEditor.Controller` for explicit Paste buttons) with smart quotes/dashes disabled, built-in `⌘A/⌘C/⌘X/⌘V/⌘Z/⇧⌘Z` forwarding, and the app-level `Edit` menu in `Sources/Mac/App.swift`.
- **Layer Boundary**: `Sources/Core/` and `Sources/Geometry/` may only import `Foundation` and `simd`. `Sources/Rendering/` may additionally import `Metal`.
- **5-Endpoint `CatParams` Sync**: any shader uniform layout change must stay synchronized across `Sources/Geometry/RigPacking.swift`, `Resources/Mikan.metal`, `Tests/Contracts.swift`, `Windows/pet_host.h`, and `Windows/shader.py`.
- **Official Cat Zero-Diff**: preserve all official `Coat.rawValue` IDs and verify zero pixel diff against the baseline (`MIKAN_PIXEL_REFERENCE=<base> ./test.sh`).
- **Options Backward Compatibility**: new `Options` / `TopPlayOptions` / `DeskRules` properties must be optional stored properties so legacy preference JSON decodes without resetting user settings.
- **Public Manifest & Docs**: register any new tracked non-Swift file in [scripts/verify.py](scripts/verify.py), keep bilingual relative links symmetric, and never include local home paths, local file URLs, or trailing whitespace.
- **Required Checks Before Finishing**:
  - `./test.sh`
  - `MIKAN_PIXEL_REFERENCE=<base> ./test.sh` (when touching traits, rig, shader, or previews)
  - `./build.sh --offline`
  - `python3 Windows/shader.py`
  - `python3 scripts/verify.py`
  - `git diff --cached --check`
