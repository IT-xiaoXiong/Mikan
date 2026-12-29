import AppKit
import simd

// Compare with exactly the same body pose before applying the final mask.
// This test never operates the pointer or draws over another application.
func pointerStudy(_ version: String) throws {
    let side=360, renderer=try Studio(360)
    let bounds=V4(0,0,1512,982), start=V2(686,475)
    var tested=0, covered=0, scenes=0
    func measure(_ pose: Pose, _ options: Options) throws {
        let spot=pose.visibleClearance, span=canvasSpan/Float(side)
        var original=pose
        original.clearance = .zero
        original.opacity=1
        let raw=try renderer.render(original,options)
        let clear=try renderer.render(pose,options)
        let a=raw.dataProvider!.data!, b=clear.dataProvider!.data!
        let before=CFDataGetBytePtr(a)!, after=CFDataGetBytePtr(b)!
        var solid=0, untouched=0
        for row in 0..<side {
            let y=(Float(side)/2-Float(row)-0.5)*span-spot.y
            for col in 0..<side {
                let x=(Float(col)+0.5-Float(side)/2)*span-spot.x
                let offset=4*(row*side+col)
                if x*x+y*y > spot.z*spot.z {
                    if x*x+y*y > spot.w*spot.w && after[offset+3]>64 { untouched+=1 }
                    continue
                }
                if before[offset+3]>200 { solid+=1 }
                precondition((after[offset]|after[offset+1]|after[offset+2]|after[offset+3])==0)
                tested+=1
            }
        }
        precondition(solid>100 && untouched>200)
        scenes+=1
        covered+=solid
        withExtendedLifetime((a,b)) {}
    }
    func measureInk(_ pose: Pose, _ options: Options) throws {
        let mark=pose.visibleClearance
        precondition(mark.z<0 && mark.w==1)
        let image=try renderer.render(pose,options)
        let data=image.dataProvider!.data!
        let bytes=CFDataGetBytePtr(data)!
        var dark=0, bright=0, filled=0
        for i in 0..<(side*side) {
            let p=bytes+4*i
            let x=(Float(i%side)+0.5-Float(side)/2)*(canvasSpan/Float(side))-mark.x
            let y=(Float(side)/2-Float(i/side)-0.5)*(canvasSpan/Float(side))-mark.y
            if x*x+y*y<mark.z*mark.z { precondition(p[3]==0) }
            let a=Int(p[3])
            for channel in 0...2 { precondition(Int(p[channel])<=a+1) }
            if a>32 { filled+=1 }
            if a>100 && Int(p[2])*2<a { dark+=1 }
            if a>80 && Int(p[2])*100>86*a { bright+=1 }
        }
        withExtendedLifetime(data) {}
        precondition(dark>180 && bright>80 && filled<side*side/12)
    }
    for coat in Coat.allCases {
        var o=Options(size:84,coatIndex:coat.rawValue)
        o.hoverStyle = .eraser
        for role in [PointerRole.arrow,.hand,.text] {
            var cat=Motion(companionSeed:11)
            for _ in 0..<190 { cat.step(1/60,mouse:start,bounds:bounds,options:o) }
            cat.context.pointer=role
            let hot=cat.center+V2(0.12,0.27)*o.unit
            cat.step(1/120,mouse:hot,bounds:bounds,options:o)
            precondition(simd_distance(hot,cat.center+V2(cat.pose.clearance.x,cat.pose.clearance.y)*o.unit)<0.01)
            // A fast crossing and an ordinary click must not cut a single pixel.
            func solid(_ pose: Pose) throws {
                precondition(pose.visibleClearance.w == 0 && pose.opacity == 1)
                var plain=pose
                plain.clearance = .zero
                let before=try renderer.render(plain,o), after=try renderer.render(pose,o)
                precondition(CFEqual(before.dataProvider!.data!, after.dataProvider!.data!))
            }
            try solid(cat.pose)
            var tap=cat
            tap.button(0,down:true,at:hot)
            tap.step(1/120,mouse:hot,bounds:bounds,options:o)
            try solid(tap.pose)
            for _ in 0..<36 { cat.step(1/120,mouse:hot,bounds:bounds,options:o) }
            try solid(cat.pose)
            for _ in 0..<37 { cat.step(1/120,mouse:hot,bounds:bounds,options:o) }
            precondition(cat.pose.clearanceScale == 1)
            try measure(cat.pose,o)
            var ink=cat.pose
            ink.clearance.z = -ink.clearance.z
            ink.clearance.w = 1
            try measureInk(ink,o)
        }
        var preview=ActivityPreview()
        for frame in 0...160 { _=preview.sample(.keyboard,time:Float(frame)/60) }
        var typing=preview.sample(.keyboard,time:2.70)
        typing.clearance=V4(0.11,-1.51,0.68,1.4)
        try measure(typing,o)
    }
    print("PASS Metal cleared \(tested) pixels in \(scenes) scenes, \(covered) previously opaque")

    try hoverStudy(version,movie:false)
}

