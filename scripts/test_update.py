"""Exercise a real Sparkle install against two disposable apps on loopback."""
import argparse
import functools
from pathlib import Path
import plistlib
import subprocess
import tempfile
import threading
import time
import uuid
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

from appcast import write_feed
from verify import ROOT, require


def run(*args, **options):
    return subprocess.run(args, check=True, **options)


def test():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tamper", choices=("feed", "archive"))
    parser.add_argument("--route", choices=("primary", "fallback", "stale", "gitee", "github", "both-down", "manual"), default="primary")
    options = parser.parse_args()
    if options.tamper and options.route in ("both-down", "manual"):
        parser.error("Choose a route with an installable package for tamper testing")
    sdk = Path(subprocess.check_output(["bash", "scripts/sparkle.sh"], cwd=ROOT, text=True).strip())
    with tempfile.TemporaryDirectory(prefix="update-test-", dir=ROOT / ".build") as tmp:
        root = Path(tmp)
        web = root / "feed"
        web.mkdir()
        requests = []

        class Handler(SimpleHTTPRequestHandler):
            def do_GET(self):
                requests.append(self.path.split("?")[0])
                super().do_GET()

        handler = functools.partial(Handler, directory=str(web))
        with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            base = f"http://127.0.0.1:{server.server_port}/"
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                exercise(sdk, root, web, base, options.tamper, options.route)
            finally:
                server.shutdown()
            expected = {
                "primary": ["/appcast.xml"], "github": ["/appcast.xml"], "gitee": ["/gitee.xml"]
            }.get(options.route, ["/appcast.xml", "/gitee.xml"])
            require([p for p in requests if p.endswith(".xml")] == expected,
                    f"Unexpected feed sequence: {requests}")
            print("PASS feed sequence", expected)


def exercise(sdk, root, web, base, tamper, route):
    app = root / "MikanUpdateProbe.app"
    contents = app / "Contents"
    binary = contents / "MacOS/Probe"
    binary.parent.mkdir(parents=True)
    run("ditto", sdk / "Sparkle.framework", contents / "Frameworks/Sparkle.framework")
    run("swiftc", "-swift-version", "5", "-D", "MIKAN_UPDATES", "-F", sdk,
        "-module-cache-path", ROOT / ".build/modules", "-Xlinker", "-rpath", "-Xlinker",
        "@executable_path/../Frameworks", *sorted((ROOT / "Sources/Core").glob("*.swift")),
        "Sources/Mac/CatNames.swift", "Sources/Mac/DeskRules.swift", "Sources/Mac/Interface.swift",
        "Sources/Mac/Updates.swift", "Tests/UpdateProbe.swift",
        "-o", binary, cwd=ROOT)
    public, temporary_key = subprocess.check_output([binary, "--test-key"]).splitlines()

    def sign(path):
        return subprocess.check_output(
            [sdk / "bin/sign_update", "--ed-key-file", "-", "-p", path],
            input=temporary_key + b"\n").decode().strip()

    info = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
    info.update(CFBundleName="MikanUpdateProbe", CFBundleDisplayName="MikanUpdateProbe",
                CFBundleIdentifier="local.mikan.updatetest." + uuid.uuid4().hex, CFBundleExecutable="Probe",
                SUPublicEDKey=public.decode(), SUFeedURL=base + "appcast.xml",
                MikanGiteeFeedURL=base + "gitee.xml", MikanTestRoute=route,
                NSAppTransportSecurity={"NSAllowsLocalNetworking": True})
    metadata = contents / "Info.plist"

    def build(version):
        info.update(CFBundleVersion=str(version), CFBundleShortVersionString=f"0.0.{version}")
        metadata.write_bytes(plistlib.dumps(info))
        run("codesign", "--force", "--sign", "-", app)

    build(2)
    archive = web / "probe.zip"
    run("ditto", "-ck", "--keepParent", "--norsrc", app, archive)
    primary = web / "appcast.xml"
    mirror = web / "gitee.xml"
    signature = sign(archive)
    if route not in ("fallback", "gitee", "both-down", "manual"):
        release = dict(info)
        if route == "stale":
            release.update(CFBundleVersion="1", CFBundleShortVersionString="0.0.1")
        write_feed(release, archive, signature, base + archive.name, primary)
        sign(primary)
    if route not in ("github", "both-down"):
        write_feed(info, archive, signature, base + archive.name, mirror)
        sign(mirror)
    feed = mirror if route in ("fallback", "gitee", "stale") else primary
    build(1)
    if route == "manual":
        run(binary, timeout=25)
        return
    if route == "both-down":
        run(binary, "--expect-stop", timeout=50)
        require(plistlib.loads(metadata.read_bytes())["CFBundleVersion"] == "1", "Unexpected installation")
        return
    if tamper:
        if tamper == "feed":
            data = feed.read_bytes()
            require(b"<title>Mikan</title>" in data, "Missing title in test feed")
            feed.write_bytes(data.replace(b"<title>Mikan</title>", b"<title>Other</title>"))
        else:
            data = bytearray(archive.read_bytes())
            data[len(data) // 2] ^= 1
            archive.write_bytes(data)
        result = subprocess.run([binary, "-AppleLanguages", "(en)"], timeout=50)
        expected = 20 if tamper == "feed" else 21
        require(result.returncode == expected, f"Expected {tamper} signature rejection, got {result.returncode}")
        require(plistlib.loads(metadata.read_bytes())["CFBundleVersion"] == "1",
                "Original app must remain intact")
        run("codesign", "--verify", "--deep", "--strict", app)
        print(f"PASS rejected modified {tamper} and preserved original version")
        return
    run(binary, timeout=50)

    # The installer runs out of process and finishes after the old bundle exits.
    # macOS may pause the filesystem swap while its background checks finish.
    # Do not remove the bundle while the independent installer still needs it.
    deadline = time.monotonic() + 240
    while time.monotonic() < deadline:
        if metadata.is_file() and plistlib.loads(metadata.read_bytes())["CFBundleVersion"] == "2":
            run("codesign", "--verify", "--deep", "--strict", app)
            print("PASS replaced test build 1 with signed build 2")
            run(binary, "--verify-nickname", timeout=10)
            return
        time.sleep(0.25)
    raise SystemExit("The disposable app was not updated")


if __name__ == "__main__":
    test()
