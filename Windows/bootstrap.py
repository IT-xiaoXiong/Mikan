"""Prepare pinned, project-local build tools for Apple Silicon. No system install."""
from pathlib import Path
import hashlib
import subprocess

TOOLS = Path(__file__).resolve().parents[1] / ".build/windows/tools"
ASSETS = [
    ("wasm.tar.gz",
     "https://download.swift.org/swift-6.4.2-release/wasm-sdk/swift-6.4.2-RELEASE/"
     "swift-6.4.2-RELEASE_wasm.artifactbundle.tar.gz",
     "83baca83553f8c443cda7b84800912e6e709c3acd2e7ebf277794ca5836c0da5"),
    ("wabt.tar.gz",
     "https://github.com/WebAssembly/wabt/releases/download/1.0.42/wabt-1.0.42-macos-arm64.tar.gz",
     "3f654779b436c628db3ca4323c51538815f5fbc887a6d5f3bb1c18d36281e240"),
    ("zig.whl",
     "https://files.pythonhosted.org/packages/16/a8/"
     "6989b2d0f61f6b33ec7f711b48089fc9d1a53787ce657e81b0b941d22f59/"
     "ziglang-0.14.1-py3-none-macosx_12_0_arm64.whl",
     "eae7d46746b8e80a4d1a8369b09f7a6aace973ee39207b1b63cfb6bb086e84dc"),
    ("nsis.zip",
     "https://downloads.sourceforge.net/project/nsis/NSIS%203/3.13/nsis-3.13.zip",
     "ba63dffc4410ee89193e1cb5a41989991bd77c61068da17e3156d136b7b0b3d8"),
    ("swift-LICENSE.txt",
     "https://raw.githubusercontent.com/swiftlang/swift/swift-6.4.2-RELEASE/LICENSE.txt",
     "770af8291f708538d8ff885a0bbc4e045cd700531741c4f99528d435c14d7f55"),
    ("wabt-LICENSE",
     "https://raw.githubusercontent.com/WebAssembly/wabt/1.0.42/LICENSE",
     "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"),
]


def prepare():
    TOOLS.mkdir(parents=True, exist_ok=True)
    for name, url, expected in ASSETS:
        dest = TOOLS / name
        if not dest.exists() or hashlib.sha256(dest.read_bytes()).hexdigest() != expected:
            temp = dest.with_suffix(".part")
            subprocess.run(["curl", "-qfSL", "--retry", "3", "--proto", "=https",
                            "--proto-redir", "=https", "-o", str(temp), url], check=True)
            if hashlib.sha256(temp.read_bytes()).hexdigest() != expected:
                raise SystemExit(f"Invalid SHA-256 for {name}")
            temp.replace(dest)
        print("Verified", name)
        if name.endswith(".tar.gz"):
            subprocess.run(["tar", "-xzf", name], check=True, cwd=TOOLS)
        if name.endswith((".whl", ".zip")):
            subprocess.run(["unzip", "-oq", name], check=True, cwd=TOOLS)
            if name == "zig.whl":
                (TOOLS / "ziglang/zig").chmod(0o755)


if __name__ == "__main__":
    prepare()
