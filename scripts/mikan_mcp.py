#!/usr/bin/env python3
"""蜜柑本机 stdio MCP 服务、静默审批提醒 Hook 和客户端配置。"""
import argparse
import json
import os
from pathlib import Path
import re
import select
import shlex
import stat
import sys
import subprocess
import tempfile
import time
from urllib import request, error


AUTO_NOTIFY = os.getenv("MIKAN_AUTO_NOTIFY") != "0"
CLIENT_NAMES = ("Codex", "Antigravity", "Claude", "Cursor", "Orca", "Windsurf")
client_source = "Agent"
INSTRUCTIONS = (
    '开始耗时或多步骤任务时，主动调用 mikan_set_status(state="working")。'
    '需要用户确认、决策或审批时，调用 mikan_remind 或 mikan_set_status(state="waitingApproval")。'
    '任务完成时用 mikan_say(action="celebrate") 简短汇报结果，或调用 mikan_set_status(state="done")。'
    '遇到阻塞错误时，调用 mikan_set_status(state="error") 并用 text 简述原因。'
    '简短问答和寒暄无需提醒。蜜柑未开启本机协同或调用失败时静默忽略，不影响主任务。'
)
STRING = {"type": "string"}
BOOL = {"type": "boolean"}
TTL = {"type": "integer", "minimum": 1, "maximum": 86400, "description": "过期秒数"}
COMMON = {
    "source": STRING, "text": STRING, "title": STRING, "callbackUrl": STRING, "ttl": TTL,
    "placement": {"enum": ["auto", "followCat", "alwaysTopRight"]},
}
NOTIFY = {
    **COMMON, "id": STRING, "urgent": BOOL,
    "action": {"enum": ["water", "pill", "report", "weekly", "stretch", "celebrate", "alert", "typing", "custom"]},
}
STEP = {
    "type": "object", "required": ["op"],
    "properties": {
        "op": {"enum": ["move", "pose", "prop", "say", "wait"]},
        "side": {"enum": ["left", "right", "notch", "pointer"]},
        "kind": STRING, "duration": {"type": "number"}, "seconds": {"type": "number"}, "text": STRING,
    },
}


def tool(name, description, fields, required, proactive=""):
    if AUTO_NOTIFY:
        description += proactive
    return {"name": name, "description": description,
            "inputSchema": {"type": "object", "properties": fields, "required": required, "additionalProperties": False}}


TOOLS = [
    tool("mikan_say", "在蜜柑旁短暂显示一条消息。", NOTIFY, ["text"],
         "完成任务或遇到阻塞时主动简报，简短问答无需提醒。"),
    tool("mikan_remind", "发送常驻提醒，点击「知道了」收起，默认每五分钟重提一次。", {
        **NOTIFY, "sticky": BOOL, "retryMinutes": {"type": "integer", "minimum": 1, "maximum": 1440},
        "snoozeMinutes": {"type": "integer", "minimum": 1, "maximum": 1440, "description": "仅供旧客户端兼容，常驻卡片不使用此字段"},
    }, ["text"], "需要用户确认或有重要待办时主动提醒。"),
    tool("mikan_set_status", "同步工作状态。审批卡默认常驻至用户收起或同来源更新状态。", {
        **COMMON, "state": {"enum": ["idle", "thinking", "working", "waitingApproval", "error", "done"]},
        "retryMinutes": {"type": "integer", "minimum": 1, "maximum": 1440},
    }, ["state"], "开始长任务、等待审批、完成或出错时主动同步。"),
    tool("mikan_run_script", "最多 30 秒。move 用 side，wait 用 seconds，其余用 duration。say 用 text，"
         "prop 用 kind cup/pill/heart/bowl，pose 用 kind peek/sit/hop/pat/roll/stretch/puff/wash/keyboard/sleep。",
         {"steps": {"type": "array", "items": STEP, "minItems": 1, "maxItems": 16}}, ["steps"]),
    tool("mikan_preview_cat", "传入猫咪配方 recipe 或 MIKAN1- 分享码 code，打开 3D 工坊等待用户确认。",
         {"recipe": {"type": "object"}, "code": STRING}, []),
]
ROUTES = {"mikan_say": "notify", "mikan_remind": "notify", "mikan_set_status": "status",
          "mikan_run_script": "script", "mikan_preview_cat": "cat/preview"}


