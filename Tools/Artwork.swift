import AppKit
import CoreText
import Metal

// Native off-screen exporter. All cat pixels come from the app's own Metal renderer.
final class Canvas {
    let cg: CGContext
    let w:Int
    let h:Int
    static let rgb=CGColorSpace(name:CGColorSpace.sRGB)!
    init(_ width:Int,_ height:Int) {
        w=width; h=height
        cg=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:Self.rgb,
                     bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)!
        cg.interpolationQuality = .high
    }
    var rect:CGRect { CGRect(x:0,y:0,width:w,height:h) }
    func color(_ hex:Int,_ a:CGFloat=1) -> CGColor {
        CGColor(srgbRed:CGFloat((hex>>16)&255)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:a)
    }
    func wash(_ top:Int,_ bottom:Int) {
        let grad=CGGradient(colorsSpace:Self.rgb,colors:[color(top),color(bottom)] as CFArray,locations:[0,1])!
        cg.drawLinearGradient(grad,start:CGPoint(x:0,y:h),end:CGPoint(x:0,y:0),options:[])
    }
    func text(_ value:String, size:CGFloat, x:CGFloat,y:CGFloat, color hex:Int,
              weight:NSFont.Weight = .semibold, centered:Bool=false) {
        let font=NSFont.systemFont(ofSize:size,weight:weight)
        let string=NSAttributedString(string:value,attributes:[.font:font,.foregroundColor:NSColor(cgColor:color(hex))!])
        let line=CTLineCreateWithAttributedString(string)
        let width=CTLineGetTypographicBounds(line,nil,nil,nil)
        cg.textPosition=CGPoint(x:x-(centered ? width*0.5 : 0),y:y)
        CTLineDraw(line,cg)
    }
    func sprinkle(x:CGFloat,y:CGFloat,r:CGFloat) {
        cg.saveGState()
        cg.translateBy(x:x,y:y)
        cg.setFillColor(color(0xFFFFEA,0.97))
        cg.move(to:CGPoint(x:0,y:r))
        for _ in 0..<4 {
            cg.addQuadCurve(to:CGPoint(x:r,y:0),control:CGPoint(x:r*0.10,y:r*0.11))
            cg.rotate(by:-.pi/2)
        }
        cg.closePath()
        cg.fillPath()
        cg.restoreGState()
    }
}

func icon() throws {
    let s=try Studio(1300)
    let canvas=Canvas(1024,1024)
    let c=canvas.cg
    var p=Pose()
    p.time=0.55
    p.yaw = -0.61
    p.look=0.18
    p.sit=1
    var o=Options()
    o.outline=false
    let cat=try s.render(p,o,canvasSpan)
    let path=CGPath(roundedRect:CGRect(x:89,y:89,width:846,height:846),cornerWidth:192,cornerHeight:192,transform:nil)
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-12),blur:23,color:canvas.color(0x204A4A,0.35))
    c.setFillColor(canvas.color(0x43AA9E))
    c.addPath(path); c.fillPath()
    c.restoreGState()
    c.addPath(path); c.clip()
    canvas.wash(0x8BDFCE,0x147372)
    canvas.sprinkle(x:193,y:475,r:48)
    canvas.sprinkle(x:808,y:699,r:66)
    canvas.sprinkle(x:797,y:381,r:33)
    c.setShadow(offset:CGSize(width:0,height:-18),blur:30,color:canvas.color(0x0A393B,0.41))
    c.draw(cat,in:CGRect(x:512-624-42,y:512-624+4,width:1248,height:1248))
    c.setShadow(offset:.zero,blur:0,color:nil)
    c.addPath(path); c.setLineWidth(10); c.setStrokeColor(canvas.color(0xFFFFFF,0.3)); c.strokePath()
    let image=c.makeImage()!
    try png(image,".build/icon.png")
    try FileManager.default.createDirectory(atPath:".build/Mikan.iconset",withIntermediateDirectories:true)
    for pt in [16,32,128,256,512] {
        for scale in [1,2] {
            let small=Canvas(pt*scale,pt*scale)
            small.cg.draw(image,in:small.rect)
            let suffix=scale==2 ? "@2x" : ""
            try png(small.cg.makeImage()!,".build/Mikan.iconset/icon_\(pt)x\(pt)\(suffix).png")
        }
    }
}

