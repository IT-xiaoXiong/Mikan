"""只访问 127.0.0.1。用临时 HOME 验证 stdio 协议、发现文件和可选的真实 QA 桥接。"""
import errno
import http.client
import http.server
import json
import os
from pathlib import Path
import shlex
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time


ROOT = Path(__file__).resolve().parents[1]
MCP = ROOT / "scripts/mikan_mcp.py"
QA = ROOT / ".build/Mikan-QA.app/Contents/MacOS/Mikan"
CALLS = [
    ("mikan_say", {"id": "qa-say", "source": "", "text": "消息已送达", "action": "celebrate"}),
    ("mikan_remind", {"id": "qa-remind", "text": "喝水", "action": "water", "snoozeMinutes": 1}),
    ("mikan_set_status", {"state": "working", "source": "Agent", "ttl": 30}),
    ("mikan_run_script", {"steps": [{"op": "prop", "kind": "cup", "duration": 1},
                                    {"op": "say", "text": "辛苦啦", "duration": 1}]}),
    ("mikan_preview_cat", {"recipe": {"name": "栗子", "fur": "#ffad66", "pattern": "tabby"}}),
]


def environment(home, config=None):
    env = dict(os.environ, HOME=str(home))
    if os.name == "nt":
        env.update(USERPROFILE=str(home), APPDATA=str(home / "AppData/Roaming"))
    for key in ("MIKAN_PORT", "MIKAN_TOKEN", "MIKAN_AUTO_NOTIFY", "MIKAN_SOURCE"):
        env.pop(key, None)
    if config:
        env.update(MIKAN_PORT=str(config["port"]), MIKAN_TOKEN=config["token"])
    return env


