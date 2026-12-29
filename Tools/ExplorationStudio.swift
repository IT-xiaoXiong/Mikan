import AppKit
import simd

private extension Canvas {
    func masthead(_ title: String) {
        wash(0xFFF9EE,0xF6EFDF)
        text(title,size:37,x:36,y:CGFloat(h)-71,color:0x332F2C,weight:.heavy)
        text("M I K A N     /     2.2",size:17,x:CGFloat(w)-200,y:CGFloat(h)-65,color:0x487569,weight:.bold)
    }
}

extension Canvas {
    func prop(_ item: WorldActor, layer: WorldPropLayer) {
        layer.update(item,scale:1)
        if layer.isHidden {return}
        cg.saveGState()
        cg.translateBy(x:CGFloat(item.position.x),y:CGFloat(item.position.y))
        cg.scaleBy(x:CGFloat(item.pop),y:CGFloat(item.pop))
        cg.translateBy(x:-layer.anchorPoint.x*layer.bounds.width,y:-layer.anchorPoint.y*layer.bounds.height)
        cg.setAlpha(CGFloat(item.opacity*item.reveal))
        cg.beginTransparencyLayer(auxiliaryInfo:nil)
        layer.draw(in:cg)
        cg.endTransparencyLayer()
        cg.restoreGState()
    }
}

func gestureMovie() throws {
    let c=Canvas(1152,744), s=try Studio(400)
    let coats: [Coat] = [.ginkgo,.apricot,.sesame,.cloud]
    let colors=[0xD4EBE3,0xFADDC6,0xEADFF4,0xDCE7F5]
    let tips=[("轻轻左右来回","摸摸它的额头。"),("停在两耳上方","等它举起爪爪。"),
              ("在前爪前横移","再迅速抽走。"),("从脸前掠过两次","在一旁停下来。")]
    var players=Array(repeating:LessonPlayer(),count:4)
    for f in 0..<475 {
        try autoreleasepool {
            c.masthead("跟着橙点，逗一逗")
            for lesson in PlayLesson.basic {
                let i=lesson.rawValue
                let x=CGFloat(28+i%2*556), y=CGFloat(26+(1-i/2)*316)
                c.tile(CGRect(x:x,y:y,width:540,height:300),radius:29,color:colors[i])
                c.tile(CGRect(x:x+29,y:y+229,width:57,height:33),radius:16,color:0xFFFFFF,opacity:0.72)
                c.text("0\(i+1)",size:17,x:x+57,y:y+239,color:0x38453F,weight:.bold,centered:true)
                c.text(lesson.title,size:33,x:x+29,y:y+160,color:0x392F2A,weight:.heavy)
                c.text(tips[i].0,size:21,x:x+29,y:y+108,color:0x504740)
                c.text(tips[i].1,size:21,x:x+29,y:y+76,color:0x504740)
                let o=Options(size:88,coatIndex:coats[i].rawValue)
                let pose=players[i].sample(lesson,time:Float(f)/60,options:o)
                c.cat(try s.render(pose,o),V2(Float(x)+380,Float(y)+153),302)
            }
            if f==52 { try png(c.cg.makeImage()!,".build/gestures-poster.png") }
            c.emit()
        }
    }
}

private struct PlayArea {
    let activity: Pastime
    let options: Options
    let pointer: V2
    var pet: Motion
    let area = V4(0,0,420,252)
    let prop=WorldPropLayer()
    private var zoom: Float = 1
    private var focus = V2(210,126)
    init(_ activity: Pastime, _ coat: Coat, _ seed: UInt64, _ x: Float) {
        self.activity = activity
        options = Options(size:79,coatIndex:coat.rawValue)
        pet = Motion(companionSeed:seed)
        pointer = V2(x,95)
        for _ in 0..<165 { pet.step(1/60,mouse:pointer,bounds:area,options:options) }
    }
    mutating func draw(_ c: Canvas, _ s: Studio, _ frame: Int) throws {
        if frame == 26 { pet.play(activity) }
        pet.step(1/60,mouse:pointer,bounds:area,options:options)
        // Hold a wide view for the approach and the ricochet. Follow the
        // subject into a close-up once the paws are in reach of the prop.
        var desired: Float = 1
        var target = V2(210,126)
        if let actor = pet.worldActor {
            let separation = simd_distance(actor.position,pet.center)
            let close = (1-smooth(53,115,separation))*actor.reveal
            desired += (activity == .yarn ? 0.58 : 0.92)*close
            target += ((pet.center+actor.position)*0.5+V2(0,9)-target)*close
        }
        let ease = damp(desired < zoom ? 12 : 5,1/60)
        zoom += (desired-zoom)*ease
        focus += (target-focus)*ease
        c.cg.translateBy(x:210,y:126)
        c.cg.scaleBy(x:CGFloat(zoom),y:CGFloat(zoom))
        c.cg.translateBy(x:-CGFloat(focus.x),y:-CGFloat(focus.y))
        c.cat(try s.render(pet.pose,options),pet.center,options.unit*canvasSpan)
        if let item=pet.worldActor { c.prop(item,layer:prop) }
    }
}

