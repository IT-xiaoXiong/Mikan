import SwiftUI
import AppKit

private extension ReminderRule {
    // Only localize untouched preset titles. User-entered titles, including
    // a title that happens to match another preset, remain verbatim.
    var displayTitle: String {
        Self.presets.contains(where:{ $0.id == id && $0.title == title }) ? tr(title) : title
    }

    var summary: String {
        switch schedule {
        case let .interval(minutes):
            if Interface.english {
                let span = activeHours.map { String(format:" · %02d:00–%02d:00",$0.lowerBound,$0.upperBound) }
                return "Every \(minutes) min" + (span ?? "")
            }
            return "每 \(minutes) 分钟" + (activeHours.map { " · \($0.lowerBound)–\($0.upperBound) 时" } ?? "")
        case let .daily(hour,minute):
            let times = ([hour*60+minute]+additionalTimes).sorted().map { String(format:"%02d:%02d",$0/60,$0%60) }
            return Interface.english ? "Daily " + times.joined(separator:", ") : "每天 " + times.joined(separator:"、")
        case let .weekly(days,hour,minute):
            let english = Interface.english
            let names = english ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"] : ["日","一","二","三","四","五","六"]
            let day = days == [2,3,4,5,6] ? (english ? "Weekdays" : "工作日") :
                (english ? "" : "周") + days.map { names[$0-1] }.joined(separator:english ? ", " : "、")
            return day + String(format:" %02d:%02d",hour,minute)
        }
    }
}

struct ReminderSettings: View {
    @ObservedObject var center: ReminderCenter
    @State private var editor: ReminderRule?
    @State private var deleting: ReminderRule?
    @State private var resetting = false
    @State private var showingGuide = false
    @State private var editingDuration = false

