#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/swift.sh

flags=(-O -whole-module-optimization)
bundle_id=$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)
case "${1:-}" in
    "")   app=dist/public/Mikan.app
          sdk=$(bash scripts/sparkle.sh)
          flags+=(-D MIKAN_UPDATES -F "$sdk" -framework Sparkle
                  -Xlinker -rpath -Xlinker @executable_path/../Frameworks) ;;
    --offline) app=.build/offline/Mikan.app ;;
    --qa) app=.build/Mikan-QA.app
          bundle_id="$bundle_id.qa"
          flags+=(-D MIKAN_QA)
          app_sources+=(Tests/WindowCheck.swift) ;;
    *)    echo "Usage: ./build.sh [--qa|--offline]" >&2; exit 2 ;;
esac

# Assemble a fresh bundle so obsolete or private resources cannot survive a rebuild.
stage=$(mktemp -d .build/bundle.XXXXXX)
bundle="$stage/${app##*/}"
mkdir -p "$bundle/Contents/"{MacOS,Resources} "$(dirname "$app")"
swiftc -target arm64-apple-macosx13.0 "${swift_flags[@]}" "${flags[@]}" \
    "${app_sources[@]}" -o "$bundle/Contents/MacOS/Mikan"
cp Resources/Info.plist "$bundle/Contents/"
cp Resources/{Mikan.metal,Mikan.icns,Cats.png,Interface.json,Workmates.rgba} scripts/mikan_mcp.py LICENSE "$bundle/Contents/Resources/"
# Newer Xcode installations ship the Metal compiler as a separate component.
# Probe the actual compiler, since the xcrun shim can exist without the tools.
if xcrun -sdk macosx metal --version >/dev/null 2>&1; then
    xcrun -sdk macosx metal -std=metal3.0 -mmacosx-version-min=13.0 \
        -c Resources/Mikan.metal -o "$stage/Mikan.air"
    xcrun -sdk macosx metallib "$stage/Mikan.air" -o "$bundle/Contents/Resources/Mikan.metallib"
else
    echo "Metal compiler unavailable. Using the bundled shader source."
fi
if [[ -z "${1:-}" ]]; then
    mkdir -p "$bundle/Contents/Frameworks"
    ditto "$sdk/Sparkle.framework" "$bundle/Contents/Frameworks/Sparkle.framework"
    cp "$sdk/LICENSE" "$bundle/Contents/Resources/Sparkle-LICENSE"
fi
plutil -replace CFBundleIdentifier -string "$bundle_id" "$bundle/Contents/Info.plist"
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - --identifier "$bundle_id" "$bundle"
codesign --verify --deep --strict --verbose=2 "$bundle"
if [[ -e "$app" ]]; then mv "$app" "$stage/previous.app"; fi
if ! mv "$bundle" "$app"; then
    if [[ -e "$stage/previous.app" ]]; then mv "$stage/previous.app" "$app"; fi
    exit 1
fi
echo "Built Mikan $version at $PWD/$app"
