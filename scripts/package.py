"""Build both release archives from only the reviewed project files. Never uploads."""
from hashlib import sha256
from pathlib import Path
import os
import posixpath
import subprocess
import plistlib
import base64
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

from verify import DEMO_MEDIA, DOC_LINK, ROOT, release_root, require, verify


def run(folder, *args):
    subprocess.run(args, cwd=folder, check=True)


def source_contents():
    """One projection of the verified tree for packaging and signing."""
    names = verify()
    base = release_root()
    files = {}
    for name in names:
        if name in DEMO_MEDIA:
            continue
        data = (ROOT / name).read_bytes()
        if name.endswith(".md"):
            data = link_demos(name, data.decode("utf-8"), base).encode("utf-8")
        files[name] = data
    return files


def link_demos(name, text, base):
    def replace(match):
        target = match[1] or match[2]
        path, sep, fragment = target.partition("#")
        media = posixpath.normpath(posixpath.join(posixpath.dirname(name), path))
        if media not in DEMO_MEDIA:
            return match[0]
        return match[0].replace(target, base + media + sep + fragment)

    return DOC_LINK.sub(replace, text)


def check_sources(path, files):
    with ZipFile(path) as archive:
        require(sorted(archive.namelist()) == sorted("Mikan/" + name for name in files),
                "Rebuild the source package")
        for name, data in files.items():
            require(archive.read("Mikan/" + name) == data, f"Rebuild after changing {name}")


def write_sources(path, files):
    with ZipFile(path, "w") as archive:
        for name, data in files.items():
            # Preserve executable bits on build and test scripts.
            entry = ZipInfo.from_file(ROOT / name, "Mikan/" + name)
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED)
    check_sources(path, files)


def write_sums(path, source_zip, app_zip, *extra):
    path.write_text("".join(f"{sha256(p.read_bytes()).hexdigest()}  {p.name}\n"
                            for p in (source_zip, app_zip, *extra)), encoding="utf-8")


def package():
    files = source_contents()
    build = ROOT / ".build"
    build.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=build, prefix="release-") as work:
        stage = Path(work)
        source_zip = stage / "Mikan-source.zip"
        app_zip = stage / "Mikan-macOS-arm64.zip"
        write_sources(source_zip, files)
        run(stage, "ditto", "-x", "-k", source_zip, stage)
        src = stage / "Mikan"
        for name, data in files.items():
            require((src / name).read_bytes() == data, f"Source differs: {name}")
        run(src, "python3", "scripts/verify.py")
        run(src, "./test.sh")
        env = dict(os.environ, MIKAN_SDK_CACHE=str(build / "sparkle"))
        subprocess.run(["./build.sh"], cwd=src, env=env, check=True)
        app = src / "dist/public/Mikan.app"
        run(src, "ditto", "-c", "-k", "--keepParent", "--norsrc", app, app_zip)
        run(stage, "ditto", "-x", "-k", app_zip, stage)
        restored = stage / "Mikan.app"
        run(stage, "codesign", "--verify", "--deep", "--strict", restored)
        run(stage, "lipo", restored / "Contents/MacOS/Mikan", "-verify_arch", "arm64")
        resources = restored / "Contents/Resources"
        expected = {"Mikan.icns", "Mikan.metal", "Cats.png", "Workmates.rgba", "Interface.json",
                    "mikan_mcp.py", "LICENSE", "Sparkle-LICENSE"}
        compiled = app / "Contents/Resources/Mikan.metallib"
        if compiled.is_file():
            library = (resources / compiled.name).read_bytes()
            require(library.startswith(b"MTLB") and library == compiled.read_bytes(), "Unexpected Metal library")
            expected.add(compiled.name)
        require({p.name for p in resources.iterdir()} == expected, "Unexpected app resources")
        require((resources / "LICENSE").read_bytes() == (ROOT / "LICENSE").read_bytes(),
                "The application must contain the project license")
        info = plistlib.loads((restored / "Contents/Info.plist").read_bytes())
        require(info.get("SUEnableAutomaticChecks") is False and
                info.get("SUAutomaticallyUpdate") is False and
                info.get("SUSendProfileInfo") is False, "Update checks must be opt-in")
        require(all(info.get(k) is True for k in ("SURequireSignedFeed",
                "SURequireFeedBundleIdentifier", "SUVerifyUpdateBeforeExtraction")),
                "Signed feed, app identity and archive verification required")
        require(len(base64.b64decode(info["SUPublicEDKey"], validate=True)) == 32 and
                info["SUFeedURL"] == "https://github.com/IT-xiaoXiong/Mikan/releases/latest/download/appcast.xml" and
                info["MikanGiteeFeedURL"] == "https://gitee.com/it-xiaoxiong/Mikan/raw/main/updates/gitee.xml",
                "Check Sparkle trust settings")
        libs = subprocess.check_output(["otool", "-L", restored / "Contents/MacOS/Mikan"])
        require(b"@rpath/Sparkle.framework/" in libs, "Missing Sparkle")
        require(b"ScreenCaptureKit" not in libs, "The QA capture framework must stay out of release builds")

        out = ROOT / "dist/public"
        out.mkdir(parents=True, exist_ok=True)
        sums = stage / "SHA256SUMS"
        write_sums(sums, source_zip, app_zip)
        # Replace only the two archives and checksums. The active app is untouched.
        for file in (source_zip, app_zip, sums):
            file.replace(out / file.name)
        print(f"Verified source, signed arm64 app and checksums in {out}")


if __name__ == "__main__":
    package()
