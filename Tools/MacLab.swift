#if MIKAN_LAB
import AppKit
import SwiftUI
import Combine
import Metal

private enum LabError: Error { case render, check }

// Finder does not start in the repository. The standalone local tool
// carries its shader and writes the optional comparison beside the app.
private enum LabFiles {
    private static let app: URL? = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.bundleURL : nil
    static let shader = app?.appendingPathComponent("Contents/Resources/Mikan.metal")
        ?? URL(fileURLWithPath:"Resources/Mikan.metal")
    static let reference = (app?.deletingLastPathComponent() ?? URL(fileURLWithPath:".build"))
        .appendingPathComponent("motion-reference.json")
}

private final class LabSurface {
    let renderer: Renderer, scratch: RenderScratch, target: MTLTexture
    static let pixels = 480
    private let prop = WorldPropLayer()

    init() throws {
        let r = try Renderer(shader:LabFiles.shader)
        guard let tex = r.texture(Self.pixels,shared:true), let scratch = r.scratch() else { throw LabError.render }
        renderer = r
        target = tex
        self.scratch = scratch
    }

    func image(_ frame: LabFrame) throws -> CGImage {
        guard let cmd = renderer.encode(frame.pose,options:frame.options,span:LabFrame.span,scratch:scratch,target:target)
        else { throw LabError.render }
        cmd.commit()
        cmd.waitUntilCompleted()
        guard cmd.status == .completed else { throw cmd.error ?? LabError.render }
        let n = target.width
        var data = Data(count:n*n*4)
        data.withUnsafeMutableBytes { b in
            target.getBytes(b.baseAddress!,bytesPerRow:4*n,from:MTLRegionMake2D(0,0,n,n),mipmapLevel:0)
        }
        let format = CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little)
        if var item = frame.item, item.reveal > 0 && item.opacity > 0 {
            let unit = Float(n)/LabFrame.span
            item.position = item.position*unit + V2(repeating:Float(n)*0.5)
            item.scale *= unit
            try data.withUnsafeMutableBytes { bytes in
                guard let ctx = CGContext(data:bytes.baseAddress,width:n,height:n,bitsPerComponent:8,
                    bytesPerRow:n*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:format.rawValue)
                else { throw LabError.render }
                prop.update(item,scale:1)
                ctx.setAlpha(CGFloat(item.opacity*item.reveal))
                ctx.translateBy(x:CGFloat(item.position.x),y:CGFloat(item.position.y))
                ctx.scaleBy(x:CGFloat(item.pop),y:CGFloat(item.pop))
                ctx.translateBy(x:-prop.anchorPoint.x*prop.bounds.width,y:-prop.anchorPoint.y*prop.bounds.height)
                prop.draw(in:ctx)
            }
        }
        guard let provider = CGDataProvider(data:data as CFData),
              let img = CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:4*n,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:format,provider:provider,
                                decode:nil,shouldInterpolate:true,intent:.defaultIntent)
        else { throw LabError.render }
        return img
    }

    func check() throws {
        var track = LabTrack()
        let take = LabTake()
        var ends: [V4] = []
        for style in LabTake.styles {
            let middle = track.sample(take,style:style,at:173)
            _ = track.sample(take,style:style,at:352)
            let replay = track.sample(take,style:style,at:173)
            guard middle.points == replay.points, middle.points.allSatisfy({$0.x.isFinite && $0.y.isFinite}),
                  middle.points[70].w == 1 else { throw LabError.check }
            let img = try image(middle)
            guard let raw = img.dataProvider?.data, let bytes = CFDataGetBytePtr(raw),
                  stride(from:3,to:CFDataGetLength(raw),by:4).contains(where:{bytes[$0] > 190})
            else { throw LabError.render }
            ends.append(middle.points[32])
        }
        guard ends[0] != ends[1], ends[1] != ends[2] else { throw LabError.check }
        print("PASS Metal lab, tip positions at frame 173",ends)
        var box = take
        box.action = .box
        let sample = track.sample(box,style:.long,at:210)
        guard let item = sample.item, item.kind == .box, item.reveal > 0.9 else { throw LabError.check }
        let plain = LabFrame(pose:sample.pose,options:sample.options,points:sample.points,item:nil)
        guard let withItem = try image(sample).dataProvider?.data,
              let withoutItem = try image(plain).dataProvider?.data, !CFEqual(withItem,withoutItem)
        else { throw LabError.check }
        print("PASS Metal lab, independent box in the same camera")
    }
}

private struct LabTile {
    var image: CGImage
    var frame: LabFrame
}