    private static let agentPrompt = """
    开始长任务时调用 mikan_set_status(state="working")。每轮回复前用 mikan_say 简报结果，完成任务时用 action="celebrate"。若需我确认或审批，改用 mikan_remind 简述需要决定的事项并等待我回复。遇到阻塞时用 mikan_set_status(state="error") 简述原因。气泡中不要包含敏感信息，蜜柑不可用时静默跳过。
    """

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Label(tr("日程提醒"),systemImage:"bell.badge").font(.headline)
                Spacer()
                Button(tr("消息记录") + " (\(center.history.count))") { center.showingHistory = true }
                Button(tr("＋ 新建")) {
                    editor = ReminderRule(title:"",body:"",schedule:.interval(minutes:30),action:.water,enabled:true)
                }
            }
            ScrollView {
                VStack(spacing:0) {
                    ForEach($center.rules) { $rule in
                        HStack(spacing:10) {
                            Toggle(rule.displayTitle,isOn:$rule.enabled).labelsHidden().toggleStyle(.switch)
                            VStack(alignment:.leading,spacing:2) {
                                HStack(spacing:4) {
                                    Text(rule.displayTitle).fontWeight(.medium)
                                    if rule.sticky { Image(systemName:"bell.fill").foregroundStyle(accent).font(.caption2) }
                                }
                                Text(rule.summary).foregroundStyle(.secondary).font(.caption).help(rule.summary)
                            }.lineLimit(1)
                            Spacer(minLength:0)
                            Button { center.notify(rule.message(at:Date())) } label: {
                                Image(systemName:"play.circle")
                            }.help(tr("试演"))
                            Button { editor = rule } label: { Image(systemName:"pencil") }.help(tr("编辑"))
                            Button { deleting = rule } label: { Image(systemName:"trash") }.help(tr("删除"))
                        }
                        .frame(height:40).buttonStyle(.borderless).padding(.horizontal,10)
                    }
                    if center.rules.isEmpty { Text(tr("新建提醒，让小猫按时来找你。")).padding() }
                }
            }
            .frame(height:119).background(.secondary.opacity(0.07),in:RoundedRectangle(cornerRadius:10))
            Picker(tr("出现位置"),selection:$center.placement) {
                Text(tr("跟随猫咪")).tag(BubblePlacement.followCat)
                Text(tr("始终右上角")).tag(BubblePlacement.alwaysTopRight)
            }.pickerStyle(.segmented)
            HStack {
                Picker(tr("气泡外观"),selection:$center.theme) {
                    ForEach(BubbleTheme.allCases,id:\.self) { Text(tr($0.name)).tag($0) }
                }.frame(maxWidth:202,alignment:.leading)
                Spacer()
                Toggle(tr("提醒提示音"),isOn:$center.reminderSound)
            }
            focusControls
            Divider()
            HStack {
                Toggle(tr("启用本机 Agent 协同"),isOn:$center.enabled).font(.headline).toggleStyle(.switch)
                Spacer(minLength:0)
                Text("127.0.0.1" + (center.port.map { ":\($0)" } ?? "")).font(.system(size:11,design:.monospaced))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button(tr("复制 Token")) { if let token = center.readToken?() { copy(token,"Token") } }.disabled(center.port == nil)
                Button(tr("重置 Token")) { resetting = true }.disabled(center.port == nil)
                Spacer()
                Button(tr("发送测试消息")) {
                    center.notify(CompanionMessage(source:"蜜柑",title:"准备好啦！",body:"提醒和工作消息会出现在这里。",
                                                   action:.celebrate,createdAt:Date()))
                }
            }
            HStack {
                Button(tr("复制 mikan:// 示例")) {
                    copy("mikan://notify?title=Mikan&text=Hello&action=celebrate&source=Orca","链接")
                }
                Button(tr("复制 MCP 配置 JSON")) { copyConfig() }
                Spacer()
                Button(tr("接入指引")) { showingGuide = true }.buttonStyle(.borderless)
            }
            Text(tr(center.feedback.isEmpty ? "仅本机回环地址可访问。请妥善保管 Token。" : center.feedback))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .controlSize(.small)
        .sheet(isPresented:$center.showingHistory) { MessageHistoryView(center:center) }
        .sheet(isPresented:$editingDuration) {
            VStack(alignment:.leading,spacing:16) {
                Text(tr("自定义专注时长")).font(.headline)
                Stepper(tr("专注") + "  \(center.customFocus) min",value:$center.customFocus,in:1...180)
                Stepper(tr("休息") + "  \(center.customRest) min",value:$center.customRest,in:1...60)
                Button(tr("完成")) { editingDuration = false }.keyboardShortcut(.defaultAction)
            }.padding(24).frame(width:280)
        }
        .sheet(isPresented:$showingGuide) { setupGuide }
        .sheet(item:$editor) { rule in
            ReminderEditor(original:rule) { result in
                if let i = center.rules.firstIndex(where:{ $0.id == result.id }) { center.rules[i] = result }
                else { center.rules.append(result) }
            }
        }
        .alert(tr("删除这条提醒？"),isPresented:Binding(get:{ deleting != nil },set:{ if !$0 { deleting = nil } })) {
            Button(tr("取消"),role:.cancel) {}
            Button(tr("删除"),role:.destructive) { center.rules.removeAll { $0.id == deleting?.id } }
        }
        .alert("重置后，之前复制的 Token 将失效。",isPresented:$resetting) {
            Button(tr("取消"),role:.cancel) {}
            Button(tr("重置"),role:.destructive) { center.resetToken?() }
        }
    }

    private var focusControls: some View {
        HStack(spacing:8) {
            Image(systemName:"timer").foregroundStyle(teal)
            if center.focus.phase == .idle {
                Picker(tr("专注计时"),selection:$center.preset) {
                    ForEach(FocusTimer.Preset.allCases,id:\.self) { preset in
                        let (work,rest) = preset == .custom ? (center.customFocus,center.customRest) : preset.minutes
                        Text(tr(preset.rawValue) + "  \(work) + \(rest)").tag(preset)
                    }
                }.labelsHidden()
                if center.preset == .custom {
                    Button { editingDuration = true } label: { Image(systemName:"pencil") }.help(tr("自定义专注时长"))
                }
            } else {
                Text(center.focusLabel).monospacedDigit().fontWeight(.semibold)
            }
            Spacer(minLength:0)
            Button(tr(center.focus.phase == .idle ? "开始专注" : center.focus.phase == .paused ? "继续" : "暂停")) {
                center.toggleFocus()
            }.buttonStyle(.borderedProminent).tint(teal)
            if center.focus.phase != .idle { Button(tr("重置")) { center.resetFocus() } }
        }.frame(height:26)
    }

    private var setupGuide: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Label("Agent 接入指引",systemImage:"pawprint.fill").font(.title2.bold())
                Spacer()
                Button("完成") { showingGuide = false }.keyboardShortcut(.defaultAction)
            }
            VStack(alignment:.leading,spacing:7) {
                HStack {
                    Label("一键配置 · 推荐",systemImage:"terminal.fill").font(.headline).foregroundStyle(teal)
                    Spacer()
                    Button("复制一键配置命令") {
                        guard let path = Bundle.main.path(forResource:"mikan_mcp",ofType:"py") else {
                            center.feedback = "应用包缺少 mikan_mcp.py"
                            return
                        }
                        let quoted = path.replacingOccurrences(of:"'",with:"'\\''")
                        copy("python3 '\(quoted)' --setup","一键配置命令")
                    }.buttonStyle(.borderedProminent).tint(teal)
                }
                Text(verbatim:"python3 '…/Contents/Resources/mikan_mcp.py' --setup")
                    .font(.system(size:12,design:.monospaced))
                Text("启用本机协同，复制命令到终端运行，再重启客户端或新开会话。自动配置已检测到的 Antigravity、Codex、Claude Desktop、Claude Code 和 Cursor。")
                Text("移动 Mikan.app 后重新运行。用 --dry-run 预览，用 --uninstall 移除。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(12).background(teal.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
            Text("蜜柑仅监听 127.0.0.1。脚本从 ~/.mikan/bridge.json（权限 0600）读取端口和 Token，无需手填。")
            Label("Orca 与手动配置",systemImage:"doc.on.clipboard").font(.headline).foregroundStyle(teal)
            VStack(alignment:.leading,spacing:5) {
                Text("将 JSON 合并到 Orca 的 MCP 设置、Claude Desktop 的「设置 → 开发者 → 编辑配置」或 Antigravity 的 ~/.gemini/config/mcp_config.json。")
                Text("Codex 用 TOML，粘贴到 ~/.codex/config.toml。新开会话加载 5 个工具。")
            }
            Label("主动提醒与权限审批",systemImage:"bell.badge.fill").font(.headline).foregroundStyle(teal)
            Text("一键配置会为 Codex 和 Claude Code 添加审批提醒 Hook。请回原会话审批，点「知道了」仅收起卡片。")
            Text("MCP 默认建议在长任务、审批和完成时提醒。需要每轮汇报可把提示词加入 GEMINI.md 或 AGENTS.md。关闭建议可在 env 设置 MIKAN_AUTO_NOTIFY=0。")
            Text(center.feedback).font(.caption).foregroundStyle(.secondary).frame(height:16)
            HStack {
                Button(tr("复制 MCP 配置 JSON")) { copyConfig() }
                Button("复制 Codex 配置 TOML") { copyConfig(codex:true) }
                Button("复制 Agent 协作提示词") { copy(Self.agentPrompt,"增强协作提示词") }
            }.controlSize(.small)
        }
        .font(.system(size:13)).lineSpacing(2).padding(22).frame(width:550)
        .fixedSize(horizontal:false,vertical:true).tint(teal)
    }

    private func copyConfig(codex: Bool = false) {
        guard let path = Bundle.main.path(forResource:"mikan_mcp",ofType:"py") else {
            center.feedback = "应用包缺少 mikan_mcp.py"
            return
        }
        do {
            if codex {
                // 使用 JSON 字符串数组转义路径，同时保留 TOML 中的普通斜杠。
                let args = try JSONSerialization.data(withJSONObject:[path],options:.withoutEscapingSlashes)
                copy("[mcp_servers.mikan]\ncommand = \"python3\"\nargs = \(String(decoding:args,as:UTF8.self))","Codex 配置")
            } else {
                let server: [String:Any] = ["command":"python3","args":[path]]
                let data = try JSONSerialization.data(withJSONObject:["mcpServers":["mikan":server]],
                                                      options:[.prettyPrinted,.withoutEscapingSlashes])
                copy(String(decoding:data,as:UTF8.self),"MCP 配置")
            }
        } catch { center.feedback = "无法生成 MCP 配置。" }
    }

    #if MIKAN_QA
    static let pasteboard = NSPasteboard.withUniqueName()
    #else
    private static let pasteboard = NSPasteboard.general
    #endif

    private func copy(_ value: String, _ label: String) {
        Self.pasteboard.clearContents()
        Self.pasteboard.setString(value,forType:.string)
        center.feedback = label + "已复制"
    }
}