func portraits() throws {
    let studio=try Studio(540)
    let strip=Canvas(1440,396)
    strip.wash(0xFFF5DF,0xFFE6CF)
    for i in 0..<4 {
        var p=Pose()
        p.time=1.32
        switch i {
        case 0: p.sit=1; p.look=0.107; p.yaw=0.6; p.tailSide = -1
        case 1: p.yaw = -1.27; p.walk=1; p.run=0.98; p.phase=0.416
        case 2: p.yaw = -0.47; p.left = 1; p.leftAge = 0.104; p.squash = 1.026
        default: p.yaw = -0.62; p.sleep=1; p.time=0.43
        }
        let img=try studio.render(p,Options(),canvasSpan)
        let side:CGFloat=474
        strip.cg.draw(img,in:CGRect(x:CGFloat(i*350+186)-side*0.5,y:176-side*0.5+(i==3 ? 35 : 0),width:side,height:side))
    }
    try png(strip.cg.makeImage()!,"docs/media/mikan.png")
}

// Small settings thumbnails are renders of the actual cats. Desktop poses
// always use the live rig and never read from this strip.
func catPicker() throws {
    let studio = try Studio(480)
    let strip = Canvas(144 * Coat.allCases.count,144)
    for coat in Coat.allCases {
        var o=Options()
        o.coatIndex=coat.rawValue
        o.outline=false
        var p=Pose()
        p.sit=1
        p.yaw=0
        p.look=coat == .ginkgo ? -0.174 : 0
        let image=try studio.render(p,o)
        let frame=CGRect(x:144 * coat.rawValue,y:0,width:144,height:144)
        let head=Rig(p,coat:coat).uniforms(o,pixels:480)[12]
        let unit:CGFloat=62
        let side=unit*CGFloat(canvasSpan)
        strip.cg.saveGState()
        strip.cg.clip(to:frame)
        strip.cg.setFillColor(strip.color(coat == .ginkgo ? 0xD8E8E1 : 0xFFF1DA))
        strip.cg.fill(frame)
        strip.cg.draw(image,in:CGRect(x:frame.midX - CGFloat(head.x)*unit-side/2,
                                     y:frame.midY - CGFloat(head.y)*unit-side/2-6,width:side,height:side))
        strip.cg.restoreGState()
    }
    try png(strip.cg.makeImage()!,"Resources/Cats.png")
}

func ginkgoStudy() throws {
    let studio=try Studio(736)
    var o=Options()
    o.coatIndex=Coat.ginkgo.rawValue
    let c=Canvas(1512,530)
    c.wash(0xEFF6EF,0xCEDFD8)
    c.text(o.coat.name,size:43,x:57,y:437,color:0x334C45,weight:.heavy)
    c.text(o.coat.englishName,size:25,x:60,y:399,color:0x668378,weight:.medium)
    c.sprinkle(x:251,y:466,r:12)
    c.sprinkle(x:150,y:271,r:15)
    c.sprinkle(x:861,y:360,r:18)
    c.sprinkle(x:1429,y:278,r:11)
    let poses: [(CGFloat,CGFloat,CGFloat)] = [(317,212,700),(712,206,658),(1187,200,664)]
    for (i,(x,y,side)) in poses.enumerated() {
        var p=Pose()
        p.time=1.04
        p.yaw = -0.43
        if i==0 { p.sit=1; p.look=0.263 }
        if i==1 { p.yaw = -0.65; p.left=1; p.leftAge=0.118; p.squash=1.026; p.look=0.26 }
        if i==2 { p.yaw = -0.67; p.sleep=1; p.sprawl=1; p.squash=0.936; p.time=0.45 }
        let cat=try studio.render(p,o)
        c.cg.draw(cat,in:CGRect(x:x-side/2,y:y-side/2,width:side,height:side))
    }
    try png(c.cg.makeImage()!,"docs/media/ginkgo.png")
}

