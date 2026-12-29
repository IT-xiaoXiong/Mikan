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
    static let height: CGFloat = 540
    @ObservedObject var prefs: Preferences
    let renderer: Renderer
    private let previewSounds = Foley()
    @State private var editingName = false
    @State private var draftName = ""
    @State private var accessible = AXIsProcessTrusted()

    var body: some View {
        HStack(spacing:0) {
            portrait
            VStack(alignment:.leading,spacing:prefs.tab == 0 || prefs.tab == 3 ? 11 : 20) {
                Picker("偏好设置",selection:$prefs.tab) {
                    Text("外观").tag(0)
                    Text("动作与声音").tag(1)
                    Text("小心思").tag(2)
                    Text("顶部乐园").tag(3)
                }.pickerStyle(.segmented).labelsHidden()
                if prefs.tab==0 { appearance }
                else if prefs.tab==1 { behavior }
                else if prefs.tab==2 { companionship }
                else { topPlayground }
                Spacer(minLength:0)
                Divider()
                HStack {
                    Image(systemName:"cursorarrow.motionlines").foregroundStyle(.secondary)
                    Text("鼠标可穿透猫咪，照常点击下方窗口。")
                        .font(.system(size:11.5)).foregroundStyle(.secondary)
                    Spacer(minLength:4)
                    Button("退出蜜柑") { NSApp.terminate(nil) }
                        .buttonStyle(.borderless).controlSize(.small)
                }
            }
            .padding(.horizontal,28).padding(.top,36).padding(.bottom,22)
            .frame(width:366,height:Self.height)
            .background(Color(nsColor:.windowBackgroundColor))
        }
        .frame(width:636,height:Self.height)
        .tint(teal)
        .onChange(of:prefs.tab) { tab in
            if tab == 2 { prefs.demo = .keyboard; accessible = AXIsProcessTrusted() }
            else if tab == 3 { prefs.demo = .topPeek }
            else if prefs.demo.pastime != nil || prefs.demo.topScene != nil { prefs.demo = .play }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            accessible = AXIsProcessTrusted()
        }
        .ignoresSafeArea()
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
            }.offset(y:-184)
            PreviewPet(renderer:renderer,options:prefs.options,demo:prefs.demo)
                .id(prefs.demo.topScene != nil)
                .frame(width:267,height:267)
                .offset(y:3)
            HStack(spacing:3) {
                ForEach(prefs.tab == 3 ? Demo.top : prefs.tab == 2 ? Demo.activities : Demo.normal,id:\.rawValue) { item in
                    Button { prefs.demo=item } label: {
                        Text(item.name)
                            .font(.system(size:12,weight:prefs.demo==item ? .bold : .medium))
                            .foregroundStyle(ink)
                            .frame(width:prefs.tab >= 2 ? 36 : 48,height:28)
                            .background(Capsule().fill(prefs.demo==item ? Color.white.opacity(0.94) : Color.clear))
                    }.buttonStyle(.plain)
                }
            }.padding(4).background(Capsule().fill(Color.white.opacity(0.41))).offset(y:182)
        }.frame(width:270,height:Self.height).clipped()
    }
    private func header(_ label: String, _ value:String="") -> some View {
        HStack {
            Text(label).font(.system(size:13,weight:.semibold))
            Spacer()
            Text(value).font(.system(size:12).monospacedDigit()).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private var appearance: some View {
        VStack(spacing:13) {
            header("选择猫咪",prefs.options.activeCustomCat?.pattern.name ?? prefs.options.coat.description)
            HStack(spacing:4) {
                ForEach(Coat.allCases,id:\.rawValue) { item in
                    let chosen = prefs.options.customCatID == nil && prefs.options.coat == item
                    Button { prefs.options.select(item) } label: {
                        VStack(spacing:4) {
                            if let image=CatPortrait.image(item) {
                                Image(nsImage:image).resizable().interpolation(.high)
                                    .frame(width:36,height:36).clipShape(Circle())
                                    .padding(3).overlay(Circle().stroke(chosen ? teal : .clear,lineWidth:2))
                            }
                            Text(prefs.names[item]).font(.system(size:11.5,weight:chosen ? .semibold : .regular))
                                .lineLimit(1).minimumScaleFactor(0.85)
                        }.frame(width:48).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(item.description).accessibilityLabel(prefs.names[item])
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
        CustomCatRow(store:prefs.customCats,selection:$prefs.options)
        VStack(spacing:8) {
            header("大小","\(Int(prefs.options.size)) pt")
            Slider(value:$prefs.options.size,in:56...184,step:2).accessibilityLabel("猫咪大小")
        }
        Toggle("奶白描边",isOn:$prefs.options.outline).toggleStyle(.switch).controlSize(.small)
            .frame(maxWidth:.infinity,alignment:.leading)
        Divider()
        VStack(spacing:10) {
            header("光标样式")
            Picker("光标样式",selection:$prefs.options.cursor) {
                Label("系统",systemImage:"cursorarrow").tag(0)
                Label("圆点",systemImage:"smallcircle.filled.circle").tag(1)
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
        VStack(alignment:.leading,spacing:10) {
            Toggle("让猫咪自己玩",isOn:$prefs.options.habits.independent)
                .accessibilityLabel("让猫咪自己玩")
            Text("打盹后偶尔会醒来逛逛、洗脸或过来蹭你。玩耍时不跟着滚轮打滚，爪印菜单可以叫回。")
                .font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Toggle("打字时让路",isOn:$prefs.options.habits.typing)
                .disabled(!prefs.options.habits.independent)
                .accessibilityLabel("打字时让路")
            Text("它会让开、打盹或跟打。点爪印菜单里的「下次一起打字」，下一轮就拿出小键盘。")
                .font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Toggle("气泡显示实际字母",isOn:$prefs.options.habits.letters)
                .disabled(!prefs.options.habits.independent || !prefs.options.habits.typing)
                .accessibilityLabel("气泡显示实际字母")
            Text("在可识别的多行编辑区，猫爪按 QWERTY 布局敲出 A–Z。共享屏幕或输入敏感信息前请关闭。")
                .font(.system(size:11.5)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if prefs.options.habits.letters && !accessible {
                Button("在辅助功能中授权…") {
                    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
                    accessible = AXIsProcessTrustedWithOptions(options)
                }.controlSize(.small)
            } else if prefs.demo == .puff {
                Button("试听「老吴」") { previewSounds.play(.yowl,prefs.options.volume) }
                    .controlSize(.small)
            } else {
                Text(prefs.options.habits.letters && accessible ? "已授权辅助功能。左侧为示例字母。" : "左侧预览用的是示例字母。")
                    .font(.caption).foregroundStyle(teal)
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
        VStack(spacing:9) {
            header("追赶速度与摆尾幅度","\(Int((prefs.options.energy*100).rounded()))%")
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
