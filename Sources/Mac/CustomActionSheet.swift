import SwiftUI
import AppKit

struct ActionMenu: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var store: CustomActionStore

    var body: some View {
        Menu(tr("自定义短剧…")) {
            Button(tr("编排短剧…")) { prefs.actionDraft = CustomActionDraft() }
            if !store.presets.isEmpty { Divider() }
            ForEach(store.presets) { preset in
                Button(preset.name) { prefs.reminders.run(preset.script) }.disabled(prefs.paused)
            }
        }.fixedSize()
    }
}

// 草稿可以暂时为空或超时，试演、分享和保存都从同一入口转成合法剧本。
final class CustomActionDraft: ObservableObject, Identifiable {
    struct Block: Identifiable {
        let id = UUID()
        var step: ScriptStep
    }

    let templates = CustomActionPreset.templates(english:Interface.english)
    @Published var name = ""
    @Published var blocks: [Block] = []
    @Published var editingID: String?
    @Published var notice = ""
    @Published var failed = false

    init() { load(templates[0],asCopy:true) }

    var duration: Double { blocks.reduce(0) { $0 + Double($1.step.duration) } }
    func load(_ preset: CustomActionPreset, asCopy: Bool) {
        editingID = asCopy ? nil : preset.id
        name = preset.name
        blocks = preset.script.steps.map { Block(step:$0) }
        notice = ""
        failed = false
    }

    func move(_ id: UUID, by offset: Int) {
        guard let index = blocks.firstIndex(where:{ $0.id == id }), blocks.indices.contains(index+offset) else { return }
        blocks.swapAt(index,index+offset)
    }

    func preset() throws -> CustomActionPreset {
        try CustomActionPreset(id:editingID ?? UUID().uuidString,name:name,script:ActionScript(steps:blocks.map(\.step)))
    }

    func perform(_ success: String, _ operation: () throws -> Void) {
        do {
            try operation()
            failed = false
            notice = tr(success)
        } catch {
            failed = true
            notice = Self.errorMessage(error)
        }
    }

    static func errorMessage(_ error: Error) -> String {
        switch error {
        case CustomActionStore.Failure.full: return tr("已保存 24 条短剧，请先删除一条。")
        case CustomActionPreset.Failure.name: return tr("请输入 1–16 字的短剧名称。")
        case CustomActionPreset.Failure.version: return tr("暂不支持此分享码版本，请更新蜜柑。")
        case CustomActionPreset.Failure.damaged: return tr("短剧分享码校验失败，请重新复制。")
        case CustomActionPreset.Failure.wrongKind: return tr("请粘贴短剧 JSON 或 MIKANACT1- 分享码。")
        default: return tr("请检查剧本格式、动作、步数或时长。")
        }
    }

    func save(to store: CustomActionStore) {
        perform("已保存到本机") {
            let value = try preset()
            try store.save(value)
            editingID = value.id
            name = value.name
        }
    }

    func copy(to board: NSPasteboard, prompt: Bool) {
        perform(prompt ? "已复制 AI 提示词" : "已复制短剧分享码") {
            let value = try prompt ? CustomActionPreset.aiActionPromptTemplate(english:Interface.english) : preset().shareCode()
            board.clearContents()
            board.setString(value,forType:.string)
        }
    }

    func preview(on center: ReminderCenter) {
        perform(center.queue.active == nil ? "正在试演" : "当前提醒结束后试演") {
            center.run(try preset().script)
        }
    }
}

