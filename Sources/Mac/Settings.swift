import AppKit
import SwiftUI
import ApplicationServices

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

struct SettingsView: View {
    static let height: CGFloat = 592
    @ObservedObject var prefs: Preferences
    let renderer: Renderer
    private let previewSounds = Foley()
    @State private var editingName = false
    @State private var draftName = ""
    @State private var accessible = AXIsProcessTrusted()
    @State private var practice = KeyboardPractice()
    @State private var topShuffle = PreviewShuffle<TopScenario>()
    @State private var desktopShuffle = PreviewShuffle<Demo>()

    var body: some View {
        HStack(spacing:0) {
            portrait
            VStack(alignment:.leading,spacing:prefs.tab == 0 || prefs.tab == 3 ? 11 : 15) {
                if let lesson = prefs.demo.lesson {
                    playGuide(lesson)
                } else {
                    Picker("偏好设置",selection:$prefs.tab) {
                        Text("外观").tag(0)
                        Text("动作与声音").tag(1)
                        Text("小心思").tag(2)
                        Text("顶部乐园").tag(3)
                        Text("提醒与协同").tag(4)
                    }.pickerStyle(.segmented).labelsHidden().controlSize(.small).padding(.horizontal,-9)
                    if prefs.tab==0 { appearance }
                    else if prefs.tab==1 { behavior }
                    else if prefs.tab==2 { companionship }
                    else if prefs.tab == 3 { topPlayground }
                    else { ReminderSettings(center:prefs.reminders) }
                }
                Spacer(minLength:0)
                Divider()
                HStack {
                    Image(systemName:"cursorarrow.motionlines").foregroundStyle(.secondary)
                    Text("点击可穿透猫咪。")
                        .font(.system(size:11.5)).foregroundStyle(.secondary)
                    if prefs.demo.lesson == nil {
                        Button("怎么逗猫") { prefs.teach() }
                            .buttonStyle(.borderless).controlSize(.small)
                    }
                    Spacer(minLength:4)
                    Button("退出蜜柑") { NSApp.terminate(nil) }
                        .buttonStyle(.borderless).controlSize(.small)
                }
            }
            .padding(.horizontal,28).padding(.top,36).padding(.bottom,22)
            .frame(width:410,height:Self.height)
            .background(Color(nsColor:.windowBackgroundColor))
        }
        .frame(width:708,height:Self.height)
        .tint(teal)
        .onChange(of:prefs.tab) { tab in
            if tab == 2 { accessible = AXIsProcessTrusted() }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            accessible = AXIsProcessTrusted()
        }
        .ignoresSafeArea()
    }

