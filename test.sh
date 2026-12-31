#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/swift.sh

# Keep the simulator independent, then verify each additional layer in order.
swiftc "${swift_flags[@]}" -typecheck "${core[@]}"
swiftc "${swift_flags[@]}" -typecheck "${rendering[@]}"
swiftc "${swift_flags[@]}" "${geometry[@]}" Sources/Mac/{CatNames,DeskRules,AgentProtocol,CustomActionStore,ReminderStorage}.swift Tests/{MotionTests,Contracts,ActivityTests,NextTests,Companion22Tests,ExplorationTests,WindowPlayTests,ReposeTests,RollTests,CustomCatTests,SharedActionTests,ReminderTests,AgentBridgeTests,LifeTests,NewMotionTests}.swift -o .build/tests
.build/tests

# 仅图形回归需要 Metal 和本地基准提交。常规测试和源码包仍可离线运行。
if [[ -n "${MIKAN_PIXEL_REFERENCE:-}" ]]; then
    pixel_dir=$(mktemp -d "$PWD/.build/pixels.XXXXXX")
    trap 'rm -rf "$pixel_dir"' EXIT
    mkdir "$pixel_dir/base" "$pixel_dir/frames"
    ref=$(git rev-parse --verify --end-of-options "$MIKAN_PIXEL_REFERENCE^{commit}")
    git archive "$ref" Sources/Core Sources/Geometry Sources/Rendering Resources |
        tar -x -C "$pixel_dir/base"
    pixel_test="$PWD/Tests/CatalogPixels.swift"
    check_catalog_pixels() (
        cd "$1"
        swiftc "${swift_flags[@]}" -target arm64-apple-macosx13.0 -O -whole-module-optimization \
            Sources/{Core,Geometry,Rendering}/*.swift "$pixel_test" -o "$pixel_dir/$2"
        "$pixel_dir/$2" "$2" "$pixel_dir/frames"
    )
    check_catalog_pixels "$pixel_dir/base" record
    check_catalog_pixels "$PWD" compare
fi
