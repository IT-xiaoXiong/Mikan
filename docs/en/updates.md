# Updates and distribution

[Home](../../README.md) · **English** · [简体中文](../zh-CN/updates.md) · [Development](development.md)

Select `sync_description` on a manual Sync Gitee run to copy only the public GitHub description. This is independent of releases and code sync.

## Windows reminders

The optional [Windows checker](../../Windows/updates.c) requests release metadata from GitHub, falling back to Gitee if needed. The [version check](../../Windows/version.h) looks for a stable three-part tag and the exact Setup executable name for the running architecture, falling back to its portable ZIP. A valid response with no newer version ends the check. Links in the app open the project’s fixed release pages. Download from a release page, quit Mikan and run Setup or extract the portable edition. The checker never runs a downloaded program. The QA window test makes no update requests.

## Choose a macOS source

Open **paw menu → Version & updates** and select **Check now…** for a single check. Background checks are off by default. In reminder and automatic download modes [Sparkle](https://sparkle-project.org/documentation/) checks daily. Turning checks off cancels future scheduled checks. A staged update may still install on quit.

| Source | Behavior |
| --- | --- |
| Automatic (GitHub first) | Check GitHub first. Try Gitee once after a network failure or when no update was found. Never switch on a signature failure. |
| Gitee only | Fetch both the feed and app from Gitee. Useful when GitHub is unreachable. |
| GitHub only | Use GitHub stable releases only. |

[The menu](../../Sources/Mac/Updates.swift) remembers the source separately from the check mode. Requests contain no input, account credentials or optional system profile. Both sites host the same app. The offline build has browser links to [Gitee](https://gitee.com/it-xiaoxiong/Mikan/releases) and [GitHub](https://github.com/IT-xiaoXiong/Mikan/releases). Updaters before 1.7.0 only use GitHub. If unreachable, install once by hand. Local nicknames survive replacement. macOS may ask for Accessibility access again.

## Maintainer setup

[The workflow](../../.github/workflows/gitee.yml) runs only in the upstream repository. Limit the GitHub Actions environment `gitee-sync` to branch `main` and tags `v*`. Create a Gitee repository token scoped to `it-xiaoxiong/Mikan` with `projects` and required scopes only. Rotate it before expiry, verify sync and revoke the old token. Use the hidden GitHub CLI prompt. Keep it out of commands, Git URLs, application resources and source files.

```sh
gh secret set GITEE_TOKEN --env gitee-sync --repo IT-xiaoXiong/Mikan
```

For ordinary merges to GitHub `main`, [the mirror](../../scripts/mirror.py) fast-forwards Gitee automatically. If the signed manifest changes, Gitee waits for verified downloads. Feature branches, drafts and prereleases are excluded. Review any independent Gitee commits and integrate them on GitHub first. Never force a sync.

## Publish a stable release

1. Increment both versions in [Info.plist](../../Resources/Info.plist), update the changelog and run `python3 scripts/test_mirror.py` and `python3 scripts/package.py` on a Mac. Packaging rebuilds from the public sources, runs tests and checks the app.
   Prepare the [Windows tools](../../Windows/README.md) and Parallels guest, quit the Windows app and run `python3 scripts/windows_release.py`. This builds both targets, tests the windows and isolated setup wizards, then stages two portable ZIPs and two per-user installers. Rebuild after changing inputs or archives. Windows updates are manual.
2. On the signing Mac run `python3 scripts/appcast.py`. [The signer](../../scripts/appcast.py) checks the source ZIP and Keychain public key, signs the app ZIP and two feeds and verifies each signature. After writing `updates/gitee.xml`, it rebuilds the compact source ZIP with the [same packaging rules](development.md) and refreshes the checksums. Review and commit the feed, then merge into `main`. Tag the tested commit with an annotated tag. Leave the signed assets unchanged.
3. Use the current version in the example below. Preflight both remotes. Push to GitHub, wait for checks, then publish a stable GitHub release with exactly these nine files.

```sh
tag=v$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
git tag -a "$tag" -m "Mikan $tag"
python3 scripts/sync.py --tag "$tag"
git push --atomic origin main "refs/tags/$tag"
# Wait for Check Mikan to pass and review the release notes before continuing
gh release create "$tag" --verify-tag --latest --title "Mikan $tag" --notes-file release-notes.md \
  dist/signed/"$tag"/{Mikan-macOS-arm64.zip,Mikan-Windows-arm64.zip,Mikan-Windows-x64.zip,Mikan-Windows-arm64-Setup.exe,Mikan-Windows-x64-Setup.exe,Mikan-source.zip,SHA256SUMS,appcast.xml,gitee.xml}
```

4. Watch [Sync Gitee](https://github.com/IT-xiaoXiong/Mikan/actions/workflows/gitee.yml). It checks the tag, versions, SHA-256 of all six packages and download URLs in the signed manifests. After the release notes it uploads the macOS app, Windows installers, Windows portable ZIPs, `SHA256SUMS`, `gitee.xml` and finally the source ZIP. A resumed run verifies existing files first. Gitee main advances only after every anonymous download matches byte for byte. GitHub serves `appcast.xml` from the latest stable release. Gitee serves `updates/gitee.xml` from `main`. Both reference a specific release on their own host.
5. To resume an interrupted release, select **Sync Gitee → Run workflow → main** with the same tag. Leave it empty for ordinary commits. Investigate any differing asset, tag conflict or branch divergence. Run `python3 scripts/mirror.py --tag "$tag"` on current main for read-only verification. If Actions is unavailable, use [the local script](../../scripts/sync.py) with `--tag "$tag" --push` once downloads are ready. It pushes refs to both hosts without uploading assets.

The [SDK setup](../../scripts/sparkle.sh) verifies the pinned archive. The app includes `Contents/Resources/Sparkle-LICENSE`. Clients require a signed feed bound to their bundle identifier and verify the archive before extraction. Keep the private key in the login Keychain under `local.mikan.cursorpet.sparkle` with a secure independent backup. Keep it out of CI. Sparkle signing does not provide Apple Developer ID signing or notarization. Forks should use their own bundle identifier, URLs, Keychain account and public key, or build with `--offline`.

## Test without publishing

Run on a logged-in Mac. The [runner](../../scripts/test_update.py) serves two feeds on loopback with a disposable bundle identifier and key. [The probe](../../Tests/UpdateProbe.swift) checks menu actions, fallback, installation on quit, local nickname persistence after restart and preservation of the old version on tampering. Mirror tests use temporary Git repositories and simulated downloads.

```sh
python3 scripts/test_mirror.py
for route in primary github gitee fallback stale manual both-down; do
  python3 scripts/test_update.py --route "$route" || exit 1
done
python3 scripts/test_update.py --tamper feed
python3 scripts/test_update.py --tamper archive
python3 scripts/test_update.py --route fallback --tamper feed
python3 scripts/test_update.py --route gitee --tamper archive
```
