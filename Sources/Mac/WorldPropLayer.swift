import QuartzCore
import CoreGraphics
import Foundation

// 和小猫共享屏幕局部坐标，不跟随小猫画布移动或缩放。
final class WorldPropLayer: CALayer {
    private var actor: WorldActor?
    private let cream = CGColor(red:1,green:0.975,blue:0.91,alpha:1)

    override init() {
        super.init()
        isHidden = true
        anchorPoint = CGPoint(x:0.5,y:0.25)
    }

    override init(layer: Any) {
        actor = (layer as? WorldPropLayer)?.actor
        super.init(layer:layer)
    }

    required init?(coder: NSCoder) { fatalError("Programmatic layer") }

    func update(_ sample: WorldActor?, scale: CGFloat) {
        guard let sample, sample.kind != .none, sample.reveal > 0, sample.opacity > 0 else {
            if !isHidden { isHidden = true; actor = nil }
            return
        }
        let repaint = isHidden || contentsScale != scale || actor?.sameDrawing(as:sample) != true
        actor = sample
        if contentsScale != scale { contentsScale = scale }
        let unit = CGFloat(sample.scale)
        // 碗和砂盆把锚点留给盆沿，鸟和球绕身体中心翻向和旋转。
        let size: CGSize
        switch sample.kind {
        case .bowl, .water: size = CGSize(width:2.1,height:2.86); anchorPoint = CGPoint(x:0.5,y:0.25)
        case .litter: size = CGSize(width:4.2,height:2.73); anchorPoint = CGPoint(x:0.5,y:0.21)
        case .bird: size = CGSize(width:1.95,height:1.65); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .yarn: size = CGSize(width:2.42,height:1.42); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .cup,.pill: size = CGSize(width:1.85,height:1.85); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .heart: size = CGSize(width:0.92,height:0.84); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .laser: size = CGSize(width:0.68,height:0.68); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .feather: size = CGSize(width:2.12,height:2.12); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .butterfly: size = CGSize(width:1.1,height:0.96); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .fish:
            let height = max(1.42,CGFloat(sample.progress)+0.71)
            size = CGSize(width:1.82,height:height)
            anchorPoint = CGPoint(x:0.5,y:0.71/height)
        case .box: size = CGSize(width:4.15,height:2.72); anchorPoint = CGPoint(x:0.5,y:0.33)
        case .paper,.leaf,.bug: size = CGSize(width:1.72,height:1.72); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .sunshine: size = CGSize(width:4.38,height:2.95); anchorPoint = CGPoint(x:0.5,y:0.5)
        case .none: return
        }
        bounds = CGRect(x:0,y:0,width:size.width*unit,height:size.height*unit)
        position = CGPoint(x:CGFloat(sample.position.x),y:CGFloat(sample.position.y))
        opacity = sample.opacity * sample.reveal
        let pop = CGFloat(sample.pop)
        setAffineTransform(CGAffineTransform(scaleX:pop,y:pop))
        isHidden = false
        if repaint { setNeedsDisplay() }
    }

    override func draw(in ctx: CGContext) {
        guard let actor else { return }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(cream)
        switch actor.kind {
        case .bowl, .water: drawBowl(actor,in:ctx)
        case .litter: drawLitter(actor,in:ctx)
        case .bird: drawBird(actor,in:ctx)
        case .yarn: drawYarn(actor,in:ctx)
        case .cup,.pill: drawReminder(actor,in:ctx)
        case .heart: drawHeart(in:ctx)
        case .laser,.feather: drawWand(actor,in:ctx)
        case .butterfly: drawButterfly(actor,in:ctx)
        case .fish: drawFish(actor,in:ctx)
        case .box: drawBox(actor,in:ctx)
        case .paper,.leaf,.sunshine,.bug: drawFind(actor,in:ctx)
        case .none: break
        }
    }

