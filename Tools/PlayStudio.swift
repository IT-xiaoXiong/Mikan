import AppKit
import simd

// Review several phases of the actual articulated rig at once, using the
// same sample clock as the settings window. No screenshots or input data.
func playSheet() throws {
    let studio = try Studio(312)
    let studies: [(Pastime,Coat,[Float])] = [
        (.caress,.apricot,[0.04,0.59,1.24,2.32,3.35]),
        (.knead,.cloud,[0.37,0.99,1.46,1.84,2.24]),
        (.beg,.sesame,[0.21,0.94,1.26,1.55,2.06]),
        (.belly,.ginkgo,[0.08,0.74,1.67,2.35,3.10]),
        (.chase,.roll,[0.1,0.61,1.02,1.36,1.95]),
        (.yarn,.milkTea,[0.54,0.89,1.65,3.1,4.34]),
        (.box,.cloud,[0.18,1.2,3.26,4.34,5.42]),
        (.perch,.midnight,[0.26,0.79,1.03,2.76,7.22]),
        (.scratch,.smoke,[0.18,0.5,1.23,1.76,2.52]),
        (.puff,.rose,[0.55,1.3,1.91,2.71,3.48]),
        (.tail,.sesame,[0.28,0.93,1.73,2.59,3.3]),
        (.edge,.roll,[0.18,0.83,1.63,2.52,3.66])]
    for k in 0..<2 {
        let c = Canvas(1240,1392)
        c.wash(0xF9EEDA,0xCFE7DE)
        for row in 0..<6 {
            let (kind,coat,times) = studies[k*6+row]
            let y = 1392-row*232-116
            var preview = ActivityPreview()
            for (i,time) in times.enumerated() {
                let pose = preview.sample(kind,time:time)
                let cat = try studio.render(pose,Options(coatIndex:coat.rawValue))
                c.cg.draw(cat,in:CGRect(x:i*248-16,y:y-138,width:280,height:280))
            }
        }
        try png(c.cg.makeImage()!,".build/life-\(k).png")
    }
}

// Replay the same six contacts for visual regression tests. Only synthetic
// key IDs are sent to the rig, no access to the user's keyboard.
func keyStudy(_ version: String) throws {
    let studio = try Studio(460)
    let c = Canvas(1056,640)
    let o = Options(size:84,coatIndex:Coat.ginkgo.rawValue)
    c.wash(0xFFF9EE,0xD8EAE4)
    c.text("M I K A N     /     "+version,size:19,x:36,y:594,color:0x237367,weight:.bold)
    c.text("落爪时刻  ·  84 pt 等比放大",size:17,x:799,y:594,color:0x48675F,weight:.medium)
    let keys:[(UInt8,String)] = [(17,"Q"),(1,"A"),(26,"Z"),(16,"P"),(KeyLayout.space,"Space"),(KeyLayout.enter,"Return")]
    for (i,item) in keys.enumerated() {
        var board = TinyKeyboard()
        board.advance(0,reveal:1)
        board.tap(item.0)
        board.advance(TinyKeyboard.contact,reveal:1)
        var pose = Pose()
        pose.sit = 1
        pose.yaw = -0.05
        pose.activity.keyboard = board
        let hand = KeyLayout.key(item.0)?.paw ?? (board.ages.x < 1 ? 0 : 1)
        let toe = Rig(pose,coat:o.coat).projectedToe(hand)
        let contact = board.targets[hand]
        let key = KeyLayout.screen(contact)
        print(version,item.1, "key",key*o.unit,"toe",toe*o.unit)
        let offset = CGFloat((i%3)*352), y = CGFloat((1-i/3)*281)
        c.cg.saveGState()
        c.cg.clip(to:CGRect(x:offset,y:y+44,width:352,height:237))
        c.cg.draw(try studio.render(pose,o),in:CGRect(x:offset+8,y:y+12,width:336,height:336))
        c.cg.restoreGState()
        c.text(item.1,size:20,x:offset+176,y:y+24,color:0x393633,weight:.bold,centered:true)
    }
    try png(c.cg.makeImage()!,".build/keys-"+version+".png")
}