private final class LabPlayer: ObservableObject {
    @Published var take = LabTake() {
        didSet {
            if take.action != oldValue.action { index = 0; fraction = 0 }
            if take != oldValue { draw() }
        }
    }
    @Published var index = 0
    @Published var playing = true
    @Published var loop = true
    @Published var skeleton = true
    @Published var contacts = true
    @Published var mass = true
    @Published var trail = true
    @Published var reference = false
    @Published var speed = 1.0
    @Published var focus = -1 { didSet { draw() } }
    @Published var status = ""
    @Published var tiles: [Int:LabTile] = [:]
    private(set) var guide: [[V4]] = []
    private let output = LabFiles.reference
    private struct Reference: Codable {
        let caption: String
        let points: [[V4]]
    }
    private var tracks = [LabTrack(),LabTrack(),LabTrack()]
    private let gpu: LabSurface
    private var last = ProcessInfo.processInfo.systemUptime
    private var fraction = 0.0
    var slots: [Int] { focus < 0 ? [0,1,2] : [focus] }

    init(_ gpu: LabSurface) {
        self.gpu = gpu
        if let data = try? Data(contentsOf:output), data.count < 65536,
           let ref = try? JSONDecoder().decode(Reference.self,from:data),
           ref.points.count == 3, ref.points.allSatisfy({$0.count == LabFrame.count}) {
            guide = ref.points
            status = ref.caption
        }
        draw()
    }
    func pin() {
        playing = false
        let name = "\(take.action.name) · \(take.coat.name) · \(take.nature.name) · #\(index) · \(take.seed)"
        let points = (0..<3).map { tracks[$0].sample(take,style:LabTake.styles[$0],at:index).points }
        do {
            try JSONEncoder().encode(Reference(caption:name,points:points)).write(to:output,options:.atomic)
            guide = points
            status = name
            reference = true
        } catch { status = error.localizedDescription }
    }
    func draw() {
        index = min(take.last,max(0,index))
        var next: [Int:LabTile] = [:]
        do {
            for slot in slots {
                let frame = tracks[slot].sample(take,style:LabTake.styles[slot],at:index)
                next[slot] = LabTile(image:try gpu.image(frame),frame:frame)
            }
            tiles = next
        } catch {
            playing = false
            status = error.localizedDescription
        }
    }
    func seek(_ i: Int) {
        playing = false
        fraction = 0
        index = i
        draw()
    }
    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        defer { last = now }
        guard playing else { return }
        fraction += min(0.10,now-last)*60*speed
        let step = Int(fraction)
        guard step > 0 else { return }
        fraction -= Double(step)
        index += step
        if index > take.last {
            if loop { index %= take.last+1 } else { index = take.last; playing = false }
        }
        draw()
    }
}

private struct LabView: View {
    @ObservedObject var player: LabPlayer
    private let beat = Timer.publish(every:1/60,on:.main,in:.common).autoconnect()

