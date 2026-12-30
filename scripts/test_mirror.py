"""Exercise release packaging and mirror safeguards without credentials."""
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import mirror as m
import package
import verify


class SourcePackageTests(unittest.TestCase):
    def test_lightweight_sources(self):
        files = package.source_contents()
        public = verify.verify()
        self.assertEqual(set(files), {n for n in public if not n.startswith("docs/media/")})
        for name, data in files.items():
            if not name.endswith(".md"):
                self.assertEqual(data, (verify.ROOT / name).read_bytes(), name)
        base = verify.release_root()
        for readme in ("README.md", "README.zh-CN.md"):
            for media in verify.DEMO_MEDIA:
                self.assertIn((base + media).encode(), files[readme])
        self.assertIn((base + "docs/media/windows-settings.png").encode(), files["Windows/README.md"])
        self.assertIn(b"](../../scripts/package.py)", files["docs/en/development.md"])

        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / m.SOURCE
            package.write_sources(path, files)
            with ZipFile(path) as archive:
                self.assertTrue(archive.getinfo("Mikan/build.sh").external_attr >> 16 & 0o111)
                archive.extractall(tmp)
            with patch.object(verify, "ROOT", Path(tmp).resolve() / "Mikan"):
                self.assertEqual(verify.verify(), sorted(files))
                readme = verify.ROOT / "README.md"
                readme.write_bytes(files["README.md"].replace(base.encode(), b"", 1))
                with self.assertRaisesRegex(SystemExit, "missing or private link"):
                    verify.verify()
            with self.assertRaises(SystemExit):
                package.check_sources(path, dict(files, LICENSE=b"stale"))
            with ZipFile(path, "a") as archive:
                archive.writestr("Mikan/docs/media/cover.gif", b"unexpected")
            with self.assertRaises(SystemExit):
                package.check_sources(path, files)


class MirrorTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.tag = "v1.2.3"
        self.meta = {"name": "Mikan", "body": "Test release"}
        self.info = {"CFBundleIdentifier": "test", "CFBundleShortVersionString": "1.2.3",
                     "CFBundleVersion": "9"}
        self.files = {m.APP: b"app", m.SOURCE: b"src"}
        self.files["SHA256SUMS"] = "".join(f"{sha256(self.files[key]).hexdigest()}  {key}\n"
                                           for key in (m.SOURCE, m.APP)).encode()
        for name, host in [("gitee.xml", m.GITEE), ("appcast.xml", "https://github.com/" + m.REPO)]:
            self.files[name] = f"""<rss xmlns:s="{m.NS[1:-1]}"><channel><s:bundleIdentifier>test</s:bundleIdentifier>
            <item><s:version>9</s:version><s:shortVersionString>1.2.3</s:shortVersionString>
            <enclosure length="3" url="{host}/releases/download/{self.tag}/{m.APP}" s:edSignature="test"/>
            </item></channel></rss>""".encode()

    def test_pinned_assets(self):
        feed = self.files["gitee.xml"]
        m.validate(self.tag, self.files, feed, self.info)
        for name in self.files:
            with self.subTest(file=name), self.assertRaises(SystemExit):
                changed = dict(self.files)
                changed[name] = (changed[name].replace(b"github.com", b"other.test")
                                 if name == "appcast.xml" else changed[name] + b"x")
                m.validate(self.tag, changed, feed, self.info)
        with self.assertRaises(SystemExit):
            m.validate("v2.0.0", self.files, feed, self.info)

    def test_both_windows_architectures_required_since_180(self):
        files = dict(self.files)
        for xml in ("gitee.xml", "appcast.xml"):
            files[xml] = files[xml].replace(b"1.2.3", b"1.8.0")
        info = dict(self.info, CFBundleShortVersionString="1.8.0")

        def validate():
            m.validate("v1.8.0", files, files["gitee.xml"], info)

        with self.assertRaises(SystemExit):
            validate()
        for name in m.WINDOWS:
            files[name] = name.encode()
            files["SHA256SUMS"] += f"{sha256(files[name]).hexdigest()}  {name}\n".encode()
        validate()
        for name in m.WINDOWS:
            original = files.pop(name)
            with self.assertRaises(SystemExit):
                validate()
            files[name] = b"wrong"
            with self.assertRaises(SystemExit):
                validate()
            files[name] = original

    def test_installers_start_at_250(self):
        from windows_release import NAMES
        self.assertEqual(m.windows_files("v2.4.9"), m.WINDOWS)
        self.assertEqual(m.windows_files("v2.5.0"), NAMES)
        self.assertEqual(m.windows_files("v3.0.0"), NAMES)
        files = dict(self.files)
        for xml in ("gitee.xml", "appcast.xml"):
            files[xml] = files[xml].replace(b"1.2.3", b"2.5.0")
        info = dict(self.info, CFBundleShortVersionString="2.5.0")

        def validate():
            m.validate("v2.5.0", files, files["gitee.xml"], info)

        for name in NAMES:
            files[name] = name.encode()
            files["SHA256SUMS"] += f"{sha256(files[name]).hexdigest()}  {name}\n".encode()
        validate()
        for name in m.INSTALLERS:
            original = files.pop(name)
            with self.subTest(missing=name), self.assertRaises(SystemExit):
                validate()
            files[name] = b"replaced"
            with self.subTest(modified=name), self.assertRaises(SystemExit):
                validate()
            files[name] = original

    def test_description_is_explicit_and_scoped(self):
        with patch.dict(m.os.environ, GITEE_TOKEN="dummySecret", GITHUB_REF=m.MAIN), \
             patch.object(m, "ref", return_value="main"), patch.object(m, "git", return_value=b""), \
             patch.object(m.subprocess, "check_output") as call:
            call.side_effect = ["Mikan & cats", b'{"description": "Mikan & cats", "private": false}']
            m.sync_description(True)
            cmd = call.call_args.args[0]
            self.assertEqual(cmd[-1], "https://gitee.com/api/v5/repos/it-xiaoxiong/Mikan")
            self.assertIn("description=Mikan & cats", cmd)
            self.assertNotIn("dummySecret", str(cmd))
            self.assertEqual(call.call_args.kwargs.get("input"), b"dummySecret")
        with patch.dict(m.os.environ, GITEE_TOKEN="test", GITHUB_REF="refs/tags/v1.8.0"):
            with self.assertRaises(SystemExit):
                m.sync_description(True)

    def test_repair_and_conflict(self):
        stored = {m.APP: self.files[m.APP]}
        uploaded = []

        def fetch(url):
            if "/tags/" in url:
                return json.dumps({"id": 8, "tag_name": self.tag, "prerelease": False})
            if "/attach_files?" in url:
                return json.dumps([{"name": key} for key in stored])
            return stored[url.split("/")[-1]]

        def post(url, token, file):
            self.assertNotIn(file.name, stored)
            uploaded.append(file.name)
            stored[file.name] = self.files[file.name]

        with patch.object(m, "fetch", fetch), patch.object(m, "post", post):
            def sync():
                m.attachments(self.root, self.tag, self.meta, self.files, "dummy")

            sync()
            sync()
            self.assertEqual(uploaded, ["SHA256SUMS", "gitee.xml", m.SOURCE])
            stored[m.APP] = b"different"
            del stored[m.SOURCE]
            with self.assertRaises(SystemExit):
                sync()
            self.assertNotIn(m.SOURCE, stored)
            # Even a conflict in the last asset must stop the first upload.
            stored.clear()
            stored[m.SOURCE] = b"different"
            with self.assertRaises(SystemExit):
                sync()
            self.assertNotIn(m.APP, stored)

    def test_installers_before_portables_and_source_last(self):
        tail = ("SHA256SUMS", "gitee.xml", m.SOURCE)
        self.assertEqual(m.mirror_files("v1.7.0"), (m.APP, *tail))
        self.assertEqual(m.mirror_files("v1.8.0"), (m.APP, *m.WINDOWS, *tail))
        order = (m.APP, *m.INSTALLERS, *m.WINDOWS, *tail)
        self.assertEqual(m.mirror_files("v2.6.0"), order)
        files = {name: name.encode() for name in order}
        release = json.dumps({"id": 8, "tag_name": "v2.6.0", "prerelease": False})

        def fetch(url):
            return release if "/tags/" in url else files[url.split("/")[-1]]

        with patch.object(m, "fetch", fetch), patch.object(m, "attachment_names", return_value=[]), \
             patch.object(m, "upload_missing") as upload:
            m.attachments(self.root, "v2.6.0", self.meta, files, "dummy")
            self.assertEqual([c.args[-1].name for c in upload.call_args_list], list(order))

    @patch.object(m.subprocess, "run")
    def test_upload_budget_and_secret(self, invoke):
        invoke.return_value = subprocess.CompletedProcess([], 0, stdout=b'{"id":1}\n201 128 0.32')
        for name, size in ((m.APP, 2239059), (m.SOURCE, 12280299)):
            with (self.root / name).open("wb") as out:
                out.truncate(size)
            m.post("https://example.invalid", "dummy", file=self.root / name)
            args = invoke.call_args.args[0]
            self.assertNotIn("dummy", " ".join(args))
            self.assertEqual(invoke.call_args.kwargs["input"], b"dummy")
            self.assertGreater(int(args[args.index("--max-time") + 1]), size / 10000 + 90)
            self.assertNotIn("-L", args)
        invoke.return_value = subprocess.CompletedProcess([], 28, stdout=b"\n000 10879281 900.00")
        with self.assertRaises(ConnectionError):
            m.post("https://example.invalid", "dummy", file=self.root / m.SOURCE)

    @patch.object(m.time, "sleep")
    def test_timeout_after_upload(self, sleep):
        names = [[], [m.APP]]
        with patch.object(m, "attachment_names", side_effect=names), \
             patch.object(m, "post", side_effect=ConnectionError) as request:
            m.upload_missing("test", "dummy", self.root / m.APP)
            request.assert_called_once()
        with patch.object(m, "attachment_names", return_value=[]), \
             patch.object(m, "post", side_effect=[ConnectionError, {}]) as request:
            m.upload_missing("test", "dummy", self.root / m.APP)
            self.assertEqual(request.call_count, 2)
        with patch.object(m, "attachment_names", return_value=[]), \
             patch.object(m, "post", side_effect=ConnectionError) as request:
            with self.assertRaises(ConnectionError):
                m.upload_missing("test", "dummy", self.root / m.APP)
            self.assertEqual(request.call_count, 3)
        with patch.object(m, "attachment_names", return_value=[]), \
             patch.object(m, "post", side_effect=SystemExit) as request:
            with self.assertRaises(SystemExit):
                m.upload_missing("test", "dummy", self.root / m.APP)
            request.assert_called_once()

    def test_main_and_tag(self):
        repo, remote = self.root / "source", self.root / "target.git"
        repo.mkdir()
        with patch.object(m, "ROOT", repo), patch.object(m, "REMOTE", str(remote)):
            m.git("init", "-q", "-b", "main")
            m.git("init", "-q", "--bare", "-b", "main", str(remote))
            m.git("config", "user.name", "Mirror Test")
            m.git("config", "user.email", "test@example.invalid")
            m.git("commit", "-qm", "base", "--allow-empty")
            m.git("push", "-q", str(remote), m.MAIN)
            base = m.ref("HEAD")
            key = "refs/tags/" + self.tag
            m.git("commit", "-qm", "next", "--allow-empty")
            m.git("tag", "-a", self.tag, "-m", "release")
            self.assertEqual(m.preflight(self.tag), (base, m.ref("HEAD")))
            m.push(self.root, key, m.ref(key), "dummy")
            m.push(self.root, m.MAIN, m.ref("HEAD"), "dummy")
            self.assertEqual(m.ref_on_gitee(m.MAIN), m.ref("HEAD"))
            (repo / m.FEED).parent.mkdir()
            (repo / m.FEED).write_bytes(self.files["gitee.xml"])
            m.git("add", m.FEED)
            m.git("commit", "-qm", "not published")
            with patch.dict(m.os.environ, GITEE_TOKEN="dummy"):
                m.run("", True)
            self.assertNotEqual(m.ref_on_gitee(m.MAIN), m.ref("HEAD"))
            m.git("tag", "-a", "-f", self.tag, "-m", "different")
            with self.assertRaises(SystemExit):
                m.preflight(self.tag)
            with self.assertRaises(SystemExit):
                m.preflight("v1.2.3-rc1")
            m.git("switch", "--detach", "-q", base)
            with self.assertRaises(subprocess.CalledProcessError):
                m.preflight("")


if __name__ == "__main__":
    unittest.main()
