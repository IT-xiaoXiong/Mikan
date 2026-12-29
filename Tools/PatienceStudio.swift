import AppKit
import simd

// Reframe the real lesson in desktop coordinates. Only the camera changes.
// The subject still runs, stops, swivels and walks on its world-space paws.
private struct ChaseSample {
    let pose: Pose
    let center: V2
    let cursor: V2
    let part: ChaseBreak.Part?
}

private struct ChaseCamera {
    let focus: V2
    let scale: Float

    init(_ frames: ArraySlice<ChaseSample>, withCursor: Bool = true, limit: Float = 2.52) {
        var low = frames.first!.center, high = low
        for sample in frames {
            let box = V2(93,87)
            low = simd_min(low,sample.center-box)
            high = simd_max(high,sample.center+box)
            if withCursor {
                low = simd_min(low,sample.cursor-V2(repeating:24))
                high = simd_max(high,sample.cursor+V2(repeating:24))
            }
        }
        focus = (low+high)*0.5
        let size = high-low
        scale = min(1104/size.x,493/size.y,limit)
    }
}

func patienceStudio(movie: Bool, clean: Bool) throws {
    var player = LessonPlayer()
    let o=Options(size:100,coatIndex:Coat.ginkgo.rawValue)
    var track=[ChaseSample]()
    for frame in 0..<1140 {
        var p=player.sample(.patience,time:Float(frame)/60,options:o)
        p.clearance = .zero
        track.append(ChaseSample(pose:p,center:player.location,cursor:player.targetPoint,part:player.breakPart))
    }
    let stop = track.firstIndex { $0.part == .protest }!
    let leave = track.firstIndex { $0.part == .leave }!
    let rest = track.firstIndex { $0.part == .relax }!
    let back = track[rest...].firstIndex { $0.part == nil }!
    let wide=ChaseCamera(track[0...stop])
    let face=ChaseCamera(track[stop...leave],withCursor:false,limit:2.66)
    let walk=ChaseCamera(track[leave...rest])
    let bed=ChaseCamera(track[rest...back],withCursor:false,limit:2.32)
    let c=Canvas(1280,720), studio=try Studio(622)
    let samples = [54,stop+48,leave+90,rest+128,back+49]
    let headings = ["再差一点就追上了","哼，不追了。","我去那边玩了","让我自己待一会儿","好啦，再陪你一会儿"]
    let paint = [0x397466,0xAF462B,0x996230,0x735981,0x356964]
    let total = min(track.count,back+168)
    try FileManager.default.createDirectory(atPath:"Preview",withIntermediateDirectories:true)
    for i in 0..<total where movie || samples.contains(i) {
        try autoreleasepool {
            let current = track[i], f=Float(i)
            var focus = wide.focus, scale=wide.scale
            func pan(_ next: ChaseCamera, _ frame: Int, _ before: Float, _ after: Float) {
                let w = smooth(-before,after,f-Float(frame))
                focus += (next.focus-focus)*w
                scale += (next.scale-scale)*w
            }
            pan(face,stop,6,39)
            pan(walk,leave,19,39)
            pan(bed,rest,7,60)
            pan(walk,back,50,7)
            func project(_ point: V2) -> V2 { V2(640,clean ? 360 : 319)+(point-focus)*scale }
            let stage = i<stop ? 0 : i<leave ? 1 : i<rest ? 2 : i<back ? 3 : 4
            c.wash(0xFFF9EE,0xFDF4E4)
            let rect=clean ? c.rect : CGRect(x:34,y:41,width:1212,height:554)
            let g=c.cg
            if !clean {
                c.text("蜜柑",size:38,x:55,y:638,color:0x3C2D24,weight:.heavy)
                c.text("M I K A N   /   2.5",size:20,x:152,y:644,color:0xAA5737,weight:.bold)
                c.text(headings[stage],size:35,x:692,y:640,color:paint[stage],weight:.bold,centered:true)
                for k in 0..<5 {
                    let mark=CGRect(x:1077+CGFloat(29*k),y:649,width:20,height:8)
                    c.tile(mark,radius:4,color:k==stage ? paint[k] : 0xDDD3BE)
                }
            }
            g.saveGState()
            g.addPath(CGPath(roundedRect:rect,cornerWidth:clean ? 0 : 35,cornerHeight:clean ? 0 : 35,transform:nil))
            g.clip()
            c.wash(0xFFEDCF,0xFBE2BE)
            // Faint ground marks keep the strides legible when the camera moves.
            let origin=project(.zero)
            let step=CGFloat(82*scale)
            var x=CGFloat(origin.x).truncatingRemainder(dividingBy:step)
            g.setFillColor(c.color(0xBD7F54,0.22))
            while x<1280 {
                var y=CGFloat(origin.y).truncatingRemainder(dividingBy:step)
                while y<720 {
                    g.fillEllipse(in:CGRect(x:x-2,y:y-2,width:4,height:4))
                    y += step
                }
                x += step
            }
            let center=project(current.center)
            c.cat(try studio.render(current.pose,o),center,o.unit*canvasSpan*scale)
            for k in (0...5).reversed() {
                let p=project(track[max(0,i-k*2)].cursor)
                let radius: CGFloat=k==0 ? 12 : CGFloat(7-k)
                let square=CGRect(x:CGFloat(p.x)-radius,y:CGFloat(p.y)-radius,width:2*radius,height:2*radius)
                if k==0 {
                    g.setFillColor(c.color(0x633626))
                    g.fillEllipse(in:square.insetBy(dx:-3,dy:-3))
                    g.setFillColor(c.color(0xFFFCF1))
                    g.fillEllipse(in:square)
                }
                g.setFillColor(c.color(0xF47632,k==0 ? 1 : 0.18))
                g.fillEllipse(in:k==0 ? square.insetBy(dx:2,dy:2) : square)
            }
            g.restoreGState()
            if clean && i == samples[1] {
                try png(c.cg.makeImage()!,".build/sulk.png")
            } else if !clean, let index=samples.firstIndex(of:i) {
                let name=index==1 ? "Preview/Mikan-Sulk.png" : ".build/sulk-\(index).png"
                try png(c.cg.makeImage()!,name)
            }
            if movie { c.emit() }
        }
    }
}