// Two backgrounds, one real pointer approach and the same clock for all
// three styles. The poster shows where the default cat ends up after walking.
func hoverStudy(_ version: String, movie: Bool) throws {
    let c=Canvas(1280,720), studio=try Studio(388)
    let area=V4(0,0,1512,982), start=V2(686,475)
    var o=Options(size:84,coatIndex:Coat.ginkgo.rawValue)
    var initial=Motion(companionSeed:2)
    for _ in 0..<195 { initial.step(1/60,mouse:start,bounds:area,options:o) }
    let hot=initial.center+V2(0.06,0.22)*o.unit
    initial.context.pointer = .hand
    let styles=HoverStyle.allCases
    var cats=styles.map { _ in initial }
    var settled=initial
    for _ in 0..<180 { settled.step(1/60,mouse:hot,bounds:area,options:o) }
    let restDelta=1.35*(settled.center-hot)
    let poster=86
    for i in 0..<(movie ? 238 : poster+1) {
        try autoreleasepool {
            let pointing=i>=50
            let mouse=pointing ? hot : start
            for j in styles.indices {
                o.hoverStyle=styles[j]
                cats[j].step(1/60,mouse:mouse,bounds:area,options:o)
            }
            guard movie || i==poster else { return }
            c.wash(0xFFF8ED,0xF6EFDD)
            c.text("蜜柑",size:38,x:47,y:647,color:0x3C2D24,weight:.heavy)
            c.text("M I K A N   /   \(version)",size:19,x:148,y:652,color:0xA85835,weight:.bold)
            let caption = !movie ? "鼠标停在关闭按钮上" : i<50 ? "准备关闭标签页" : i<77 ? "刚碰到时保持实体" :
                          i<102 ? "停稳后露出按钮" : "挪开一点，再看看你"
            c.text(caption,size:27,x:940,y:649,color:0x34635B,weight:.bold,centered:true)
            for (j,style) in styles.enumerated() {
                o.hoverStyle=style
                var cat=cats[j]
                if !movie && style == .solid {
                    for _ in 0..<156 { cat.step(1/60,mouse:hot,bounds:area,options:o) }
                }
                let x=CGFloat(34+j*409)
                let label=["实体让位  ·  默认","局部擦除","细线稿"][j]
                c.text(label,size:26,x:x+196,y:570,color:0x42392F,weight:.bold,centered:true)
                let image=try studio.render(cat.pose,o)
                for k in 0...1 {
                    let dark=k==1
                    let y=CGFloat(300-k*264)
                    let rect=CGRect(x:x,y:y,width:392,height:241)
                    let g=c.cg
                    g.saveGState()
                    g.addPath(CGPath(roundedRect:rect,cornerWidth:23,cornerHeight:23,transform:nil))
                    g.clip()
                    g.setFillColor(c.color(dark ? 0x182930 : 0xD3E9E2))
                    g.fill(rect)
                    let dx=1.35*(cat.center-hot)
                    let center=V2(Float(x)+196,Float(y)+120)
                    let button = center - V2(0.44*restDelta.x,0.44*restDelta.y)
                    let bx=CGFloat(button.x), by=CGFloat(button.y)
                    let tab=dark ? 0x33474D : 0xFFFFFF
                    let fg=dark ? 0xF2FEFC : 0x31504A
                    c.tile(CGRect(x:bx-149,y:by-32,width:184,height:64),radius:15,color:tab)
                    c.text("Notes",size:23,x:bx-129,y:by-8,color:fg,weight:.medium)
                    c.tile(CGRect(x:bx-18,y:by-18,width:36,height:36),radius:18,color:0xD96449)
                    g.setStrokeColor(c.color(0xFFFFFF))
                    g.setLineWidth(3.0)
                    g.setLineCap(.round)
                    for sign: CGFloat in [-1,1] {
                        g.move(to:CGPoint(x:bx-6,y:by+6*sign))
                        g.addLine(to:CGPoint(x:bx+6,y:by-6*sign))
                        g.strokePath()
                    }
                    c.cat(image,button+dx,1.35*o.unit*canvasSpan)
                    g.restoreGState()
                }
            }
            if movie { c.emit() }
            else { try png(c.cg.makeImage()!,"Preview/Focus-\(version).png") }
        }
    }
}

