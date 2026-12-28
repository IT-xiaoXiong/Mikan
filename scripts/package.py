"""Build both release archives from only the reviewed project files. Never uploads."""
from hashlib import sha256
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

from verify import ROOT, require, verify


def run(folder, *args):
    subprocess.run(args, cwd=folder, check=True)


def package():
    files = verify()
    build = ROOT / ".build"
    build.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=build, prefix="release-") as work:
        stage = Path(work)
        source_zip = stage / "Mikan-source.zip"
        app_zip = stage / "Mikan-macOS-arm64.zip"
        with ZipFile(source_zip, "w", compression=ZIP_DEFLATED) as archive:
            for name in files:
                archive.write(ROOT / name, "Mikan/" + name)
        run(stage, "ditto", "-x", "-k", source_zip, stage)
        src = stage / "Mikan"
        for name in files:
            require((src / name).read_bytes() == (ROOT / name).read_bytes(), f"Source differs: {name}")
        run(src, "./test.sh")
        run(src, "./build.sh")
        app = src / "dist/public/Mikan.app"
        run(src, "ditto", "-c", "-k", "--keepParent", "--norsrc", app, app_zip)
        run(stage, "ditto", "-x", "-k", app_zip, stage)
        restored = stage / "Mikan.app"
        run(stage, "codesign", "--verify", "--deep", "--strict", restored)
        run(stage, "lipo", restored / "Contents/MacOS/Mikan", "-verify_arch", "arm64")
        resources = restored / "Contents/Resources"
        require({p.name for p in resources.iterdir()} == {"Mikan.icns", "Mikan.metal", "Cats.png", "LICENSE"},
                "Unexpected app resources")
        require((resources / "LICENSE").read_bytes() == (ROOT / "LICENSE").read_bytes(),
                "The application must contain the project license")
        libs = subprocess.check_output(["otool", "-L", restored / "Contents/MacOS/Mikan"])
        require(b"ScreenCaptureKit" not in libs, "The QA capture framework must stay out of release builds")

        out = ROOT / "dist/public"
        out.mkdir(parents=True, exist_ok=True)
        sums = stage / "SHA256SUMS"
        sums.write_text("".join(f"{sha256(p.read_bytes()).hexdigest()}  {p.name}\n"
                                for p in (source_zip, app_zip)), encoding="utf-8")
        # Replace only the two archives and checksums. The active app is untouched.
        for file in (source_zip, app_zip, sums):
            file.replace(out / file.name)
        print(f"Verified source, signed arm64 app and checksums in {out}")


if __name__ == "__main__":
    package()
