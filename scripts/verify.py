"""Validate the public source tree without a network connection or a window server."""
from pathlib import Path
import json
import plistlib
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]

# Enumerate distributable assets explicitly. A developer's other previews stay local.
FILES = """
.gitignore .github/workflows/check.yml .github/workflows/gitee.yml .github/ISSUE_TEMPLATE/bug.md
.github/pull_request_template.md LICENSE README.md README.zh-CN.md
AGENTS.md CONTRIBUTING.md CONTRIBUTING.zh-CN.md CHANGELOG.md
build.sh test.sh studio.sh motion-lab.sh scripts/swift.sh scripts/verify.py scripts/package.py scripts/sparkle.sh scripts/appcast.py scripts/test_update.py scripts/sync.py
scripts/mirror.py scripts/test_mirror.py scripts/mikan_mcp.py Tests/test_mikan_mcp.py
scripts/windows_release.py Windows/Readme.txt Windows/Sounds.swift Windows/PropFrames.swift Windows/PropAtlas.swift Windows/settings.h Windows/settings.c
Windows/README.md Windows/README.zh-CN.md Windows/bootstrap.py Windows/build.sh Windows/guest.py
Windows/InstallerArt.swift Windows/Setup.nsi Windows/SetupCheck.cs
Windows/Compile.cs Windows/WindowCheck.cs Windows/assets.py Windows/shader.py Windows/notices.py
Windows/VectorMath.swift Windows/MotionBridge.swift Windows/pet_host.h Windows/pet_host.c
Windows/renderer.h Windows/renderer.c Windows/lab.c Windows/desktop.c Windows/typing_focus.c Windows/typing_focus.h Windows/test.c
Windows/panel.c Windows/panel.h Windows/studio.c Windows/studio.h
Windows/agenda.h Windows/agenda.c Windows/rule_editor.c Windows/bubble.h Windows/bubble.c
Windows/Bridge/module.modulemap Windows/Bridge/wire.h Windows/codec.zig Windows/codec.h
Windows/agent.h Windows/agent.c Windows/discovery.c Windows/local.zig
Windows/calendar.c Windows/WallClock.swift Windows/Workbench.swift Windows/companion.h
Windows/office.c Windows/office.h Windows/updates.c Windows/version.h
Resources/Info.plist Resources/Interface.json Resources/Mikan.icns Resources/Cats.png Resources/Mikan.metal Resources/Workmates.rgba
docs/en/architecture.md docs/zh-CN/architecture.md
docs/en/development.md docs/zh-CN/development.md
docs/en/updates.md docs/zh-CN/updates.md
docs/en/feature-sync-checklist.md docs/zh-CN/feature-sync-checklist.md
docs/specs/top-playground/01-domain-feature-design.md
docs/specs/top-playground/02-technical-dev-guide.md
docs/specs/custom-cat-studio/01-domain-feature-design.md
docs/specs/custom-cat-studio/02-technical-dev-guide.md
docs/specs/reminders-agent-bridge/01-domain-feature-design.md
docs/specs/reminders-agent-bridge/02-technical-dev-guide.md
docs/specs/v26-studio-reminders-office/01-domain-feature-design.md
docs/specs/v26-studio-reminders-office/02-technical-dev-guide.md
docs/specs/extensible-architecture/01-domain-architecture-design.md
docs/specs/extensible-architecture/02-technical-refactor-guide.md
docs/media/windows-settings.png docs/media/windows-habits.png docs/media/windows.gif docs/media/windows.mp4
docs/media/windows-studio.png docs/media/windows-weekly-rule.png docs/media/windows-bubble.png docs/media/wheel.gif
docs/media/repose.png docs/media/sulk.png docs/media/sulk.gif docs/media/bird.png docs/media/bird.gif
docs/media/cover.png docs/media/cover.gif docs/media/settings.png docs/media/activities.png
docs/media/mikan.png docs/media/mikan.mp4 docs/media/ginkgo.png docs/media/ginkgo.mp4
docs/media/life.gif docs/media/practice.mp4 docs/media/pursuit.mp4 docs/media/ledge.mp4 docs/media/visits.mp4
docs/media/visits.png docs/media/focus.png docs/media/glance.mp4
docs/media/gestures.gif docs/media/gestures.mp4 docs/media/finds.mp4 docs/media/finds.png docs/media/privacy.mp4 docs/media/rebound.mp4
""".split()
SWIFT_DIRS = ("Sources/Core", "Sources/Geometry", "Sources/Rendering", "Sources/Mac", "Tests", "Tools")
BINARY = {".gif", ".icns", ".png", ".mp4", ".rgba"}
DEMO_MEDIA = frozenset(name for name in FILES if name.startswith("docs/media/"))
DOC_LINK = re.compile(r'\]\(([^)\s]+)\)|(?:href|src|srcset)="([^"]+)"')


def release_root():
    version = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
    return f"https://raw.githubusercontent.com/IT-xiaoXiong/Mikan/v{version}/"


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def check_imports(name, contents):
    allowed = {"Foundation", "simd"}
    if name.startswith("Sources/Rendering/"):
        allowed.add("Metal")
    elif not name.startswith(("Sources/Core/", "Sources/Geometry/")):
        return
    imports = re.findall(r"(?m)^[ \t]*(?:@\w+\s+)*import\s+(?:(?:class|struct|func|enum|protocol|var|let|typealias)\s+)?(\w+)", contents)
    extra = set(imports) - allowed
    require(not extra, f"{name} imports {sorted(extra)} outside its layer")