// Four normal desktop simulations. The pointer moves onto an obscured
// checkbox, clicks once and stays put. No expression is set by the movie.
func glanceMovie() throws {
    let renderer=try Studio(370), c=Canvas(1264,884)
    let area=V4(0,0,1512,982), start=V2(712,443)
    let examples: [(Coat,UInt64,String)]=[
        (.ginkgo,1,"歪头"),(.cloud,30,"探头"),(.roll,6,"慢眨眼"),(.apricot,31,"闻一闻")]
    let options=examples.map { Options(size:84,coatIndex:$0.0.rawValue) }
    var actors=examples.map { Motion(companionSeed:$0.1) }
    var buttons=[V2]()
    for i in actors.indices {
        for _ in 0..<200 { actors[i].step(1/60,mouse:start,bounds:area,options:options[i]) }
        buttons.append(actors[i].center+V2(0.06,0.22)*options[i].unit)
    }
    let scale: Float=1.87
    var seen=Set<Int>()
    for frame in 0..<324 {
        try autoreleasepool {
            let t=Float(frame)/60
            c.wash(0xFDF1DD,0xC6E6DE)
            c.text("M I K A N    /    2.2",size:18,x:36,y:839,color:0x35776B,weight:.bold)
            let caption=frame<62 ? "鼠标移入" : frame<82 ? "停稳后露出按钮" :
                frame<108 ? "点击一次" : frame<204 ? "给你让个位置" : "再偷偷看一眼"
            c.text(caption,size:26,x:632,y:834,color:0x3B3332,weight:.bold,centered:true)
            c.text("模拟按钮    ·    原速",size:17,x:1084,y:838,color:0x536D66,weight:.medium)
            for i in actors.indices {
                let hot=buttons[i], o=options[i]
                let point=start+(hot-start)*smooth(0.60,0.87,t)
                actors[i].context.pointer=simd_distance(point,hot)<12 ? .hand : .arrow
                if frame==82 || frame==88 { actors[i].button(0,down:frame==82,at:hot) }
                actors[i].step(1/60,mouse:point,bounds:area,options:o)
                let p=actors[i].pose
                if p.interest>0.66 && p.opacity>0.95 && p.sit>0.6 {
                    if [abs(p.tilt-1)>0.8,p.peekOffset.y>0.05,p.slowBlink>0.62,p.peekOffset.y < -0.05][i] {
                        seen.insert(i)
                    }
                }
                let x=CGFloat(22+i%2*618), y=CGFloat(20+(1-i/2)*405)
                let tile=CGRect(x:x,y:y,width:602,height:390)
                c.tile(tile,radius:25,color:[0xFFFEFB,0xF9FCF8,0xFFFAF2,0xFFFFFC][i])
                let left=i==1 || i==2
                let rx=x+(left ? 26 : 408)
                c.text(examples[i].0.name+"   /   "+examples[i].2,size:21,x:rx+82,y:y+338,
                       color:0x406D60,weight:.bold,centered:true)
                let target=V2(Float(x+301),Float(y+179))
                let r=CGRect(x:x+273,y:y+151,width:56,height:56)
                let normal=frame<82
                c.tile(r,radius:16,color:normal ? 0xD97654 : 0x31806D)
                if normal { c.tile(r.insetBy(dx:4,dy:4),radius:12,color:0xFFF5ED) }
                else {
                    c.cg.setLineCap(.round)
                    c.cg.setLineJoin(.round)
                    c.cg.setLineWidth(5)
                    c.cg.setStrokeColor(c.color(0xFFFFFF))
                    c.cg.move(to:CGPoint(x:r.midX-14,y:r.midY))
                    c.cg.addLine(to:CGPoint(x:r.midX-5,y:r.midY-10))
                    c.cg.addLine(to:CGPoint(x:r.midX+14,y:r.midY+11))
                    c.cg.strokePath()
                }
                c.cat(try renderer.render(p,o),target+(actors[i].center-hot)*scale,scale*o.unit*canvasSpan)
                let tip=target+(point-hot)*scale
                let ring=CGRect(x:CGFloat(tip.x)-11,y:CGFloat(tip.y)-11,width:22,height:22)
                for (width,color) in [(5,0xFFFFFF),(3,0xD36936)] {
                    c.cg.setStrokeColor(c.color(color))
                    c.cg.setLineWidth(CGFloat(width))
                    c.cg.strokeEllipse(in:ring)
                }
                let pulse=sat((t-82/60)/0.36)
                if pulse>0 && pulse<1 {
                    c.cg.setStrokeColor(c.color(0xF08540,1-CGFloat(pulse)))
                    c.cg.strokeEllipse(in:ring.insetBy(dx:-CGFloat(pulse)*39,dy:-CGFloat(pulse)*39))
                }
            }
            if [19,73,94,245].contains(frame) { try png(c.cg.makeImage()!,".build/glance-\(frame).png") }
            c.emit()
        }
    }
    precondition(seen.count==4)
}
