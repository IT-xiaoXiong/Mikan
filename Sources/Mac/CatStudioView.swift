import AppKit
import SwiftUI
import UniformTypeIdentifiers

// 预览和粘贴导入只修改窗口草稿，保存时才替换当前档案。
final class CatStudioDraft: ObservableObject {
    @Published var cat: CustomCatRecipe
    @Published var demo = Demo.play
    @Published var tab = 0
    @Published var message = ""
    @Published var failed = false
    @Published var dropping = false
    @Published var sampling = false
    private var photoRequest = 0
    @Published var reply = ""

    init(_ cat: CustomCatRecipe) { self.cat = cat }

    func apply(_ incoming: CustomCatRecipe) {
        photoRequest += 1
        sampling = false
        var replacement = incoming
        replacement.id = cat.id
        cat = replacement
    }

    func sample(_ photo: CustomCatStore.Photo) {
        // 首次分离主体比普通取色慢，连续换图时只应用最后一张。
        photoRequest += 1
        let request = photoRequest
        sampling = true
        report("")
        DispatchQueue.global(qos:.userInitiated).async {
            let result = Result { try CustomCatStore.extractPalette(from:photo) }
            DispatchQueue.main.async {
                guard request == self.photoRequest else { return }
                self.sampling = false
                switch result {
                case .success(let coat):
                    coat.apply(to:&self.cat)
                    self.report("照片估计为\(coat.pattern.name)，主毛色 \(coat.fur.hex)，可手动微调。")
                case .failure(let error): self.report(error.localizedDescription,failed:true)
                }
            }
        }
    }

    func report(_ text: String, failed: Bool = false) {
        message = text
        self.failed = failed
    }
}

@MainActor final class CatStudioController: NSWindowController, NSWindowDelegate {
    let draft: CatStudioDraft
    let original: CustomCatRecipe
    private weak var store: CustomCatStore?

    init(store: CustomCatStore, recipe: CustomCatRecipe) {
        original = recipe
        draft = CatStudioDraft(recipe)
        self.store = store
        let window = CatStudioWindow(contentRect:NSRect(origin:.zero,size:CatStudioView.size),
                              styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        super.init(window:window)
        window.title = "捏猫工坊"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        let host = CatStudioHost(rootView:CatStudioView(store:store,draft:draft) { [weak window] in window?.close() })
        host.sizingOptions = []
        host.registerForDraggedTypes(CatStudioHost.imageTypes)
        window.contentView = host
        window.delegate = self
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("工坊窗口由代码创建") }

    func windowWillClose(_ notification: Notification) { store?.studio = nil }
}

extension CustomCatStore {
    @MainActor func presentStudio(draft: CustomCatRecipe) {
        if let current = studio, current.original.id != draft.id {
            if current.draft.cat != current.original {
                let confirm = NSAlert()
                confirm.messageText = "舍弃当前草稿并打开另一只猫？"
                confirm.addButton(withTitle:"继续编辑")
                confirm.addButton(withTitle:"舍弃草稿")
                guard confirm.runModal() == .alertSecondButtonReturn else { return }
            }
            current.close()
        }
        if studio == nil { studio = CatStudioController(store:self,recipe:draft) }
        #if MIKAN_QA
        studio?.window?.orderFrontRegardless()
        #else
        NSApp.activate(ignoringOtherApps:true)
        studio?.showWindow(nil)
        #endif
    }
}

private extension RGBColor {
    var color: Color { Color(.sRGB,red:Double(r),green:Double(g),blue:Double(b)) }
}

struct CatStudioView: View {
    static let size = NSSize(width:808,height:558)
    private static let inspirations = [
        CustomCatRecipe(name:"三花"),
        CustomCatRecipe(name:"奶牛猫",pattern:.bicolor,fur:RGBColor(0xFFF8EB),pat1:RGBColor(0x34333C),eye:RGBColor(0xDFBD56)),
        CustomCatRecipe(name:"暹罗",pattern:.colorpoint,fur:RGBColor(0xF2DABB),pat1:RGBColor(0x62443D),eye:RGBColor(0x82C7E4),socks:false),
        CustomCatRecipe(name:"蓝眼布偶",pattern:.colorpoint,fur:RGBColor(0xFFF6EE),pat1:RGBColor(0x958786),eye:RGBColor(0x66B6E5),longHair:true),
        CustomCatRecipe(name:"金渐层",pattern:.shaded,fur:RGBColor(0xFFF0CF),pat1:RGBColor(0xD0873C),eye:RGBColor(0x7DB89A),longHair:true)
    ]
    @State private var practice = KeyboardPractice()
    let store: CustomCatStore
    @ObservedObject var draft: CatStudioDraft
    let close: () -> Void

