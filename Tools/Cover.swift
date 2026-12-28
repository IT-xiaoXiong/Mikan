import AppKit
import CoreText

// Both actors run the desktop simulator. The two cameras follow their roots.
private struct Actor {
    let options: Options
    let mouse: V2
    var motion = Motion()

    init(_ cat: Coat) {
        options = Options(size: 160, coatIndex: cat.rawValue, sleepDelay: cat.longHair ? 4.05 : 20)
        // The opposite screen edges make the cats settle facing one another.
        mouse = V2(cat.longHair ? 400 : 1150, 260)
        for _ in 0..<720 { advance() }
    }

    mutating func advance() {
        motion.step(0.01, mouse: mouse, bounds: V4(0,0,1200,740), options: options)
    }

    mutating func tap(_ button: Int) {
        motion.button(button, down:true, at:mouse)
        motion.button(button, down:false, at:mouse)
    }
}

private func masthead(_ c: Canvas) -> CGImage {
    let g = c.cg
    let colors = [c.color(0xFFE1BF), c.color(0xFFF1CF), c.color(0xE0EFE3)] as CFArray
    let sky = CGGradient(colorsSpace:Canvas.rgb, colors:colors, locations:[0,0.48,1])!
    g.drawLinearGradient(sky, start:CGPoint(x:0,y:70), end:CGPoint(x:c.w,y:210), options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    for (x,y,r) in [(68,244,15),(305,198,9),(727,260,14),(976,115,9),(621,79,7),(94,67,7)] {
        c.sprinkle(x:CGFloat(x),y:CGFloat(y),r:CGFloat(r))
    }
    let face = NSFont.systemFont(ofSize:104,weight:.heavy)
    let font = NSFont(descriptor:face.fontDescriptor.withDesign(.rounded) ?? face.fontDescriptor, size:104) ?? face
    let word = NSAttributedString(string:"Mikan",attributes:[.font:font,.kern:-3,
        .foregroundColor:NSColor(cgColor:c.color(0x20473E))!])
    let line = CTLineCreateWithAttributedString(word)
    let origin = 512 - CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil)) / 2
    g.textPosition = CGPoint(x:origin,y:135)
    CTLineDraw(line,g)
    let ix = origin + (CTLineGetOffsetForStringIndex(line,1,nil) + CTLineGetOffsetForStringIndex(line,2,nil))/2 - 1.5
    g.setFillColor(c.color(0xF18A3A))
    g.fillEllipse(in:CGRect(x:ix-13,y:196,width:26,height:26))
    g.setFillColor(c.color(0x40896D))
    g.move(to:CGPoint(x:ix-1,y:224))
    g.addQuadCurve(to:CGPoint(x:ix+21,y:237),control:CGPoint(x:ix+2,y:239))
    g.addQuadCurve(to:CGPoint(x:ix-1,y:224),control:CGPoint(x:ix+19,y:222))
    g.fillPath()
    c.text("蜜  柑",size:25,x:512,y:85,color:0x426759,weight:.bold,centered:true)
    g.setStrokeColor(c.color(0x426759,0.45))
    g.setLineWidth(2)
    g.setLineCap(.round)
    for a in [436,560] {
        g.move(to:CGPoint(x:a,y:94))
        g.addLine(to:CGPoint(x:a+28,y:94))
        g.strokePath()
    }
    c.text("macOS   ·   Windows",size:19,x:512,y:48,color:0x396354,weight:.semibold,centered:true)
    return g.makeImage()!
}

private func cursor(_ c: Canvas, _ point: CGPoint, _ press: CGFloat) {
    let g = c.cg
    g.saveGState()
    g.translateBy(x:point.x,y:point.y)
    if press > 0 && press < 1 {
        let radius = 10 + 20 * press
        g.setLineWidth(3)
        g.setStrokeColor(c.color(0xEF8229,1-press))
        g.strokeEllipse(in:CGRect(x:-radius,y:-radius,width:radius*2,height:radius*2))
    }
    g.rotate(by:0.17)
    g.move(to:.zero)
    for (x,y) in [(0,-27),(7,-20),(13,-32),(19,-29),(13,-17),(23,-16)] {
        g.addLine(to:CGPoint(x:x,y:y))
    }
    g.closePath()
    g.setFillColor(c.color(0x23574C))
    g.setStrokeColor(c.color(0xFFFFFF))
    g.setLineWidth(3)
    g.setLineJoin(.round)
    g.drawPath(using:.fillStroke)
    g.restoreGState()
}

func cover() throws {
    let studio = try Studio(508)
    let c = Canvas(1024,320)
    let backdrop = masthead(c)
    var mikan = Actor(.apricot), ginkgo = Actor(.ginkgo)
    for frame in 0..<175 {
        try autoreleasepool {
            if frame == 28 || frame == 47 { mikan.tap(frame == 28 ? 0 : 1) }
            if frame == 31 { ginkgo.motion.arouse() }
            for _ in 0..<4 { mikan.advance(); ginkgo.advance() }

            c.cg.draw(backdrop,in:c.rect)
            func draw(_ actor: Actor, x: CGFloat, side: CGFloat) throws {
                let image = try studio.render(actor.motion.pose,actor.options)
                c.cg.draw(image,in:CGRect(x:x-side/2,y:141-side/2,width:side,height:side))
            }
            try draw(mikan, x:183, side:440)
            try draw(ginkgo, x:833, side:396)
            let t = Float(frame) / 25
            let swoop = window(t,0.32,1.32,2.07,3.42)
            let f = CGFloat(swoop)
            let point = CGPoint(x:343-78*f,y:115-59*f+CGFloat(8*sin(t*tau/7)))
            cursor(c,point,CGFloat(sat((t-(frame<47 ? 1.30 : 2.06))/0.43)))
            if frame == 0 { try png(c.cg.makeImage()!,"docs/media/cover.png") }
            let pixels = Data(bytesNoCopy:c.cg.data!,count:c.w*c.h*4,deallocator:.none)
            FileHandle.standardOutput.write(pixels)
        }
    }
}