func findsMovie() throws {
    let c=Canvas(1320,764), s=try Studio(268)
    var items=[PlayArea(.box,.apricot,5,90),PlayArea(.yarn,.ginkgo,3,90),PlayArea(.fish,.sesame,9,330),
               PlayArea(.meal,.smoke,3,90),PlayArea(.drink,.rose,5,330),PlayArea(.litter,.cloud,6,90)]
    let names = ["纸箱躲猫猫","弹回来的毛线球","拍一拍小鱼","开饭啦","喝口水","认真刨砂"]
    let tint = [0xFADDC6,0xD2EDE4,0xEAE0F3,0xDCE7F5,0xF5E2D7,0xF5E8C8]
    for f in 0..<728 {
        try autoreleasepool {
            c.masthead("今天，去哪里玩？")
            for i in items.indices {
                let x=CGFloat(18+i%3*432), y=CGFloat(22+(1-i/3)*327)
                let card=CGRect(x:x,y:y,width:420,height:311)
                c.tile(card,radius:28,color:tint[i])
                c.text(names[i],size:24,x:x+22,y:y+264,color:0x403732,weight:.bold)
                c.cg.saveGState()
                c.cg.clip(to:card)
                c.cg.translateBy(x:x,y:y+3)
                try items[i].draw(c,s,f)
                c.cg.restoreGState()
            }
            if f==312 { try png(c.cg.makeImage()!,".build/finds-poster.png") }
            c.emit()
        }
    }
}

// Fixed toy inputs only. This exporter does not link the desktop input monitor.
func privacyMovie() throws {
    let c = Canvas(1080,600), s = try Studio(640)
    let room = V4(0,0,1512,982), mouse = V2(670,432)
    var o = Options(size:84,coatIndex:Coat.ginkgo.rawValue)
    o.habits.bubbles = .letters
    var pet = Motion(companionSeed:20)
    pet.invite(true)
    for f in 0..<500 {
        if f%12 == 0 { pet.key(caret:mouse) }
        pet.step(1/60,mouse:mouse,bounds:room,options:o)
        if pet.wantsKeys { break }
    }
    precondition(pet.wantsKeys)
    let letters: [UInt8] = [13,9,1,15] // miao
    let start = pet.center
    let protect = 154, release = 329
    for f in 0..<423 {
        try autoreleasepool {
            let down = f >= protect && f < release
            if f == protect || f == release { pet.protectInput(down) }
            let age = f-19
            if age>=0 && age%24 == 0 && age/24<letters.count {
                pet.key(caret:mouse,glyph:letters[age/24])
            }
            if f == 122 { pet.key(caret:mouse,glyph:KeyLayout.space) }
            pet.step(1/60,mouse:mouse,bounds:room,options:o)
            if down { precondition(pet.pose.activity.keyboard.bubbles.isEmpty) }
            if f == 287 { precondition(pet.pose.coverEyes == 1) }
            c.wash(0xFFF9EC,0xF4EADF)
            c.tile(CGRect(x:485,y:24,width:570,height:552),radius:48,color:0xD1EAE1)
            let mint=0x27695E, ink=0x3C3532
            c.text("M I K A N     /     macOS",size:19,x:52,y:517,color:mint,weight:.bold)
            c.text(down ? "我不偷看。" : f<protect ? "一起敲拼音" : "可以看了吗？",
                   size:49,x:49,y:369,color:ink,weight:.heavy)
            let note = down ? "识别到密码框，收起键盘捂住眼睛" :
                f<protect ? "按下字母，爪子跟着去找键位" : "离开密码框，再慢慢放下爪子"
            c.text(note,size:21,x:53,y:317,color:ink,weight:.medium)
            if f < protect {
                for (i,key) in ["M","I","A","O"].enumerated() {
                    let x=CGFloat(52+83*i)
                    let active = (0..<16).contains(age-i*24)
                    let y: CGFloat = active ? 204 : 210
                    c.tile(CGRect(x:x,y:y,width:68,height:66),radius:17,color:active ? mint : 0xFFFDF8)
                    c.text(key,size:27,x:x+34,y:y+23,color:active ? 0xFFFFFF : mint,weight:.bold,centered:true)
                }
            } else {
                c.tile(CGRect(x:52,y:210,width:338,height:64),radius:22,color:0xFFFDF8)
                c.text(down ? "已暂停跟打" : "保护动作结束",size:23,x:221,y:233,color:mint,weight:.bold,centered:true)
            }
            c.text("模拟输入   ·   原速",size:18,x:54,y:59,color:0x74665A,weight:.medium)
            let offset = (pet.center-start)/o.unit
            c.cat(try s.render(pet.pose,o),V2(770,279)+offset*89,570)
            if [109,184,222,282,348,417].contains(f) {
                try png(c.cg.makeImage()!,".build/shy-\(f).png")
            }
            c.emit()
        }
    }
}

