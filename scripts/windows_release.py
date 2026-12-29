"""Build portable ZIPs and per-user installers after testing both targets in Parallels."""
from hashlib import sha256
from pathlib import Path
from shutil import copyfile
import json
import plistlib
import struct
import subprocess
import sys
import zipfile

from verify import ROOT, require, verify

ARCHES = {"arm64": ("ARM64", 0xAA64), "x64": ("x64", 0x8664)}
NAMES = tuple(f"Mikan-Windows-{arch}{suffix}" for suffix in (".zip", "-Setup.exe") for arch in ARCHES)
OUT = ROOT / "dist/public"
RECORD = ROOT / ".build/windows/verified.json"


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def inputs():
    return {name: digest(ROOT/name) for name in verify()
            if name.startswith(("Windows/", "Sources/Core/", "Sources/Geometry/", "Resources/"))
            or name in ("LICENSE", "Sources/Mac/Foley.swift", "Sources/Mac/WorldPropLayer.swift", "scripts/windows_release.py",
                        "scripts/mikan_mcp.py")}


def check_pe(data, machine):
    require(data[:2] == b"MZ", "Missing Windows executable header")
    offset = struct.unpack_from("<I", data, 60)[0]
    require(data[offset:offset+4] == b"PE\0\0" and
            struct.unpack_from("<H", data, offset+4)[0] == machine, "Wrong Windows architecture")
    version = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
    require((version+"\0").encode("utf-16le") in data, "Check the Windows product version")


def verified_archives():
    require(RECORD.is_file(), "Run python3 scripts/windows_release.py before signing")
    paths = [OUT/name for name in NAMES]
    require(json.loads(RECORD.read_text()) == {"inputs":inputs(), "files":{p.name:digest(p) for p in paths}},
            "Windows inputs or archives changed after testing")
    return paths


def stage_packages(source, out):
    out.mkdir(parents=True, exist_ok=True)
    shared = ["LICENSE.txt", "ThirdPartyNotices.txt", "Readme.txt", "mikan_mcp.py"]
    for name, path in (("LICENSE.txt", "LICENSE"), ("Readme.txt", "Windows/Readme.txt"),
                       ("mikan_mcp.py", "scripts/mikan_mcp.py")):
        require(digest(source/name) == digest(ROOT/path), f"Stale Windows payload: {name}")
    for arch, (suffix, machine) in ARCHES.items():
        exe = source / f"Mikan-{suffix}.exe"
        check_pe(exe.read_bytes(), machine)
        setup = source / f"Mikan-Windows-{arch}-Setup.exe"
        data = setup.read_bytes()
        # NSIS uses a 32-bit launcher on both targets. The installed application
        # is checked above and compared byte-for-byte in the guest wizard test.
        check_pe(data, 0x014C)
        require(f"Mikan setup ({suffix})".encode("utf-16le") in data, "Wrong setup target")
        copyfile(setup, out/setup.name)
        require(digest(setup) == digest(out/setup.name), "Invalid Windows installer copy")
        archive = out / f"Mikan-Windows-{arch}.zip"
        files = [exe, *(source/name for name in shared)]
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as z:
            for file in files:
                z.write(file, "Mikan/" + file.name)
        with zipfile.ZipFile(archive) as z:
            require(z.testzip() is None and all(z.read("Mikan/"+f.name) == f.read_bytes() for f in files),
                    "Invalid Windows ZIP")


def build():
    before = inputs()
    subprocess.run(["./Windows/build.sh"], cwd=ROOT, check=True)
    for command in ("test", "windows", "setup-test"):
        subprocess.run([sys.executable, "Windows/guest.py", command], cwd=ROOT, check=True)
    stage_packages(ROOT / "dist/Windows", OUT)
    require(before == inputs(), "Windows sources changed while building")
    RECORD.write_text(json.dumps({"inputs":before,"files":{n:digest(OUT/n) for n in NAMES}}))
    print("Verified", *verified_archives())


if __name__ == "__main__":
    build()