private struct Choreography {
    var motion=Motion()
    var mouse=V2(315,212)
    var o=Options()
    let bounds=V4(0,0,768,432)
    var label="跟随"
    var pulse:Float=10
    var clicks=0
    init(_ coat: Coat) {
        o.coatIndex=coat.rawValue
        o.size=183
        o.sleepDelay=10
        for _ in 0..<15 { motion.step(1/60,mouse:mouse,bounds:bounds,options:o) }
    }
    mutating func step(_ frame:Int) {
        let t=Float(frame)/60
        pulse+=1/60
        if t<4.8 {
            label="Walk, then run    ·    追着光标走，再加速跑"
            mouse.x = 315 - 145*smooth(0.52,1.72,t) + 453*smooth(1.90,2.82,t) - 261*smooth(2.96,3.82,t) - 54*smooth(3.62,4.53,t)
            mouse.y = 212 + 64*smooth(0.68,2.15,t) - 127*smooth(3.49,4.50,t)
        }
        if frame==288 || frame==341 || frame==394 {
            clicks=(frame-288)/53
            label=["Left click    ·    左爪拍地","Right click    ·    右爪拍地","Middle click    ·    双爪扑击"][clicks]
            motion.button(clicks,down:true,at:mouse)
            motion.button(clicks,down:false,at:mouse)
            pulse=0
        }
        if frame==462 {
            label="Drag to grab    ·    拖动时双爪抓握"
            motion.button(0,down:true,at:mouse)
            pulse=0
        }
        if frame>=462 && frame<=588 {
            mouse.x = 308 + 248*smooth(7.72,9.6,t)
            mouse.y = 149 + 73*smooth(7.76,8.75,t) - 61*smooth(8.92,9.8,t)
        }
        if frame==588 { motion.button(0,down:false,at:mouse) }
        if frame==626 || frame==681 {
            label="Scroll to roll    ·    滚动时蜷身打滚"
            motion.scroll(frame==626 ? -6 : 6,enabled:true)
            pulse=0
        }
        if frame>=741 && frame<778 {
            label="Shake for a dizzy spell    ·    快速晃动，晕乎乎"
            mouse.x=457+93*cos(Float(frame-741)*0.562)
        }
        if frame>=778 && frame<842 { mouse=V2(364,158) }
        if frame==889 { label="Back on four paws    ·    重新站稳" }
        if frame==973 { label="Time for a break    ·    坐下歇一会儿" }
        if frame==1105 {
            // Skip only the quiet waiting interval. Pose transitions use real simulation time.
            let skip = o.coat == .ginkgo ? 185 : 155
            for _ in 0..<skip { motion.step(1/60,mouse:mouse,bounds:bounds,options:o) }
            label="A little nap    ·    趴下，睡个好觉"
        }
        if frame==1223 && o.coat == .ginkgo { label="One paw in the air    ·    翻个身，露出小肉垫" }
        if frame>=1347 {
            label="Wake up and stretch    ·    醒来伸个懒腰"
            mouse.x=364+153*smooth(22.45,23.73,t)
            mouse.y=158-15*smooth(22.45,23.73,t)
        }
        motion.step(1/60,mouse:mouse,bounds:bounds,options:o)
    }
}

func film(_ coat: Coat = .apricot) throws {
    let s=try Studio(434)
    let background=Canvas(1280,720)
    let silver = coat == .ginkgo
    background.wash(silver ? 0xF3F8F0 : 0xFFFAF0,silver ? 0xD5E6DF : 0xFBE2CA)
    background.text(coat.englishName,size:36,x:51,y:638,color:silver ? 0x334C45 : 0x503626,weight:.heavy)
    background.text(coat.name,size:20,x:54,y:609,color:silver ? 0x53796B : 0xB65B2A,weight:.bold)
    let still=background.cg.makeImage()!
    let c=Canvas(1280,720)
    var demo=Choreography(coat)
    let factor:CGFloat=1280/768
    for frame in 0..<1488 {
        try autoreleasepool {
            demo.step(frame)
            c.cg.draw(still,in:c.rect)
            let center=demo.motion.center
            let side=CGFloat(demo.o.unit*canvasSpan)*factor
            let pet=try s.render(demo.motion.pose,demo.o)
            let box=CGRect(x:CGFloat(center.x)*factor-side*0.5,y:CGFloat(center.y)*factor-side*0.5,width:side,height:side)
            c.cg.draw(pet,in:box)
            let spot=CGPoint(x:CGFloat(demo.mouse.x)*factor,y:CGFloat(demo.mouse.y)*factor)
            let marker=CGRect(x:spot.x-10,y:spot.y-10,width:20,height:20)
            c.cg.setFillColor(c.color(0xFFFFFF)); c.cg.fillEllipse(in:marker)
            c.cg.setFillColor(c.color(0x176D65)); c.cg.fillEllipse(in:marker.insetBy(dx:3,dy:3))
            if demo.pulse<0.52 {
                let f=CGFloat(demo.pulse)/0.52
                c.cg.setStrokeColor(c.color(0x176D65,1-f))
                c.cg.setLineWidth(3*(1-f))
                c.cg.strokeEllipse(in:marker.insetBy(dx:-30*f,dy:-30*f))
            }
            c.text(demo.label,size:26,x:640,y:49,color:silver ? 0x405F54 : 0x54382B,weight:.semibold,centered:true)
            let data=Data(bytesNoCopy:c.cg.data!,count:1280*720*4,deallocator:.none)
            FileHandle.standardOutput.write(data)
        }
    }
}

