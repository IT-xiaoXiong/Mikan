import AppKit
import SwiftUI
import ApplicationServices
import UniformTypeIdentifiers

enum CatPortrait {
    private static let icons: [Coat:NSImage] = {
        guard let url=Bundle.main.url(forResource:"Cats",withExtension:"png"),
              let image=NSImage(contentsOf:url),
              let strip=image.cgImage(forProposedRect:nil,context:nil,hints:nil),
              strip.width == strip.height * Coat.allCases.count else { return [:] }
        let side=strip.height
        var result=[Coat:NSImage]()
        for cat in Coat.allCases {
            let rect=CGRect(x:cat.rawValue * side,y:0,width:side,height:side)
            guard let face=strip.cropping(to:rect) else { continue }
            result[cat]=NSImage(cgImage:face,size:NSSize(width:36,height:36))
        }
        return result
    }()

    static func image(_ cat: Coat) -> NSImage? { icons[cat] }
    static func menuIcon(_ cat: Coat) -> NSImage? {
        guard let face=icons[cat] else { return nil }
        return NSImage(size:NSSize(width:18,height:18),flipped:false) { box in
            NSBezierPath(ovalIn:box).addClip()
            face.draw(in:box)
            return true
        }
    }
}

let accent=Color(red:0.85, green:0.365, blue:0.108)
let ink=Color(red:0.26,green:0.185,blue:0.148)
let teal=Color(red:0.055,green:0.515,blue:0.465)

struct TailPicker: View {
    @Binding var selection: TailStyle
    let custom: Bool
    var body: some View {
        HStack {
            Text(tr("尾巴长度")).fontWeight(.semibold).lineLimit(1).frame(width:82,alignment:.leading)
            Picker(tr("尾巴长度"),selection:$selection) {
                ForEach(TailStyle.allCases,id:\.rawValue) { style in
                    Text(tr(custom && style == .original ? "未指定" : style.name)).tag(style)
                }
            }.pickerStyle(.segmented).labelsHidden()
        }
    }
}

struct SettingsView: View {
    static let height: CGFloat = 592
    @ObservedObject var prefs: Preferences
    let renderer: Renderer
    let clearNavigationFocus: () -> Void
    private let previewSounds = Foley()
    @State private var editingName = false
    @State private var draftName = ""
    @Environment(\.colorScheme) private var scheme
    @State private var accessible = AXIsProcessTrusted()
    @State private var practice = KeyboardPractice()
    @State private var topShuffle = PreviewShuffle<TopScenario>()
    @State private var desktopShuffle = PreviewShuffle<Demo>()
    @State private var showAccessHelp = false

    private var tint: Color { scheme == .dark ? Color(red:0.31,green:0.799,blue:0.732) : teal }

    var body: some View {
        HStack(spacing:0) {
            portrait.environment(\.colorScheme,.light).tint(ink)
            VStack(alignment:.leading,spacing:layoutSpacing) {
                if let lesson = prefs.demo.lesson {
                    playGuide(lesson)
                } else {
                    navigation
                    switch prefs.page {
                    case .appearance: appearance
                    case .motion: behavior
                    case .habits: companionship
                    case .playground: topPlayground
                    case .general: office
                    case .reminders: ReminderSettings(center:prefs.reminders,workmateMode:$prefs.options.workmateMode)
                    }
                }
                Spacer(minLength:0)
                Divider()
                HStack {
                    Image(systemName:"cursorarrow.motionlines").foregroundStyle(.secondary)
                    Text(tr("点击可穿透猫咪。"))
                        .font(.system(size:11.5)).foregroundStyle(.secondary)
                    if prefs.demo.lesson == nil {
                        Button(tr("怎么逗猫")) { prefs.teach() }
                            .buttonStyle(.borderless).controlSize(.small)
                    }
                    Spacer(minLength:4)
                    Button(tr("退出蜜柑")) { NSApp.terminate(nil) }
                        .buttonStyle(.borderless).controlSize(.small)
                }
            }
            .padding(.horizontal,28).padding(.top,26).padding(.bottom,20)
            .frame(width:410,height:Self.height)
            .background(Color(nsColor:.windowBackgroundColor))
        }
        .frame(width:708,height:Self.height)
        .tint(tint)
        .sheet(item:$prefs.actionDraft) { draft in
            CustomActionSheet(draft:draft,store:prefs.reminders.actions,prefs:prefs)
        }
        .onChange(of:prefs.page) { page in
            clearNavigationFocus()
            if page == .habits { accessible = AXIsProcessTrusted() }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            accessible = AXIsProcessTrusted()
        }
        .ignoresSafeArea()
    }

    private var layoutSpacing: CGFloat {
        switch prefs.page {
        case .appearance, .playground: return 11
        case .habits: return 14
        case .motion, .general, .reminders: return 9
        }
    }

