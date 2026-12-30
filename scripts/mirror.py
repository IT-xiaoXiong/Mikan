"""Mirror a tested GitHub release to Gitee. Neither build nor sign anything here."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import time
from xml.etree import ElementTree as XML

from verify import ROOT, require

REPO = "IT-xiaoXiong/Mikan"
GITEE = "https://gitee.com/it-xiaoxiong/Mikan"
REMOTE = "https://it-xiaoxiong@gitee.com/it-xiaoxiong/Mikan.git"
API = "https://gitee.com/api/v5/repos/it-xiaoxiong/Mikan/releases"
MAIN = "refs/heads/main"
FEED = "updates/gitee.xml"
APP, SOURCE = "Mikan-macOS-arm64.zip", "Mikan-source.zip"
WINDOWS = ("Mikan-Windows-arm64.zip", "Mikan-Windows-x64.zip")
INSTALLERS = ("Mikan-Windows-arm64-Setup.exe", "Mikan-Windows-x64-Setup.exe")


def windows_files(tag):
    version = tuple(map(int, tag.removeprefix("v").split(".")))
    if version >= (2, 5, 0):
        return WINDOWS + INSTALLERS
    return WINDOWS if version >= (1, 8, 0) else ()


def mirror_files(tag):
    # Give installers priority without changing the historical checksum order.
    windows = windows_files(tag)
    apps = (name for name in INSTALLERS + WINDOWS if name in windows)
    return (APP, *apps, "SHA256SUMS", "gitee.xml", SOURCE)


NS = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"


def git(*args, **kwargs):
    return subprocess.check_output(["git", "-c", "credential.helper=", "-c", "http.followRedirects=false",
                                    *args], cwd=ROOT, **kwargs)


def ref(name):
    return git("rev-parse", "--verify", name).decode().strip()


def preflight(tag):
    require(not tag or re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag), "Expected vX.Y.Z")
    head = ref("HEAD")
    tagref = "refs/tags/" + tag
    remote = {key: sha for sha, key in (line.split() for line in
              git("ls-remote", "--refs", REMOTE, MAIN, tagref).decode().splitlines())}
    require(MAIN in remote, "Missing Gitee main")
    base = remote[MAIN]
    # checkout uses full history. A Gitee-only commit must be integrated first.
    git("merge-base", "--is-ancestor", base, head)
    if tag:
        require(git("cat-file", "-t", tagref).strip() == b"tag", "Use an annotated tag")
        git("merge-base", "--is-ancestor", tagref, head)
        require(tagref not in remote or remote[tagref] == ref(tagref), "Gitee has a different tag")
    return base, head


def push(folder, key, value, token):
    if ref_on_gitee(key) == value:
        return
    helper = folder / "askpass"
    helper.write_text('#!/bin/sh\ncase "$1" in *Password*) printf "%s\\n" "$GITEE_TOKEN";; *) exit 1;; esac\n')
    helper.chmod(0o700)
    env = dict(os.environ, GIT_ASKPASS=str(helper), GIT_TERMINAL_PROMPT="0", GITEE_TOKEN=token, LC_ALL="C")
    git("push", "--no-follow-tags", REMOTE, value + ":" + key, env=env)
    require(ref_on_gitee(key) == value, "Unexpected Gitee ref after push")


def ref_on_gitee(key):
    return git("ls-remote", "--refs", REMOTE, key).decode().partition("\t")[0] or None


def fetch(url):
    return subprocess.check_output(["curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                                    "--retry", "2", "--retry-max-time", "480", "--connect-timeout", "20",
                                    "--speed-limit", "4096", "--speed-time", "75", "--max-time", "600", url])


def post(url, token, fields=None, file=None):
    # The token is a multipart field read from stdin. Never log API bodies or
    # forward authenticated writes on redirects. Reconcile before retrying.
    # Some hosted runners sustain only ~12 KB/s to Gitee. Allow 6 KiB/s
    # plus three minutes for setup and server processing, with a hard cap.
    seconds = min(2400, 180 + (file.stat().st_size + 6143) // 6144) if file else 180
    args = ["curl", "-q", "-sS", "--http1.1", "-H", "Expect:", "--connect-timeout", "20",
            "--speed-limit", "4096", "--speed-time", "75", "--max-time", str(seconds),
            "--proto", "=https", "-F", "access_token=<-"]
    for key, value in (fields or {}).items():
        args.extend(["--form-string", key + "=" + value])
    if file:
        args.extend(["-F", "file=@" + str(file)])
    proc = subprocess.run([*args, "-w", "\n%{http_code} %{size_upload} %{time_total}", url],
                          input=token.encode(), stdout=subprocess.PIPE)
    body, _, stats = proc.stdout.rpartition(b"\n")
    require(re.fullmatch(rb"[0-9]{3} [0-9]+ [0-9.]+", stats), "Missing Gitee transfer status")
    status, size, duration = stats.decode().split()
    if file:
        print(f"{file.name}: HTTP {status}, sent {size} bytes in {duration}s")
    if proc.returncode in (6, 7, 18, 28, 52, 55, 56) or status in ("408", "502", "503", "504"):
        raise ConnectionError(f"Gitee transfer interrupted (curl {proc.returncode}, HTTP {status})")
    require(proc.returncode == 0 and status in ("200", "201"),
            f"Gitee write failed (HTTP {status}). Check token and release.")
    return json.loads(body)


def validate(tag, files, feed, info):
    require(files["gitee.xml"] == feed, "Gitee manifest differs from the tagged source")
    archives = (SOURCE, APP, *windows_files(tag))
    require(all(files.get(name) for name in archives), "Missing application or source archive")
    sums = "".join(f"{sha256(files[name]).hexdigest()}  {name}\n" for name in archives)
    require(files["SHA256SUMS"] == sums.encode(), "Unexpected checksums or file names")
    require(tag == "v" + info["CFBundleShortVersionString"], "Wrong release version")
    signatures = set()
    for name, host in [("gitee.xml", GITEE), ("appcast.xml", "https://github.com/" + REPO)]:
        channel = XML.fromstring(files[name]).find("channel")
        item = channel.find("item")
        link = item.find("enclosure")
        require(channel.findtext(NS + "bundleIdentifier") == info["CFBundleIdentifier"]
                and item.findtext(NS + "version") == info["CFBundleVersion"]
                and item.findtext(NS + "shortVersionString") == tag[1:]
                and link.get("url") == f"{host}/releases/download/{tag}/{APP}"
                and link.get("length") == str(len(files[APP])), f"Wrong metadata in {name}")
        signatures.add(link.get(NS + "edSignature"))
    require(len(signatures) == 1 and all(signatures), "Mismatched archive signatures")


def github(folder, tag):
    gh = ["gh", "release"]
    args = ["--repo", REPO, tag]
    meta = json.loads(subprocess.check_output([*gh, "view", *args, "--json",
                                               "name,tagName,body,isDraft,isPrerelease"]))
    require(meta["tagName"] == tag and not meta["isDraft"] and not meta["isPrerelease"],
            "Only published stable releases can be mirrored")
    names = (*mirror_files(tag), "appcast.xml")
    patterns = [arg for name in names for arg in ("--pattern", name)]
    subprocess.run([*gh, "download", *args, "--dir", folder, *patterns], check=True)
    files = {name: (folder / name).read_bytes() for name in names}
    validate(tag, files, git("show", f"refs/tags/{tag}:{FEED}"),
             plistlib.loads(git("show", f"refs/tags/{tag}:Resources/Info.plist")))
    return meta, files


def attachment_names(url):
    listing = json.loads(fetch(url + "?per_page=100"))
    require(isinstance(listing, list) and len(listing) < 100, "Check the Gitee attachment list")
    existing = [asset["name"] for asset in listing]
    require(len(existing) == len(set(existing)), "Gitee has duplicate assets")
    return existing


def upload_missing(url, token, file):
    for attempt in range(3):
        if file.name in attachment_names(url):
            return  # A previous request may have succeeded even if the response was lost.
        print(f"Uploading {file.name} (attempt {attempt + 1})")
        try:
            post(url, token, file=file)
            return
        except ConnectionError:
            time.sleep(8 * (attempt + 1))
            if attempt == 2 and file.name not in attachment_names(url):
                raise


def attachments(folder, tag, meta, files, token):
    release = json.loads(fetch(f"{API}/tags/{tag}"))
    if release is None:
        require(token, "Missing Gitee release")
        release = post(API, token, {"name": meta["name"] or tag, "body": meta["body"] or tag,
                                    "tag_name": tag, "target_commitish": ref("refs/tags/" + tag + "^{commit}"),
                                    "prerelease": "false"})
    require(release["tag_name"] == tag and not release["prerelease"] and isinstance(release["id"], int),
            "Unexpected Gitee release")
    url = f"{API}/{release['id']}/attach_files"
    existing = attachment_names(url)
    # Check every existing file before adding anything. Never replace an asset.
    for name in sorted(mirror_files(tag), key=lambda name: name not in existing):
        if name not in existing:
            require(token, f"Missing Gitee file: {name}")
            upload_missing(url, token, folder / name)
        require(fetch(f"{GITEE}/releases/download/{tag}/{name}") == files[name],
                f"Anonymous download differs on Gitee: {name}")
        print("Verified", name, sha256(files[name]).hexdigest())


def sync_description(publish):
    # Invoked separately on main. No tags, branches, releases or access settings.
    token = os.environ.pop("GITEE_TOKEN", "")
    require(publish and token and os.getenv("GITHUB_REF") == MAIN, "Use the main-only description job")
    require(ref("HEAD") == ref(MAIN) and not git("status", "--porcelain"), "Check out a clean main")
    about = subprocess.check_output(["gh", "repo", "view", REPO, "--json", "description",
                                    "--jq", ".description"], text=True).strip()
    require(about and about != "null", "GitHub has no description to sync")
    endpoint = API.removesuffix("/releases")
    args = ["curl", "-q", "-fsS", "--proto", "=https", "--max-time", "60", "--request", "PATCH",
            "--data-urlencode", "access_token@-", "--data-urlencode", "name=Mikan",
            "--data-urlencode", "description=" + about, endpoint]
    data = subprocess.check_output(args, input=token.encode())
    result = json.loads(data)
    require(result.get("description") == about and result.get("private") is False,
            "Check the Gitee repository description and visibility")
    print("Gitee description verified.")


def run(tag, publish):
    token = os.environ.pop("GITEE_TOKEN", "") if publish else ""
    require(not publish or token, "Set GITEE_TOKEN in the gitee-sync environment")
    if publish:
        require(ref("HEAD") == ref(MAIN) and not git("status", "--porcelain"),
                "Check out a clean main before publishing")
    base, head = preflight(tag)
    changed = bool(git("diff", "--name-only", base, head, "--", FEED))
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        if tag:
            meta, files = github(folder, tag)
            if changed:
                require(git("show", f"{head}:{FEED}") == files["gitee.xml"],
                        "A different update is pending. Sync the newest release first.")
            key = "refs/tags/" + tag
            if publish:
                push(folder, key, ref(key), token)
            require(ref_on_gitee(key) == ref(key), "Gitee tag does not match")
            attachments(folder, tag, meta, files, token)
        elif changed:
            print("Gitee main held until the new release has verified downloads.")
            return
        if publish:
            push(folder, MAIN, head, token)
        require(ref_on_gitee(MAIN) == head, "Gitee main differs")
        if tag and git("show", f"{head}:{FEED}") == files["gitee.xml"]:
            require(fetch(f"{GITEE}/raw/main/{FEED}") == files["gitee.xml"], "Check the public update feed")
        print("Gitee verified at", head, tag)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", default="")
    parser.add_argument("--publish", action="store_true", help="Allow writes using GITEE_TOKEN")
    parser.add_argument("--description", action="store_true", help="Only sync the public description")
    args = parser.parse_args()
    if args.description:
        require(not args.tag, "Choose either a release or a description update")
        sync_description(args.publish)
    else:
        run(args.tag, args.publish)