// One deterministic pointer track for visual regression checks across releases.
func followStudy(_ version: String, play: Bool = false) throws {
    let stage=Canvas(896,704)
    let s=try Studio(432)
    var motion=Motion()
    var options=Options()
    options.size = play ? 94 : 126
    options.sleepDelay = 10
    let bounds = V4(0,0,448,352)
    var pulse:Float = 4
    for f in 0..<(play ? 960 : 600) {
        try autoreleasepool {
            let t=Float(f)/60
            let x:Float, y:Float, title:String
            pulse += 1/60
            if play {
                let up = smooth(0.22,1.12,t)
                let approach = sat((t-1.51)/2.16)
                let leave = smooth(12.85,13.75,t)
                x = 161 + 8*approach + 197*leave
                y = 95 + 132*up - 91*approach - 4*leave
                let spot = V2(x,y)
                if f == 396 || f == 450 {
                    let button = f == 396 ? 0 : 1
                    motion.button(button,down:true,at:spot)
                    motion.button(button,down:false,at:spot)
                    pulse = 0
                }
                if f == 608 {
                    // Cut only unchanging seated time. Do not accelerate the poses.
                    for _ in 0..<313 { motion.step(1/60,mouse:spot,bounds:bounds,options:options) }
                }
                switch t {
                case ..<1.51: title="向上追"
                case ..<3.67: title="慢慢靠近"
                case ..<4.4: title="停一停"
                case ..<5.58: title="回身"
                case ..<6.6: title="坐下"
                case ..<7.5: title="左键"
                case ..<8.38: title="右键"
                case ..<10.46: title="休息"
                case ..<12.85: title="入睡"
                case ..<13.82: title="叫醒"
                default: title="追上去"
                }
            } else {
                let walk=smooth(0.38,2.27,t)
                let dash=smooth(2.42,3.31,t)
                let reverse=smooth(3.42,4.18,t)
                let up=smooth(4.68,5.62,t)
                let brake=smooth(4.13,4.66,t)
                x=142 + 163*walk - 218*dash + 278*reverse - 113*brake
                y=169 + 24*walk - 17*dash - 47*reverse - 14*brake + 111*up
                title = t<2.42 ? "慢走" : t<3.42 ? "起跑" : t<4.68 ? "折返" : t<5.62 ? "向上追" : t<7.42 ? "停步回身" : "坐下"
            }
            motion.step(1/60,mouse:V2(x,y),bounds:bounds,options:options)
            stage.wash(0xFAF7F0,0xF4EDE1)
            stage.text(version,size:21,x:38,y:650,color:0x614837,weight:.semibold)
            stage.text(title,size:22,x:806,y:650,color:0x967764,centered:true)
            // Leave visual breathing room in both recordings, without changing
            // the simulation coordinates or the time between frames.
            stage.cg.saveGState()
            stage.cg.translateBy(x:44.8,y:10)
            stage.cg.scaleBy(x:0.90,y:0.90)
            let size=CGFloat(options.unit*canvasSpan)*2
            let pt=motion.center
            let image=try s.render(motion.pose,options)
            let rect=CGRect(x:CGFloat(pt.x)*2-size/2,y:CGFloat(pt.y)*2-size/2,width:size,height:size)
            stage.cg.draw(image,in:rect)
            let dot=CGRect(x:CGFloat(x*2-11),y:CGFloat(y*2-11),width:22,height:22)
            stage.cg.setFillColor(stage.color(0xFFFFFF));stage.cg.fillEllipse(in:dot)
            stage.cg.setFillColor(stage.color(0x24392F));stage.cg.fillEllipse(in:dot.insetBy(dx:3,dy:3))
            if pulse < 0.32 {
                let phase = CGFloat(pulse / 0.32)
                stage.cg.setStrokeColor(stage.color(0x177A69,1 - phase))
                stage.cg.setLineWidth(3*(1 - phase))
                stage.cg.strokeEllipse(in:dot.insetBy(dx:-19*phase,dy:-19*phase))
            }
            stage.cg.restoreGState()
            if play ? f%15==0 : (f%10==0 && f>325 && f<456) {
                let info=String(format:"%.2f  offset %.1f %.1f  yaw %.2f  step %.2f \n",
                                t,pt.x-x,pt.y-y,motion.pose.yaw,motion.pose.walk)
                FileHandle.standardError.write(Data(info.utf8))
            }
            let bytes=Data(bytesNoCopy:stage.cg.data!,count:896*704*4,deallocator:.none)
            FileHandle.standardOutput.write(bytes)
        }
    }
}

