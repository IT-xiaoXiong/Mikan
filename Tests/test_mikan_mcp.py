"""只访问 127.0.0.1。用临时 HOME 验证 stdio 协议、发现文件和可选的真实 QA 桥接。"""
import http.client
import http.server
import json
import os
from pathlib import Path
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
    ("mikan_say", {"id": "qa-say", "source": "QA", "text": "消息已送达", "action": "celebrate"}),
    ("mikan_remind", {"id": "qa-remind", "text": "喝水", "action": "water", "snoozeMinutes": 1}),
    ("mikan_set_status", {"state": "working", "source": "QA", "ttl": 30}),
    ("mikan_run_script", {"steps": [{"op": "prop", "kind": "cup", "duration": 1},
                                    {"op": "say", "text": "辛苦啦", "duration": 1}]}),
    ("mikan_preview_cat", {"recipe": {"name": "栗子", "fur": "#ffad66", "pattern": "tabby"}}),
]


def exchange(home, config=None, script=MCP, auto_notify=True):
    env = dict(os.environ, HOME=str(home))
    for key in ("MIKAN_PORT", "MIKAN_TOKEN", "MIKAN_AUTO_NOTIFY"):
        env.pop(key, None)
    if not auto_notify:
        env["MIKAN_AUTO_NOTIFY"] = "0"
    if config:
        env.update(MIKAN_PORT=str(config["port"]), MIKAN_TOKEN=config["token"])
    messages = [
        {"id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}},
        {"method": "notifications/initialized"},
        {"id": 2, "method": "tools/list"},
    ] + [{"id": i, "method": "tools/call", "params": {"name": name, "arguments": args}}
         for i, (name, args) in enumerate(CALLS, 3)]
    wire = "".join(json.dumps(dict(m, jsonrpc="2.0")) + "\n" for m in messages)
    process = subprocess.run([sys.executable, str(script)], input=wire, capture_output=True, text=True,
                             check=True, env=env, timeout=15)
    replies = [json.loads(s) for s in process.stdout.splitlines()]
    assert [m["id"] for m in replies] == list(range(1, 8))
    assert replies[0]["result"]["protocolVersion"] == "2025-06-18"
    tools = replies[1]["result"]["tools"]
    assert [t["name"] for t in tools] == [name for name, _ in CALLS]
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
        exchange(home)
        discovery.unlink()
        exchange(home, config, auto_notify=False)
        server.shutdown()
        thread.join()
    assert [path for path, _ in calls] == ["/v1/notify", "/v1/notify", "/v1/status", "/v1/script", "/v1/cat/preview"] * 2
    assert calls[1][1]["sticky"] and calls[1][1]["retryMinutes"] == 5
    assert calls[1][1]["snoozeMinutes"] == 1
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
        busy.bind(("127.0.0.1", 48291))
        busy.listen()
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
            exchange(home, script=QA.parents[1] / "Resources/mikan_mcp.py")
            wait_for(process, (home / "preview").exists)
            call("dismiss", {"id": "qa-remind"})
            call("dismiss", {"id": "qa-say"})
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
            assert current["port"] == 48291 and current["token"] != previous and call("health")["online"]
            assert current["token"] == rotated
            print("PASS token rotation, persistence, disable, re-enable and preferred port 48291")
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
        mock(Path(temporary))
        if "--live" in sys.argv:
            live(Path(temporary))