extension Canvas {
    func emit() {
        FileHandle.standardOutput.write(Data(bytesNoCopy:cg.data!,count:w*h*4,deallocator:.none))
    }

    func tile(_ rect: CGRect, radius: CGFloat, color hex: Int, opacity: CGFloat = 1) {
        cg.setFillColor(color(hex,opacity))
        cg.addPath(CGPath(roundedRect:rect,cornerWidth:radius,cornerHeight:radius,transform:nil))
        cg.fillPath()
    }

    func cat(_ image: CGImage, _ center: V2, _ size: Float) {
        let side=CGFloat(size)
        cg.draw(image,in:CGRect(x:CGFloat(center.x)-side/2,y:CGFloat(center.y)-side/2,width:side,height:side))
    }
}

// Fixed camera, real point scale and fixed time steps. The inset samples
// exactly the same pose as the desktop, with no interpolation or retiming.
func pursuitMovie() throws {
    let c=Canvas(1512,982), studio=try Studio(478)
    let o=Options(size:84,coatIndex:Coat.ginkgo.rawValue)
    let start=V2(20,25), end=V2(1490,956), area=V4(0,0,1512,982)
    var pet=Motion(companionSeed:56)
    for _ in 0..<180 { pet.step(1/60,mouse:start,bounds:area,options:o) }
    for f in 0..<744 {
        try autoreleasepool {
            let t=Float(f)/60
            let along=smooth(0.74,0.844,t)-smooth(6.43,6.534,t)
            let p=start+(end-start)*along
            pet.step(1/60,mouse:p,bounds:area,options:o)
            let art=try studio.render(pet.pose,o)
            c.wash(0xFFF7E9,0xCDE6DC)
            for i in 1...26 {
                let d=start+(end-start)*(Float(i)/27)
                c.cg.setFillColor(c.color(0x397B6C,0.19))
                c.cg.fillEllipse(in:CGRect(x:CGFloat(d.x)-2,y:CGFloat(d.y)-2,width:4,height:4))
            }
            c.text("M I K A N    /    2.2",size:23,x:64,y:891,color:0x33796A,weight:.bold)
            c.text("追上鼠标，歇一会儿。",size:47,x:61,y:807,color:0x3D332F,weight:.heavy)
            c.text("84 pt     ·     原速回放     ·     60 fps",size:23,x:64,y:755,color:0x436660,weight:.medium)
            c.tile(CGRect(x:986,y:50,width:470,height:368),radius:38,color:0xFFFFFA,opacity:0.74)
            c.text("同步放大  ×3",size:20,x:1025,y:366,color:0x426B60,weight:.bold)
            let v=Int(simd_length(pet.velocity).rounded())
            c.text("\(v) / \(Int(o.topSpeed.rounded())) pt/s",size:19,x:1334,y:366,color:0x426B60,weight:.semibold,centered:true)
            c.cat(art,V2(1221,221),o.unit*canvasSpan*3)
            c.cat(art,pet.center,o.unit*canvasSpan)
            let pt=CGRect(x:CGFloat(p.x)-8,y:CGFloat(p.y)-8,width:16,height:16)
            c.cg.setFillColor(c.color(0xFFFFFF))
            c.cg.fillEllipse(in:pt)
            c.cg.setFillColor(c.color(0xF27932))
            c.cg.fillEllipse(in:pt.insetBy(dx:2.2,dy:2.2))
            if f==136 || f==492 { try png(c.cg.makeImage()!,".build/runner-\(f).png") }
            c.emit()
        }
    }
}