    private func drawFind(_ prop: WorldActor, in c: CGContext) {
        let unit = CGFloat(prop.scale)
        let phase = CGFloat(prop.phase)
        c.translateBy(x:bounds.midX,y:bounds.midY)
        c.scaleBy(x:unit/64,y:unit/64)
        func polygon(_ points: [CGPoint], fill: CGColor, stroke: CGColor, width: CGFloat) {
            c.setFillColor(fill)
            c.setStrokeColor(stroke)
            c.setLineWidth(width)
            c.addLines(between:points)
            c.closePath()
            c.drawPath(using:.fillStroke)
        }
        let gold = CGColor(red:1,green:0.74,blue:0.22,alpha:1)
        let ink = CGColor(red:0.18,green:0.15,blue:0.25,alpha:1)
        let fold = CGColor(red:0.52,green:0.63,blue:0.72,alpha:1)
        switch prop.kind {
        case .paper:
            c.rotate(by:phase)
            let paper = CGColor(red:0.97,green:0.98,blue:1,alpha:1)
            let shade = CGColor(red:0.74,green:0.85,blue:0.91,alpha:1)
            let points = [CGPoint(x:-29,y:-4),CGPoint(x:-22,y:19),CGPoint(x:-4,y:28),
                          CGPoint(x:18,y:22),CGPoint(x:29,y:5),CGPoint(x:21,y:-17),
                          CGPoint(x:6,y:-27),CGPoint(x:-18,y:-21)]
            polygon(points,fill:paper,stroke:cream,width:8)
            polygon(points,fill:paper,stroke:fold,width:2.4)
            polygon([points[0],CGPoint(x:-5,y:4),points[7]],fill:shade,stroke:fold,width:1.55)
            polygon([points[3],CGPoint(x:10,y:0),points[5],points[4]],fill:shade,stroke:fold,width:1.55)
            polygon([points[7],CGPoint(x:7,y:-10),points[5],points[6]],fill:shade,stroke:fold,width:1.55)
            c.move(to:CGPoint(x:-5,y:4))
            c.addLines(between:[CGPoint(x:-17,y:16),CGPoint(x:6,y:11)])
            c.strokePath()
        case .leaf:
            c.rotate(by:0.43*sin(phase)-0.31)
            let rib = CGColor(red:0.72,green:0.37,blue:0.08,alpha:1)
            for width: CGFloat in [8,2.3] {
                c.setLineWidth(width)
                c.setStrokeColor(width > 3 ? cream : rib)
                c.setFillColor(gold)
                c.move(to:CGPoint(x:0,y:-15))
                c.addCurve(to:CGPoint(x:-37,y:18),control1:CGPoint(x:-22,y:-10),control2:CGPoint(x:-31,y:4))
                c.addQuadCurve(to:CGPoint(x:-4,y:32),control:CGPoint(x:-23,y:34))
                c.addLine(to:CGPoint(x:1,y:18))
                c.addLine(to:CGPoint(x:6,y:32))
                c.addQuadCurve(to:CGPoint(x:38,y:14),control:CGPoint(x:26,y:33))
                c.addQuadCurve(to:CGPoint(x:0,y:-15),control:CGPoint(x:20,y:-8))
                c.drawPath(using:.fillStroke)
                c.move(to:CGPoint(x:0,y:-15))
                c.addQuadCurve(to:CGPoint(x:7,y:-40),control:CGPoint(x:-4,y:-29))
                c.strokePath()
            }
            for dx in [-22,-9,12,25] {
                c.move(to:CGPoint(x:0,y:-13))
                c.addLine(to:CGPoint(x:dx,y:18))
                c.strokePath()
            }
        case .sunshine:
            // Very low alpha and no hard outline, even behind small text.
            c.rotate(by:0.13)
            c.scaleBy(x:1,y:0.54)
            let colors = [CGColor(red:1,green:0.86,blue:0.49,alpha:0.22),
                          CGColor(red:1,green:0.78,blue:0.38,alpha:0.14),
                          CGColor(red:1,green:0.72,blue:0.33,alpha:0)]
            if let g = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,locations:[0,0.62,1]) {
                c.drawRadialGradient(g,startCenter:.zero,startRadius:0,endCenter:.zero,endRadius:132,options:[])
            }
        case .bug:
            c.rotate(by:0.17*sin(phase))
            for s: CGFloat in [-1,1] {
                for j in -1...1 {
                    c.setStrokeColor(ink)
                    c.setLineWidth(4.4)
                    let y = CGFloat(j)*14
                    c.move(to:CGPoint(x:13*s,y:y))
                    c.addLine(to:CGPoint(x:27*s,y:y+sin(phase*2+y)*6))
                    c.strokePath()
                }
            }
            c.setFillColor(ink)
            c.fillEllipse(in:CGRect(x:-14,y:6,width:28,height:25))
            c.setFillColor(CGColor(red:0.87,green:0.32,blue:0.24,alpha:1))
            c.setStrokeColor(ink)
            c.setLineWidth(3)
            c.addEllipse(in:CGRect(x:-19,y:-25,width:38,height:42))
            c.drawPath(using:.fillStroke)
            c.setFillColor(ink)
            for s: CGFloat in [-1,1] { c.fillEllipse(in:CGRect(x:8*s-4,y:-11,width:8,height:8)) }
            c.setFillColor(cream)
            c.fill(CGRect(x:-2,y:-7,width:4,height:17))
            c.fillEllipse(in:CGRect(x:-3,y:-16,width:6,height:6))
        default: break
        }
    }

    private func drawReminder(_ prop: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/100,y:bounds.height/100)
        let wave = sin(CGFloat(prop.phase)*2 * .pi)
        c.setLineWidth(7)
        if prop.kind == .cup {
            let glass = CGMutablePath()
            glass.move(to:CGPoint(x:14,y:86))
            glass.addLine(to:CGPoint(x:86,y:86))
            glass.addLine(to:CGPoint(x:78,y:19))
            glass.addQuadCurve(to:CGPoint(x:69,y:11),control:CGPoint(x:77,y:11))
            glass.addLine(to:CGPoint(x:31,y:11))
            glass.addQuadCurve(to:CGPoint(x:22,y:19),control:CGPoint(x:23,y:11))
            glass.closeSubpath()
            c.setFillColor(CGColor(red:0.68,green:0.90,blue:0.98,alpha:1))
            c.addPath(glass)
            c.drawPath(using:.fillStroke)
            c.addPath(glass)
            c.clip()
            c.setFillColor(CGColor(red:0.18,green:0.63,blue:0.86,alpha:1))
            c.move(to:CGPoint(x:0,y:54))
            c.addCurve(to:CGPoint(x:100,y:54),control1:CGPoint(x:35,y:54+wave*22),control2:CGPoint(x:65,y:54-wave*22))
            c.addLine(to:CGPoint(x:100,y:0))
            c.addLine(to:.zero)
            c.fillPath()
            c.setFillColor(cream)
            c.fillEllipse(in:CGRect(x:56,y:31+wave*4,width:9,height:9))
            c.setLineWidth(5)
            c.move(to:CGPoint(x:31,y:68))
            c.addLine(to:CGPoint(x:34,y:43))
            c.strokePath()
        } else {
            c.saveGState()
            c.translateBy(x:51,y:46)
            c.rotate(by:0.77)
            let capsule = CGPath(roundedRect:CGRect(x:-43,y:-19,width:86,height:38),
                                 cornerWidth:19,cornerHeight:19,transform:nil)
            c.setFillColor(CGColor(red:1,green:0.38,blue:0.36,alpha:1))
            c.addPath(capsule)
            c.drawPath(using:.fillStroke)
            c.addPath(capsule)
            c.clip()
            c.setFillColor(CGColor(red:1,green:0.77,blue:0.32,alpha:1))
            c.fill(CGRect(x:0,y:-20,width:44,height:40))
            c.setLineWidth(4)
            c.move(to:CGPoint(x:0,y:19))
            c.addLine(to:CGPoint(x:0,y:-19))
            c.strokePath()
            c.restoreGState()
            c.translateBy(x:21,y:78)
            c.scaleBy(x:1+0.23*wave,y:1+0.23*wave)
            c.setLineWidth(4)
            c.setFillColor(CGColor(red:1,green:0.68,blue:0.12,alpha:1))
            c.addLines(between:[CGPoint(x:0,y:14),CGPoint(x:4,y:4),CGPoint(x:13,y:0),CGPoint(x:4,y:-4),
                                CGPoint(x:0,y:-14),CGPoint(x:-4,y:-4),CGPoint(x:-13,y:0),CGPoint(x:-4,y:4)])
            c.closePath()
            c.drawPath(using:.fillStroke)
        }
    }

    private func drawWand(_ item: WorldActor, in c: CGContext) {
        c.translateBy(x:bounds.midX,y:bounds.midY)
        c.scaleBy(x:bounds.width/100,y:bounds.height/100)
        if item.kind == .laser {
            let radius = 34+7*CGFloat(sin(6*item.phase))
            c.setFillColor(CGColor(red:1,green:0.08,blue:0.20,alpha:0.23))
            c.fillEllipse(in:CGRect(x:-radius,y:-radius,width:2*radius,height:2*radius))
            c.setFillColor(CGColor(red:1,green:0.09,blue:0.21,alpha:1))
            c.fillEllipse(in:CGRect(x:-20,y:-20,width:40,height:40))
            c.setFillColor(cream)
            c.fillEllipse(in:CGRect(x:-12,y:-6,width:15,height:15))
            return
        }
        // Each vane swings about the gold crimp rather than its centre.
        c.translateBy(x:0,y:19)
        c.rotate(by:CGFloat(item.phase)*0.44)
        let coral = CGColor(red:0.98,green:0.45,blue:0.39,alpha:1)
        let sea = CGColor(red:0.15,green:0.65,blue:0.62,alpha:1)
        for i in 0..<2 {
            c.saveGState()
            c.rotate(by:i == 0 ? -0.44 : 0.43)
            if i == 0 { c.scaleBy(x:0.93,y:0.81) }
            c.setLineWidth(3)
            c.setStrokeColor(cream)
            c.setFillColor(i == 0 ? coral : sea)
            c.move(to:.zero)
            c.addCurve(to:CGPoint(x:-5,y:-55),control1:CGPoint(x:-22,y:-15),control2:CGPoint(x:-8,y:-46))
            c.addQuadCurve(to:CGPoint(x:11,y:-28),control:CGPoint(x:10,y:-44))
            c.addLine(to:CGPoint(x:4,y:-30))
            c.addLine(to:CGPoint(x:11,y:-22))
            c.addQuadCurve(to:.zero,control:CGPoint(x:12,y:-9))
            c.drawPath(using:.fillStroke)
            c.setLineWidth(1.8)
            c.move(to:.zero)
            c.addQuadCurve(to:CGPoint(x:-4,y:-44),control:CGPoint(x:3,y:-20))
            c.strokePath()
            c.restoreGState()
        }
        c.setFillColor(CGColor(red:1,green:0.78,blue:0.22,alpha:1))
        c.fillEllipse(in:CGRect(x:-6,y:-6,width:12,height:12))
        c.setLineWidth(2.5)
        c.strokeEllipse(in:CGRect(x:-6,y:-6,width:12,height:12))
    }

    private func drawButterfly(_ insect: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/100,y:bounds.height/88)
        c.translateBy(x:50,y:39)
        let brown = CGColor(red:0.35,green:0.19,blue:0.12,alpha:1)
        let gold = CGColor(red:1,green:0.76,blue:0.16,alpha:1)
        let orange = CGColor(red:1,green:0.48,blue:0.13,alpha:1)
        let open = 0.76 + 0.24*sin(CGFloat(insect.phase)*18)
        let wing = open*(1-CGFloat(insect.progress)*0.42)
        for side: CGFloat in [-1,1] {
            c.saveGState()
            c.scaleBy(x:side,y:1)
            c.setLineWidth(3)
            c.setStrokeColor(brown)
            c.move(to:CGPoint(x:1,y:12))
            c.addQuadCurve(to:CGPoint(x:10,y:34),control:CGPoint(x:1,y:31))
            c.strokePath()
            c.scaleBy(x:wing,y:1)
            c.setStrokeColor(cream)
            c.setLineWidth(5)
            c.setFillColor(orange)
            c.addEllipse(in:CGRect(x:2,y:-31,width:32,height:35))
            c.drawPath(using:.fillStroke)
            c.setFillColor(gold)
            c.move(to:CGPoint(x:3,y:-4))
            c.addCurve(to:CGPoint(x:44,y:31),control1:CGPoint(x:7,y:22),control2:CGPoint(x:37,y:45))
            c.addQuadCurve(to:CGPoint(x:3,y:-4),control:CGPoint(x:55,y:-1))
            c.drawPath(using:.fillStroke)
            c.setFillColor(cream)
            c.fillEllipse(in:CGRect(x:22,y:12,width:11,height:12))
            c.restoreGState()
        }
        c.setFillColor(brown)
        c.fillEllipse(in:CGRect(x:-5,y:-16,width:10,height:35))
    }

    private func drawFish(_ fish: WorldActor, in c: CGContext) {
        let unit = CGFloat(fish.scale)
        c.translateBy(x:bounds.midX,y:0.71*unit)
        if fish.progress > 0 {
            c.setLineWidth(max(1,unit*0.05))
            c.setStrokeColor(CGColor(gray:0.35,alpha:0.9))
            c.move(to:.zero)
            c.addLine(to:CGPoint(x:-0.28*unit*CGFloat(sin(4.6*fish.phase)),y:unit*CGFloat(fish.progress)))
            c.strokePath()
        }
        c.scaleBy(x:unit/64,y:unit/64)
        c.rotate(by:0.23*sin(CGFloat(fish.phase)*4.6))
        c.scaleBy(x:-CGFloat(fish.facing),y:1)
        let blue = CGColor(red:0.16,green:0.53,blue:0.74,alpha:1)
        c.setFillColor(blue)
        c.setStrokeColor(cream)
        c.setLineWidth(5)
        c.move(to:CGPoint(x:-19,y:0))
        c.addLine(to:CGPoint(x:-47,y:21))
        c.addQuadCurve(to:CGPoint(x:-47,y:-21),control:CGPoint(x:-40,y:0))
        c.closePath()
        c.drawPath(using:.fillStroke)
        c.move(to:CGPoint(x:-13,y:17))
        c.addLine(to:CGPoint(x:-9,y:32))
        c.addLine(to:CGPoint(x:14,y:19))
        c.drawPath(using:.fillStroke)
        c.setFillColor(CGColor(red:0.42,green:0.78,blue:0.94,alpha:1))
        c.addEllipse(in:CGRect(x:-27,y:-24,width:73,height:48))
        c.drawPath(using:.fillStroke)
        c.setFillColor(cream)
        c.fillEllipse(in:CGRect(x:-14,y:-23,width:51,height:14))
        c.setFillColor(CGColor(gray:0.14,alpha:1))
        c.fillEllipse(in:CGRect(x:20,y:0,width:12,height:13))
        c.setFillColor(cream)
        c.fillEllipse(in:CGRect(x:26,y:6,width:4,height:4))
        c.setStrokeColor(blue)
        c.setLineWidth(3)
        for x: CGFloat in [-12,0] {
            c.move(to:CGPoint(x:x,y:9))
            c.addQuadCurve(to:CGPoint(x:x,y:-7),control:CGPoint(x:x+6,y:1))
            c.strokePath()
        }
    }

    private func drawBox(_ box: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/168,y:bounds.height/110)
        // Raise the rim while keeping the feet of the box on the floor.
        let h = 53+15*CGFloat(box.progress)
        let ink = CGColor(red:0.55,green:0.29,blue:0.14,alpha:1)
        c.setLineWidth(6)
        c.setFillColor(CGColor(red:0.86,green:0.56,blue:0.30,alpha:1))
        c.addPath(CGPath(roundedRect:CGRect(x:20,y:5,width:128,height:h-5),
                         cornerWidth:6,cornerHeight:6,transform:nil))
        c.drawPath(using:.fillStroke)
        c.setFillColor(CGColor(red:0.99,green:0.76,blue:0.47,alpha:1))
        for side: CGFloat in [-1,1] {
            c.saveGState()
            c.translateBy(x:84,y:h)
            c.scaleBy(x:side,y:1)
            c.move(to:CGPoint(x:32,y:0))
            c.addLine(to:CGPoint(x:64,y:0))
            c.addLine(to:CGPoint(x:79,y:17))
            c.addLine(to:CGPoint(x:45,y:13))
            c.closePath()
            c.drawPath(using:.fillStroke)
            c.restoreGState()
        }
        // Folded lip, a short strip of tape, and a centered paw stamp.
        c.setFillColor(CGColor(red:0.99,green:0.77,blue:0.48,alpha:1))
        c.fill(CGRect(x:24,y:h-9,width:120,height:5))
        c.fill(CGRect(x:43,y:h-20,width:12,height:13))
        c.translateBy(x:84,y:h/2-1)
        c.setFillColor(ink)
        c.fillEllipse(in:CGRect(x:-10,y:-7,width:20,height:13))
        for x: CGFloat in [-10,0,10] {
            c.fillEllipse(in:CGRect(x:x-3,y:x == 0 ? 9 : 6,width:6,height:7))
        }
    }

    private func drawHeart(in c: CGContext) {
        c.scaleBy(x:bounds.width/48,y:bounds.height/44)
        c.setFillColor(CGColor(red:1,green:0.35,blue:0.46,alpha:1))
        c.setLineWidth(4)
        c.move(to:CGPoint(x:24,y:4))
        c.addCurve(to:CGPoint(x:24,y:34),control1:CGPoint(x:-18,y:29),control2:CGPoint(x:13,y:51))
        c.addCurve(to:CGPoint(x:24,y:4),control1:CGPoint(x:35,y:51),control2:CGPoint(x:66,y:29))
        c.closePath()
        c.drawPath(using:.fillStroke)
    }

    private func drawBowl(_ bowl: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/100,y:bounds.height/136)
        let water = bowl.kind == .water
        let teal = water ? CGColor(red:0.18,green:0.44,blue:0.72,alpha:1) : CGColor(red:0.11,green:0.53,blue:0.53,alpha:1)
        let mint = water ? CGColor(red:0.53,green:0.81,blue:1,alpha:1) : CGColor(red:0.42,green:0.84,blue:0.77,alpha:1)
        let food = water ? 0 : CGFloat(bowl.progress)
        c.setLineWidth(5)
        for i in 0..<3 {
            let t = (CGFloat(bowl.phase)*0.85 + CGFloat(i)/3).truncatingRemainder(dividingBy:1)
            let x = 29 + CGFloat(i)*21, y = 68 + 37*t
            c.setAlpha(sin(.pi*t) * min(1,food*5))
            c.move(to:CGPoint(x:x,y:y))
            c.addCurve(to:CGPoint(x:x+3,y:y+24),control1:CGPoint(x:x-16,y:y+10),
                       control2:CGPoint(x:x+13,y:y+12))
            c.strokePath()
        }
        c.setAlpha(1)
        c.move(to:CGPoint(x:9,y:43))
        c.addLine(to:CGPoint(x:19,y:15))
        c.addQuadCurve(to:CGPoint(x:81,y:15),control:CGPoint(x:50,y:3))
        c.addLine(to:CGPoint(x:91,y:43))
        c.closePath()
        c.setLineWidth(9)
        c.setFillColor(teal)
        c.drawPath(using:.fillStroke)
        let rim = CGRect(x:8,y:30,width:84,height:28)
        c.setFillColor(mint)
        c.fillEllipse(in:rim)
        c.setLineWidth(6)
        c.strokeEllipse(in:rim)
        c.setFillColor(teal)
        c.fillEllipse(in:rim.insetBy(dx:6,dy:6))
        if water {
            let level = CGFloat(bowl.progress)
            let surface = CGRect(x:17,y:36,width:66,height:7+10*level)
            c.setFillColor(CGColor(red:0.41,green:0.88,blue:1,alpha:1))
            c.fillEllipse(in:surface)
            c.setLineWidth(2.8)
            let pulse = CGFloat(bowl.phase.truncatingRemainder(dividingBy:0.32)/0.32)
            let ripple = level < 1 ? pulse : 0.58
            c.setAlpha(1-0.65*ripple)
            c.strokeEllipse(in:surface.insetBy(dx:21-17*ripple,dy:2.7-1.7*ripple))
            c.setAlpha(1)
            c.setFillColor(cream)
            c.fillEllipse(in:CGRect(x:27,y:42,width:10,height:4))
            if level < 1 && level > 0.37 {
                for sign: CGFloat in [-1,1] {
                    let x = 50+sign*(13+14*pulse)
                    let y = 46+20*4*pulse*(1-pulse)
                    c.fillEllipse(in:CGRect(x:x,y:y,width:4,height:6))
                }
            }
        } else if food > 0 {
            c.saveGState()
            c.translateBy(x:50,y:43)
            c.scaleBy(x:min(1,food*2.4),y:food)
            c.setFillColor(CGColor(red:0.64,green:0.31,blue:0.14,alpha:1))
            c.fillEllipse(in:CGRect(x:-33,y:-4,width:66,height:26))
            c.setFillColor(CGColor(red:0.99,green:0.66,blue:0.26,alpha:1))
            for (x,y) in [(-23,8),(-10,15),(3,18),(19,11),(8,4),(-8,4)] {
                c.fillEllipse(in:CGRect(x:x-5,y:y-4,width:10,height:9))
            }
            c.restoreGState()
        }
        c.setFillColor(cream)
        c.fillEllipse(in:CGRect(x:43,y:14,width:14,height:10))
        for x in [39,47,55] {
            c.fillEllipse(in:CGRect(x:x,y:24,width:6,height:6))
        }
    }

    private func drawLitter(_ tray: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/160,y:bounds.height/126)
        let blue = CGColor(red:0.32,green:0.56,blue:0.74,alpha:1)
        let rim = CGColor(red:0.65,green:0.83,blue:0.94,alpha:1)
        let sand = CGColor(red:0.98,green:0.81,blue:0.56,alpha:1)
        c.setLineWidth(6)
        let lip: CGFloat = 37
        c.addPath(CGPath(roundedRect:CGRect(x:9,y:4,width:142,height:lip+14),cornerWidth:14,cornerHeight:14,transform:nil))
        c.setFillColor(blue)
        c.drawPath(using:.fillStroke)
        c.setFillColor(CGColor(red:0.39,green:0.66,blue:0.84,alpha:1))
        c.addPath(CGPath(roundedRect:CGRect(x:12,y:14,width:136,height:lip-6),cornerWidth:11,cornerHeight:11,transform:nil))
        c.fillPath()
        c.addPath(CGPath(roundedRect:CGRect(x:5,y:lip,width:150,height:23),cornerWidth:11,cornerHeight:11,transform:nil))
        c.setFillColor(rim)
        c.drawPath(using:.fillStroke)
        c.setFillColor(sand)
        c.fillEllipse(in:CGRect(x:14,y:lip+6,width:132,height:13))
        c.setFillColor(CGColor(red:0.83,green:0.56,blue:0.29,alpha:0.72))
        for x: CGFloat in [42,58,79,90,107,117] {
            c.fillEllipse(in:CGRect(x:x,y:lip+11+2*cos(x),width:3.8,height:2.6))
        }
        c.setFillColor(cream)
        c.fillEllipse(in:CGRect(x:67,y:19,width:26,height:7))
        if tray.progress == 0.3 || tray.progress == 0.9 {
            let side: CGFloat = tray.progress < 0.5 ? -1 : 1
            for i in 0..<4 {
                let t = (CGFloat(tray.phase)*2.22 + CGFloat(i)*0.25).truncatingRemainder(dividingBy:1)
                let x = 80 + side*(22+44*t)
                let y = lip + 15 + (32+6*CGFloat(i))*4*t*(1-t)
                c.setFillColor(sand)
                c.setLineWidth(2)
                c.addEllipse(in:CGRect(x:x-3,y:y-3,width:7,height:7))
                c.drawPath(using:.fillStroke)
            }
        } else if tray.progress == 0.6 {
            let y = lip + 50 + 3*sin(CGFloat(tray.phase)*5)
            c.move(to:CGPoint(x:136,y:y+13))
            c.addCurve(to:CGPoint(x:136,y:y-9),control1:CGPoint(x:132,y:y+7),control2:CGPoint(x:119,y:y-8))
            c.addCurve(to:CGPoint(x:136,y:y+13),control1:CGPoint(x:153,y:y-8),control2:CGPoint(x:140,y:y+7))
            c.setLineWidth(3)
            c.setFillColor(CGColor(red:0.33,green:0.75,blue:0.94,alpha:1))
            c.drawPath(using:.fillStroke)
        }
    }

    private func drawBird(_ bird: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/112,y:bounds.height/96)
        if bird.facing < 0 { c.translateBy(x:112,y:0); c.scaleBy(x:-1,y:1) }
        if let depth = bird.peck {
            // Pivot over planted toes. The folded wing and tail follow
            // the body while the feet remain at the same screen position.
            c.setStrokeColor(CGColor(red:0.86,green:0.41,blue:0.13,alpha:1))
            c.setLineWidth(4)
            for x: CGFloat in [45,66] {
                c.move(to:CGPoint(x:x,y:19))
                c.addLine(to:CGPoint(x:x+1,y:4))
                c.addLine(to:CGPoint(x:x+10,y:4))
                c.strokePath()
            }
            c.setStrokeColor(cream)
            c.translateBy(x:59,y:31)
            c.rotate(by:CGFloat(depth) * -0.84)
            c.translateBy(x:-59,y:-31)
        }
        let wing = CGColor(red:0.16,green:0.45,blue:0.70,alpha:1)
        c.setLineWidth(5)
        c.move(to:CGPoint(x:42,y:29))
        c.addLine(to:CGPoint(x:5,y:49))
        c.addQuadCurve(to:CGPoint(x:34,y:21),control:CGPoint(x:8,y:25))
        c.setFillColor(wing)
        c.drawPath(using:.fillStroke)
        c.move(to:CGPoint(x:81,y:45))
        c.addLine(to:CGPoint(x:108,y:54))
        c.addLine(to:CGPoint(x:85,y:63))
        c.setFillColor(CGColor(red:1,green:0.56,blue:0.16,alpha:1))
        c.drawPath(using:.fillStroke)
        c.setFillColor(CGColor(red:0.37,green:0.75,blue:0.95,alpha:1))
        c.addEllipse(in:CGRect(x:24,y:10,width:69,height:71))
        c.drawPath(using:.fillStroke)
        c.setFillColor(cream)
        c.fillEllipse(in:CGRect(x:39,y:11,width:48,height:34))
        c.setFillColor(CGColor(gray:0.13,alpha:1))
        c.fillEllipse(in:CGRect(x:66,y:48,width:16,height:18))
        c.setFillColor(cream)
        c.fillEllipse(in:CGRect(x:74,y:57,width:5,height:6))
        c.translateBy(x:50,y:40)
        c.rotate(by:bird.peck != nil ? 0.14 : -0.5-0.73*sin(CGFloat(bird.phase)*22))
        c.setFillColor(wing)
        c.fillEllipse(in:CGRect(x:-39,y:-12,width:44,height:26))
    }

    private func drawYarn(_ ball: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/174,y:bounds.height/102)
        c.translateBy(x:87,y:0)
        let coral = CGColor(red:0.94,green:0.34,blue:0.32,alpha:1)
        let thread = CGMutablePath()
        let behind: CGFloat = ball.rollingLeft ? 1 : -1
        thread.move(to:CGPoint(x:0,y:18))
        thread.addCurve(to:CGPoint(x:behind*80,y:11),control1:CGPoint(x:behind*45,y:-12),
                        control2:CGPoint(x:behind*56,y:31))
        c.setLineWidth(12)
        c.addPath(thread)
        c.strokePath()
        c.setLineWidth(6)
        c.setStrokeColor(coral)
        c.addPath(thread)
        c.strokePath()
        c.translateBy(x:0,y:51)
        c.rotate(by:-CGFloat(ball.phase))
        c.setStrokeColor(cream)
        c.setFillColor(coral)
        c.addEllipse(in:CGRect(x:-44,y:-44,width:88,height:88))
        c.drawPath(using:.fillStroke)
        c.addEllipse(in:CGRect(x:-40,y:-40,width:80,height:80))
        c.clip()
        c.setStrokeColor(CGColor(red:1,green:0.7,blue:0.65,alpha:1))
        c.setLineWidth(4)
        for y in stride(from:-44,through:34,by:13) {
            let h = CGFloat(y)
            c.move(to:CGPoint(x:-42,y:h))
            c.addQuadCurve(to:CGPoint(x:44,y:h+32),control:CGPoint(x:-4,y:h-15))
            c.strokePath()
        }
        for x: CGFloat in [-25,-12,1] {
            c.move(to:CGPoint(x:x-13,y:40))
            c.addQuadCurve(to:CGPoint(x:x+39,y:-42),control:CGPoint(x:x+29,y:18))
            c.strokePath()
        }
    }
}