class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def display_source(info):
    override = os.getenv("MIKAN_SOURCE", "").strip()
    candidates = [override] if override else [info.get("name"), info.get("title")]
    names = [value.strip() for value in candidates
             if isinstance(value, str) and value.strip() and value.strip().lower() != "agent"]
    for value in names:
        for name in CLIENT_NAMES:
            if name.lower() in value.lower():
                return name
    return names[0][:32] if names else "Agent"


def forward(name, args, timeout=5):
    port, token = os.getenv("MIKAN_PORT"), os.getenv("MIKAN_TOKEN")
    if not (port and token):
        config = json.loads((Path.home() / ".mikan" / "bridge.json").read_text(encoding="utf-8"))
        port, token = port or config["port"], token or config["token"]
    port = int(port)
    if not 0 < port <= 65535 or not isinstance(token, str) or not token:
        raise ValueError("本机配置无效")
    if name == "mikan_remind":
        args = {"sticky": True, "retryMinutes": 5, **args}
    data = json.dumps(args, ensure_ascii=False, allow_nan=False).encode()
    if len(data) > 65536:
        raise ValueError("消息超过 64 KB")
    url = "http://127.0.0.1:{}/v1/{}".format(port, ROUTES[name])
    outgoing = request.Request(url, data=data, headers={"Authorization": "Bearer " + token,
                                                        "Content-Type": "application/json"})
    # 不继承系统代理，不跟随重定向。每次调用都重新读取端口与凭据。
    client = request.build_opener(request.ProxyHandler({}), NoRedirect())
    with client.open(outgoing, timeout=timeout) as response:
        return json.loads(response.read())


def stdin_ready(remaining):
    if os.name != "nt":
        return bool(select.select([sys.stdin], [], [], remaining)[0])
    # Windows select() accepts sockets, not the anonymous pipe used by hooks.
    # A host may keep its write end open, so only read bytes already present.
    import ctypes
    import msvcrt
    from ctypes import wintypes
    handle = wintypes.HANDLE(msvcrt.get_osfhandle(sys.stdin.fileno()))
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    if kernel.GetFileType(handle) == 1:  # regular file, including redirected input
        return True
    available = wintypes.DWORD()
    deadline = time.monotonic() + remaining
    while kernel.PeekNamedPipe(handle, None, 0, None, ctypes.byref(available), None):
        if available.value:
            return True
        if time.monotonic() >= deadline:
            break
        time.sleep(0.002)
    return False


def approval_text():
    # 某些宿主会一直保持管道打开。限制读取总量和等待时间，不等待 EOF。
    fallback = "有待确认的权限审批，请回到会话查看。"
    if sys.stdin is None or sys.stdin.isatty():
        return fallback
    data = bytearray()
    deadline = time.monotonic() + 0.05
    while len(data) < 65536:
        remaining = deadline - time.monotonic()
        if remaining <= 0 or not stdin_ready(remaining):
            break
        chunk = os.read(sys.stdin.fileno(), 65536 - len(data))
        if not chunk:
            break
        data.extend(chunk)
    try:
        payload = json.loads(data)
    except (ValueError, RecursionError):
        return fallback
    if not isinstance(payload, dict):
        return fallback

    def summary(value):
        return " ".join(value.split()) if isinstance(value, str) else ""

    tool_name = summary(payload.get("tool_name"))
    inputs = payload.get("tool_input")
    inputs = inputs if isinstance(inputs, dict) else {}
    detail = (summary(inputs.get("command")) or Path(summary(inputs.get("file_path"))).name
              or summary(payload.get("message")))
    if any(key in detail.lower() for key in ("token", "password", "secret", "api_key", "authorization", "bearer ")):
        detail = "请在会话中查看操作详情"
    text = " · ".join(part for part in (tool_name, detail) if part)
    if not text:
        return fallback
    return "请确认操作「" + (text[:96] + "…" if len(text) > 96 else text) + "」。"


def hook():
    parser = argparse.ArgumentParser()
    parser.add_argument("--hook", choices=("approval", "clear"), required=True)
    parser.add_argument("--source")
    options = parser.parse_args()
    source = (options.source or "").strip()[:32] or display_source({})
    args = {"source": source, "state": "working"}
    if options.hook == "approval":
        args.update(state="waitingApproval", title="等待审批", text=approval_text())
    forward("mikan_set_status", args, timeout=0.3)