def exchange(home, config=None, script=MCP, auto_notify=True, client=None, source=None):
    env = environment(home, config)
    if not auto_notify:
        env["MIKAN_AUTO_NOTIFY"] = "0"
    if source:
        env["MIKAN_SOURCE"] = source
    messages = [
        {"id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "clientInfo": client or {}}},
        {"method": "notifications/initialized"},
        {"id": 2, "method": "tools/list"},
    ] + [{"id": i, "method": "tools/call", "params": {"name": name, "arguments": args}}
         for i, (name, args) in enumerate(CALLS, 3)]
    if source:
        messages[3]["params"]["arguments"] = dict(CALLS[0][1], source="手动来源")
    wire = "".join(json.dumps(dict(m, jsonrpc="2.0")) + "\n" for m in messages)
    process = subprocess.run([sys.executable, str(script)], input=wire, capture_output=True, text=True, encoding="utf-8",
                             check=True, env=env, timeout=15)
    replies = [json.loads(s) for s in process.stdout.splitlines()]
    assert [m["id"] for m in replies] == list(range(1, 8))
    assert replies[0]["result"]["protocolVersion"] == "2025-06-18"
    tools = replies[1]["result"]["tools"]
    assert [t["name"] for t in tools] == [name for name, _ in CALLS]
    reminder = tools[1]["description"]
    assert "知道了" in reminder and "已完成" not in reminder and "推迟" not in reminder
    instructions = replies[0]["result"].get("instructions", "")
    if auto_notify:
        assert all(part in instructions for part in ("working", "waitingApproval", "done", "error",
                                                     "mikan_say", "mikan_remind", "简短问答", "静默忽略"))
    else:
        assert not instructions
    assert all(("主动" in tool["description"]) == auto_notify for tool in tools[:3])
    for reply in replies[2:]:
        assert not reply["result"]["isError"], reply
        assert json.loads(reply["result"]["content"][0]["text"])["ok"]


def run_hook(home, mode, payload=b"", source=None, config=None, script=MCP):
    command = [sys.executable, str(script), "--hook", mode]
    if source:
        command += ["--source", source]
    proc = subprocess.run(command, input=payload, capture_output=True, timeout=3, env=environment(home, config))
    assert proc.returncode == 0 and not proc.stdout and not proc.stderr


def installer(root):
    home = root / "临时配置"
    home.mkdir()
    script = root / "Mikan's Test.app/Contents/Resources/mikan_mcp.py"
    script.parent.mkdir(parents=True)
    shutil.copyfile(MCP, script)

    def run(*args, valid=True):
        result = subprocess.run([sys.executable, str(script), *args, "--home", str(home)],
                                env=environment(root), capture_output=True, text=True, encoding="utf-8", timeout=5)
        assert (result.returncode == 0) == valid, result
        return result.stdout + result.stderr

    def snapshot():
        return {p: (p.read_bytes(), p.stat().st_mtime_ns) for p in home.rglob("*") if p.is_file()}

    assert run("--setup").count("已跳过") == 5 and not list(home.iterdir())
    claude = "AppData/Roaming/Claude" if os.name == "nt" else "Library/Application Support/Claude"
    servers = [home / p for p in (".gemini/config/mcp_config.json", claude + "/claude_desktop_config.json",
                                  ".claude.json", ".cursor/mcp.json")]
    hooks = {home / ".codex/hooks.json": "Codex", home / ".claude/settings.json": "Claude"}
    toml = home / ".codex/config.toml"
    base = ('# 保留注释\nmodel = "demo"\ndeveloper_instructions = """\n[mcp_servers.mikan]\n"""\n'
            '[mcp_servers.mikan_extra]\ncommand = "other"\n')
    original = {"theme": "auto", "mcpServers": {"other": {"command": "other"}}}
    other = {"matcher": "Bash", "hooks": [{"type": "command", "command": "orca hook --existing"}]}
    events = {"PermissionRequest": "approval", "PostToolUse": "clear"}
    previous = {"permissions": {"allow": ["Read"]}, "hooks": {key: [other] for key in (*events, "Stop")}}
    for path in servers + list(hooks):
        path.parent.mkdir(parents=True, exist_ok=True)
        if path != servers[-1]:
            path.write_text(json.dumps(previous if path in hooks else original), encoding="utf-8")
    toml.write_text(base, encoding="utf-8")
    toml.chmod(0o640)
    before = snapshot()
    assert "仅预览" in run("--dry-run") and snapshot() == before
    servers[-1].write_text("{broken", encoding="utf-8")
    broken = snapshot()
    assert "格式错误" in run("--setup", valid=False) and snapshot() == broken
    servers[-1].unlink()

    def verify():
        for path in servers:
            doc = json.loads(path.read_text(encoding="utf-8"))
            entry = doc["mcpServers"].pop("mikan")
            assert entry == {"command": sys.executable, "args": [str(script.resolve())]}
            if path != servers[-1]:
                assert doc == original
        config = toml.read_text(encoding="utf-8")
        assert config.startswith(base) and config[len(base):].count("[mcp_servers.mikan]") == 1
        assert json.dumps(str(script.resolve()), ensure_ascii=False) in config
        if os.name == "nt":
            assert os.access(toml, os.R_OK | os.W_OK)
        else:
            assert stat.S_IMODE(toml.stat().st_mode) == 0o640
        for path, source in hooks.items():
            doc = json.loads(path.read_text(encoding="utf-8"))
            for event, mode in events.items():
                group = doc["hooks"][event].pop()
                assert len(group["hooks"]) == 1
                command = group["hooks"][0]["command"]
                expected = [sys.executable, str(script.resolve()), "--hook", mode, "--source", source]
                if os.name == "nt":
                    assert command == subprocess.list2cmdline(expected)
                else:
                    assert shlex.split(command) == expected
            assert doc == previous

    assert "重启客户端或新开会话生效" in run("--setup")
    verify()
    for path, (data, _) in before.items():
        assert path.with_name(path.name + ".mikan.bak").read_bytes() == data
    installed = snapshot()
    run("--setup")
    assert installed == snapshot()

    config = toml.read_text(encoding="utf-8")[len(base):].replace("[mcp_servers.mikan]", "[mcp_servers.mikan] # 蜜柑")
    config = config.replace("args = [", "args = [\n  ").rstrip()[:-1] + ", # 脚本\n]\n"
    tail = '# 其他配置\n[projects."test"]\ntrust_level = "trusted"\n'
    env_section = '[mcp_servers.mikan.env]\nMIKAN_AUTO_NOTIFY = "0"\n'
    toml.write_text(base + config + tail + env_section, encoding="utf-8")
    target = root / "Applications/Mikan.app/Contents/Resources/mikan_mcp.py"
    target.parent.mkdir(parents=True)
    script.rename(target)
    script = target
    run("--setup")
    verify()
    config = toml.read_text(encoding="utf-8")
    assert "# 蜜柑" in config and "# 脚本" in config and config.endswith(tail + env_section)
    assert toml.with_name("config.toml.mikan.bak").read_text(encoding="utf-8") == base
    moved = snapshot()
    run("--setup")
    run("--uninstall", "--dry-run")
    assert moved == snapshot()
    run("--uninstall")
    for path in servers:
        doc = json.loads(path.read_text(encoding="utf-8"))
        assert "mikan" not in doc.get("mcpServers", {})
        if path != servers[-1]:
            assert doc == original
    for path in hooks:
        assert json.loads(path.read_text(encoding="utf-8")) == previous
    assert toml.read_text(encoding="utf-8") == base + "# 蜜柑\n# 脚本\n" + tail
    removed = snapshot()
    run("--uninstall")
    assert removed == snapshot()
    servers[-1].write_text('{"mcpServers":{"mikan":{"command":"other"}}}', encoding="utf-8")
    foreign = snapshot()
    run("--uninstall")
    assert foreign == snapshot()
    assert "其他服务" in run("--setup", valid=False) and foreign == snapshot()
    print("PASS isolated setup for five clients, dry run, invalid JSON, backups, migration, idempotency and uninstall")


def mock(home):
    calls = []

    class Echo(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            assert self.headers["Authorization"] == "Bearer test"
            calls.append((self.path, json.loads(self.rfile.read(int(self.headers["Content-Length"])))))
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'{"ok":true}')

        def log_message(self, *args):
            pass

    with http.server.HTTPServer(("127.0.0.1", 0), Echo) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        config = {"port": server.server_port, "token": "test"}
        discovery = home / ".mikan/bridge.json"
        discovery.parent.mkdir()
        discovery.write_text(json.dumps(config), encoding="utf-8")
        exchange(home, client={"name": "codex_cli_rs"})
        discovery.unlink()
        exchange(home, config, auto_notify=False, client={"name": "antigravity-ide"})
        paths = ["/v1/notify", "/v1/notify", "/v1/status", "/v1/script", "/v1/cat/preview"]
        assert [path for path, _ in calls] == paths * 2
        assert calls[1][1]["sticky"] and calls[1][1]["retryMinutes"] == 5
        assert calls[1][1]["snoozeMinutes"] == 1
        for offset, expected in [(0, "Codex"), (5, "Antigravity")]:
            assert [body["source"] for _, body in calls[offset:offset+3]] == [expected] * 3
        for info, expected in [({"name": "desktop", "title": "Claude Code"}, "Claude"),
                               ({"name": "cursor-mcp"}, "Cursor"), ({"name": "Orca IDE"}, "Orca"),
                               ({"name": "Windsurf"}, "Windsurf"), ({"name": "猫"*40}, "猫"*32), ({}, "Agent")]:
            exchange(home, config, client=info)
            assert all(body["source"] == expected for _, body in calls[-5:-2])
        exchange(home, config, client={"name": "Claude"}, source="测试助手")
        assert [body["source"] for _, body in calls[-5:-2]] == ["手动来源", "测试助手", "测试助手"]
        print("PASS client name/title, fallback, truncation, MIKAN_SOURCE and explicit source")

        run_hook(home, "approval", b'{"tool_name":"Bash","tool_input":{"command":"git status"}}', "Codex", config)
        path, approval = calls[-1]
        assert path == "/v1/status" and approval["state"] == "waitingApproval" and approval["source"] == "Codex"
        assert "ttl" not in approval and "Bash" in approval["text"] and "git status" in approval["text"]
        run_hook(home, "approval", b'{"tool_input":{"file_path":"docs/notes.txt"}}', "Claude", config)
        assert "notes.txt" in calls[-1][1]["text"]
        run_hook(home, "approval", b'{"message":"review requested"}', "Claude", config)
        assert "review requested" in calls[-1][1]["text"]
        for payload in (b"", b"[]", b"not JSON", b" " * 65536 + b'{"message":"too late"}'):
            run_hook(home, "approval", payload, "Claude", config)
            assert "待确认" in calls[-1][1]["text"]
        # 保持 stdin 写端打开，确保 Hook 不等待宿主关闭管道。
        with subprocess.Popen([sys.executable, str(MCP), "--hook", "approval"], env=environment(home, config),
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as proc:
            try:
                assert proc.wait(timeout=3) == 0
                assert not proc.stdout.read() and not proc.stderr.read()
            finally:
                if proc.poll() is None:
                    proc.kill()
        assert calls[-1][1]["source"] == "Agent" and "待确认" in calls[-1][1]["text"]
        run_hook(home, "clear", source="Codex", config=config)
        assert calls[-1] == ("/v1/status", {"state": "working", "source": "Codex"})
        server.shutdown()
        thread.join()
    run_hook(home, "approval")
    run_hook(home, "clear", config=config)
    with socket.socket() as stalled:
        stalled.bind(("127.0.0.1", 0))
        stalled.listen()
        run_hook(home, "approval", config={"port": stalled.getsockname()[1], "token": "test"})
    print("PASS approval and clear hooks, bounded stdin, silent offline and timeout")
    print("PASS initialize.instructions and proactive descriptions on by default, off with MIKAN_AUTO_NOTIFY=0")
    print("PASS mock HTTP, initialize, notification, tools/list, five tools, discovery and environment overrides")


def wait_for(process, condition):
    end = time.monotonic() + 12
    while not condition():
        assert process.poll() is None, "QA 提前退出"
        if time.monotonic() > end:
            raise TimeoutError("等待 QA 配置或工坊窗口超时")
        time.sleep(0.1)


def live(home):
    discovery = home / ".mikan/bridge.json"

    def config():
        return json.loads(discovery.read_text(encoding="utf-8"))

    def call(path, payload=None, status=200, secret=None):
        connection = http.client.HTTPConnection("127.0.0.1", current["port"], timeout=4)
        token = current["token"] if secret is None else secret
        headers = {"Authorization": "Bearer " + token} if token else {}
        data = None if payload is None else json.dumps(payload).encode()
        connection.request("GET" if payload is None else "POST", "/v1/" + path, data, headers)
        result = connection.getresponse()
        assert result.status == status, (path, result.status, status)
        value = json.loads(result.read())
        connection.close()
        return value

    with socket.socket() as busy:
        # 日常实例可能已经占用首选端口。只连接临时目录中 QA 自己公布的端口。
        try:
            busy.bind(("127.0.0.1", 48291))
            busy.listen()
            owns_port = True
        except OSError as exc:
            if exc.errno != errno.EADDRINUSE:
                raise
            owns_port = False
        env = dict(os.environ, MIKAN_QA_HOME=str(home))
        process = subprocess.Popen([str(QA), "--bridge-run"], cwd=ROOT, env=env)
        try:
            wait_for(process, discovery.exists)
            current = config()
            assert current["port"] != 48291
            assert len(bytes.fromhex(current["token"])) == 32
            assert stat.S_IMODE(discovery.stat().st_mode) == 0o600
            sockets = subprocess.check_output(["/usr/sbin/lsof", "-nP", "-a", "-p", str(process.pid),
                                               "-iTCP", "-sTCP:LISTEN"], text=True)
            assert "127.0.0.1:" + str(current["port"]) in sockets
            assert "*:" + str(current["port"]) not in sockets
            print("PASS loopback listener, port fallback", current["port"], "and mode 0600")
            busy.close()
            assert call("health")["online"]
            call("health", status=401, secret="")
            call("notify", {"text": "x"}, 401, "wrong")
            call("notify", {"text": "x", "callbackUrl": "javascript:alert"}, 400)
            call("notify", {"text": "x" * 65536}, 413)
            call("script", {"steps": [{"op": "exec"}]}, 400)
            call("cat/preview", {"code": "MIKAN1-bad"}, 400)
            call("missing", {}, 404)
            print("PASS HTTP health, 401, callback, size, script, recipe and route checks")
            bundled = QA.parents[1] / "Resources/mikan_mcp.py"
            exchange(home, script=bundled, client={"name": "codex-cli"})
            wait_for(process, (home / "preview").exists)
            call("dismiss", {"id": "qa-remind"})
            call("dismiss", {"id": "qa-say"})
            run_hook(home, "approval", b'{"tool_name":"Edit"}', "Claude", script=bundled)
            wait_for(process, (home / "hook-visible").exists)
            run_hook(home, "clear", source="Claude", script=bundled)
            wait_for(process, lambda: not (home / "hook-visible").exists())
            print("PASS bundled approval hook shows the Claude card, clear removes it")
            print("PASS bundled MCP, five tools, 3D draft preview and dismiss")
            previous = current["token"]
            (home / "rotate").touch()
            wait_for(process, lambda: config()["token"] != previous)
            current = config()
            call("health", status=401, secret=previous)
            assert call("health")["online"]
            rotated = current["token"]
            (home / "disable").touch()
            wait_for(process, lambda: not discovery.exists())
            (home / "enable").touch()
            wait_for(process, discovery.exists)
            current = config()
            if owns_port:
                assert current["port"] == 48291
            assert current["token"] != previous and call("health")["online"]
            assert current["token"] == rotated
            print("PASS token rotation, persistence, disable and re-enable on", current["port"])
        finally:
            (home / "stop").touch()
            try:
                process.wait(timeout=8)
            except subprocess.TimeoutExpired:
                process.terminate()
                process.wait(timeout=5)
        assert process.returncode == 0 and not discovery.exists()
        print("PASS exit removes discovery file and leaves cat library unchanged")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temporary:
        installer(Path(temporary))
        mock(Path(temporary))
        if "--live" in sys.argv:
            live(Path(temporary))
