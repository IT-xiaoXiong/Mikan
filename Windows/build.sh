#!/bin/bash
# From the macOS host. Executables need only Windows at run time.
set -euo pipefail
cd "$(dirname "$0")/.."
b="$PWD/.build/windows"
out="dist/Windows"
case "${1:-}" in
    --qa) out="$b/qa" ;;
    --lab) out="$b/lab" ;;
    "") ;;
    *) echo 'usage: Windows/build.sh [--qa | --lab]' >&2; exit 2 ;;
esac
sdk="$b/tools/swift-6.4.2-RELEASE_wasm.artifactbundle/swift-6.4.2-RELEASE_wasm/wasm32-unknown-wasip1"
wabt="$b/tools/wabt-1.0.42"
zig="$b/tools/ziglang/zig"
if [[ ! -x "$zig" || ! -x "$wabt/bin/wasm2c" || ! -d "$sdk" || ! -f "$b/tools/nsis-3.13/Bin/makensis.exe" ]]; then
    echo 'First run python3 Windows/bootstrap.py' >&2
    exit 1
fi
export ZIG_GLOBAL_CACHE_DIR="$b/zig-global" ZIG_LOCAL_CACHE_DIR="$b/zig-cache"
lib="$sdk/swift.xctoolchain/usr/lib"
wasi="$sdk/WASI.sdk/lib/wasm32-wasip1"
runtime="$wabt/share/wabt/wasm2c"
mkdir -p "$b/swift" "$out"

echo "Compiling the shared Swift simulator and rig"
sources=()
swift_opts=(-swift-version 5)
exports=(--export=pet_init)
files=(Sources/{Core,Geometry}/*.swift)
if [[ "${1:-}" == --lab ]]; then
    files+=(Tools/MotionLab.swift)
    swift_opts+=(-D MIKAN_LAB)
    exports+=(--export=pet_lab --export=pet_lab_name)
fi
for src in "${files[@]}"; do
    converted="$b/swift/${src##*/}"
    sed -E -e 's/^import Foundation$/import WASILibc/' -e '/^import simd$/d' "$src" > "$converted"
    sources+=("$converted")
done
swiftc -target wasm32-unknown-wasip1 -resource-dir "$lib/swift_static" \
    -sdk "$sdk/WASI.sdk" -module-cache-path "$b/swift-cache" "${swift_opts[@]}" \
    -wmo -Osize -static-stdlib -parse-as-library -I Windows/Bridge -module-name PetCore -c \
    "${sources[@]}" Windows/{MotionBridge,VectorMath,PropFrames,WallClock,Workbench}.swift -o "$b/pet.o"
# swiftrt registers the generic Swift type metadata used by rig arrays.
"$zig" wasm-ld --no-entry "${exports[@]}" --export=pet_config --export=pet_event \
    --export=pet_buffer --export=pet_exchange --export=pet_wants_keys --export=pet_allowed --export=pet_preview --export=pet_cue --export=pet_frame --export=pet_guest --export=pet_needs_surface --export-memory --stack-first -z stack-size=1048576 -O2 --strip-all \
    -o "$b/core.wasm" "$wasi/crt1-reactor.o" "$lib/swift_static/wasi/wasm32/swiftrt.o" \
    "$b/pet.o" -L"$lib/swift_static/wasi" -lswiftCore -lswiftWASILibc -L"$wasi" \
    -lc -lc++ -lc++abi -lwasi-emulated-mman -lwasi-emulated-signal -lwasi-emulated-process-clocks \
    "$lib/clang/lib/wasip1/libclang_rt.builtins-wasm32.a"

