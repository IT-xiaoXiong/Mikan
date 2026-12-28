"""Sign one verified Mikan release for Sparkle. This script never posts a release."""
from pathlib import Path
from tempfile import TemporaryDirectory
from xml.etree import ElementTree as XML
import plistlib
import re
import shutil
import subprocess
import zipfile

from package import write_sources, write_sums
from windows_release import verified_archives
from verify import ROOT, require, verify

ACCOUNT = "local.mikan.cursorpet.sparkle"
RELEASES = "https://github.com/IT-xiaoXiong/Mikan/releases"
GITEE = "https://gitee.com/it-xiaoxiong/Mikan"
NAMESPACE = "http://www.andymatuschak.org/xml-namespaces/sparkle"


def write_feed(info, archive, signature, url, destination):
    XML.register_namespace("sparkle", NAMESPACE)
    root = XML.Element("rss", version="2.0")
    channel = XML.SubElement(root, "channel")
    XML.SubElement(channel, "title").text = "Mikan"
    ns = "{" + NAMESPACE + "}"
    XML.SubElement(channel, ns + "bundleIdentifier").text = info["CFBundleIdentifier"]
    item = XML.SubElement(channel, "item")
    version = info["CFBundleShortVersionString"]
    XML.SubElement(item, "title").text = "Mikan " + version
    XML.SubElement(item, ns + "version").text = info["CFBundleVersion"]
    XML.SubElement(item, ns + "shortVersionString").text = version
    XML.SubElement(item, ns + "minimumSystemVersion").text = info["LSMinimumSystemVersion"]
    XML.SubElement(item, "enclosure", {
        "url": url, "type": "application/octet-stream", "length": str(archive.stat().st_size),
        ns + "edSignature": signature,
    })
    XML.indent(root)
    XML.ElementTree(root).write(destination, encoding="utf-8", xml_declaration=True)


def tool(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def sign():
    # A separate, explicit maintainer step. Ordinary builds never ask for signing keys.
    source = ROOT / "dist/public"
    subprocess.run(["shasum", "-a", "256", "-c", "SHA256SUMS"], cwd=source, check=True)
    sdk = Path(tool("bash", "scripts/sparkle.sh"))
    info = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
    version = info["CFBundleShortVersionString"]
    require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version), "Use a stable numeric version")
    require(info["SUFeedURL"] == RELEASES + "/latest/download/appcast.xml", "Unexpected feed URL")
    require(info["MikanGiteeFeedURL"] == GITEE + "/raw/main/updates/gitee.xml", "Unexpected Gitee feed URL")
    # Never sign an archive prepared from another working tree.
    with zipfile.ZipFile(source / "Mikan-source.zip") as packed:
        files = verify()
        require(sorted(packed.namelist()) == ["Mikan/" + f for f in files], "Rebuild the source package")
        for name in files:
            require(packed.read("Mikan/" + name) == (ROOT / name).read_bytes(), f"Rebuild after changing {name}")
    windows = verified_archives()
    public = tool(sdk / "bin/generate_keys", "--account", ACCOUNT, "-p")
    require(public == info["SUPublicEDKey"], "The signing key does not match this app")
    signer = [sdk / "bin/sign_update", "--account", ACCOUNT]
    target = ROOT / "dist/signed" / ("v" + version)
    target.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=ROOT / ".build", prefix="sign-") as folder:
        archive = Path(folder) / "Mikan-macOS-arm64.zip"
        shutil.copyfile(source / archive.name, archive)
        with zipfile.ZipFile(archive) as z:
            require(plistlib.loads(z.read("Mikan.app/Contents/Info.plist")) == info,
                    "Release archive does not match the current app version and signing configuration")
        signature = tool(*signer, "-p", archive)
        tool(*signer, "--verify", archive, signature)
        for name, releases in [("appcast.xml", RELEASES), ("gitee.xml", GITEE + "/releases")]:
            feed = archive.with_name(name)
            write_feed(info, archive, signature, f"{releases}/download/v{version}/{archive.name}", feed)
            tool(*signer, "-p", feed)
            tool(*signer, "--verify", feed)

        # Gitee serves the signed feed at a stable raw/main URL. That XML
        # isn't a build input. Refresh only the sources and their checksum.
        stable = ROOT / "updates/gitee.xml"
        stable.parent.mkdir(exist_ok=True)
        require(stable.parent.resolve() == stable.parent and not stable.is_symlink(), "Invalid feed path")
        staged = archive.with_name("stable.xml")
        shutil.copyfile(archive.with_name("gitee.xml"), staged)
        staged.replace(stable)
        src = archive.with_name("Mikan-source.zip")
        sums = archive.with_name("SHA256SUMS")
        write_sources(src, verify())
        write_sums(sums, src, archive, *windows)
        for path in windows:
            shutil.copyfile(path, target / path.name)
        for path in (src, sums):
            shutil.copyfile(path, source / path.name)
        for path in (archive, archive.with_name("appcast.xml"), archive.with_name("gitee.xml"), src, sums):
            path.replace(target / path.name)
        print(f"Signed and verified {target}. Review updates/gitee.xml before tagging. No upload performed.")


if __name__ == "__main__":
    sign()
