import AppKit
import simd

// Use the same visit a desktop cat makes. Start each camera after touchdown
// and the walk. The optional second gesture comes from the tray command.
private struct Visitor {
    static let area=V4(0,0,1512,982)
    static let mouse=V2(776,312)
    let options: Options
    let still: Int
    let next: Pastime?
    let change: Int
    var pet: Motion
    let origin: V2

    init(_ coat: Coat, _ activity: Pastime, _ moment: Float, then: Pastime? = nil) {
        let o=Options(size:84,coatIndex:coat.rawValue)
        let surface=DesktopContext(window:V4(110,56,1160,720))
        let seed=(UInt64(0)..<500).first { value in
            var companion=Companion(seed:value)
            companion.request(.perch)
            _=companion.guide(1/60,now:4,mouse:Self.mouse,center:Self.mouse,yaw:-0.5,
                              bounds:Self.area,options:o,idle:4,safe:true,sleeping:false,
                              waking:false,context:surface)
            return companion.ledgeActivity==activity
        }!
        var cat=Motion(companionSeed:seed)
        cat.context=surface
        for _ in 0..<240 { cat.step(1/60,mouse:Self.mouse,bounds:Self.area,options:o) }
        cat.play(.perch)
        for _ in 0..<1040 {
            cat.step(1/60,mouse:Self.mouse,bounds:Self.area,options:o)
            if cat.pose.activity.performance.content>0.92 { break }
        }
        precondition(cat.ledgeActivity==activity && cat.pose.activity.performance.perch>0.95)
        origin=cat.center
        pet=cat
        options=o
        still=Int((moment+0.5)*60)
        next=then
        change=Int((activity.duration+0.57)*60)
    }

    mutating func advance(_ frame: Int) {
        if frame==change, let next { pet.play(next) }
        pet.step(1/60,mouse:Self.mouse,bounds:Self.area,options:options)
        precondition(pet.pastime == .perch && simd_distance(pet.center,origin)<0.5)
    }

    func paint(_ c: Canvas, _ i: Int, _ image: CGImage) {
        let x=CGFloat(26+i%3*388), y=CGFloat(25+(1-i/3)*365)
        let rect=CGRect(x:x,y:y,width:372,height:349)
        let greens=[0xF6FAF6,0xFFF9EE,0xF9F6F4,0xFFF8F2,0xF6F9FC,0xFAFDF9]
        c.cg.saveGState()
        c.cg.addPath(CGPath(roundedRect:rect,cornerWidth:23,cornerHeight:23,transform:nil))
        c.cg.clip()
        c.tile(rect,radius:23,color:greens[i])
        let edge=CGRect(x:x+17,y:y-34,width:338,height:159)
        c.tile(edge,radius:17,color:0x9ABBB0)
        c.tile(edge.insetBy(dx:1.5,dy:1.5),radius:16,color:0xFFFFFF)
        for (j,ink) in [0xE99574,0xF4BD56,0x72B69C].enumerated() {
            c.tile(CGRect(x:x+33+CGFloat(j*15),y:y+101,width:9,height:9),radius:4.5,color:ink)
        }
        let u=options.unit*2.24
        c.cat(image,V2(Float(x+186),Float(y+125)+1.28*u),canvasSpan*u)
        let title=pet.ledgeActivity == .nap && pet.pose.sprawl>0.15 ? "翻身" : pet.ledgeActivity!.name
        c.text(options.coat.name+"   ·   "+title,size:18,x:x+186,y:y+14,color:0x3A6257,weight:.semibold,centered:true)
        c.cg.restoreGState()
    }
}

func visitsMovie(_ version: String) throws {
    var guests=[Visitor(.ginkgo,.nap,4.49),Visitor(.cloud,.wash,1.97,then:.knead),
                Visitor(.apricot,.pray,0.95,then:.caress),Visitor(.roll,.puff,1.18,then:.loaf),
                Visitor(.sesame,.belly,1.67,then:.scratch),Visitor(.milkTea,.hiss,1.11,then:.belly)]
    let live=Canvas(1200,830), still=Canvas(1200,830), studio=try Studio(392)
    func banner(_ c: Canvas) {
        c.wash(0xFCF2DD,0xC9E6DC)
        c.text("M I K A N     /     "+version,size:18,x:36,y:775,color:0x307766,weight:.bold)
        c.text("窗台上的小心思",size:30,x:600,y:770,color:0x393733,weight:.bold,centered:true)
        c.text("AT THE WINDOW",size:15,x:1017,y:775,color:0x4E716A,weight:.semibold)
    }
    banner(still)
    for frame in 0..<507 {
        try autoreleasepool {
            banner(live)
            for i in guests.indices {
                guests[i].advance(frame)
                let actor=guests[i]
                let art=try studio.render(actor.pet.pose,actor.options)
                actor.paint(live,i,art)
                if frame==actor.still { actor.paint(still,i,art) }
            }
            if [125,244,477].contains(frame) { try png(live.cg.makeImage()!,".build/rim-\(frame).png") }
            live.emit()
        }
    }
    try png(still.cg.makeImage()!,"Preview/Visits-\(version).png")
}