SCRIPT = str(Path(__file__).resolve())
CLIENTS = {
    "Antigravity": (".gemini/config", [(".gemini/config/mcp_config.json", "mcp")]),
    "Codex": (".codex", [(".codex/config.toml", "toml"), (".codex/hooks.json", "Codex")]),
    "Claude Desktop": ("Library/Application Support/Claude", [("Library/Application Support/Claude/claude_desktop_config.json", "mcp")]),
    "Claude Code": (".claude", [(".claude.json", "mcp"), (".claude/settings.json", "Claude")]),
    "Cursor": (".cursor", [(".cursor/mcp.json", "mcp")]),
}


if os.name == "nt":
    CLIENTS["Claude Desktop"] = ("AppData/Roaming/Claude", [("AppData/Roaming/Claude/claude_desktop_config.json", "mcp")])


def hook_command(words):
    if os.name != "nt":
        return shlex.join(words)
    # Use the Windows argv format. Do not turn shell metacharacters in
    # untrusted paths into a command line for a client to execute.
    if any(re.search(r'[%!&|<>^"\r\n]', arg) for arg in words):
        raise ValueError("安装路径含 Windows 命令行特殊字符，请移动后再配置")
    return subprocess.list2cmdline(words)


def hook_words(command):
    if os.name != "nt":
        return shlex.split(command)
    import ctypes
    from ctypes import wintypes
    count = ctypes.c_int()
    parse = ctypes.windll.shell32.CommandLineToArgvW
    parse.argtypes = (wintypes.LPCWSTR, ctypes.POINTER(ctypes.c_int))
    parse.restype = ctypes.POINTER(wintypes.LPWSTR)
    argv = parse(command, ctypes.byref(count))
    if not argv:
        return []
    try:
        return argv[:count.value]
    finally:
        ctypes.windll.kernel32.LocalFree(ctypes.cast(argv, ctypes.c_void_p))


def is_mikan_hook(entry, suffix):
    if not isinstance(entry, dict) or entry.get("type") != "command" or not isinstance(entry.get("command"), str):
        return False
    try:
        words = hook_words(entry["command"])
    except ValueError:
        return False
    return (len(words) == 6 and Path(words[0]).name.lower().startswith("python")
            and Path(words[1]).name == "mikan_mcp.py" and words[2:] == suffix)


def update_hooks(hooks, source, remove):
    for event, mode in (("PermissionRequest", "approval"), ("PostToolUse", "clear")):
        suffix = ["--hook", mode, "--source", source]
        groups = hooks.get(event, [])
        if not isinstance(groups, list):
            raise ValueError(f"hooks.{event} 应为数组")
        updated = []
        for group in groups:
            entries = group.get("hooks") if isinstance(group, dict) else None
            if not isinstance(entries, list):
                updated.append(group)
                continue
            keep = [item for item in entries if not is_mikan_hook(item, suffix)]
            if keep or not entries:
                updated.append({**group, "hooks": keep})
        if not remove:
            command = hook_command([sys.executable, SCRIPT, *suffix])
            updated.append({"hooks": [{"type": "command", "command": command}]})
        if updated:
            hooks[event] = updated
        elif groups:
            del hooks[event]


def update_json(text, kind, remove):
    def unique_keys(pairs):
        values = dict(pairs)
        if len(values) != len(pairs):
            raise ValueError("JSON 中存在重复键，请先合并")
        return values

    doc = json.loads(text, object_pairs_hook=unique_keys)
    key = "mcpServers" if kind == "mcp" else "hooks"
    if not isinstance(doc, dict) or not isinstance(doc.get(key, {}), dict):
        raise ValueError(f"JSON 顶层和 {key} 应为对象")
    if remove and key not in doc:
        return text
    section = doc.setdefault(key, {})
    before = section.copy()
    if kind == "mcp":
        old = section.get("mikan", {})
        if "mikan" in section:
            args = old.get("args") if isinstance(old, dict) else None
            if not (isinstance(args, list) and len(args) == 1 and isinstance(args[0], str)
                    and Path(args[0]).name == "mikan_mcp.py"):
                if remove:
                    return text
                raise ValueError("mcpServers.mikan 已用于其他服务，请手动检查")
        if remove:
            section.pop("mikan", None)
        else:
            section["mikan"] = {**old, "command": sys.executable, "args": [SCRIPT]}
    else:
        update_hooks(section, kind, remove)
    return text if section == before else json.dumps(doc, ensure_ascii=False, indent=2) + "\n"