struct CustomActionSheet: View {
    @ObservedObject var draft: CustomActionDraft
    @ObservedObject var store: CustomActionStore
    @ObservedObject var prefs: Preferences
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false
    @State private var importing = false

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label(tr("自定义短剧"),systemImage:"theatermasks.fill").font(.title2.bold())
                Spacer()
                Menu(tr("我的短剧") + "  \(store.presets.count)/24") {
                    ForEach(store.presets) { preset in
                        Button(preset.name) { draft.load(preset,asCopy:false) }
                    }
                }.fixedSize().disabled(store.presets.isEmpty)
                Menu(tr("从模板新建")) {
                    ForEach(draft.templates) { preset in
                        Button(preset.name) { draft.load(preset,asCopy:true) }
                    }
                }.fixedSize()
            }
            HStack(spacing:12) {
                TextField(tr("短剧名称（1–16 字）"),text:$draft.name).textFieldStyle(.roundedBorder)
                Text("\(draft.blocks.count) / 16 " + tr("步") + "   ·   " + String(format:"%.1f / 30 s",draft.duration))
                    .monospacedDigit().foregroundStyle(draft.duration > 30 ? Color.red : .secondary)
                if draft.editingID != nil {
                    Button(role:.destructive) { deleting = true } label: { Image(systemName:"trash") }
                        .help(tr("删除短剧"))
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing:8) {
                        ForEach($draft.blocks) { $block in
                            HStack(spacing:8) {
                                StepEditor(step:$block.step)
                                Spacer(minLength:0)
                                Button { draft.move(block.id,by:-1) } label: { Image(systemName:"arrow.up") }
                                    .disabled(block.id == draft.blocks.first?.id).help(tr("上移"))
                                Button { draft.move(block.id,by:1) } label: { Image(systemName:"arrow.down") }
                                    .disabled(block.id == draft.blocks.last?.id).help(tr("下移"))
                                Button { draft.blocks.removeAll { $0.id == block.id } } label: { Image(systemName:"minus.circle") }
                                    .help(tr("删除步骤"))
                            }
                            .buttonStyle(.borderless).controlSize(.small)
                            .padding(.horizontal,12).frame(height:46)
                            .background(.quaternary.opacity(0.45),in:RoundedRectangle(cornerRadius:10))
                            .id(block.id)
                        }
                        HStack(spacing:8) {
                            ForEach(StepEditor.defaults.indices,id:\.self) { index in
                                Button {
                                    let block = CustomActionDraft.Block(step:StepEditor.defaults[index])
                                    draft.blocks.append(block)
                                    DispatchQueue.main.async { proxy.scrollTo(block.id,anchor:.bottom) }
                                } label: { Label(tr(StepEditor.labels[index]),systemImage:"plus") }
                            }
                        }.disabled(draft.blocks.count >= 16).controlSize(.small).padding(.vertical,6)
                    }.padding(.trailing,6)
                }.frame(height:295)
            }
            Divider()
            HStack {
                Button(tr("复制 AI 提示词")) { draft.copy(to:.general,prompt:true) }
                Button(tr("导入 JSON 或分享码")) { importing = true }
                Button(tr("复制分享码")) { draft.copy(to:.general,prompt:false) }
            }.controlSize(.small)
            HStack {
                Text(draft.notice).font(.caption).foregroundStyle(draft.failed ? Color.red : .secondary)
                    .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                Spacer()
                Button(tr("完成")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button { draft.preview(on:prefs.reminders) } label: {
                    Label(tr("立即试演"),systemImage:"play.fill")
                }.disabled(prefs.paused || draft.blocks.isEmpty)
                Button(tr("保存")) { draft.save(to:store) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width:626)
        .sheet(isPresented:$importing) { SkitImportSheet(draft:draft) }
        .alert(tr("删除这条短剧？"),isPresented:$deleting) {
            Button(tr("取消"),role:.cancel) {}
            Button(tr("删除"),role:.destructive) {
                guard let id = draft.editingID else { return }
                draft.perform("已删除短剧") {
                    try store.delete(id)
                    draft.load(draft.templates[0],asCopy:true)
                }
            }
        }
    }
}

