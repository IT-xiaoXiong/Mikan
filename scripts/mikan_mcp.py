#!/usr/bin/env python3
"""蜜柑本机 stdio MCP 服务。"""
import json
import os
from pathlib import Path
import sys
from urllib import request, error


AUTO_NOTIFY = os.getenv("MIKAN_AUTO_NOTIFY") != "0"
CLIENT_NAMES = ("Codex", "Antigravity", "Claude", "DeepSeek", "Cursor", "Windsurf")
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
# 从 Swift 短剧注册表导出，随应用独立分发。Tests/Contracts.swift 校验并生成更新稿。
POSES = "peek sit hop pat roll stretch puff wash keyboard sleep console dazed loaf nuzzle caress knead belly beg pray shake scratch tail blep sneeze hiss sploot yawn startle".split()
PROPS = "cup pill heart bowl water fish yarn box butterfly bird".split()
STEP = {
    "type": "object", "required": ["op"],
    "properties": {
        "op": {"enum": ["move", "pose", "prop", "say", "wait"]},
        "side": {"enum": ["left", "right", "notch", "pointer"]},
        "kind": {"enum": POSES + PROPS},
        "duration": {"type": "number", "exclusiveMinimum": 0, "maximum": 30},
        "seconds": {"type": "number", "exclusiveMinimum": 0, "maximum": 30},
        "text": {"type": "string", "minLength": 1, "maxLength": 240},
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
    tool("mikan_set_status", "同步工作状态。并行任务用各自固定的 task_id。审批卡默认常驻至用户收起或同任务更新状态。", {
        "task_id": {"type": "string", "pattern": "^[A-Za-z0-9._-]{1,64}$", "description": "同一来源内区分并行任务。请使用简短、不含隐私的标识。"},
        "heartbeat": {"type": "boolean", "description": "仅续期仍活跃的 working 或 thinking，不附带消息或回调。"},
        **COMMON, "state": {"enum": ["idle", "thinking", "working", "waitingApproval", "error", "done"]},
        "retryMinutes": {"type": "integer", "minimum": 1, "maximum": 1440},
    }, ["state"], "开始长任务、等待审批、完成或出错时主动同步。"),
    tool("mikan_run_script", "最多 30 秒。move 用 side，wait 用 seconds，其余用 duration。say 用 text，"
         f"pose 的 kind 可选 {'/'.join(POSES)}，prop 的 kind 可选 {'/'.join(PROPS)}。keyboard 只表演敲键盘。",
         {"steps": {"type": "array", "items": STEP, "minItems": 1, "maxItems": 16}}, ["steps"]),
    tool("mikan_preview_cat", "传入猫咪配方 recipe 或 MIKAN1- / MIKAN2- 分享码 code，打开 3D 工坊等待用户确认。",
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
            text, failed = "蜜柑返回 HTTP {}，请检查参数及本机协同状态。".format(exc.code), True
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
    if len(sys.argv) != 1:
        sys.exit("蜜柑 MCP 服务由客户端通过标准输入输出启动，无需额外参数。")
    for line in sys.stdin.buffer:
        try:
            response = rpc(json.loads(line))
        except (ValueError, RecursionError):
            response = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "JSON 格式错误"}}
        if response is not None:
            print(json.dumps(response, ensure_ascii=False), flush=True)