// Three fixed cameras. At 60 fps each 120 Hz sample is shown for two
// simulation ticks' worth of screen time. Dots stay in desktop coordinates.
func stepStudy(_ version: String) throws {
    let stage = Canvas(896,704)
    let studio = try Studio(600)
    var options = Options()
    options.size = 94
    let bounds = V4(0,0,1450,900)
    let shoots = [(96..<510, V2(659,395), CGFloat(3.62)),
                  (186..<781, V2(599,382), CGFloat(3.05)),
                  (994..<1450, V2(615,412), CGFloat(4))]
    for (index,shot) in shoots.enumerated() {
        let (frames,camera,scale) = shot
        var motion = Motion()
        for f in 0..<frames.upperBound {
            let t = Float(f)/120
            let mouse: V2, title: String
            switch index {
            case 0:
                let forward = min(2,max(0,t-0.16))
                let back = min(2.20,max(0,t-2.16))
                mouse = V2(694 - 56 * forward + 39 * back,370)
                title = t<2.16 ? "慢走" : "小步后退"
            case 1:
                let approach = sat((t-1.51)/2.16)
                mouse = V2(581+8*approach,326+132*smooth(0.22,1.12,t)-91*approach)
                title = t<3.67 ? "靠近" : t<4.40 ? "停步" : t<5.58 ? "绕到右上" : "坐下"
            default:
                mouse = V2(589-13*smooth(10.68,10.87,t),367)
                title = t<9.94 ? "趴下" : t<10.70 ? "打盹" : t<10.9 ? "醒来" : t<11.48 ? "伸懒腰" : "收爪"
            }
            motion.step(1/120,mouse:mouse,bounds:bounds,options:options)
            if !frames.contains(f) { continue }
            try autoreleasepool {
                stage.wash(0xFAF7F0,0xF4EDE1)
                stage.text(version + "    /    0.5×",size:22,x:40,y:646,color:0x614837)
                stage.text(title,size:24,x:795,y:644,color:0x765442,centered:true)
                let cg = stage.cg
                cg.setFillColor(stage.color(0xA47A62,0.27))
                for x in stride(from:28,through:868,by:35) {
                    for y in stride(from:35,through:598,by:35) {
                        cg.fillEllipse(in:CGRect(x:x,y:y,width:3,height:3))
                    }
                }
                func screen(_ p: V2) -> CGPoint {
                    CGPoint(x:448+scale*CGFloat(p.x-camera.x),y:326+scale*CGFloat(p.y-camera.y))
                }
                let pt = screen(motion.center)
                let side = CGFloat(options.unit*canvasSpan)*scale
                let rect = CGRect(x:pt.x-side/2,y:pt.y-side/2,width:side,height:side)
                cg.draw(try studio.render(motion.pose,options),in:rect)
                let cursor = screen(mouse)
                let dot = CGRect(x:cursor.x-12,y:cursor.y-12,width:24,height:24)
                cg.setFillColor(stage.color(0xFFFFFF)); cg.fillEllipse(in:dot)
                cg.setFillColor(stage.color(0x24392F)); cg.fillEllipse(in:dot.insetBy(dx:3,dy:3))
                FileHandle.standardOutput.write(Data(bytesNoCopy:cg.data!,count:896*704*4,deallocator:.none))
            }
        }
    }
}