    func tile(_ t: LabTile, _ slot: Int) -> some View {
        let joints = t.frame.points
        return VStack {
            Text(LabTake.styles[slot].name).font(.headline)
            ZStack {
                RoundedRectangle(cornerRadius:14).fill(Color(red:0.09,green:0.125,blue:0.16))
                Image(decorative:t.image,scale:1).resizable()
                Canvas { context, size in
                    func pt(_ p: V4) -> CGPoint {
                        CGPoint(x:size.width*CGFloat(0.5+p.x/LabFrame.span),y:size.height*CGFloat(0.5-p.y/LabFrame.span))
                    }
                    func lines(_ data: [V4], _ indices: [Int], _ color: Color, _ width: CGFloat = 1.55) {
                        var path = Path()
                        for (i,j) in indices.enumerated() {
                            if i == 0 { path.move(to:pt(data[j])) } else { path.addLine(to:pt(data[j])) }
                        }
                        context.stroke(path,with:.color(color),lineWidth:width)
                    }
                    func dot(_ i: Int, _ r: CGFloat, _ color: Color) {
                        let p = pt(joints[i])
                        let rect = CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r)
                        context.fill(Path(ellipseIn:rect),with:.color(color))
                        context.stroke(Path(ellipseIn:rect),with:.color(.black.opacity(0.5)),lineWidth:1)
                    }
                    func rig(_ data: [V4], _ color: Color) {
                        for first in [0,4,8,12,16] { lines(data,Array(first...first+3),color) }
                        lines(data,Array(20...32),color)
                    }
                    if player.take.fixed && player.skeleton {
                        let d = size.width*CGFloat(canvasSpan/LabFrame.span)
                        let frame = CGRect(x:(size.width-d)*0.5,y:(size.height-d)*0.5,width:d,height:d)
                        context.stroke(Path(frame),with:.color(.white.opacity(0.24)),style:StrokeStyle(lineWidth:1,dash:[4,4]))
                    }
                    if player.reference && !player.guide.isEmpty { rig(player.guide[slot],.pink.opacity(0.85)) }
                    if player.skeleton {
                        rig(joints,.cyan)
                        for i in 0..<20 { dot(i,2.15,.white) }
                    }
                    if player.contacts {
                        for i in [7,11,15,19] { dot(i,4.9,joints[i].w > 0 ? .green : .orange) }
                    }
                    if player.mass {
                        lines(joints,[33,34],.yellow)
                        dot(33,5.4,.yellow)
                        dot(34,2.7,.yellow)
                    }
                    if player.trail {
                        lines(joints,(LabFrame.trailIndex..<joints.count).filter { joints[$0].w > 0 },.mint,2)
                        dot(32,3.6,.mint)
                    }
                }
            }.aspectRatio(1,contentMode:.fit)
            Text("支撑 \(t.frame.contactCount)/4   ·   尾尖 \(String(format:"%+.2f  %+.2f",joints[32].x,joints[32].y))")
                .monospacedDigit().foregroundStyle(.secondary)
        }
    }
    var body: some View {
        VStack(spacing:16) {
            HStack {
                Text("Mikan  /  动作调试台").font(.title2.bold())
                Spacer()
                Picker("动作",selection:$player.take.action) {
                    ForEach(LabTake.actions,id:\.rawValue) { Text($0.name).tag($0) }
                }.frame(width:160)
                Picker("猫咪",selection:$player.take.coat) {
                    ForEach(Coat.allCases,id:\.rawValue) { Text($0.name).tag($0) }
                }.frame(width:144)
                Picker("性格",selection:$player.take.nature) {
                    ForEach(Temperament.allCases,id:\.rawValue) { Text($0.name).tag($0) }
                }.frame(width:136)
                Text("种子")
                TextField("0–9999",value:Binding(get:{player.take.seed},set:{
                    player.take.seed = min(9999,max(0,$0))
                }),format:.number.grouping(.never))
                    .monospacedDigit().frame(width:55).accessibilityLabel("种子")
                Stepper("种子",value:$player.take.seed,in:0...9999).labelsHidden()
            }
            HStack {
                Picker("镜头",selection:$player.focus) {
                    Text("三尾同看").tag(-1)
                    ForEach(0..<3,id:\.self) { Text(LabTake.styles[$0].name).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width:290)
                Spacer()
                Toggle("固定镜头",isOn:$player.take.fixed).help("打开骨架时，虚线表示桌宠画布的边界")
                Toggle("骨架",isOn:$player.skeleton)
                Toggle("落爪",isOn:$player.contacts)
                Toggle("估算重心",isOn:$player.mass)
                Toggle("尾迹",isOn:$player.trail)
            }
            HStack(spacing:14) {
                ForEach(player.slots,id:\.self) { i in
                    if let t = player.tiles[i] { tile(t,i) }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack {
                Button("保存参考帧") { player.pin() }
                Toggle("粉色对照",isOn:$player.reference).disabled(player.guide.isEmpty)
                Text(player.status).lineLimit(1).foregroundStyle(.secondary)
                Spacer()
                Text("绿 · 着地     橙 · 离地     黄 · 重心     薄荷 · 尾迹").font(.caption)
            }
            Divider()
            HStack {
                Button("上一帧") { player.seek(player.index-1) }.keyboardShortcut(.leftArrow,modifiers:[])
                Button(player.playing ? "暂停" : "播放") {
                    if player.index == player.take.last { player.seek(0) }
                    player.playing.toggle()
                }.keyboardShortcut(.space,modifiers:[])
                Button("下一帧") { player.seek(player.index+1) }.keyboardShortcut(.rightArrow,modifiers:[])
                Slider(value:Binding(get:{Double(player.index)},set:{player.seek(Int($0.rounded()))}),
                       in:0...Double(player.take.last),step:1)
                Text(String(format:"%05d    %06.2f s",player.index,Double(player.index)/60)).monospacedDigit()
                Picker("速度",selection:$player.speed) {
                    ForEach([0.25,0.5,1,2],id:\.self) { Text(String(format:"%g×",$0)).tag($0) }
                }.labelsHidden().frame(width:84)
                Toggle("循环",isOn:$player.loop)
            }
        }.padding(22).frame(minWidth:930,minHeight:570).onReceive(beat) { _ in player.tick() }
    }
}

@main
private final class MacLab: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    static func main() throws {
        let surface = try LabSurface()
        if CommandLine.arguments.contains("--check") { try surface.check(); return }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let actions = NSMenu()
        let appItem = NSMenuItem(), editItem = NSMenuItem()
        actions.addItem(appItem)
        actions.addItem(editItem)
        let main = NSMenu(title:"Mikan")
        main.addItem(withTitle:"退出动作调试台",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        appItem.submenu = main
        let edit = NSMenu(title:"编辑")
        edit.addItem(withTitle:"剪切",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"复制",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"粘贴",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"全选",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        editItem.submenu = edit
        app.mainMenu = actions
        let delegate = MacLab()
        app.delegate = delegate
        let view = LabView(player:LabPlayer(surface))
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:1140,height:682),
                              styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        delegate.window = window
        window.title = "Mikan Motion Lab"
        window.contentView = NSHostingView(rootView:view)
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps:true)
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif
