import AppKit
import simd

// The same synthetic desktop and seed as the settings rehearsal. Every paw,
// wing and expression is driven by Motion. Only the framing is editorial.
private struct BirdFrame {
    let center: V2
    let pose: Pose
    let actor: WorldActor?
}

func birdStudio(movie: Bool, clean: Bool) throws {
    let options=Options(size:86,coatIndex:Coat.ginkgo.rawValue)
    let area=V4(0,0,526,342), mouse=V2(70,171)
    var m=Motion(companionSeed:29)
    m.place(at:mouse,options)
    m.play(.birdHunt)
    var frames=[BirdFrame]()
    for i in 0..<900 {
        m.step(1/60,mouse:mouse,bounds:area,options:options)
        if i>0 && m.pastime != .birdHunt { break }
        frames.append(BirdFrame(center:m.center,pose:m.pose,actor:m.worldActor))
    }
    let watch=frames.firstIndex { $0.pose.activity.performance.flatten>0.75 }!
    let dash=frames.firstIndex { $0.pose.activity.performance.dart>0.40 }!
    let stop=frames.indices.first { $0>dash && frames[$0].pose.activity.performance.flatten>0.75 }!
    let crouch=frames.firstIndex { $0.pose.activity.performance.haunch>0.31 }!
    let jump=frames.firstIndex { $0.pose.activity.performance.leap>0.04 }!
    let miss=frames.firstIndex { $0.pose.activity.performance.land>0.86 }!
    let sigh=frames.firstIndex { $0.pose.activity.performance.regret>0.12 }!
    let end=min(frames.count,sigh+108)
    let headings=["嘘，有只小鸟","趴好，别让它发现","再近一点点","扭一扭……扑！","咦？刚才还在这儿","我才没有想抓它"]
    let accents=[0x2D716F,0x41734C,0x41734C,0xB65327,0x3C6589,0x735A7C]
    let samples=[watch-12,watch+22,crouch+15,jump+19,miss+36,sigh+58]
    let c=Canvas(1280,720), layer=WorldPropLayer(), studio=try Studio(580)
    try FileManager.default.createDirectory(atPath:"Preview",withIntermediateDirectories:true)
    for i in 0..<end where movie || samples.contains(i) {
        try autoreleasepool {
            let shot=frames[i]
            let f=Float(i)
            // Lock the camera for both stops so the cat's feet and the
            // bird stay fixed against the sprigs during the wind-up.
            // Follow only a fraction of the real displacement. A timed
            // camera pan can make a perfectly planted paw slide backwards.
            let x=shot.center.x
            let one=frames[watch].center.x, two=frames[stop].center.x
            let first=sat((x-frames[0].center.x)/max(1,one-frames[0].center.x))
            let near=sat((x-one)/max(1,two-one))
            let flight=smooth(Float(jump)-6,Float(miss)+15,f)
            let close=smooth(Float(miss)+24,Float(sigh)+21,f)
            let stage=i<watch ? 0 : i<dash-18 ? 1 : i<stop ? 2 : i<miss ? 3 : i<sigh ? 4 : 5
            let focus=V2(229+51*first+49*near+45*flight+7*close,193-27*near+36*flight-42*close)
            let scale=2.34+0.74*first+0.64*near-1.10*flight+1.49*close
            func project(_ v: V2) -> V2 { V2(640,clean ? 364 : 314)+(v-focus)*scale }
            c.wash(0xFFF9EE,0xFBF3E5)
            let rect=clean ? c.rect : CGRect(x:34,y:41,width:1212,height:554)
            let g=c.cg
            if !clean {
                c.text("蜜柑",size:38,x:55,y:638,color:0x3C2D24,weight:.heavy)
                c.text("M I K A N   /   2.5",size:20,x:152,y:644,color:0xAA5737,weight:.bold)
                c.text(headings[stage],size:35,x:675,y:640,color:accents[stage],weight:.bold,centered:true)
                for k in headings.indices {
                    let mark=CGRect(x:1048+CGFloat(29*k),y:649,width:20,height:8)
                    c.tile(mark,radius:4,color:k==stage ? accents[k] : 0xDDD3BE)
                }
            }
            g.saveGState()
            g.addPath(CGPath(roundedRect:rect,cornerWidth:clean ? 0 : 35,cornerHeight:clean ? 0 : 35,transform:nil))
            g.clip()
            c.wash(0xDDF3F0,0xCFEBCC)
            // Fixed sprigs make the grounded footsteps easy to judge.
            for k in -3...14 {
                let pos=project(V2(Float(k*53+15),Float(142+(k*k*17)%29)))
                let x=CGFloat(pos.x), y=CGFloat(pos.y), s=CGFloat(scale)
                g.setLineCap(.round)
                g.setLineWidth(1.8*s)
                g.setStrokeColor(c.color(0x76B383,0.33))
                g.move(to:CGPoint(x:x-3*s,y:y+3*s))
                g.addLine(to:CGPoint(x:x,y:y))
                g.move(to:CGPoint(x:x+1.5*s,y:y))
                g.addLine(to:CGPoint(x:x+3.5*s,y:y+5*s))
                g.strokePath()
                g.setFillColor(c.color(0x4C9167,0.16))
                g.fillEllipse(in:CGRect(x:x-11*s,y:y-0.5*s,width:4.6*s,height:1.8*s))
            }
            c.cat(try studio.render(shot.pose,options),project(shot.center),options.unit*canvasSpan*scale)
            if var bird=shot.actor {
                bird.position=project(bird.position)
                bird.scale *= scale
                c.prop(bird,layer:layer)
            }
            g.restoreGState()
            if clean && i==samples[3] {
                try png(c.cg.makeImage()!,".build/bird.png")
            } else if !clean, let k=samples.firstIndex(of:i) {
                let name=k==3 ? "Preview/Mikan-Bird.png" : ".build/bird-\(k).png"
                try png(c.cg.makeImage()!,name)
            }
            if movie { c.emit() }
        }
    }
}