def links(name, contents, files, media_root):
    normalized = set()
    for markdown, html in DOC_LINK.findall(contents):
        target = (markdown or html).split("#")[0]
        if media_root and target.startswith(media_root + "docs/media/"):
            media = target.removeprefix(media_root)
            require(media in DEMO_MEDIA, f"{name} links to unknown media: {media}")
            normalized.add(media)
            continue
        if not target or target.startswith("https://"):
            continue
        path = (ROOT / name).parent.joinpath(target).resolve()
        require(path in files, f"{name} has a missing or private link to {target}")
        normalized.add(path.relative_to(ROOT).as_posix())
    return normalized


def verify():
    names = set(FILES)
    # Checkouts always need every asset. The release ZIP uses tagged URLs
    # instead. Relative links to omitted files must still fail verification.
    media_root = None
    if not (ROOT / ".git").exists() and not (ROOT / "docs/media").exists():
        names.difference_update(DEMO_MEDIA)
        media_root = release_root()
    # Created at the first signed dual-host release. Include it in the public
    # checks, source ZIP and Git tree without requiring private keys on forks.
    if (ROOT / "updates/gitee.xml").is_file():
        names.add("updates/gitee.xml")
    for folder in SWIFT_DIRS:
        sources = list((ROOT / folder).glob("*.swift"))
        require(sources, f"No Swift sources in {folder}")
        names.update(p.relative_to(ROOT).as_posix() for p in sources)
    # Swift 文件按目录收集，额外检查跨端依赖的模块没有被移出源码包。
    for module in ("Core/BubbleLayout", "Core/FocusTimer", "Mac/PowerMonitor", "Mac/ShortcutRecorder",
                   "Core/LivingMotion", "Core/CatDay", "Core/PlayTogether", "Core/DailyScene",
                   "Core/BoxAmbush", "Core/GuestVisit", "Mac/GuestInvitation",
                   "Core/Appearance", "Core/CustomAction", "Mac/CustomActionSheet", "Mac/CustomActionStore"):
        require(f"Sources/{module}.swift" in names, f"Missing public module: {module}")
    if (ROOT / ".git").exists():
        raw = subprocess.check_output(["git", "ls-files", "-z", "--cached", "--others",
                                       "--exclude-standard"], cwd=ROOT)
        candidates = set(raw.decode().split("\0")) - {""}
        require(candidates == names,
                f"Review Git files outside the manifest: {sorted(candidates - names)}. "
                f"Missing from Git: {sorted(names - candidates)}")

    private_terms = ROOT / ".local/exclude-terms.txt"
    excluded = []
    if private_terms.is_file():
        excluded = [s.strip().casefold() for s in private_terms.read_text(encoding="utf-8").splitlines()
                    if s.strip()]
    files = {ROOT / name for name in names}
    docs = {}
    for name in sorted(names):
        path = ROOT / name
        require(path.is_file() and path.resolve() == path and path.stat().st_size,
                f"Missing, empty or linked file: {name}")
        require(not any(term in name.casefold() for term in excluded), "Private file name detected")
        if path.suffix in BINARY:
            continue
        text = path.read_text(encoding="utf-8")
        require(not any(term in text.casefold() for term in excluded), f"Private term in {name}")
        require(not re.search(r"/(?:Users|home)/[^/\s]+/|file:/{2}|BEGIN [A-Z ]*PRIVATE KEY", text),
                f"Check local paths or private material in {name}")
        if path.suffix == ".swift":
            check_imports(name, text)
        if path.suffix == ".md":
            docs[name] = links(name, text, files, media_root)

    labels = json.loads((ROOT / "Resources/Interface.json").read_text(encoding="utf-8"))
    for key in ("乐园活动", "只巡逻", "原地坐着", "起居与陪伴", "玩具与惊喜", "白袜", "白下巴",
                "顶部大小", "自定义", "全选", "撤销", "重做", "自定义短剧…", "立即试演", "选用已保存的短剧", "导入 JSON 或分享码", "导入草稿", "折耳", "短腿", "开启异瞳", "体型", "消息记录", "气泡外观", "提醒提示音",
                "一二三木头猫", "来回传球", "拨纸团", "串门 5 分钟", "用分享码邀请…", "送客", "当前任务",
                "开始专注", "会议隐身", "恢复默认快捷键", "电池或低电量时省电（30 fps）"):
        require(labels.get(key), f"Missing shared translation: {key}")
    for language in ("en", "zh-CN"):
        name = f"docs/{language}/architecture.md"
        architecture = (ROOT / name).read_text(encoding="utf-8")
        require(all(label in architecture for label in ("69", "373", "5,968", "`eye2`", "67", "`workPanel`", "68", "`expression`")),
                f"Check shader layout in {name}")

    def shared_targets(doc):
        return {link.replace("zh-CN/", "en/").replace(".zh-CN.md", ".md")
                for link in docs[doc]}

    for english, chinese in [("README.md", "README.zh-CN.md"),
                             ("Windows/README.md", "Windows/README.zh-CN.md"),
                             ("CONTRIBUTING.md", "CONTRIBUTING.zh-CN.md"),
                             ("docs/en/architecture.md", "docs/zh-CN/architecture.md"),
                             ("docs/en/development.md", "docs/zh-CN/development.md"),
                             ("docs/en/updates.md", "docs/zh-CN/updates.md"),
                             ("docs/en/feature-sync-checklist.md", "docs/zh-CN/feature-sync-checklist.md")]:
        require(english in docs[chinese] and chinese in docs[english],
                f"Missing language switch between {english} and {chinese}")
        require(shared_targets(english) == shared_targets(chinese),
                f"Check links and media parity in {english} and {chinese}")
    require(DEMO_MEDIA <= docs["README.md"],
            "Some public media are missing from the READMEs")
    print(f"Verified {len(names)} public files, Swift imports and {len(docs)} Markdown documents.")
    return sorted(names)


if __name__ == "__main__":
    verify()