def update_toml(text, remove):
    # 只编辑蜜柑表的启动命令和参数，保留其他表、设置项及行内注释。
    newline = "\r\n" if "\r\n" in text else "\n"
    command = json.dumps(sys.executable, ensure_ascii=False)
    script = json.dumps(SCRIPT, ensure_ascii=False)
    string = r'''(?:"(?:\\.|[^"\\\n])*"|'[^'\n]*')'''
    # 先跳过注释和字符串，避免把多行提示词里的配置示例当成真实表头。
    literal = r'''(?s:""".*?"""|'{3}.*?'{3})''' + "|" + string
    tokens = rf"(?m)^[ \t]*\[(.+?)\][ \t]*(?=#|\r?$)|{literal}|#[^\r\n]*"
    headers = [token for token in re.finditer(tokens, text) if token[1] is not None]
    table = r"""[ \t]*(?:mcp_servers|"mcp_servers"|'mcp_servers')\s*\.\s*(?:mikan|"mikan"|'mikan')\s*"""
    indexes = [i for i, h in enumerate(headers) if re.fullmatch(table, h[1])]
    if not indexes:
        if remove:
            return text
        prefix = newline if text and not text.endswith("\n") else ""
        return text + prefix + newline.join(["[mcp_servers.mikan]", f"command = {command}", f"args = [{script}]", ""])
    if len(indexes) != 1:
        raise ValueError("存在多个 [mcp_servers.mikan] 表，请先检查配置")
    index = indexes[0]
    start = headers[index].start()
    end = headers[index+1].start() if index+1 < len(headers) else len(text)
    block = text[start:end]
    cmd = re.search(rf"(?m)^[ \t]*command[ \t]*=[ \t]*({string})[ \t]*(?=#|\r?$)", block)
    gap = r"(?:\s|#[^\r\n]*)*"
    arg = re.search(rf"(?m)^[ \t]*args[ \t]*=[ \t]*\[{gap}({string}){gap},?{gap}\][ \t]*(?=#|\r?$)", block)
    if not cmd or not arg or Path(arg[1][1:-1]).name != "mikan_mcp.py":
        if remove:
            return text
        raise ValueError("无法确认 [mcp_servers.mikan] 的启动命令，请手动检查")
    if remove:
        # 单独的 env 子表也属于该服务器。逆序移除各表，保留表间的其他配置与注释。
        for i in reversed(range(len(headers))):
            if i == index or re.match(table + r"\.", headers[i][1]):
                first = headers[i].start()
                last = headers[i+1].start() if i+1 < len(headers) else len(text)
                comments = re.findall(rf"{literal}|(#[^\r\n]*)", text[first:last])
                text = text[:first] + "".join(line + newline for line in comments if line) + text[last:]
        return text
    for match, value in sorted([(cmd, command), (arg, script)], key=lambda pair: pair[0].start(), reverse=True):
        block = block[:match.start(1)] + value + block[match.end(1):]
    return text[:start] + block + text[end:]


def atomic_write(path, data, mode):
    stream = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    temp = Path(stream.name)
    try:
        with stream:
            stream.write(data)
            stream.flush()
            if os.name != "nt":
                os.fchmod(stream.fileno(), mode)
        # Close the file before replacing the destination on Windows.
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)


def configure(home, remove, dry_run):
    # 先验证所有客户端的文件，再开始写入。演练模式不创建目录、备份或临时文件。
    changes = []
    summary = []
    for client, (directory, targets) in CLIENTS.items():
        if not (home / directory).is_dir():
            summary.append(f"{client} 未检测到配置目录，已跳过")
            continue
        planned = []
        for relative, kind in targets:
            path = home / relative
            if path.is_symlink() or not path.resolve().is_relative_to(home):
                raise ValueError(f"{relative} 指向其他位置，请手动检查")
            existing = path.exists()
            if remove and not existing:
                continue
            original = path.read_bytes() if existing else None
            try:
                text = original.decode("utf-8") if existing else ("{}" if kind != "toml" else "")
                result = update_toml(text, remove) if kind == "toml" else update_json(text, kind, remove)
            except ValueError as exc:
                raise ValueError(f"{relative} 格式错误或配置冲突，{exc}") from exc
            if result != text:
                mode = stat.S_IMODE(path.stat().st_mode) if existing else 0o600
                changes.append((path, original, result.encode("utf-8"), mode))
                planned.append(relative)
        if planned:
            action = ("将移除" if remove else "将配置") if dry_run else ("已移除" if remove else "已配置")
            summary.append(f"{client} {action} {'、'.join(planned)}")
        else:
            summary.append(f"{client} 无需更改")
    if not dry_run:
        for path, original, data, mode in changes:
            backup = path.with_name(path.name + ".mikan.bak")
            if original is not None and not backup.exists():
                atomic_write(backup, original, mode)
            atomic_write(path, data, mode)
    print(*summary, sep="\n")
    print("仅预览，未写入文件。" if dry_run else "重启客户端或新开会话生效。")


