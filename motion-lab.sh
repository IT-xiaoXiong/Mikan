#!/bin/bash
# Local developer tool. The regular app and QA bundle never include the lab.
set -euo pipefail
cd "$(dirname "$0")"
source scripts/swift.sh
if [[ "$#" -gt 1 || ( "$#" -eq 1 && "$1" != --check && "$1" != --build ) ]]; then
    echo 'usage: ./motion-lab.sh [--build | --check]' >&2
    exit 2
fi
swiftc -target arm64-apple-macosx13.0 "${swift_flags[@]}" -D MIKAN_LAB -O -whole-module-optimization \
    "${rendering[@]}" Sources/Mac/WorldPropLayer.swift Tools/{MotionLab,MacLab}.swift -o .build/Mikan-Lab
# Give Finder a native launcher. No updater, URL handlers or login item.
app=.build/Mikan-Lab.app
stage=$(mktemp -d .build/lab.XXXXXX)
trap 'rm -rf "$stage"' EXIT
bundle="$stage/Mikan-Lab.app"
mkdir -p "$bundle/Contents/"{MacOS,Resources}
cp .build/Mikan-Lab "$bundle/Contents/MacOS/"
cp Resources/{Mikan.metal,Mikan.icns,Workmates.rgba} LICENSE "$bundle/Contents/Resources/"
info="$bundle/Contents/Info.plist"
plutil -create xml1 "$info"
plutil -insert CFBundleIdentifier -string local.mikan.motionlab "$info"
plutil -insert CFBundleName -string 'Mikan Lab' "$info"
plutil -insert CFBundleExecutable -string Mikan-Lab "$info"
plutil -insert CFBundleIconFile -string Mikan.icns "$info"
plutil -insert CFBundlePackageType -string APPL "$info"
plutil -insert LSMinimumSystemVersion -string 13.0 "$info"
plutil -insert NSHighResolutionCapable -bool YES "$info"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
# A check must exercise the self-contained bundle, including its textures,
# before it replaces the previous working copy.
if [[ "${1:-}" == --check ]]; then "$bundle/Contents/MacOS/Mikan-Lab" --check; fi
if [[ -e "$app" ]]; then mv "$app" "$stage/previous.app"; fi
if ! mv "$bundle" "$app"; then
    if [[ -e "$stage/previous.app" ]]; then mv "$stage/previous.app" "$app"; fi
    exit 1
fi
if [[ "$#" -eq 0 ]]; then "$app/Contents/MacOS/Mikan-Lab"; fi
