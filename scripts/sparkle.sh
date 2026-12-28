#!/bin/bash
# Verify the pinned upstream archive before using either the framework or its tools.
set -euo pipefail
cd "$(dirname "$0")/.."
release=2.11.1
digest=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
name=Sparkle-$release.tar.xz
cache="${MIKAN_SDK_CACHE:-$PWD/.build/sparkle}/$release"
mkdir -p "$cache"
cd "$cache"
if [[ ! -f "$name" ]]; then
    download=$(mktemp ./download.XXXXXX)
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --max-time 150 \
        -o "$download" "https://github.com/sparkle-project/Sparkle/releases/download/$release/$name"
    echo "$digest  $download" | shasum -a 256 -c - >&2
    mv "$download" "$name"
fi
echo "$digest  $name" | shasum -a 256 -c - >&2
tar -xf "$name" Sparkle.framework bin LICENSE
codesign --verify --strict --deep Sparkle.framework
pwd