    private var previewOptions: Options {
        var o = Options()
        o.activeCustomCat = draft.cat
        return o
    }

    var body: some View {
        HStack(spacing:0) {
            preview
            VStack(alignment:.leading,spacing:18) {
                Picker("编辑内容",selection:$draft.tab) {
                    Text("外观").tag(0)
                    Text("性格").tag(1)
                    Text("AI 照片与分享").tag(2)
                }.pickerStyle(.segmented).labelsHidden()
                if draft.tab == 0 { appearance }
                else if draft.tab == 1 { personality }
                else { sharing }
                Spacer(minLength:0)
                Text(draft.message).font(.callout).lineLimit(2)
                    .foregroundStyle(draft.failed ? Color.red : Color.secondary)
                Divider()
                HStack {
                    Spacer()
                    Button("取消",action:close).keyboardShortcut(.cancelAction)
                    Button("保存并换上这只猫") {
                        do { try store.save(draft.cat); close() }
                        catch { draft.report(error.localizedDescription,failed:true) }
                    }.keyboardShortcut(draft.tab == 2 ? nil : .defaultAction).buttonStyle(.borderedProminent)
                        .disabled(draft.sampling)
                }
            }.padding(.horizontal,26).padding(.top,40).padding(.bottom,22)
        }
        .frame(width:Self.size.width,height:Self.size.height)
        .background(Color(nsColor:.windowBackgroundColor)).tint(teal).ignoresSafeArea()
        .overlay { if draft.dropping { RoundedRectangle(cornerRadius:16).stroke(teal,lineWidth:4).allowsHitTesting(false) } }
    }