// Two synthetic rectangles in desktop coordinates. The whole trip, including
// the decision to step off, is advanced by the same Motion as the live pet.
func ledgeMovie() throws {
    let c=Canvas(960,540), studio=try Studio(464)
    let screen=V4(0,0,960,540), panel=V4(64,44,896,320), field=V4(86,108,874,230)
    let mouse=V2(671,184), caret=V2(494,166)
    for editor in [false,true] {
        let o=Options(size:118,coatIndex:(editor ? Coat.roll : .ginkgo).rawValue)
        var pet=Motion(companionSeed:11)
        for _ in 0..<180 { pet.step(1/60,mouse:mouse,bounds:screen,options:o) }
        pet.context=DesktopContext(window:editor ? screen : panel,editor:editor ? field : nil)
        pet.play(.perch)
        let keyDown=504
        for frame in 0..<(editor ? 804 : 1080) {
            try autoreleasepool {
                let typed=editor && frame>=keyDown
                if editor && frame==keyDown { pet.key(caret:caret) }
                if !editor && frame==30 { pet.play(.pray) }
                let pointer=mouse+(V2(342,105)-mouse)*smooth(0.28,0.80,Float(frame)/60)
                pet.step(1/60,mouse:pointer,bounds:screen,options:o)
                let art=try studio.render(pet.pose,o)
                c.wash(0xFFF8EC,0xCADFD6)
                if editor { c.tile(c.rect,radius:0,color:0xFFFCF6,opacity:0.68) }
                c.text("M I K A N    /    2.2      ·      \(editor ? "02" : "01")",size:17,x:66,y:471,color:0x29776A,weight:.bold)
                c.text(editor ? "等你回来打字" : "去窗边晒太阳",size:38,x:64,y:407,color:0x3D332F,weight:.heavy)
                c.text(editor ? "输入框上沿" : "窗口上沿",size:18,x:67,y:367,color:0x416C60,weight:.medium)
                if editor {
                    let r=CGRect(x:Int(field.x),y:Int(field.y),width:Int(field.z-field.x),height:Int(field.w-field.y))
                    c.tile(r,radius:23,color:typed ? 0x398573 : 0xA2B9B1)
                    c.tile(r.insetBy(dx:2.5,dy:2.5),radius:21,color:0xFFFFFF)
                    c.tile(CGRect(x:122,y:160,width:348,height:12),radius:6,color:0xE0E9E4)
                    if typed {
                        c.tile(CGRect(x:477,y:160,width:12,height:12),radius:5,color:0x579B87)
                    }
                    if !typed || (frame-keyDown)%57<33 {
                        c.tile(CGRect(x:typed ? 494 : 476,y:152,width:2,height:28),radius:1,color:0x387C69)
                    }
                    c.text(typed ? "收到一次按键" : "输入暂停中",size:17,x:88,y:66,color:0x397862,weight:.bold)
                } else {
                    let r=CGRect(x:Int(panel.x),y:Int(panel.y),width:Int(panel.z-panel.x),height:Int(panel.w-panel.y))
                    c.tile(r.offsetBy(dx:0,dy:-6),radius:24,color:0x52796B,opacity:0.08)
                    c.tile(r,radius:24,color:0x9BB6AB)
                    c.tile(r.insetBy(dx:1.5,dy:1.5),radius:23,color:0xFFFDF9)
                    for (i,ink) in [0xE99772,0xF1C55D,0x73BDA5].enumerated() {
                        c.tile(CGRect(x:94+i*24,y:286,width:13,height:13),radius:7,color:ink)
                    }
                    c.tile(CGRect(x:66,y:265,width:828,height:1),radius:0,color:0xE1E9E3)
                    for (i,length) in [157,309,254,288].enumerated() {
                        let rect=CGRect(x:105,y:211-36*i,width:length,height:i==0 ? 15 : 10)
                        c.tile(rect,radius:7,color:i==0 ? 0xA5C5BA : 0xDEE9E4)
                    }
                }
                c.text("模拟边界    ·    原速回放",size:16,x:711,y:472,color:0x55786D,weight:.medium)
                c.cat(art,pet.center,o.unit*canvasSpan)
                if [130,138,146,155,163,172,186,217,287,466,532,577].contains(frame) {
                    try png(c.cg.makeImage()!,".build/\(editor ? "field" : "ledge")-\(frame).png")
                }
                c.emit()
            }
        }
    }
}