    private var navigation: some View {
        let section = prefs.page.section
        return VStack(alignment:.leading,spacing:10) {
            HStack(spacing:2) {
                ForEach(SettingsSection.allCases,id:\.self) { group in
                    let selected = section == group
                    Button { prefs.selectSection(group) } label: {
                        HStack(spacing:5) {
                            Image(systemName:group.symbol).font(.system(size:12,weight:.medium))
                                .accessibilityHidden(true)
                            Text(tr(group.rawValue))
                                .font(.system(size:12.5,weight:selected ? .semibold : .medium))
                                .lineLimit(1).minimumScaleFactor(0.88)
                        }
                        .frame(maxWidth:.infinity,minHeight:30)
                        .foregroundStyle(selected ? tint : Color.primary.opacity(0.80))
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius:8)
                                    .fill(Color(nsColor:.controlBackgroundColor))
                                    .shadow(color:.black.opacity(0.11),radius:1.5,y:0.7)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .navigationFocusStyle()
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(3)
            .background(.secondary.opacity(0.10),in:RoundedRectangle(cornerRadius:11))
            .accessibilityElement(children:.contain).accessibilityLabel(tr("偏好设置"))

            // Keep the sibling visible at a stable position without a
            // second strip of tabs or a menu hiding the typing controls.
            if let other = SettingsPage.allCases.first(where:{ $0.section == section && $0 != prefs.page }) {
                HStack {
                    Text(tr(prefs.page.rawValue)).font(.system(size:15,weight:.bold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength:5)
                    Button { prefs.page = other } label: {
                        HStack(spacing:5) {
                            Text(tr(other.rawValue)).font(.system(size:12.5,weight:.semibold))
                            Image(systemName:"chevron.right").font(.system(size:10,weight:.bold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(tint).padding(.horizontal,10).frame(height:24)
                        .background(tint.opacity(0.10),in:Capsule())
                        .contentShape(Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private func playGuide(_ lesson: PlayLesson) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(tr("怎么逗猫")).font(.system(size:20,weight:.bold))
                Spacer()
                Button(tr("返回设置")) { prefs.finishLesson() }
                    .keyboardShortcut(.cancelAction)
            }
            Text(tr("跟着橙点移动普通箭头，不用点击。"))
                .font(.system(size:12)).foregroundStyle(.secondary)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:2),spacing:8) {
                ForEach(PlayLesson.allCases,id:\.rawValue) { item in
                    let selected = item == lesson
                    Button { prefs.teach(item) } label: {
                        HStack(spacing:7) {
                            Image(systemName:selected ? "arrow.counterclockwise.circle.fill" : "play.circle")
                                .font(.system(size:18)).foregroundStyle(selected ? tint : .secondary)
                            Text(tr(item.title)).font(.system(size:13,weight:.semibold))
                                .lineLimit(1).minimumScaleFactor(0.80)
                            Spacer(minLength:0)
                        }
                        .padding(.horizontal,10).frame(height:44)
                        .background(RoundedRectangle(cornerRadius:11)
                            .fill(selected ? tint.opacity(0.15) : Color.secondary.opacity(0.07)))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).help(tr(item.hint))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Text(tr(lesson.hint))
                .font(.system(size:14,weight:.semibold)).frame(maxWidth:.infinity,minHeight:40,alignment:.leading)
            Divider()
            Text(tr("选黏人并打开「空闲时自己玩」，或选自由模式。玩完让它歇一会儿。想直接看动作，点爪印里的「逗一逗」。"))
                .font(.system(size:12)).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
        }
    }
    private func nameHeading(_ coat: Coat) -> some View {
        HStack(spacing:6) {
            Color.clear.frame(width:22,height:22)
            Text(prefs.names.display(coat,english:Interface.english)).font(.system(size:26,weight:.heavy,design:.rounded))
                .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
            Button {
                draftName = prefs.names.display(coat,english:Interface.english)
                editingName = true
            } label: {
                Image(systemName:"pencil").font(.system(size:13,weight:.semibold))
                    .foregroundStyle(ink.opacity(0.7)).frame(width:22,height:22)
                    .background(.white.opacity(0.55),in:Circle())
            }
            .buttonStyle(.plain).help(tr("修改昵称")).accessibilityLabel(tr("修改昵称"))
            .popover(isPresented:$editingName) {
                VStack(alignment:.leading,spacing:12) {
                    Text(tr("猫咪昵称")).font(.headline)
                    TextField(tr("1 到 8 个字符"),text:$draftName)
                    Text(tr("昵称只保存在这台 Mac 上，更新后会保留。"))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button(tr("恢复默认名")) {
                            prefs.names.restore(coat)
                            editingName = false
                        }
                        Spacer()
                        Button(tr("取消")) { editingName = false }.keyboardShortcut(.cancelAction)
                        Button(tr("保存")) {
                            prefs.names.rename(coat,to:draftName)
                            editingName = false
                        }.keyboardShortcut(.defaultAction)
                            .disabled(CatNames.validated(draftName) == nil)
                    }
                }.padding(16).frame(width:290)
            }
        }.frame(maxWidth:248)
            .onChange(of:coat) { _ in editingName = false }
    }

    private var topPreview: TopScenario? {
        prefs.page == .playground && prefs.demo.lesson == nil ? prefs.topPreview : nil
    }

    private var portrait: some View {
        let silver = prefs.options.isLongHair
        let mint = [Color(red:0.933,green:0.965,blue:0.928),Color(red:0.79,green:0.885,blue:0.864)]
        return ZStack {
            LinearGradient(colors:silver ? mint : [Color(red:1,green:0.963,blue:0.853),Color(red:0.99,green:0.844,blue:0.675)],
                           startPoint:.topLeading,endPoint:.bottomTrailing)
            Circle().fill(Color.white.opacity(0.28)).frame(width:222,height:222).offset(y:1)
            VStack(spacing:2) {
                if let cat = prefs.options.activeCustomCat {
                    Button { prefs.customCats.presentStudio(draft:cat) } label: {
                        HStack(spacing:6) {
                            Text(cat.name).font(.system(size:26,weight:.heavy,design:.rounded))
                            Image(systemName:"pencil")
                        }.foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                    }.buttonStyle(.plain).help(tr("编辑自定义猫咪"))
                } else { nameHeading(prefs.options.coat) }
                Text((prefs.options.activeCustomCat.map { tr($0.pattern.name) } ?? (Interface.english ? tr(prefs.options.coat.description) : prefs.names.subtitle(for:prefs.options.coat))).uppercased()).font(.system(size:10,weight:.bold,design:.rounded))
                    .tracking(3.0).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth:246).foregroundStyle(silver ? teal : accent)
            }.offset(y:-209)
            PreviewPet(renderer:renderer,options:prefs.options,demo:prefs.demo,practice:practice,topPreview:topPreview,
                       suspended:{ [store=prefs.customCats] in store.studio?.window?.isVisible == true })
                .id(prefs.replay*2 + (topPreview != nil || prefs.demo.topScene != nil ? 1 : 0))
                .frame(width:298,height:298)
                .offset(y:-6)
            if let lesson = prefs.demo.lesson {
                VStack(spacing:9) {
                    HStack(spacing:6) {
                        Circle().fill(accent).frame(width:9,height:9)
                        Text(tr("橙点代表鼠标")).font(.system(size:12,weight:.medium)).foregroundStyle(ink)
                    }
                    Button(tr("再看一次")) { prefs.teach(lesson) }.controlSize(.small)
                }.offset(y:206)
            } else {
                previewControls.offset(y:206)
            }
        }.frame(width:298,height:Self.height).clipped()
    }

    private var previewControls: some View {
        let canShuffle = prefs.page == .habits || prefs.page == .playground
        let action = tr(topPreview?.name ?? prefs.demo.name)
        let caption = tr("预览 · ") + action
        return VStack(spacing:9) {
            HStack(spacing:2) {
                ForEach(prefs.page == .playground ? Demo.top : prefs.page == .habits ? [Demo.keyboard,.beg,.belly,.puff] : Demo.normal,id:\.rawValue) { item in
                    let selected = prefs.page == .playground ? topPreview == item.topScene : prefs.demo == item
                    Button {
                        if let scene = item.topScene { prefs.topPreview = scene }
                        else { prefs.demo = item }
                    } label: {
                        Text(tr(item.name)).lineLimit(1).minimumScaleFactor(0.65)
                            .font(.system(size:12,weight:selected ? .bold : .medium))
                            .foregroundStyle(ink).frame(width:prefs.page == .playground ? 42 : 55,height:28)
                            .background(Capsule().fill(selected ? Color.white.opacity(0.94) : Color.clear))
                    }.buttonStyle(.plain)
                }
            }.padding(4).background(Capsule().fill(Color.white.opacity(0.41)))
            HStack(spacing:canShuffle ? 8 : 12) {
                Menu {
                    ForEach(TopScenario.groups,id:\.title) { group in
                        actionGroup(group.title,group.scenes)
                    }
                    if topPreview == nil {
                        Section(tr("桌面专属")) {
                            ForEach(Demo.activities.filter { $0.pastime.map(TopScenario.desktopOnlyPastimes.contains) == true },id:\.rawValue) { item in
                                Button(tr(item.name)) { prefs.demo = item }
                            }
                        }
                    }
                } label: {
                    Label(canShuffle ? action : caption,systemImage:"play.circle")
                        .lineLimit(1).minimumScaleFactor(0.85)
                }.menuStyle(.borderlessButton).fixedSize()
                    .help(caption).accessibilityLabel(caption)
                if canShuffle {
                    Button {
                        if let scene = topPreview {
                            prefs.topPreview = topShuffle.next(after:scene,in:TopScenario.activities)
                        } else {
                            prefs.demo = desktopShuffle.next(after:prefs.demo,in:Demo.activities)
                        }
                    } label: {
                        Label(tr("换一个"),systemImage:"shuffle")
                            .font(.system(size:11,weight:.medium))
                    }.buttonStyle(.borderless).fixedSize().help(tr("随机预览另一个动作"))
                }
                if prefs.demo == .keyboard {
                    PracticeButton(practice:practice)
                        .frame(width:92,height:24)
                        .help(tr("只在此按钮获得焦点时试按 A–Z 等键，按 Esc 退出。试按不会开启跨应用跟打。"))
                } else if let kind = topPreview?.pastime ?? prefs.demo.pastime {
                    let title = prefs.playsOnTop && kind.topScene == nil ? "仅桌面可用" :
                        prefs.playsOnTop ? "在顶部播放" : "在桌面播放"
                    Button(tr(title)) { prefs.perform?(kind) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(!prefs.canPlay(kind))
                        .help(tr(prefs.canPlay(kind) ? "让猫咪在当前位置做这个动作" : "请检查陪伴状态、活动区域与动作开关"))
                } else if let scene = topPreview {
                    Button(tr(prefs.playsOnTop ? "在顶部播放" : "去顶部播放")) { prefs.visitTop?(scene) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(prefs.paused || prefs.options.top.scope == .desktopOnly || !prefs.options.top.allows(scene))
                }
            }.font(.system(size:12,weight:.medium)).foregroundStyle(ink).frame(height:25)
        }
    }
    private func actionGroup(_ name: String, _ scenes: [TopScenario]) -> some View {
        Section(tr(name)) {
            ForEach(scenes,id:\.rawValue) { scene in
                if topPreview != nil {
                    Button(tr(scene.name)) { prefs.topPreview = scene }
                } else if let item = scene.desktopDemo {
                    Button(tr(item.name)) { prefs.demo = item }
                }
            }
        }
    }

    private func header(_ label: String, _ value:String="") -> some View {
        HStack {
            Text(label).font(.system(size:13,weight:.semibold))
            Spacer()
            Text(value).font(.system(size:12).monospacedDigit()).foregroundStyle(.secondary)
        }
    }
    private var tailSelection: Binding<TailStyle> {
        Binding(get:{ prefs.options.resolvedTail },set:{ value in
            if var cat = prefs.options.activeCustomCat {
                cat.tailStyle = value
                do { try prefs.customCats.save(cat) }
                catch { NSAlert(error:error).runModal() }
            } else { prefs.options.coatTail = value }
        })
    }

    @ViewBuilder private var appearance: some View {
        VStack(spacing:8) {
            let normalCalico = prefs.options.coat == .roll && [.standard,.long].contains(prefs.options.coatTail)
            header(tr("选择猫咪"),tr(prefs.options.activeCustomCat?.pattern.name ?? (normalCalico ? "三花" : prefs.options.coat.description)))
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:7),spacing:7) {
                ForEach(Coat.allCases,id:\.rawValue) { item in
                    let chosen = prefs.options.customCatID == nil && prefs.options.coat == item
                    Button { prefs.options.select(item) } label: {
                        VStack(spacing:4) {
                            if let image=CatPortrait.image(item) {
                                Image(nsImage:image).resizable().interpolation(.high)
                                    .frame(width:36,height:36).clipShape(Circle())
                                    .padding(3).overlay(Circle().stroke(chosen ? teal : .clear,lineWidth:2))
                            }
                            Text(prefs.names.display(item,english:Interface.english)).font(.system(size:11.5,weight:chosen ? .semibold : .regular))
                                .lineLimit(1).minimumScaleFactor(0.85)
                        }.frame(width:46).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(prefs.names.display(item,english:Interface.english)+" · "+tr(item.description)).accessibilityLabel(prefs.names.display(item,english:Interface.english))
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
        CustomCatRow(store:prefs.customCats,selection:$prefs.options)
        HStack {
            Text(tr("性格")).fontWeight(.semibold)
            Spacer()
            if let cat = prefs.options.activeCustomCat {
                Button(tr("在工坊调整性格")) {
                    prefs.customCats.presentStudio(draft:cat)
                    if let studio = prefs.customCats.studio, studio.draft.cat.id == cat.id {
                        studio.draft.tab = 1
                    }
                }.controlSize(.small)
            } else {
                Picker(tr("性格"),selection:$prefs.options.nature) {
                    ForEach(Temperament.allCases,id:\.rawValue) { value in
                        Text(tr(value.name) + (value == prefs.options.coat.traits.nature ? tr(" · 默认") : "")).tag(value)
                    }
                }.labelsHidden().frame(width:174)
            }
        }
        VStack(spacing:6) {
            header(tr("大小"),"\(Int(prefs.options.size)) pt")
            Slider(value:$prefs.options.size,in:56...184,step:2).accessibilityLabel(tr("猫咪大小"))
        }
        TailPicker(selection:tailSelection,custom:prefs.options.activeCustomCat != nil)
        HStack {
            Text(tr("配饰")).fontWeight(.semibold).lineLimit(1).frame(width:82,alignment:.leading)
            Picker(tr("配饰"),selection:$prefs.options.decoration) {
                ForEach(Accessory.allCases,id:\.rawValue) { item in
                    Text(tr(item.name)).tag(item)
                }
            }.pickerStyle(.segmented).labelsHidden().disabled(prefs.options.activeCustomCat != nil)
        }
        HStack {
            Text(tr("光标样式")).fontWeight(.semibold).lineLimit(1).frame(width:82,alignment:.leading)
            Picker(tr("光标样式"),selection:$prefs.options.cursor) {
                Label(tr("系统"),systemImage:"cursorarrow").tag(0)
                Label(tr("圆环"),systemImage:"circle").tag(1)
                Label(tr("爪印"),systemImage:"pawprint.fill").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
        }
        HStack {
            Toggle(tr("在程序坞显示图标"),isOn:$prefs.options.showDockIcon)
                .toggleStyle(.switch).controlSize(.small)
                .help(tr("开启后可在程序坞和强制退出列表中看到蜜柑"))
            Spacer()
            Toggle(tr("奶白描边"),isOn:$prefs.options.outline).toggleStyle(.switch).controlSize(.small)
        }
    }
    @ViewBuilder private var companionship: some View {
        let habits = prefs.options.habits
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(tr("陪伴模式")).fontWeight(.semibold)
                Spacer()
                ActionMenu(prefs:prefs,store:prefs.reminders.actions)
            }
            Picker(tr("陪伴模式"),selection:$prefs.options.habits.mode) {
                ForEach(Company.allCases,id:\.rawValue) { mode in
                    Text(tr(mode.name)).tag(mode)
                }
            }.pickerStyle(.segmented).labelsHidden()
            Text(tr(habits.mode.help)).font(.system(size:12)).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            if habits.mode == .follow {
                Toggle(tr("空闲时自己玩"),isOn:$prefs.options.habits.independent)
            }
            Divider()
            Toggle(habits.mode == .quiet ? tr("打字时让路") : tr("打字时让路或跟打"),isOn:$prefs.options.habits.typing)
                .disabled(habits.mode == .follow && !habits.independent)
            Picker(tr("键盘气泡"),selection:$prefs.options.habits.bubbles) {
                ForEach(Bubbles.allCases,id:\.rawValue) { value in
                    Text(tr(value.name)).tag(value)
                }
            }.pickerStyle(.segmented).labelsHidden().disabled(!habits.canType)
            if habits.bubbles == .letters && habits.canType {
                Toggle(tr("严格识别输入框"),isOn:$prefs.options.habits.strictInput)
                Text(tr("开启后仅多行编辑区显示字母，部分窗口只冒爱心。关闭后也支持普通单行框、搜索框和可确认的空打，未识别的敏感框可能显示字母。"))
                    .font(.system(size:11.5)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Text(tr("拼音也按实体键显示 A–Z，空格冒爱心。识别到密码框会捂眼。共享屏幕或输入敏感信息前请关闭实际字母。"))
                    .font(.system(size:11.5)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                HStack(spacing:6) {
                    if accessible {
                        Text(tr("上次检测 · ")+tr(prefs.letterState.rawValue))
                            .font(.caption).foregroundStyle(teal).fixedSize(horizontal:false,vertical:true)
                    } else {
                        Button(tr("在辅助功能中授权…")) {
                            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
                            accessible = AXIsProcessTrustedWithOptions(options)
                        }.controlSize(.small)
                    }
                    Spacer(minLength:0)
                    Button(tr("更新后没字母？")) { showAccessHelp = true }
                        .buttonStyle(.borderless).controlSize(.small)
                        .popover(isPresented:$showAccessHelp,arrowEdge:.bottom) { accessHelp }
                }
            } else {
                Text(habits.canType ? tr("只跟随节奏。识别到密码框时会捂眼。可从爪印菜单选择「下次一起打字」。") : tr("跟打已关闭。"))
                    .font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if prefs.demo == .puff {
                Button(tr("试听「老吴」")) { previewSounds.play(.yowl,prefs.options.volume,coat:prefs.options.coat) }
            }
        }.toggleStyle(.switch).controlSize(.small)
    }
    private var accessHelp: some View {
        VStack(alignment:.leading,spacing:10) {
            Label(tr("检查当前蜜柑的权限"),systemImage:"hand.raised").font(.headline)
            Text(accessible ? tr("辅助功能已授权") : tr("当前应用未获辅助功能授权"))
                .foregroundStyle(accessible ? teal : accent)
            Text(tr("覆盖更新后，旧的授权可能失效。若系统开关已启用但这里仍显示未授权，请在「隐私与安全性 → 辅助功能」中选中旧的蜜柑，点减号移除。把访达选中的当前应用重新添加并开启。"))
            if prefs.letterState == .rhythm || prefs.letterState == .unavailable {
                Text(tr("系统只提供了打字节奏。如果已授权且多行编辑区仍收不到字母，可再检查「输入监控」。"))
            }
            Text(tr("先在普通多行编辑区试按字母。开启严格识别后，部分窗口只能看到爱心。"))
                .foregroundStyle(.secondary)
            HStack {
                Button(tr("在访达定位当前应用")) {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                Button(tr("打开辅助功能")) {
                    if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }.font(.callout).fixedSize(horizontal:false,vertical:true)
            .frame(width:320,alignment:.leading).padding(18)
    }

    @State private var editingMeetings = false

    private var office: some View {
        VStack(alignment:.leading,spacing:9) {
            header(tr("界面语言"))
            Picker(tr("界面语言"),selection:$prefs.desk.language) {
                ForEach(AppLanguage.allCases,id:\.rawValue) { item in
                    Text(tr(item.name)).tag(item)
                }
            }.pickerStyle(.segmented).labelsHidden()
            Divider()
            header(tr("免打扰"))
            HStack {
                Toggle(tr("快捷键暂停或继续"),isOn:$prefs.desk.shortcut)
                Spacer()
                ShortcutRecorder(binding:$prefs.desk.shortcutKey)
            }
            if prefs.shortcutUnavailable {
                Text(tr("快捷键不可用，请检查其他软件的快捷键设置。")).font(.caption).foregroundStyle(accent)
            }
            Toggle(tr("前台窗口全屏时隐藏"),isOn:$prefs.desk.fullscreen)
            HStack {
                Text(tr("使用以下应用时隐藏")).fontWeight(.semibold)
                Spacer()
                addApplications($prefs.desk.applications)
            }
            applicationList($prefs.desk.applications)
                .frame(height:52)
            Divider()
            HStack {
                Toggle(tr("会议隐身"),isOn:$prefs.meetingManual)
                if prefs.meetingAuto {
                    Text(tr("自动隐身中")).font(.caption).foregroundStyle(teal)
                }
                Spacer()
                Button(tr("管理应用…")) { editingMeetings = true }.controlSize(.small)
            }
            Toggle(tr("会议或录屏应用运行时自动隐身"),isOn:Binding(
                get:{ prefs.desk.autoHideInMeeting == true },set:{ prefs.desk.autoHideInMeeting = $0 }))
            Text(tr("隐身时隐藏猫咪和气泡，暂停声音。仅检查应用标识，不截屏。"))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Toggle(tr("电池或低电量时省电（30 fps）"),isOn:Binding(
                get:{ prefs.desk.lowPowerCap30 == true },set:{ prefs.desk.lowPowerCap30 = $0 }))
        }.toggleStyle(.checkbox)
        .sheet(isPresented:$editingMeetings) {
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text(tr("会议与录屏应用")).font(.title2.bold())
                    Spacer()
                    Button(tr("完成")) { editingMeetings = false }.keyboardShortcut(.defaultAction)
                }
                Text(tr("列表中任一应用在运行时即可触发隐身，包括后台运行。退出应用后自动恢复。"))
                    .font(.callout).foregroundStyle(.secondary)
                applicationList($prefs.desk.meetingList,showIDs:true)
                HStack {
                    Button(tr("恢复预设")) { prefs.desk.meetingApps = nil }
                    Spacer()
                    addApplications($prefs.desk.meetingList)
                }
            }.padding(22).frame(width:476,height:410)
        }
    }

    private func addApplications(_ list: Binding<[String:String]>) -> some View {
        Button(tr("添加应用…")) {
            let picker = NSOpenPanel()
            picker.allowedContentTypes = [.application]
            picker.directoryURL = FileManager.default.urls(for:.applicationDirectory,in:.localDomainMask).first
            picker.allowsMultipleSelection = true
            picker.begin { result in
                guard result == .OK else { return }
                for url in picker.urls {
                    guard let id = Bundle(url:url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier else { continue }
                    list.wrappedValue[id] = url.deletingPathExtension().lastPathComponent
                }
            }
        }.controlSize(.small)
    }

    private func applicationList(_ list: Binding<[String:String]>, showIDs: Bool = false) -> some View {
        ScrollView {
            VStack(spacing:6) {
                if list.wrappedValue.isEmpty {
                    Text(tr("可添加开会、直播或演示时常用的应用。")).font(.callout)
                        .frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.secondary)
                }
                ForEach(list.wrappedValue.keys.sorted(),id:\.self) { id in
                    HStack {
                        Text(list.wrappedValue[id] ?? id).lineLimit(1)
                        Spacer()
                        if showIDs { Text(id).font(.caption).foregroundStyle(.secondary) }
                        Button { list.wrappedValue[id] = nil } label: {
                            Image(systemName:"minus.circle")
                        }.buttonStyle(.plain).accessibilityLabel(tr("移除"))
                    }
                }
            }.padding(8)
        }.background(Color.secondary.opacity(0.07),in:RoundedRectangle(cornerRadius:8))
    }

    private var topPlayground: some View {
        VStack(alignment:.leading,spacing:9) {
            VStack(spacing:4) {
                header(tr("活动模式"))
                Picker(tr("活动模式"),selection:$prefs.options.top.scope) {
                    Text(tr("仅桌面")).tag(ActivityScope.desktopOnly)
                    Text(tr("桌面+顶部")).tag(ActivityScope.both)
                    Text(tr("仅顶部")).tag(ActivityScope.topOnly)
                }.pickerStyle(.segmented).labelsHidden()
            }
            VStack(spacing:4) {
                header(tr("顶部体型"))
                Picker(tr("顶部体型"),selection:$prefs.options.top.sizeMode) {
                    Text(tr("贴合刘海")).tag(TopSizeMode.fitNotch)
                    Text(tr("舒适大号")).tag(TopSizeMode.cozy)
                    Text(tr("保持原大小")).tag(TopSizeMode.keepSize)
                    Text(tr("自定义")).tag(TopSizeMode.custom)
                }.pickerStyle(.segmented).labelsHidden()
                if prefs.options.top.sizeMode == .custom {
                    HStack(spacing:10) {
                        Text(tr("顶部大小"))
                        Slider(value:$prefs.options.top.customSize,in:32...184,step:2)
                            .accessibilityLabel(tr("顶部大小"))
                        Text("\(Int(prefs.options.top.customSize)) pt")
                            .monospacedDigit().frame(width:52,alignment:.trailing)
                    }.padding(.top,3)
                }
            }
            VStack(spacing:4) {
                header(tr("靠近顶部避让"))
                Picker(tr("靠近顶部避让"),selection:$prefs.options.top.avoidance) {
                    Text(tr("反方向避让")).tag(TopAvoidanceMode.dodgeOpposite)
                    Text(tr("原地淡出")).tag(TopAvoidanceMode.fade)
                    Text(tr("关闭")).tag(TopAvoidanceMode.none)
                }.pickerStyle(.segmented).labelsHidden()
            }
            Group {
                header(tr("顶部区域"))
                HStack {
                    Toggle(tr("自由活动"),isOn:$prefs.options.top.freeRoam)
                    Spacer()
                    Toggle(tr("刘海区"),isOn:$prefs.options.top.notchZone)
                    Spacer()
                    Toggle(tr("右上角"),isOn:$prefs.options.top.trayZone)
                }.toggleStyle(.checkbox)
                Divider()
                VStack(alignment:.leading,spacing:4) {
                    HStack {
                        Text(tr("乐园活动")).fontWeight(.semibold)
                        Spacer()
                        Picker(tr("乐园活动"),selection:$prefs.options.top.activityFilter) {
                            ForEach(TopActivityFilter.allCases,id:\.rawValue) { filter in
                                Text(tr(filter.name(freeRoam:prefs.options.top.freeRoam))).tag(filter)
                            }
                        }.labelsHidden().frame(width:166)
                    }
                    Text(String(format:tr(prefs.options.top.activityHint),prefs.options.top.activityCount))
                        .font(.caption).foregroundStyle(prefs.options.top.hasZone ? Color.secondary : accent)
                }
                Toggle(tr("连追躲入刘海"),isOn:$prefs.options.top.hideInNotchOnChase)
                    .disabled(prefs.options.top.avoidance != .dodgeOpposite || !prefs.options.top.notchZone)
                Toggle(tr("全屏隐藏菜单栏时暂停"),isOn:$prefs.options.top.hideInFullscreen)
            }
        }.controlSize(.small).toggleStyle(.switch)
    }
    @ViewBuilder private var behavior: some View {
        VStack(spacing:10) {
            HStack {
                Text(tr("追赶速度"))
                Spacer()
                Picker(tr("追赶速度"),selection:$prefs.options.chaseSpeed) {
                    ForEach(ChaseSpeed.allCases,id:\.rawValue) { speed in Text(tr(speed.name)).tag(speed) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:245)
            }
            HStack {
                Text(tr("步幅"))
                Spacer()
                Picker(tr("步幅"),selection:$prefs.options.stepSize) {
                    ForEach(StepSize.allCases,id:\.rawValue) { stride in Text(tr(stride.name)).tag(stride) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:245)
            }
        }
        .onChange(of:prefs.options.stepSize) { _ in prefs.demo = .play }
        .onChange(of:prefs.options.chaseSpeed) { _ in prefs.demo = .play }
        VStack(spacing:6) {
            header(tr("动作活力与摆尾"),tr("最高")+" \(Int(prefs.options.topSpeed.rounded())) pt/s")
            Slider(value:$prefs.options.energy,in:0...1,step:0.05).accessibilityLabel(tr("动作活力"))
        }
        HStack {
            Text(tr("空闲多久后睡觉"))
            Spacer()
            Picker(tr("等待时间"),selection:$prefs.options.sleepDelay) {
                ForEach([10,20,45,60,120,300],id:\.self) { x in
                    Text(x<60 ? "\(x) "+tr("秒") : "\(x/60) "+tr("分钟")).tag(Float(x))
                }
            }.labelsHidden().frame(width:104)
        }
        HStack(spacing:23) {
            Toggle(tr("滚轮互动"),isOn:$prefs.options.rolls)
            Toggle(tr("晃动摔倒"),isOn:$prefs.options.stumbles)
        }.toggleStyle(.switch).controlSize(.small)
        Divider()
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(tr("鼠标悬停"))
                Spacer()
                Picker(tr("鼠标悬停"),selection:$prefs.options.hoverStyle) {
                    ForEach(HoverStyle.allCases,id:\.rawValue) { style in Text(tr(style.name)).tag(style) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:253)
            }
            if prefs.options.hoverStyle != .solid {
                HStack {
                    Text(tr("停留时间"))
                    Spacer()
                    Picker(tr("停留时间"),selection:$prefs.options.hoverDelay) {
                        ForEach(HoverDelay.allCases,id:\.rawValue) { delay in Text(delay.name).tag(delay) }
                    }.pickerStyle(.segmented).labelsHidden().frame(width:253)
                }
            }
            Text(tr(prefs.options.hoverStyle == .solid ? "猫咪会让开，始终保持实体。" : "停稳后露出鼠标下方，点击和逗猫不触发。"))
                .font(.caption).foregroundStyle(.secondary)
        }
        Divider()
        VStack(spacing:8) {
            HStack {
                Toggle(tr("互动音效"),isOn:$prefs.options.sounds).toggleStyle(.switch).controlSize(.small)
                Spacer()
                Button(tr("试听")) { previewSounds.play(.wake,prefs.options.volume,coat:prefs.options.coat) }
            }
            HStack {
                Image(systemName:"speaker.fill")
                Slider(value:$prefs.options.volume,in:0...1).accessibilityLabel(tr("音量"))
                Image(systemName:"speaker.wave.3.fill")
            }.foregroundStyle(.secondary)
        }
    }
}

private extension View {
    @ViewBuilder func navigationFocusStyle() -> some View {
        if #available(macOS 14, *) { focusEffectDisabled() }
        else { focusable(false) }
    }
}

private struct CustomCatRow: View {
    @ObservedObject var store: CustomCatStore
    @Binding var selection: Options
    @State private var removing: CustomCatRecipe?
    @State private var error = ""

    var body: some View {
        VStack(spacing:6) {
            HStack {
                Text(tr("我的自定义猫咪")).font(.system(size:13,weight:.semibold))
                Spacer()
                Button { store.presentStudio(draft:CustomCatRecipe()) } label: {
                    Label(tr("捏一只新猫"),systemImage:"plus")
                }.controlSize(.small).disabled(store.cats.count >= CustomCatStore.limit)
            }
            if store.cats.isEmpty {
                Text(tr("从花色灵感、猫咪照片或分享码开始。"))
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading)
            } else {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:12) {
                        ForEach(store.cats) { cat in
                            let chosen = cat.id == selection.customCatID
                            HStack(spacing:4) {
                                Button { selection.activeCustomCat = cat } label: {
                                    HStack(spacing:5) {
                                        if let image = store.portrait(cat) {
                                            Image(nsImage:image).resizable().frame(width:32,height:32)
                                                .padding(2).overlay(Circle().stroke(chosen ? teal : .clear,lineWidth:2))
                                        }
                                        Text(cat.name).font(.system(size:12,weight:chosen ? .semibold : .regular))
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                                Menu {
                                    Button(tr("编辑")) { store.presentStudio(draft:cat) }
                                    Button(tr("删除"),role:.destructive) { removing = cat }
                                } label: { Image(systemName:"ellipsis.circle") }
                                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                                    .help("编辑或删除\(cat.name)")
                            }
                        }
                    }.padding(2)
                }.frame(height:41)
            }
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .alert("删除「\(removing?.name ?? "")」？",isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing = nil } }),
               presenting:removing) { cat in
            Button(tr("取消"),role:.cancel) {}
            Button(tr("删除"),role:.destructive) {
                do { try store.delete(cat.id) }
                catch { self.error = error.localizedDescription }
            }
        } message: { _ in Text("将从这台 Mac 移除配方。可先在工坊复制分享码留存。") }
    }
}