    private var preview: some View {
        VStack(spacing:0) {
            Label("捏猫工坊",systemImage:"pawprint.fill").font(.system(size:22,weight:.heavy,design:.rounded))
                .foregroundStyle(ink).padding(.top,43)
            ZStack {
                Circle().fill(.white.opacity(0.36)).frame(width:248,height:248)
                PreviewPet(renderer:store.renderer,options:previewOptions,demo:draft.demo,practice:practice)
                    .id(draft.demo.topScene != nil).frame(width:314,height:314)
            }
            HStack(spacing:3) {
                ForEach([Demo.play,.nap,.topPeek,.topButterfly],id:\.rawValue) { demo in
                    Button { draft.demo = demo } label: {
                        Text(demo.name).font(.system(size:13,weight:draft.demo == demo ? .semibold : .regular))
                            .frame(width:58,height:28).foregroundStyle(ink)
                            .background(draft.demo == demo ? .white : .clear,in:Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(4).background(.white.opacity(0.46),in:Capsule())
            Spacer()
            Text("一键灵感").font(.headline).foregroundStyle(ink).padding(.bottom,12)
            HStack(spacing:3) {
                ForEach(Self.inspirations) { style in
                    Button {
                        var cat = style
                        cat.name = draft.cat.name
                        cat.personality = draft.cat.personality
                        cat.hat = draft.cat.hat
                        cat.neck = draft.cat.neck
                        draft.apply(cat)
                        draft.report("")
                    } label: {
                        VStack(spacing:6) {
                            HStack(spacing:0) {
                                style.fur.color
                                style.pat1.color
                                if style.pattern == .calico { style.pat2.color }
                                else { style.eye.color }
                            }.frame(width:36,height:24).clipShape(Capsule())
                                .overlay(Capsule().stroke(.white,lineWidth:2))
                            Text(style.name).font(.system(size:12)).foregroundStyle(ink)
                        }.frame(width:60).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.bottom,33)
        }.frame(width:346)
            .background(LinearGradient(colors:[Color(red:1,green:0.965,blue:0.865),Color(red:1,green:0.85,blue:0.72)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing))
    }

    private func swatch(_ label: String, _ rgb: Binding<RGBColor>) -> some View {
        let selected = Binding<Color>(get:{ rgb.wrappedValue.color },set:{ color in
            guard let s = NSColor(color).usingColorSpace(.sRGB) else { return }
            rgb.wrappedValue = RGBColor(r:Float(s.redComponent),g:Float(s.greenComponent),b:Float(s.blueComponent))
        })
        return VStack(spacing:6) {
            Text(label).font(.callout)
            ColorPicker(label,selection:selected,supportsOpacity:false).labelsHidden()
            Text(rgb.wrappedValue.hex).font(.system(size:10,design:.monospaced)).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity)
    }

    private var appearance: some View {
        VStack(alignment:.leading,spacing:17) {
            HStack(spacing:12) {
                Text("名字").font(.headline)
                TextField("1–8 字昵称",text:$draft.cat.name).textFieldStyle(.roundedBorder)
                Text("\(draft.cat.name.count) / 8").font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment:.leading,spacing:6) {
                Text("毛色花纹").font(.headline)
                Picker("花纹",selection:$draft.cat.pattern) {
                    ForEach(CatPattern.allCases,id:\.self) { Text($0.name).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
            }
            HStack {
                swatch("主毛色",$draft.cat.fur)
                swatch("斑纹 1",$draft.cat.pat1)
                swatch("斑纹 2",$draft.cat.pat2)
                swatch("瞳色",$draft.cat.eye)
            }.padding(.vertical,12).background(.quaternary.opacity(0.5),in:RoundedRectangle(cornerRadius:12))
            HStack {
                Toggle("长毛蓬松",isOn:$draft.cat.longHair)
                Spacer()
                Toggle("白手套和白下巴",isOn:$draft.cat.socks)
            }.toggleStyle(.switch).controlSize(.small)
            Divider()
            Picker("头饰",selection:$draft.cat.hat) {
                ForEach(CatHat.allCases,id:\.self) { Text($0.name).tag($0) }
            }.pickerStyle(.segmented)
            Picker("颈饰",selection:$draft.cat.neck) {
                ForEach(CatNeck.allCases,id:\.self) { Text($0.name).tag($0) }
            }.pickerStyle(.segmented)
        }
    }

    private var personality: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("一键性格").font(.headline)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:10) {
                ForEach(PersonalityPreset.allCases,id:\.rawValue) { preset in
                    let selected = preset.personality == draft.cat.personality
                    Button { draft.cat.personality = preset.personality } label: {
                        Text(preset.rawValue).font(.system(size:12,weight:.medium)).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth:.infinity,minHeight:30).foregroundStyle(selected ? .white : Color.primary)
                            .background(selected ? teal : Color.secondary.opacity(0.10),in:Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Divider()
            TraitSlider(label:"干饭欲",value:$draft.cat.personality.appetite)
            TraitSlider(label:"爱玩度",value:$draft.cat.personality.playfulness)
            TraitSlider(label:"懒度",value:$draft.cat.personality.laziness)
            TraitSlider(label:"粘人度",value:$draft.cat.personality.affection)
            TraitSlider(label:"社恐度",value:$draft.cat.personality.shyness)
            Text("保存后，性格会影响桌面互动和顶部乐园的日常活动。").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func copy(_ text: String, message: String) {
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(text,forType:.string) { draft.report(message) }
        else { draft.report("无法写入剪贴板，请重试。",failed:true) }
    }

    private var sharing: some View {
        VStack(alignment:.leading,spacing:12) {
            Button("📷 复制 AI 识图提示词") {
                copy(CustomCatRecipe.aiPromptTemplate,message:"已复制提示词，可与照片一起发给你选择的 AI。")
            }
            Text("1. 复制提示词。  2. 自行将照片和提示词发给 AI。\n3. 粘贴完整回复，解析后在左侧预览。")
                .font(.callout).foregroundStyle(.secondary).lineSpacing(3)
            Button {
                guard let window = store.studio?.window else { return }
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.image]
                panel.prompt = "识别毛色"
                panel.beginSheetModal(for:window) { response in
                    if response == .OK, let url = panel.url { draft.sample(.file(url)) }
                }
            } label: {
                VStack(spacing:4) {
                    Label("拖入图片或点击选择照片",systemImage:"photo.on.rectangle.angled").font(.headline)
                    Text(draft.sampling ? "正在本机分析毛色与花纹…" : "本机估计花纹、毛色和白袜，照片不会上传").font(.caption)
                }
                .frame(maxWidth:.infinity,minHeight:58).foregroundStyle(teal)
                .background(teal.opacity(draft.dropping ? 0.16 : 0.06),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(teal.opacity(0.55),style:StrokeStyle(lineWidth:1,dash:[5,4])))
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack(spacing:10) {
                Text("当前花纹").font(.callout)
                Picker("当前花纹",selection:$draft.cat.pattern) {
                    ForEach(CatPattern.allCases,id:\.self) { Text($0.name).tag($0) }
                }.labelsHidden().frame(width:114)
                Spacer()
                let colors = [draft.cat.fur,draft.cat.pat1,draft.cat.pat2]
                ForEach(colors.indices,id:\.self) { i in
                    Circle().fill(colors[i].color).frame(width:20,height:20)
                        .overlay(Circle().stroke(.secondary.opacity(0.35))).help(colors[i].hex)
                }
            }
            HStack {
                Text("AI 回复或 MIKAN1- 分享码").font(.headline)
                Spacer()
                Button("粘贴") {
                    if let value = NSPasteboard.general.string(forType:.string), !value.isEmpty {
                        draft.reply = value
                        draft.report("")
                    } else { draft.report("剪贴板中没有文字，请先复制回复或分享码。",failed:true) }
                }.controlSize(.small)
            }
            RecipeEditor(text:$draft.reply)
                .frame(height:88)
                .clipShape(RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).stroke(.secondary.opacity(0.3)).allowsHitTesting(false))
            HStack {
                Button("解析导入") {
                    do {
                        draft.apply(try store.importDraft(from:draft.reply))
                        draft.report("已导入「\(draft.cat.name)」的草稿，保存后才会切换。")
                    } catch { draft.report(error.localizedDescription,failed:true) }
                }.disabled(draft.reply.isEmpty)
                Spacer()
                Button("🔗 复制分享码") {
                    do { copy(try RecipeShareCode.encode(draft.cat),message:"已复制离线分享码，包含名字、外观与性格。") }
                    catch { draft.report(error.localizedDescription,failed:true) }
                }
            }
        }
    }
}

// 拖动时只刷新当前行。松手后按 1% 精度写回，避免每个鼠标事件都更新整只猫和预览。
private struct TraitSlider: View {
    let label: String
    @Binding var value: Float
    @State private var tracking: Float?

    private func commit(_ position: Float) {
        let rounded = (position*100).rounded()/100
        if value != rounded { value = rounded }
    }

    var body: some View {
        let position = Binding<Float>(get:{ tracking ?? value },set:{ next in
            if tracking != nil { tracking = next }
            else { commit(next) } // 键盘及辅助功能可直接改值
        })
        HStack(spacing:12) {
            Text(label).frame(width:44,alignment:.leading)
            Slider(value:position,in:0...1) { editing in
                if editing { tracking = value }
                else if let final = tracking {
                    commit(final)
                    tracking = nil
                }
            }.accessibilityLabel(label)
            Text("\(Int(((tracking ?? value)*100).rounded()))%")
                .monospacedDigit().frame(width:44,alignment:.trailing)
        }
    }
}
