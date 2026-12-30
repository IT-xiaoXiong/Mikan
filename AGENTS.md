# Mikan AI Coding Agent Guide

When modifying this repository as an AI coding assistant, follow these mandatory synchronization rules so official features, Cat Studio (DIY), Top Playground (menu bar / taskbar), and Windows stay in lockstep automatically.

See the full bilingual checklists in [Feature Sync Checklist (EN)](docs/en/feature-sync-checklist.md) and [特性联动同步清单 (ZH-CN)](docs/zh-CN/feature-sync-checklist.md).

## 1. Mandatory Sync When Adding or Changing Cat Breeds, Coats, Traits, or Accessories

Whenever you add or modify any official cat (`Coat`), anatomy trait (`CatTraits`: `fold`, `legs`, `width`, `skull`, `ears`, `mane`, `bobtail`, `TailStyle`), marking (`Marking`), heterochromia (`eye2`), or accessory (`CatHat`, `CatNeck`):

1. **Sync Cat Studio Core (`Sources/Core/CustomCat.swift`)**: expose the new breed anatomy / pattern / eye / accessory field on `CustomCatRecipe` using backward-compatible optional stored properties (so older saved JSON decodes losslessly).
2. **Sync AI Photo Prompt & Share Code (`Sources/Core/CustomCat.swift`, `Sources/Core/RecipeShareCode.swift`)**: update `CustomCatRecipe.aiPromptTemplate` and `MIKAN1-` encoding/decoding while preserving 100% backward compatibility with older `MIKAN1-` codes.
3. **Sync Rig & Shader (`Sources/Geometry/Rig.swift`, `Sources/Geometry/RigPacking.swift`, `Resources/Mikan.metal`)**: ensure custom cats resolve the new trait through `Options.resolvedTraits` / `CatParams` without altering any official cat's rendered pixels.
4. **Sync Both Host UIs (`Sources/Mac/CatStudioView.swift`, `Windows/studio.c`, `Resources/Interface.json`)**: add matching controls and bilingual labels.
5. **Pass Contract Guards (`Tests/Contracts.swift`, `Tests/CustomCatTests.swift`)**: verify all official breed anatomy traits and AI prompt keys are covered.

## 2. Mandatory Sync When Adding or Changing Cat Actions or Scenes

Whenever you add or modify any desktop action (`Pastime`, `Demo`, `ActivityPose`, `Repose`):

1. **Sync Top Playground (`Sources/Core/SharedActions.swift`, `Sources/Core/TopStage.swift`)**: add the action to `TopScenario` and `TopScenario.activities` with appropriate `fit` headroom and duration so menu bar / taskbar users get it too.
2. **Or Explicitly Exempt Desktop-Only Actions**: if an action physically requires desktop-only geometry (such as typing keyboard, window ledge perch, or cursor chase), explicitly add it to `TopScenario.desktopOnlyPastimes` with a short comment explaining why.
3. **Sync Menus & Previews (`Sources/Core/PreviewCycle.swift`, `Sources/Mac/Settings.swift`, `Sources/Mac/App.swift`, `Windows/desktop.c`)** and keep `Tests/Contracts.swift` passing (the action coverage test will fail if any `Pastime` is neither synced nor explicitly exempted).

## 3. Hard Architecture & Verification Guardrails

- **Layer boundary**: `Sources/Core/` and `Sources/Geometry/` may only import `Foundation` and `simd`. `Sources/Rendering/` may additionally import `Metal`.
- **5-endpoint `CatParams` sync**: any shader uniform layout change must stay synchronized across `Sources/Geometry/RigPacking.swift`, `Resources/Mikan.metal`, `Tests/Contracts.swift`, `Windows/pet_host.h`, and `Windows/shader.py`.
- **Official cat zero-diff**: preserve all official `Coat.rawValue` IDs and verify zero pixel diff against the baseline (`MIKAN_PIXEL_REFERENCE=<base> ./test.sh`).
- **Options backward compatibility**: new `Options` properties must be optional stored properties so legacy preference JSON decodes without resetting user settings.
- **Public manifest & docs**: register any new tracked non-Swift file in [scripts/verify.py](scripts/verify.py), keep bilingual relative links symmetric, and never include local home paths, local file URLs, or trailing whitespace.
- **Required checks before finishing**:
  - `./test.sh`
  - `./build.sh --offline`
  - `python3 Windows/shader.py`
  - `python3 scripts/verify.py`
  - `git diff --cached --check`