private struct SkitImportSheet: View {
    let draft: CustomActionDraft
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var issue = ""

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text(tr("导入 JSON 或分享码")).font(.title2.bold())
            Text(tr("按 ⌘V 粘贴 AI 回复或 MIKANACT1- 分享码。可先编辑，导入后生成新草稿。"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            TextEditor(text:$text)
                .font(.system(size:13,design:.monospaced))
                .disableAutocorrection(true).focused($focused)
                .accessibilityLabel(tr("短剧内容"))
                .scrollContentBackground(.hidden)
                .padding(10).frame(height:206)
                .background(Color(nsColor:.textBackgroundColor),in:RoundedRectangle(cornerRadius:9))
                .overlay(RoundedRectangle(cornerRadius:9).stroke(.secondary.opacity(0.35)))
                // Sheet 获得焦点时窗口可能尚未成为 keyWindow。只配置实际开始编辑的文本框。
                .onReceive(NotificationCenter.default.publisher(for:NSText.didBeginEditingNotification)) { event in
                    guard focused, let editor = event.object as? NSTextView, editor === editor.window?.firstResponder else { return }
                    editor.isAutomaticQuoteSubstitutionEnabled = false
                    editor.isAutomaticDashSubstitutionEnabled = false
                    editor.isAutomaticTextReplacementEnabled = false
                }
            HStack {
                // 菜单栏应用没有常驻编辑菜单，仅在用户明确按下 ⌘V 或点按钮时交给文本框粘贴。
                Button(tr("粘贴")) {
                    NSApp.sendAction(#selector(NSTextView.pasteAsPlainText(_:)),to:nil,from:nil)
                }.keyboardShortcut("v",modifiers:.command)
                if !issue.isEmpty {
                    Text(issue).font(.caption).foregroundStyle(.red).lineLimit(2)
                }
                Spacer(minLength:0)
                Button(tr("取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("导入草稿")) {
                    do {
                        let value = try CustomActionPreset.importDraft(text)
                        draft.load(value,asCopy:true)
                        draft.notice = tr("已导入新草稿")
                        dismiss()
                    } catch {
                        issue = CustomActionDraft.errorMessage(error)
                    }
                }.keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).frame(width:520)
        .onAppear { focused = true }
    }
}

private struct StepEditor: View {
    @Binding var step: ScriptStep
    static let labels = ["移动","姿态","道具","说话","等待"]
    static let defaults: [ScriptStep] = [.move(side:"right"),ScriptPoseSpec.hop.step,
        .prop(kind:"heart",duration:2),.say(text:"",duration:2),.wait(seconds:1)]
    private static let directions = [("left","左侧"),("right","右侧"),("notch","刘海区"),("pointer","指针旁")]

    private var index: Int {
        switch step {
        case .move: return 0
        case .pose: return 1
        case .prop: return 2
        case .say: return 3
        case .wait: return 4
        }
    }

    private var duration: Binding<Float> {
        Binding(get:{ step.duration },set:{ seconds in
            switch step {
            case .move: break
            case let .pose(kind,_): step = .pose(kind:kind,duration:seconds)
            case let .prop(kind,_): step = .prop(kind:kind,duration:seconds)
            case let .say(text,_): step = .say(text:text,duration:seconds)
            case .wait: step = .wait(seconds:seconds)
            }
        })
    }

    private func choice(_ options: [(key: String,name: String)], _ value: String, _ change: @escaping (String) -> Void) -> some View {
        Picker("",selection:Binding(get:{ value },set:change)) {
            ForEach(options,id:\.key) { item in Text(tr(item.name)).tag(item.key) }
        }.labelsHidden().frame(width:152)
    }

    var body: some View {
        Picker("",selection:Binding(get:{ index },set:{ step = Self.defaults[$0] })) {
            ForEach(Self.labels.indices,id:\.self) { i in Text(tr(Self.labels[i])).tag(i) }
        }.labelsHidden().frame(width:92)
        Group {
            switch step {
            case let .move(side):
                choice(Self.directions,side) { step = .move(side:$0) }
            case let .pose(kind,_):
                Picker("",selection:Binding(get:{ kind },set:{ step = ScriptPoseSpec.byKey[$0]!.step })) {
                    ForEach(ScriptPoseSpec.catalog,id:\.key) { spec in Text(tr(spec.name)).tag(spec.key) }
                }.labelsHidden().frame(width:152)
            case let .prop(kind,t):
                choice(ScriptPropSpec.catalog.map { ($0.key,$0.name) },kind) { step = .prop(kind:$0,duration:t) }
            case let .say(text,t):
                TextField(tr("输入台词"),text:Binding(get:{ text },set:{ step = .say(text:$0,duration:t) }))
                    .textFieldStyle(.roundedBorder)
            case .wait: Color.clear.frame(height:1)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
        Stepper(value:duration,in:0.1...30,step:0.1) {
            Text(String(format:"%.1f s",step.duration)).monospacedDigit()
        }.fixedSize().disabled(index == 0)
    }
}
