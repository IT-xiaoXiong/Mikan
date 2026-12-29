import SwiftUI
import AppKit

private extension ReminderRule {
    var summary: String {
        switch schedule {
        case let .interval(minutes):
            return "每 \(minutes) 分钟" + (activeHours.map { " · \($0.lowerBound)–\($0.upperBound) 时" } ?? "")
        case let .daily(hour,minute):
            let times = ([hour*60+minute]+additionalTimes).sorted().map { String(format:"%02d:%02d",$0/60,$0%60) }
            return "每天 " + times.joined(separator:"、")
        case let .weekly(days,hour,minute):
            let names = ["日","一","二","三","四","五","六"]
            let day = days == [2,3,4,5,6] ? "工作日" : "周" + days.map { names[$0-1] }.joined(separator:"、")
            return day + String(format:" %02d:%02d",hour,minute)
        }
    }
}

struct ReminderSettings: View {
    @ObservedObject var center: ReminderCenter
    @State private var editor: ReminderRule?
    @State private var deleting: ReminderRule?
    @State private var resetting = false

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Label("日程提醒",systemImage:"bell.badge").font(.headline)
                Spacer()
                Button("＋ 新建") {
                    editor = ReminderRule(title:"",body:"",schedule:.interval(minutes:30),action:.water,enabled:true)
                }
            }
            ScrollView {
                VStack(spacing:0) {
                    ForEach($center.rules) { $rule in
                        HStack(spacing:10) {
                            Toggle(rule.title,isOn:$rule.enabled).labelsHidden().toggleStyle(.switch)
                            VStack(alignment:.leading,spacing:2) {
                                HStack(spacing:4) {
                                    Text(rule.title).fontWeight(.medium)
                                    if rule.sticky { Image(systemName:"bell.fill").foregroundStyle(accent).font(.caption2) }
                                }
                                Text(rule.summary).foregroundStyle(.secondary).font(.caption).help(rule.summary)
                            }.lineLimit(1)
                            Spacer(minLength:0)
                            Button { center.notify(rule.message(at:Date())) } label: {
                                Image(systemName:"play.circle")
                            }.help("试演")
                            Button { editor = rule } label: { Image(systemName:"pencil") }.help("编辑")
                            Button { deleting = rule } label: { Image(systemName:"trash") }.help("删除")
                        }
                        .frame(height:40).buttonStyle(.borderless).padding(.horizontal,10)
                    }
                    if center.rules.isEmpty { Text("新建提醒，让小猫按时来找你。").padding() }
                }
            }
            .frame(height:201).background(.secondary.opacity(0.07),in:RoundedRectangle(cornerRadius:10))
            Picker("出现位置",selection:$center.placement) {
                Text("跟随猫咪").tag(BubblePlacement.followCat)
                Text("始终右上角").tag(BubblePlacement.alwaysTopRight)
            }.pickerStyle(.segmented)
            Divider()
            HStack {
                Toggle("启用本机 Agent 协同",isOn:$center.enabled).font(.headline).toggleStyle(.switch)
                Spacer(minLength:0)
                Text("127.0.0.1" + (center.port.map { ":\($0)" } ?? "")).font(.system(size:11,design:.monospaced))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("复制 Token") { if let token = center.readToken?() { copy(token,"Token") } }.disabled(center.port == nil)
                Button("重置 Token") { resetting = true }.disabled(center.port == nil)
                Spacer()
                Button("发送测试消息") {
                    center.notify(CompanionMessage(source:"蜜柑",title:"准备好啦！",body:"提醒和工作消息会出现在这里。",
                                                   action:.celebrate,createdAt:Date()))
                }
            }
            HStack {
                Button("复制 mikan:// 示例") {
                    copy("mikan://notify?title=Mikan&text=Hello&action=celebrate&source=Orca","链接")
                }
                Button("复制 MCP 配置 JSON") {
                    guard let path = Bundle.main.path(forResource:"mikan_mcp",ofType:"py") else {
                        center.feedback = "应用包缺少 mikan_mcp.py"
                        return
                    }
                    let server: [String:Any] = ["command":"python3","args":[path]]
                    if let data = try? JSONSerialization.data(withJSONObject:["mcpServers":["mikan":server]],options:.prettyPrinted) {
                        copy(String(decoding:data,as:UTF8.self),"MCP 配置")
                    }
                }
            }
            Text(center.feedback.isEmpty ? "仅本机回环地址可访问。请妥善保管 Token。" : center.feedback)
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .controlSize(.small)
        .sheet(item:$editor) { rule in
            ReminderEditor(original:rule) { result in
                if let i = center.rules.firstIndex(where:{ $0.id == result.id }) { center.rules[i] = result }
                else { center.rules.append(result) }
            }
        }
        .alert("删除这条提醒？",isPresented:Binding(get:{ deleting != nil },set:{ if !$0 { deleting = nil } })) {
            Button("取消",role:.cancel) {}
            Button("删除",role:.destructive) { center.rules.removeAll { $0.id == deleting?.id } }
        }
        .alert("重置后，之前复制的 Token 将失效。",isPresented:$resetting) {
            Button("取消",role:.cancel) {}
            Button("重置",role:.destructive) { center.resetToken?() }
        }
    }

    private func copy(_ value: String, _ label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value,forType:.string)
        center.feedback = label + "已复制"
    }
}

private struct ReminderEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rule: ReminderRule
    @State private var frequency = 0
    @State private var interval = 30
    @State private var time = "09:00"
    @State private var weekdays = Set(2...6)
    @State private var limited = false
    @State private var start = 9
    @State private var end = 18
    @State private var script = ""
    @State private var error = ""
    let save: (ReminderRule) -> Void

    init(original: ReminderRule, save: @escaping (ReminderRule) -> Void) {
        self.save = save
        _rule = State(initialValue:original)
        if let hours = original.activeHours {
            _limited = State(initialValue:true)
            _start = State(initialValue:hours.lowerBound)
            _end = State(initialValue:hours.upperBound)
        }
        switch original.schedule {
        case let .interval(minutes): _interval = State(initialValue:minutes)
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
                    Stepper("每 \(interval) 分钟",value:$interval,in:1...1440)
                    Spacer()
                    Toggle("限定时段",isOn:$limited)
                }
                if limited {
                    HStack {
                        Stepper("从 \(start) 时",value:$start,in:0...(end-1))
                        Stepper("到 \(end) 时",value:$end,in:(start+1)...24)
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
                if rule.sticky { Stepper("每 \(rule.retryMinutes) 分钟重试",value:$rule.retryMinutes,in:1...1440) }
            }
            HStack {
                Text(error).foregroundStyle(.red).font(.caption)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") { commit() }.keyboardShortcut(.defaultAction)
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
            value.schedule = .interval(minutes:interval)
            if limited { value.activeHours = start..<end }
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
