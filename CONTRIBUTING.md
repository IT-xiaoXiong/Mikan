# Contributing to Mikan

[Home](README.md) · **English** · [简体中文](CONTRIBUTING.zh-CN.md)

Thanks for spending time with the cats. Issues and patches are welcome in English or Chinese.

## Report a movement problem

Describe the gesture, the position of the pointer when it stopped, what the cat did and what you expected. Include the version, display layout and refresh rate, input device, cat and size. A cropped clip is especially helpful for paw sliding or abrupt turns. Remove private windows and notifications first.

## Make a change

1. Pick one behavior and reproduce it. Read the [architecture](docs/en/architecture.md) to find the layer responsible.
2. Run `./test.sh` before editing. For a motion fix, add a deterministic input sequence to [the movement tests](Tests/MotionTests.swift) that exposes the problem.
3. Run `./test.sh`, `./build.sh` and `python3 scripts/verify.py`. For a visual or input change, use the relevant [graphical checks](docs/en/development.md) on a Mac and include a short comparison when possible.
4. Describe what changed, the cases you checked and anything you could not test. Update both documentation languages when the interface or workflow changes.

## Boundaries worth keeping

- Keep motion independent of AppKit and frame rate. Check slow approaches, retreat, turning, a sleeping click and the first step after waking.
- Preserve saved coat IDs and the Swift/Metal frame layout. For a new cat, add art generated from the rig and check the smallest and largest sizes.
- Keep the pet local and click-through. Do not include pointer logs, private reference photos, third-party game assets or signing material.
- New documents and media go into the public manifest in [verify.py](scripts/verify.py). Use relative links so a downloaded archive works offline.

Only submit material you can share under the [project license](LICENSE). It allows noncommercial modification and distribution with notices retained.
