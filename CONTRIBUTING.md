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

## Branches, commits and releases

[GitHub](https://github.com/IT-xiaoXiong/Mikan) is the integration point. [Gitee](https://gitee.com/it-xiaoxiong/Mikan) carries the same stable history and releases. Issues are welcome on either site. Submit a change on just one host so maintainers can integrate it once.

- Keep `main` releasable. Start a short branch from the current `main` for each change, including urgent fixes. Merge after review and tests, then delete the branch. No permanent `develop` branch is needed.
- Use names such as `feat/paw-timing`, `fix/tail-jitter`, `docs/installation` or `chore/release-1.7.0`.
- Write focused commits in the form `type(scope): summary`, for example `fix(motion): keep the supporting paw planted while reversing`. Run `git diff --cached --check` and check your author email before committing.
- Open a PR into `main` describing the impact and tests. Maintainers may squash or fast-forward reviewed changes. Integrate any independent Gitee commits first. Never force-push, rewrite published history or move tags.
- Create annotated stable tags `vX.Y.Z` only on tested `main` commits. Both remotes should have the same commit and tag objects. Follow the [release workflow](docs/en/updates.md) to publish once on GitHub and verify automatic delivery to Gitee.

```sh
git switch main
git pull --ff-only origin main
git switch -c fix/tail-jitter
```

## Boundaries worth keeping

- Keep motion independent of AppKit and frame rate. Check slow approaches, retreat, turning, a sleeping click and the first step after waking.
- Preserve saved coat IDs and the Swift/Metal frame layout. For a new cat, add art generated from the rig and check the smallest and largest sizes.
- Whenever adding or modifying cat traits, coats, heterochromia, accessories, or actions, sync Cat Studio and Top Playground using the [feature sync checklist](docs/en/feature-sync-checklist.md) and [AGENTS.md](AGENTS.md), and keep contract tests green.
- Keep the pet local and click-through. Do not include pointer logs, private reference photos, third-party game assets or signing material.
- New documents and media go into the public manifest in [verify.py](scripts/verify.py). Keep links relative for offline use in a checkout. The packager rewrites demo links only in the release ZIP.

Only submit material you can share under the [project license](LICENSE). It allows noncommercial modification and distribution with notices retained.
