"""Preflight both hosts. Push main and one immutable release tag only with --push."""
import argparse
import plistlib
import re
import subprocess

from verify import ROOT, require

HOSTS = {"origin": "github.com/IT-xiaoXiong/Mikan", "gitee": "gitee.com/it-xiaoxiong/Mikan"}


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def remote_refs(remote, refs):
    lines = git("ls-remote", "--refs", remote, *refs).splitlines()
    return {ref: sha for sha, ref in (line.split() for line in lines)}


def check_remote(remote, path, wanted):
    host, repo = path.split("/", 1)
    allowed = {f"https://{path}", f"git@{host}:{repo}", f"ssh://git@{path}"}
    for flags in ((), ("--push",)):
        url = git("remote", "get-url", *flags, "--all", remote)
        require(url.removesuffix(".git") in allowed, f"Check the fetch and push URLs of {remote}")
    mirror = subprocess.run(["git", "config", "--type=bool", "--get", f"remote.{remote}.mirror"],
                            cwd=ROOT, text=True, capture_output=True)
    require(mirror.returncode == 1 or (mirror.returncode == 0 and mirror.stdout.strip() == "false"),
            f"Cannot use a mirror remote for {remote}")
    existing = remote_refs(remote, wanted)
    main = "refs/heads/main"
    if main in existing:
        git("fetch", "--no-tags", remote, main)
        require(git("rev-parse", "FETCH_HEAD") == existing[main], f"{remote} changed during preflight")
        require(subprocess.run(["git", "merge-base", "--is-ancestor", existing[main], wanted[main]],
                               cwd=ROOT).returncode == 0, f"Merge {remote}/main before syncing")
    for name, sha in existing.items():
        require(name == main or wanted[name] == sha, f"Conflicting tag on {remote}: {name}")


def sync():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", help="Existing local vX.Y.Z tag at main")
    parser.add_argument("--push", action="store_true", help="Publish after both dry runs pass")
    args = parser.parse_args()
    require(git("branch", "--show-current") == "main" and not git("status", "--porcelain"),
            "Switch to a clean main before publishing")
    main = "refs/heads/main"
    wanted = {main: git("rev-parse", main)}
    if args.tag:
        version = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
        require(re.fullmatch(r"v\d+\.\d+\.\d+", args.tag) and args.tag == "v" + version,
                "Tag must match the application version")
        ref = "refs/tags/" + args.tag
        require(git("cat-file", "-t", ref) == "tag", "Use an annotated tag")
        require(git("rev-parse", ref + "^{commit}") == wanted[main], "Tag does not point to main")
        wanted[ref] = git("rev-parse", ref)
    # Pin the exact objects checked here. Never mirror branches, force a push,
    # delete a ref, or send a maintainer's other local tags.
    refspecs = [sha + ":" + ref for ref, sha in wanted.items()]
    for remote, path in HOSTS.items():
        check_remote(remote, path, wanted)
        git("push", "--dry-run", "--no-follow-tags", remote, *refspecs)
    if not args.push:
        print("Both dry runs passed. No refs pushed.")
        return
    for remote in HOSTS:
        git("push", "--no-follow-tags", remote, *refspecs)
    for remote in HOSTS:
        require(remote_refs(remote, wanted) == wanted, f"Check {remote} after push")
    print("GitHub and Gitee agree:", wanted)


if __name__ == "__main__":
    sync()
