# Feature Sync Checklist (For Developers and AI Assistants)

[Home](../../README.md) · **English** · [简体中文](../zh-CN/feature-sync-checklist.md) · [Development](development.md) · [AI Agent Guide](../../AGENTS.md)

Mikan maintains **official cats**, **Cat Studio (DIY)**, **desktop behaviors**, **Top Playground (menu bar / taskbar)**, and **macOS / Windows hosts** from one shared core. Whenever you add a new breed trait, coat pattern, accessory, or cat action, follow this checklist in the same change so Cat Studio and Top Playground never drift behind.

Automated checks in [Contracts.swift](../../Tests/Contracts.swift) and [verify.py](../../scripts/verify.py) guard against missed updates.

---

## 1. Adding a Cat Breed, Anatomy Trait, Pattern, Eye Style, or Accessory

When adding an official cat in [Cat.swift](../../Sources/Core/Cat.swift) or extending `CatTraits` in [Traits.swift](../../Sources/Core/Traits.swift) (such as folded ears `fold`, short legs `legs`, body/skull width `width`/`skull`, long hair `mane`, `TailStyle`, heterochromia, `Marking`, or hats/neckwear), sync every row below:

| Sync point | Target files | Required update |
| --- | --- | --- |
| **Studio data model** | [CustomCat.swift](../../Sources/Core/CustomCat.swift) | Add backward-compatible optional stored properties to `CustomCatRecipe` and update inspiration presets if relevant |
| **AI photo prompt** | [CustomCat.swift](../../Sources/Core/CustomCat.swift) | Document the new JSON field and allowed values in `aiPromptTemplate` so external vision models emit it automatically |
| **Offline share code** | [RecipeShareCode.swift](../../Sources/Core/RecipeShareCode.swift) | Encode and decode the new field while keeping all existing `MIKAN1-` codes 100% readable |
| **Rig and shader** | [Options.swift](../../Sources/Core/Options.swift), [Rig.swift](../../Sources/Geometry/Rig.swift), [RigPacking.swift](../../Sources/Geometry/RigPacking.swift), [Mikan.metal](../../Resources/Mikan.metal) | Route custom anatomy/eye traits through `Options.resolvedTraits` / `CatParams` with zero pixel diff for all official cats |
| **Both Studio UIs** | [CatStudioView.swift](../../Sources/Mac/CatStudioView.swift), [studio.c](../../Windows/studio.c), [Interface.json](../../Resources/Interface.json) | Add matching interactive controls, live preview support, and bilingual strings |
| **Contracts and tests** | [Contracts.swift](../../Tests/Contracts.swift), [CustomCatTests.swift](../../Tests/CustomCatTests.swift) | Keep official-trait coverage assertions, legacy JSON decoding, share-code round trips, and prompt field checks green |

---

## 2. Adding a Desktop Action or Scene

When adding a new action in [Companion.swift](../../Sources/Core/Companion.swift) (`Pastime`), [ActivityPose.swift](../../Sources/Core/ActivityPose.swift), or [Repose.swift](../../Sources/Core/Repose.swift), sync every row below:

| Sync point | Target files | Required update |
| --- | --- | --- |
| **Top Playground mapping** | [SharedActions.swift](../../Sources/Core/SharedActions.swift), [TopStage.swift](../../Sources/Core/TopStage.swift) | If playable on the menu bar / taskbar, add it to `TopScenario`, `TopScenario.activities`, `sharedPose` (or custom branch), `fit` headroom, and duration |
| **Desktop-only exemption** | [SharedActions.swift](../../Sources/Core/SharedActions.swift) | If the action strictly requires desktop geometry (such as keyboard typing, window ledge perch, or pointer chase), register it in `TopScenario.desktopOnlyPastimes` with a short comment |
| **Previews and menus** | [PreviewCycle.swift](../../Sources/Core/PreviewCycle.swift), [Settings.swift](../../Sources/Mac/Settings.swift), [App.swift](../../Sources/Mac/App.swift), [desktop.c](../../Windows/desktop.c) | Sync preview entries, menu sections, sound cues, and bilingual labels |
| **Contract and rotation tests** | [Contracts.swift](../../Tests/Contracts.swift), [SharedActionTests.swift](../../Tests/SharedActionTests.swift) | Ensure every `Pastime` is either mapped to Top Playground or explicitly exempted, and verify full top rotation coverage |

---

### 2.1. Typing and letter bubbles

- Check [Mac options](../../Sources/Core/Options.swift) and [Windows preferences](../../Windows/settings.h). New installs default to **Hearts** with **Strict field detection** off. Keep strict detection on for **Letters** when upgrading from versions without a separate switch. Read `Options1`–`Options8` on Windows, preserve explicit choices and write `Options9`.
- Test live typing separately from **Try keys**. Only **Letters** with the desktop keyboard open may show physical A–Z positions. Test Pinyin and Space (heart) without reading candidates or editor text. Check that the menu bar and taskbar use rhythm only.
- With strict detection on, check ordinary multiline editors, limited to native controls on Windows. With it off, also check single-line inputs, Mac search fields and confirmed desktop focus. In a browser, [Windows UI Automation](../../Windows/typing_focus.c) must confirm a focused non-password Edit control. Unknown focus and timeouts give rhythm only. A detected password makes the cat cover its eyes.
- Check [Mac](../../Sources/Mac/Typing.swift) callbacks and the single held-key fallback with existing permissions. On [Windows](../../Windows/desktop.c), keep sampling hook-free. Test short and overlapping taps without guessing a letter when the sample is ambiguous.

---

## 3. Changing `CatParams` Uniform Layout

If appending a new header `float4` is unavoidable (append after custom fields; never shift existing official fields):

1. Sync all 5 files: `Sources/Geometry/RigPacking.swift`, `Resources/Mikan.metal`, `Tests/Contracts.swift`, `Windows/pet_host.h`, `Windows/shader.py`.
2. Update the vector counts in [architecture.md](architecture.md) and [zh-CN/architecture.md](../zh-CN/architecture.md).
3. Run `MIKAN_PIXEL_REFERENCE=<baseline> ./test.sh` to verify zero pixel diff across all official cats.

---

## 4. Required Verification Commands

```sh
./test.sh
./build.sh --offline
python3 Windows/shader.py
python3 scripts/verify.py
git diff --cached --check
```
