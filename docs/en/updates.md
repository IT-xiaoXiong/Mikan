# Updates and distribution

[Home](../../README.md) · **English** · [简体中文](../zh-CN/updates.md) · [Development](development.md)

## User choices

Open the paw menu and choose **版本与更新**. **检查更新…** checks once. The three mutually exclusive modes disable automatic checks, show reminders only, or download and install on quit. The default is off. Changing to off stops future scheduled checks. An update already staged for installation may still be applied at exit. A manual check can open the installation dialog at any time Sparkle allows a new check.

[The menu](../../Sources/Mac/Updates.swift) uses [Sparkle](https://sparkle-project.org/documentation/) to keep downloads and installation outside the animation loop. Background checks are scheduled daily. GitHub receives ordinary network requests. Mikan sends no pointer data, GitHub tokens or optional system profile. Use [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases) for manual downloads. The offline build only has the browser shortcut.

A private repo, missing release or inaccessible feed can give an update error even when a browser can open the repo. A signed-in browser session does not authorize Sparkle. Automatic distribution requires an anonymously readable feed and matching archive. No credentials are bundled. Older copies without the updater need one manual installation.

## Maintainer workflow

1. Increment the numeric build and display version in [Info.plist](../../Resources/Info.plist). Verify the changelog and run `python3 scripts/package.py`. This step builds from the source ZIP and needs no signing secret.
2. On the signing Mac run `python3 scripts/appcast.py`. [The signer](../../scripts/appcast.py) checks the package checksums, matches the Keychain public key to the bundled key, signs both the ZIP and the feed and verifies the signatures. The private key stays in Keychain under account `local.mikan.cursorpet.sparkle`. Maintain a secure independent backup. Keep signing credentials out of source files and CI.
3. For an authorized release, use tag `vX.Y.Z` and the exact files `appcast.xml` and `Mikan-macOS-arm64.zip` from `dist/signed/vX.Y.Z/`. Include the matching source archive and checksums from `dist/public/`. The latest stable release serves the feed, while the enclosure URL points to that exact tag. Do not edit signed files. Publishing is a separate decision and is never done by these scripts.

The [SDK setup](../../scripts/sparkle.sh) verifies the pinned upstream archive. The binary includes Sparkle's notices under `Contents/Resources/Sparkle-LICENSE`. Mikan requires a signed feed bound to its bundle identifier and a signed archive before extraction. Sparkle signing does not provide Apple Developer ID signing or notarization. Forks should use their own bundle identifier, repository URLs, Keychain account and public key, or build with `--offline`.

## Test without publishing

From a logged-in Mac run the following commands. The [test runner](../../scripts/test_update.py) serves two disposable app versions on loopback using a separate bundle identifier and ephemeral signing key. [The probe](../../Tests/UpdateProbe.swift) drives the real menu, checks that the app begins with automatic checks off and verifies replacement on exit. The new test app then launches and checks the nickname saved by the old version against the same cat ID. The two negative tests check that altered downloads are rejected and the original signed test app remains intact.

```sh
python3 scripts/test_update.py
python3 scripts/test_update.py --tamper feed
python3 scripts/test_update.py --tamper archive
```