// Keep a single camera through launch and landing. Only follow the walk
// to the ball. The ground plane remains fixed throughout the rebound.
func reboundMovie() throws {
    let c=Canvas(1080,720), s=try Studio(644)
    let options=Options(size:79,coatIndex:Coat.ginkgo.rawValue)
    var pet=Motion(companionSeed:3)
    let pointer=V2(90,95), area=V4(0,0,420,252)
    for _ in 0..<165 { pet.step(1/60,mouse:pointer,bounds:area,options:options) }
    let prop=WorldPropLayer()
    var stage=0
    let notes=["咦，毛线球！","拍一下。","怎么回来了？","吓我一跳！","老吴！","嚼两下，没事了。"]
    for f in 0..<514 {
        try autoreleasepool {
            if f == 26 { pet.play(.yarn) }
            pet.step(1/60,mouse:pointer,bounds:area,options:options)
            let p=pet.pose
            if p.activity.performance.bat > 0.6 {stage=max(stage,1)}
            if let a=pet.worldActor, a.velocity.x*a.facing<0 {stage=max(stage,2)}
            if p.activity.performance.startle > 0.08 {stage=max(stage,3)}
            if p.activity.calling {stage=max(stage,4)}
            if p.activity.chew > 0.3 {stage=max(stage,5)}
            c.wash(0xFFFBED,0xF5EFDF)
            c.text(notes[stage],size:40,x:44,y:648,color:0x3A322F,weight:.heavy)
            c.text("M I K A N    /    原速",size:19,x:841,y:652,color:0x427665,weight:.bold)
            let box=CGRect(x:24,y:24,width:1032,height:581)
            c.tile(box,radius:40,color:0xD0EBE1)
            c.cg.saveGState()
            c.cg.addPath(CGPath(roundedRect:box,cornerWidth:40,cornerHeight:40,transform:nil))
            c.cg.clip()
            let zoom: CGFloat=4.6
            let pan=60+135.652*smooth(49,159,Float(f))
            c.cg.translateBy(x:24-CGFloat(pan)*zoom,y:-348)
            c.cg.scaleBy(x:zoom,y:zoom)
            c.cat(try s.render(p,options),pet.center,options.unit*canvasSpan)
            if let actor=pet.worldActor { c.prop(actor,layer:prop) }
            c.cg.restoreGState()
            if [192,218,237,242,253,269,305,402].contains(f) {
                try png(c.cg.makeImage()!,".build/rebound-\(f).png")
            }
            c.emit()
        }
    }
    precondition(stage==5)
}