echo "Compiling shaders in Windows"
python3 Windows/shader.py
python3 Windows/guest.py shaders
iconutil -c iconset -o "$b/icon.iconset" Resources/Mikan.icns
swiftc -module-cache-path "$PWD/.build/modules" Sources/Core/*.swift Sources/Mac/Foley.swift \
    Windows/Sounds.swift -o "$b/sounds"
"$b/sounds" "$b"
swiftc -module-cache-path "$PWD/.build/modules" Sources/Core/{Math,WorldActor}.swift \
    Sources/Mac/WorldPropLayer.swift Windows/{PropFrames,PropAtlas}.swift -o "$b/items"
"$b/items" "$b"
python3 Windows/assets.py
swift -module-cache-path "$PWD/.build/modules" Windows/InstallerArt.swift "$b"

# Split generated C into translation units to bound peak compiler memory.
"$wabt/bin/wasm2c" -n pet "$b/core.wasm" --num-outputs=16 -o "$b/pet.c"
opts=(-DWASM_RT_USE_MMAP=0 -DWASM_RT_MEMCHECK_BOUNDS_CHECK=1 -DNDEBUG
      -I"$wabt/include" -I"$runtime" -I"$b" -O2)
units=("$b"/pet_{0..15}.c "$runtime"/wasm-rt-{impl,mem-impl,exceptions-impl}.c)
key=$({ shasum -a 256 "$b/core.wasm" Windows/bootstrap.py "${units[@]}" "$b/pet.h"; printf '%s\\n' "${opts[@]}"; } | shasum -a 256)
for arch in aarch64 x86_64; do
    echo "Building $arch"
    dir="$b/$arch"
    mkdir -p "$dir"
    objects=()
    for src in "${units[@]}"; do
        base=${src##*/}
        objects+=("$dir/${base%.c}.obj")
    done
    if [[ ! -e "$dir/cache-key" || $(cat "$dir/cache-key") != "$key" ]] ||
       ! (for obj in "${objects[@]}"; do [[ -s "$obj" ]] || exit 1; done); then
        (
            cd "$dir"
            printf '%s\0' "${units[@]}" | xargs -0 -P 4 -n 1 "$zig" cc \
                -target "$arch-windows-gnu" "${opts[@]}" -c
        )
        echo "$key" > "$dir/cache-key"
    fi
    "$zig" build-obj Windows/codec.zig -I Windows -lc -OReleaseSafe -target "$arch-windows-gnu" -femit-bin="$dir/codec.obj"
    common=(-target "$arch-windows-gnu" "${opts[@]}" -s -Wall -Wextra -Wno-unused-parameter
            -Werror -IWindows Windows/pet_host.c Windows/calendar.c Windows/renderer.c "$dir/codec.obj" "${objects[@]}"
            "$b/Mikan.res" -luser32 -lgdi32 -ld3d11 -lbcrypt)
    name=ARM64
    if [[ "$arch" = x86_64 ]]; then name=x64; fi
    if [[ "${1:-}" == --lab ]]; then
        "$zig" cc "${common[@]}" -DMIKAN_LAB Windows/lab.c -lcomctl32 -lshell32 -lgdiplus -lshlwapi -lole32 \
            -o "$out/Mikan-Lab-$name.exe"
        continue
    fi
    "$zig" cc "${common[@]}" Windows/desktop.c Windows/typing_focus.c Windows/settings.c Windows/panel.c Windows/studio.c Windows/agenda.c Windows/rule_editor.c Windows/bubble.c Windows/agent.c Windows/discovery.c -lws2_32 -lcrypt32 Windows/office.c Windows/updates.c -lwinhttp -lcomdlg32 -lgdiplus -lshlwapi -lwinmm -ladvapi32 -lole32 -loleaut32 -Wl,--subsystem,windows -lshell32 -lshcore -ldwmapi \
        -o "$out/Mikan-$name.exe"
    "$zig" cc "${common[@]}" Windows/test.c -o "$b/test-$arch.exe"
done

if [[ "${1:-}" == --lab ]]; then exit 0; fi
cp scripts/mikan_mcp.py Windows/Readme.txt "$out/"
cp LICENSE "$out/LICENSE.txt"
python3 Windows/notices.py "$out"
python3 Windows/guest.py setup-build "$@"
echo "Built Windows ARM64 and x64 applications and installers in $out"