    private func playGuide(_ lesson: PlayLesson) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("怎么逗猫").font(.system(size:20,weight:.bold))
                Spacer()
                Button("返回设置") { prefs.finishLesson() }
                    .keyboardShortcut(.cancelAction)
            }
            Text("等猫醒着停稳，用普通箭头跟着橙点试试，不用按键。")
                .font(.system(size:12)).foregroundStyle(.secondary)
            ForEach(PlayLesson.allCases,id:\.rawValue) { item in
                let selected = item == lesson
                Button { prefs.teach(item) } label: {
                    HStack(spacing:12) {
                        Image(systemName:selected ? "arrow.counterclockwise.circle.fill" : "play.circle")
                            .font(.system(size:22)).foregroundStyle(selected ? teal : Color.secondary)
                        VStack(alignment:.leading,spacing:4) {
                            Text(item.action.name).font(.system(size:13,weight:.semibold))
                            Text(item.hint).font(.system(size:12)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength:0)
                    }
                    .padding(.horizontal,14).frame(height:61)
                    .background(RoundedRectangle(cornerRadius:11)
                        .fill(selected ? teal.opacity(0.12) : Color.secondary.opacity(0.07)))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Text("选黏人并打开「空闲时自己玩」，或选自由模式。玩完让它歇一会儿。想直接看动作，点爪印里的「逗一逗」。")
                .font(.system(size:12)).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
        }
    }
    private func nameHeading(_ coat: Coat) -> some View {
        HStack(spacing:6) {
            Color.clear.frame(width:22,height:22)
            Text(prefs.names[coat]).font(.system(size:26,weight:.heavy,design:.rounded))
                .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
            Button {
                draftName = prefs.names[coat]
                editingName = true
            } label: {
                Image(systemName:"pencil").font(.system(size:13,weight:.semibold))
                    .foregroundStyle(ink.opacity(0.7)).frame(width:22,height:22)
                    .background(.white.opacity(0.55),in:Circle())
            }
            .buttonStyle(.plain).help("修改昵称").accessibilityLabel("修改昵称")
            .popover(isPresented:$editingName) {
                VStack(alignment:.leading,spacing:12) {
                    Text("猫咪昵称").font(.headline)
                    TextField("1 到 8 个字符",text:$draftName)
                    Text("昵称只保存在这台 Mac 上，更新后会保留。")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("恢复默认名") {
                            prefs.names.restore(coat)
                            editingName = false
                        }
                        Spacer()
                        Button("取消") { editingName = false }.keyboardShortcut(.cancelAction)
                        Button("保存") {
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
        prefs.tab == 3 && prefs.demo.lesson == nil ? prefs.topPreview : nil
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
                    }.buttonStyle(.plain).help("编辑自定义猫咪")
                } else { nameHeading(prefs.options.coat) }
                Text(prefs.options.activeCustomCat?.pattern.name ?? prefs.names.subtitle(for:prefs.options.coat).uppercased()).font(.system(size:10,weight:.bold,design:.rounded))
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
                        Text("橙点代表鼠标").font(.system(size:12,weight:.medium)).foregroundStyle(ink)
                    }
                    Button("再看一次") { prefs.teach(lesson) }.controlSize(.small)
                }.offset(y:206)
            } else {
                previewControls.offset(y:206)
            }
        }.frame(width:298,height:Self.height).clipped()
    }

    private var previewControls: some View {
        VStack(spacing:9) {
            HStack(spacing:2) {
                ForEach(prefs.tab == 3 ? Demo.top : prefs.tab == 2 ? [Demo.keyboard,.beg,.belly,.puff] : Demo.normal,id:\.rawValue) { item in
                    let selected = prefs.tab == 3 ? topPreview == item.topScene : prefs.demo == item
                    Button {
                        if let scene = item.topScene { prefs.topPreview = scene }
                        else { prefs.demo = item }
                    } label: {
                        Text(item.name)
                            .font(.system(size:12,weight:selected ? .bold : .medium))
                            .foregroundStyle(ink).frame(width:prefs.tab == 3 ? 42 : 55,height:28)
                            .background(Capsule().fill(selected ? Color.white.opacity(0.94) : Color.clear))
                    }.buttonStyle(.plain)
                }
            }.padding(4).background(Capsule().fill(Color.white.opacity(0.41)))
            HStack(spacing:prefs.tab == 2 || prefs.tab == 3 ? 8 : 12) {
                Menu {
                    ForEach(TopScenario.groups,id:\.title) { group in
                        actionGroup(group.title,group.scenes)
                    }
                    if topPreview == nil {
                        Section("桌面专属") {
                            Button(Demo.keyboard.name) { prefs.demo = .keyboard }
                            Button(Demo.perch.name) { prefs.demo = .perch }
                        }
                    }
                } label: {
                    Label("预览 · " + (topPreview?.name ?? prefs.demo.name),systemImage:"play.circle")
                }.menuStyle(.borderlessButton).fixedSize()
                if prefs.tab == 2 || prefs.tab == 3 {
                    Button {
                        if let scene = topPreview {
                            prefs.topPreview = topShuffle.next(after:scene,in:TopScenario.activities)
                        } else {
                            prefs.demo = desktopShuffle.next(after:prefs.demo,in:Demo.activities)
                        }
                    } label: {
                        Label("换一个",systemImage:"shuffle")
                            .font(.system(size:11,weight:.medium))
                    }.buttonStyle(.borderless).help("随机预览另一个动作")
                }
                if prefs.demo == .keyboard {
                    PracticeButton(practice:practice)
                        .frame(width:102,height:24)
                        .help("只在此按钮获得焦点时试按 A–Z 等键，按 Esc 退出。试按不会开启跨应用跟打。")
                } else if let kind = topPreview?.pastime ?? prefs.demo.pastime {
                    let title = prefs.playsOnTop && kind.topScene == nil ? "仅桌面可用" :
                        prefs.playsOnTop ? "在顶部播放" : "在桌面播放"
                    Button(title) { prefs.perform?(kind) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(!prefs.canPlay(kind))
                        .help(prefs.canPlay(kind) ? "让猫咪在当前位置做这个动作" : "请检查陪伴状态、活动区域与动作开关")
                } else if let scene = topPreview {
                    Button(prefs.playsOnTop ? "在顶部播放" : "去顶部播放") { prefs.visitTop?(scene) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(prefs.paused || prefs.options.top.scope == .desktopOnly || !prefs.options.top.allows(scene))
                }
            }.font(.system(size:12,weight:.medium)).foregroundStyle(ink).frame(height:25)
        }
    }
    private func actionGroup(_ name: String, _ scenes: [TopScenario]) -> some View {
        Section(name) {
            ForEach(scenes,id:\.rawValue) { scene in
                if topPreview != nil {
                    Button(scene.name) { prefs.topPreview = scene }
                } else if let item = scene.desktopDemo {
                    Button(item.name) { prefs.demo = item }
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
    @ViewBuilder private var appearance: some View {
        VStack(spacing:8) {
            header("选择猫咪",prefs.options.activeCustomCat?.pattern.name ?? prefs.options.coat.description)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:5),spacing:10) {
                ForEach(Coat.allCases,id:\.rawValue) { item in
                    let chosen = prefs.options.customCatID == nil && prefs.options.coat == item
                    Button { prefs.options.select(item) } label: {
                        VStack(spacing:4) {
                            if let image=CatPortrait.image(item) {
                                Image(nsImage:image).resizable().interpolation(.high)
                                    .frame(width:39,height:39).clipShape(Circle())
                                    .padding(3).overlay(Circle().stroke(chosen ? teal : .clear,lineWidth:2))
                            }
                            Text(prefs.names[item]).font(.system(size:11.5,weight:chosen ? .semibold : .regular))
                                .lineLimit(1).minimumScaleFactor(0.85)
                        }.frame(width:62).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(item.description).accessibilityLabel(prefs.names[item])
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
        CustomCatRow(store:prefs.customCats,selection:$prefs.options)
        HStack {
            Text("性格").fontWeight(.semibold)
            Spacer()
            if let cat = prefs.options.activeCustomCat {
                Button("在工坊调整性格") {
                    prefs.customCats.presentStudio(draft:cat)
                    if let studio = prefs.customCats.studio, studio.draft.cat.id == cat.id {
                        studio.draft.tab = 1
                    }
                }.controlSize(.small)
            } else {
                Picker("性格",selection:$prefs.options.nature) {
                    ForEach(Temperament.allCases,id:\.rawValue) { value in
                        Text(value.name + (value == prefs.options.coat.traits.nature ? " · 默认" : "")).tag(value)
                    }
                }.labelsHidden().frame(width:123)
            }
            Toggle("奶白描边",isOn:$prefs.options.outline).toggleStyle(.switch).controlSize(.small)
        }
        VStack(spacing:6) {
            header("大小","\(Int(prefs.options.size)) pt")
            Slider(value:$prefs.options.size,in:56...184,step:2).accessibilityLabel("猫咪大小")
        }
        VStack(spacing:10) {
            header("光标样式")
            Picker("光标样式",selection:$prefs.options.cursor) {
                Label("系统",systemImage:"cursorarrow").tag(0)
                Label("圆环",systemImage:"circle").tag(1)
                Label("爪印",systemImage:"pawprint.fill").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
        }
        VStack(alignment:.leading,spacing:4) {
            Toggle("在程序坞显示图标",isOn:$prefs.options.showDockIcon)
                .toggleStyle(.switch).controlSize(.small)
            Text("开启后可在程序坞和强制退出列表中看到蜜柑")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private var companionship: some View {
        let habits = prefs.options.habits
        VStack(alignment:.leading,spacing:10) {
            header("陪伴模式")
            Picker("陪伴模式",selection:$prefs.options.habits.mode) {
                ForEach(Company.allCases,id:\.rawValue) { mode in
                    Text(mode.name).tag(mode)
                }
            }.pickerStyle(.segmented).labelsHidden()
            Text(habits.mode.help).font(.system(size:12)).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            if habits.mode == .follow {
                Toggle("空闲时自己玩",isOn:$prefs.options.habits.independent)
            }
            Divider()
            Toggle(habits.mode == .quiet ? "打字时让路" : "打字时让路或跟打",isOn:$prefs.options.habits.typing)
                .disabled(habits.mode == .follow && !habits.independent)
            Picker("键盘气泡",selection:$prefs.options.habits.bubbles) {
                ForEach(Bubbles.allCases,id:\.rawValue) { value in
                    Text(value.name).tag(value)
                }
            }.pickerStyle(.segmented).labelsHidden().disabled(!habits.canType)
            if habits.bubbles == .letters && habits.canType {
                Text("多行编辑区按实体键显示 A–Z，拼音也可以。空格冒爱心，识别到密码框会捂眼。共享屏幕或输入敏感信息前请关闭。")
                    .font(.system(size:11.5)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if accessible {
                    Text("上次检测 · "+prefs.letterState.rawValue).font(.caption).foregroundStyle(teal)
                } else {
                    Button("在辅助功能中授权…") {
                        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
                        accessible = AXIsProcessTrustedWithOptions(options)
                    }.controlSize(.small)
                }
            } else {
                Text(habits.canType ? "只跟随节奏。识别到密码框时会捂眼。可从爪印菜单选择「下次一起打字」。" : "跟打已关闭。")
                    .font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if prefs.demo == .puff {
                Button("试听「老吴」") { previewSounds.play(.yowl,prefs.options.volume) }
            }
        }.toggleStyle(.switch).controlSize(.small)
    }
    private var topPlayground: some View {
        VStack(alignment:.leading,spacing:9) {
            VStack(spacing:4) {
                header("活动模式")
                Picker("活动模式",selection:$prefs.options.top.scope) {
                    Text("仅桌面").tag(ActivityScope.desktopOnly)
                    Text("桌面+顶部").tag(ActivityScope.both)
                    Text("仅顶部").tag(ActivityScope.topOnly)
                }.pickerStyle(.segmented).labelsHidden()
            }
            VStack(spacing:4) {
                header("顶部体型")
                Picker("顶部体型",selection:$prefs.options.top.sizeMode) {
                    Text("贴合刘海").tag(TopSizeMode.fitNotch)
                    Text("舒适大号").tag(TopSizeMode.cozy)
                    Text("保持原大小").tag(TopSizeMode.keepSize)
                }.pickerStyle(.segmented).labelsHidden()
            }
            VStack(spacing:4) {
                header("靠近顶部避让")
                Picker("靠近顶部避让",selection:$prefs.options.top.avoidance) {
                    Text("反方向避让").tag(TopAvoidanceMode.dodgeOpposite)
                    Text("原地淡出").tag(TopAvoidanceMode.fade)
                    Text("关闭").tag(TopAvoidanceMode.none)
                }.pickerStyle(.segmented).labelsHidden()
            }
            Group {
                header("顶部区域")
                HStack {
                    Toggle("自由活动",isOn:$prefs.options.top.freeRoam)
                    Spacer()
                    Toggle("刘海区",isOn:$prefs.options.top.notchZone)
                    Spacer()
                    Toggle("右上角",isOn:$prefs.options.top.trayZone)
                }.toggleStyle(.checkbox)
                if !prefs.options.top.hasZone {
                    Text("请至少保留一个顶部活动区域").font(.caption).foregroundStyle(accent)
                }
                Divider()
                HStack {
                    Toggle("生活起居",isOn:$prefs.options.top.dailyLife)
                    Spacer()
                    Toggle("追逐玩耍",isOn:$prefs.options.top.chaseAndToys)
                }
                Toggle("连追躲入刘海",isOn:$prefs.options.top.hideInNotchOnChase)
                    .disabled(prefs.options.top.avoidance != .dodgeOpposite || !prefs.options.top.notchZone)
                Toggle("全屏隐藏菜单栏时暂停",isOn:$prefs.options.top.hideInFullscreen)
            }
        }.controlSize(.small).toggleStyle(.switch)
    }
    @ViewBuilder private var behavior: some View {
        VStack(spacing:10) {
            HStack {
                Text("追赶速度")
                Spacer()
                Picker("追赶速度",selection:$prefs.options.chaseSpeed) {
                    ForEach(ChaseSpeed.allCases,id:\.rawValue) { speed in Text(speed.name).tag(speed) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:245)
            }
            HStack {
                Text("步幅")
                Spacer()
                Picker("步幅",selection:$prefs.options.stepSize) {
                    ForEach(StepSize.allCases,id:\.rawValue) { stride in Text(stride.name).tag(stride) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:245)
            }
        }
        .onChange(of:prefs.options.stepSize) { _ in prefs.demo = .play }
        .onChange(of:prefs.options.chaseSpeed) { _ in prefs.demo = .play }
        VStack(spacing:6) {
            header("动作活力与摆尾","最高 \(Int(prefs.options.topSpeed.rounded())) pt/s")
            Slider(value:$prefs.options.energy,in:0...1,step:0.05).accessibilityLabel("动作活力")
        }
        HStack {
            Text("空闲多久后睡觉")
            Spacer()
            Picker("等待时间",selection:$prefs.options.sleepDelay) {
                ForEach([10,20,45,60,120,300],id:\.self) { x in
                    Text(x<60 ? "\(x) 秒" : "\(x/60) 分钟").tag(Float(x))
                }
            }.labelsHidden().frame(width:104)
        }
        HStack(spacing:23) {
            Toggle("滚轮打滚",isOn:$prefs.options.rolls)
            Toggle("晃动摔倒",isOn:$prefs.options.stumbles)
        }.toggleStyle(.switch).controlSize(.small)
        Divider()
        VStack(spacing:12) {
            HStack {
                Toggle("互动音效",isOn:$prefs.options.sounds).toggleStyle(.switch).controlSize(.small)
                Spacer()
                Button("试听") { previewSounds.play(.wake,prefs.options.volume) }
            }
            HStack {
                Image(systemName:"speaker.fill")
                Slider(value:$prefs.options.volume,in:0...1).accessibilityLabel("音量")
                Image(systemName:"speaker.wave.3.fill")
            }.foregroundStyle(.secondary)
        }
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
                Text("我的自定义猫咪").font(.system(size:13,weight:.semibold))
                Spacer()
                Button { store.presentStudio(draft:CustomCatRecipe()) } label: {
                    Label("捏一只新猫",systemImage:"plus")
                }.controlSize(.small).disabled(store.cats.count >= CustomCatStore.limit)
            }
            if store.cats.isEmpty {
                Text("从花色灵感、猫咪照片或分享码开始。")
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
                                    Button("编辑") { store.presentStudio(draft:cat) }
                                    Button("删除",role:.destructive) { removing = cat }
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
            Button("取消",role:.cancel) {}
            Button("删除",role:.destructive) {
                do { try store.delete(cat.id) }
                catch { self.error = error.localizedDescription }
            }
        } message: { _ in Text("将从这台 Mac 移除配方。可先在工坊复制分享码留存。") }
    }
}