func practiceMovie() throws {
    let c=Canvas(960,540), studio=try Studio(548)
    var o=Options(size:84,coatIndex:Coat.ginkgo.rawValue)
    o.habits.bubbles = .letters
    let examples:[(UInt8,String)] = [(17,"Q"),(1,"A"),(26,"Z"),(16,"P"),(KeyLayout.space,"空格"),
                                   (KeyLayout.enter,"回车"),(13,"M"),(9,"I"),(11,"K"),(1,"A"),(14,"N")]
    let onsets=[30,83,136,189,242,295,363,387,411,435,459]
    let practice=KeyboardPractice()
    practice.setActive(true)
    var next=0
    for f in 0..<582 {
        try autoreleasepool {
            let t=Float(f)/60
            _=practice.sample(t)
            if next < onsets.count && f == onsets[next] {
                practice.press(examples[next].0,shifted:false)
                next += 1
            }
            let pose=practice.sample(t)
            c.wash(0xFFF8EB,0xC9E5D9)
            c.text("M I K A N   /   2.2",size:18,x:57,y:454,color:0x237367,weight:.bold)
            c.text("一起敲键盘",size:42,x:54,y:374,color:0x3D332F,weight:.heavy)
            c.text("空格在猫咪这边",size:21,x:57,y:331,color:0x426B60,weight:.medium)
            for (j,item) in examples.prefix(6).enumerated() {
                let x=CGFloat(58+(j%3)*96), y=CGFloat(208-(j/3)*81)
                let active=next==j+1 && f-onsets[j] < 42
                c.tile(CGRect(x:x,y:y,width:82,height:64),radius:16,color:active ? 0xE87331:0xFFFCF5)
                c.text(item.1,size:23,x:x+41,y:y+24,color:active ? 0xFFFFFF:0x3D574D,weight:.bold,centered:true)
            }
            c.text("合成按键演示  ·  原速",size:17,x:58,y:58,color:0x426B60,weight:.medium)
            c.cat(try studio.render(pose,o),V2(662,267),548)
            if f==462 { try png(c.cg.makeImage()!,".build/typing-contact.png") }
            c.emit()
        }
    }
}

// A seamless strip for the bilingual README. Each action plays in its
// original time range with a small breathing pause between repetitions.
func lifeStrip() throws {
    let c=Canvas(960,304), studio=try Studio(376)
    let cats:[(Coat,Pastime,Float)] = [(.cloud,.box,0),(.sesame,.beg,0.7),(.roll,.yarn,0.32)]
    var studies=[ActivityPreview](repeating:ActivityPreview(),count:3)
    for f in 0..<180 {
        try autoreleasepool {
            let t=Float(f)/25
            c.wash(0xFCF1DC,0xCFE6DC)
            for (i,(coat,kind,lag)) in cats.enumerated() {
                let x=Float(i*320+160)
                let local=max(0,t-lag)
                let duration=max(3.4,kind.duration+0.8)
                let clock=kind == .beg && local>duration ? local-duration : min(duration-0.01,local)
                let pose=studies[i].sample(kind,time:clock)
                let o=Options(coatIndex:coat.rawValue)
                c.cat(try studio.render(pose,o),V2(x+(kind == .yarn ? 21:0),163),kind == .yarn ? 332:367)
                c.text(coat.englishName,size:19,x:CGFloat(x),y:26,color:0x345F58,weight:.bold,centered:true)
            }
            if f==37 || f==106 { try png(c.cg.makeImage()!,".build/strip-\(f).png") }
            c.emit()
        }
    }
}