def rpc(message):
    global client_source
    def fail(code, reason):
        return {"jsonrpc": "2.0", "id": identity, "error": {"code": code, "message": reason}}

    identity = message.get("id") if isinstance(message, dict) else None
    if not isinstance(message, dict) or message.get("jsonrpc") != "2.0" or not isinstance(message.get("method"), str):
        return fail(-32600, "无效请求")
    if "id" not in message:
        return None
    method, params = message["method"], message.get("params", {})
    if not isinstance(params, dict):
        return fail(-32602, "参数必须为对象")
    if method == "initialize":
        info = params.get("clientInfo")
        client_source = display_source(info if isinstance(info, dict) else {})
        versions = ("2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25")
        version = params.get("protocolVersion")
        result = {"protocolVersion": version if version in versions else versions[-1],
                  "capabilities": {"tools": {}}, "serverInfo": {"name": "mikan-mcp", "version": "1.0.0"}}
        if AUTO_NOTIFY:
            result["instructions"] = INSTRUCTIONS
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": TOOLS}
    elif method == "tools/call":
        name = params.get("name")
        args = params.get("arguments", {})
        spec = next((item["inputSchema"] for item in TOOLS if item["name"] == name), None)
        if (not spec or not isinstance(args, dict) or set(args) - spec["properties"].keys()
                or not all(key in args for key in spec["required"])):
            return fail(-32602, "工具名或参数无效")
        source = args.get("source", "")
        if ("source" in spec["properties"] and isinstance(source, str)
                and source.strip().lower() in ("", "agent")):
            args = {**args, "source": client_source}
        try:
            text = json.dumps(forward(name, args), ensure_ascii=False)
            failed = False
        except error.HTTPError as exc:
            text, failed = "蜜柑返回 HTTP {}，请检查参数和 Token。".format(exc.code), True
        except (OSError, ValueError, TypeError, KeyError):
            text, failed = "无法调用蜜柑。请先启用本机协同并检查配置与参数。", True
        result = {"content": [{"type": "text", "text": text}], "isError": failed}
    else:
        return fail(-32601, "未知方法")
    return {"jsonrpc": "2.0", "id": identity, "result": result}


if __name__ == "__main__":
    if os.name == "nt":
        # MCP clients exchange UTF-8 over anonymous pipes regardless of the code page.
        for stream in (sys.stdout, sys.stderr):
            if stream is not None and not stream.isatty():
                stream.reconfigure(encoding="utf-8", newline="\n")
    if "--hook" in sys.argv[1:]:
        # Hook 只负责提示，任何投递失败都不能干预宿主权限决策或污染其输出。
        try:
            hook()
        except Exception:
            pass
        sys.exit(0)
    if len(sys.argv) > 1:
        parser = argparse.ArgumentParser(description="配置或移除本机蜜柑 MCP 服务和审批提醒")
        action = parser.add_mutually_exclusive_group()
        action.add_argument("--setup", action="store_true", help="配置已安装的客户端")
        action.add_argument("--uninstall", action="store_true", help="移除蜜柑配置")
        parser.add_argument("--dry-run", action="store_true", help="只预览更改")
        parser.add_argument("--home", type=Path, default=Path.home(), help="指定配置根目录")
        options = parser.parse_args()
        if not (options.setup or options.uninstall or options.dry_run):
            parser.error("请指定 --setup、--uninstall 或 --dry-run")
        try:
            configure(options.home.expanduser().resolve(), options.uninstall, options.dry_run)
        except (OSError, ValueError) as exc:
            sys.exit(f"蜜柑配置失败，{exc}")
        sys.exit(0)
    for line in sys.stdin.buffer:
        try:
            response = rpc(json.loads(line))
        except (ValueError, RecursionError):
            response = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "JSON 格式错误"}}
        if response is not None:
            print(json.dumps(response, ensure_ascii=False), flush=True)