private struct ReminderEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rule: ReminderRule
    @State private var frequency = 0
    @State private var interval = "30"
    @State private var time = "09:00"
    @State private var weekdays = Set(2...6)
    @State private var limited = false
    @State private var start = "9"
    @State private var end = "18"
    @State private var retryMinutes: String
    @State private var script = ""
    @State private var error = ""
    let save: (ReminderRule) -> Void

    init(original: ReminderRule, save: @escaping (ReminderRule) -> Void) {
        self.save = save
        _rule = State(initialValue:original)
        _retryMinutes = State(initialValue:String(original.retryMinutes))
        if let hours = original.activeHours {
            _limited = State(initialValue:true)
            _start = State(initialValue:String(hours.lowerBound))
            _end = State(initialValue:String(hours.upperBound))
        }
        switch original.schedule {
        case let .interval(minutes): _interval = State(initialValue:String(minutes))
        case let .daily(h,m):
            _frequency = State(initialValue:1)
            _time = State(initialValue:([h*60+m]+original.additionalTimes).map { String(format:"%02d:%02d",$0/60,$0%60) }.joined(separator:", "))
        case let .weekly(days,h,m):
            _frequency = State(initialValue:2)
            _weekdays = State(initialValue:Set(days))
            _time = State(initialValue:String(format:"%02d:%02d",h,m))
        }
        if let value = original.script, let data = try? JSONEncoder().encode(value) {
            _script = State(initialValue:String(decoding:data,as:UTF8.self))
        }
    }

    private func numberField(_ label: String, _ text: Binding<String>) -> some View {
        TextField(label,text:text).textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing).frame(width:62).accessibilityLabel(label)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("提醒详情").font(.title2.bold())
                Spacer()
                Toggle("启用",isOn:$rule.enabled).toggleStyle(.switch)
            }
            TextField("标题",text:$rule.title)
            TextField("提醒内容",text:$rule.body,axis:.vertical).lineLimit(2...4)
            Picker("周期",selection:$frequency) {
                Text("间隔").tag(0)
                Text("每天").tag(1)
                Text("每周").tag(2)
            }.pickerStyle(.segmented)
            if frequency == 0 {
                HStack {
                    Text("每")
                    numberField("间隔分钟",$interval)
                    Text(tr("分钟"))
                    Spacer()
                    Toggle("限定时段",isOn:$limited)
                }
                if limited {
                    HStack {
                        Text("从")
                        numberField("开始时刻",$start)
                        Text("时到")
                        numberField("结束时刻",$end)
                        Text("时")
                    }
                }
            } else {
                TextField("时刻",text:$time)
                if frequency == 1 { Text("可输入多个时刻，如 08:30, 12:00, 18:30").font(.caption) }
                else {
                    HStack {
                        ForEach(1...7,id:\.self) { day in
                            Toggle(["日","一","二","三","四","五","六"][day-1],isOn:Binding(
                                get:{ weekdays.contains(day) },set:{ if $0 { weekdays.insert(day) } else { weekdays.remove(day) } }
                            )).toggleStyle(.button)
                        }
                    }
                }
            }
            Picker("演出动作",selection:$rule.action) {
                ForEach(ReminderAction.allCases,id:\.self) { Text($0.name).tag($0) }
            }
            if rule.action == .custom {
                Text("粘贴含 steps 的 JSON 剧本，最多 16 步、30 秒。").font(.caption)
                TextEditor(text:$script).font(.system(.body,design:.monospaced)).frame(height:86)
            }
            HStack {
                Toggle("强提醒",isOn:$rule.sticky)
                if rule.sticky {
                    Text("每")
                    numberField("重试分钟",$retryMinutes)
                    Text("分钟重试")
                }
            }
            HStack {
                Text(error).foregroundStyle(.red).font(.caption)
                Spacer()
                Button(tr("取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("保存")) { commit() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width:445).tint(teal)
    }

    private func commit() {
        var value = rule
        value.title = value.title.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.title.isEmpty else { error = "请填写标题。"; return }
        value.activeHours = nil
        value.additionalTimes = []
        if frequency == 0 {
            guard let minutes = Int(interval), (1...1440).contains(minutes) else {
                error = "间隔分钟需为 1–1440 之间的整数。"; return
            }
            value.schedule = .interval(minutes:minutes)
            if limited {
                guard let from = Int(start), let to = Int(end), (0...23).contains(from), (1...24).contains(to), from < to else {
                    error = "时段需为 0–24 的整点，开始须早于结束。"; return
                }
                value.activeHours = from..<to
            }
        } else {
            let parts = time.components(separatedBy:CharacterSet(charactersIn:",，、"))
            var times: [Int] = []
            for part in parts {
                let hm = part.trimmingCharacters(in:.whitespaces).components(separatedBy:":")
                guard hm.count == 2, let h = Int(hm[0]), let m = Int(hm[1]), (0...23).contains(h), (0...59).contains(m)
                else { error = "请按 24 小时制输入时刻，如 08:30。"; return }
                times.append(h*60+m)
            }
            let h = times[0]/60, m = times[0]%60
            if frequency == 1 {
                value.schedule = .daily(hour:h,minute:m)
                value.additionalTimes = Array(Set(times.dropFirst()).subtracting([times[0]])).sorted()
            } else {
                guard !weekdays.isEmpty && times.count == 1 else { error = "请选星期并输入一个时刻。"; return }
                value.schedule = .weekly(weekdays:weekdays.sorted(),hour:h,minute:m)
            }
        }
        if value.sticky {
            guard let retry = Int(retryMinutes), (1...1440).contains(retry) else {
                error = "重试间隔需为 1–1440 之间的整数。"; return
            }
            value.retryMinutes = retry
        }
        value.script = nil
        if value.action == .custom {
            guard let parsed = try? JSONDecoder().decode(ActionScript.self,from:Data(script.utf8))
            else { error = "请检查剧本格式、动作、步数或时长。"; return }
            value.script = parsed
        }
        save(value)
        dismiss()
    }
}

private struct MessageHistoryView: View {
    @ObservedObject var center: ReminderCenter

    private var sources: String {
        let states: [AgentState:String] = [.thinking:"思考中",.working:"工作中",.error:"出错",.done:"已完成",.waitingApproval:"等待审批"]
        return center.activeSources.map { $0.source + " · " + tr(states[$0.state] ?? "空闲") }.joined(separator:"    ")
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label(tr("消息记录"),systemImage:"clock.arrow.circlepath").font(.title2.bold())
                Spacer()
                Button(tr("清空记录"),role:.destructive) { center.removeHistory() }.disabled(center.history.isEmpty)
                Button(tr("完成")) { center.showingHistory = false }.keyboardShortcut(.defaultAction)
            }
            if !sources.isEmpty {
                ScrollView(.horizontal,showsIndicators:false) {
                    Text(sources).font(.callout.weight(.semibold)).foregroundStyle(teal).padding(8)
                }.background(teal.opacity(0.09),in:RoundedRectangle(cornerRadius:8))
            }
            Text(tr("仅在本机保留最近 20 条消息，删除记录不会取消待办。"))
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(spacing:10) {
                    if center.history.isEmpty { Text(tr("暂无消息")).foregroundStyle(.secondary).padding(.top,80) }
                    ForEach(center.history) { entry in
                        let message = entry.message
                        VStack(alignment:.leading,spacing:7) {
                            HStack {
                                Text(message.source).font(.caption.bold()).padding(.horizontal,8).padding(.vertical,3)
                                    .background(teal.opacity(0.14),in:Capsule()).lineLimit(1)
                                Text(message.createdAt,style:.relative).foregroundStyle(.secondary).font(.caption)
                                Spacer()
                                Text(tr(entry.status.rawValue)).font(.caption).foregroundStyle(.secondary)
                                Button { center.removeHistory(entry.id) } label: { Image(systemName:"trash") }
                                    .buttonStyle(.borderless).help(tr("删除"))
                            }
                            Text(message.title).font(.headline)
                            if !message.body.isEmpty { Text(message.body).textSelection(.enabled) }
                            if let url = message.callbackURL, CompanionMessage.allowedCallback(url) {
                                Button(tr("跳转会话 ↗")) { NSWorkspace.shared.open(url) }
                                    .buttonStyle(.borderless).help(url.absoluteString)
                            }
                        }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                            .background(.secondary.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
                    }
                }
            }
        }.padding(22).frame(width:536,height:476)
    }
}
