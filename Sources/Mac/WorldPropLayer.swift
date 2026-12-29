import QuartzCore
import CoreGraphics
import Foundation

// 和小猫共享屏幕局部坐标，不跟随小猫画布移动或缩放。
final class WorldPropLayer: CALayer {
    private var actor: WorldActor?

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
        guard let sample, sample.kind == .bowl, sample.reveal > 0, sample.opacity > 0 else {
            if !isHidden { isHidden = true; actor = nil }
            return
        }
        actor = sample
        contentsScale = scale
        let unit = CGFloat(sample.scale)
        bounds = CGRect(x:0,y:0,width:2.1*unit,height:2.86*unit)
        position = CGPoint(x:CGFloat(sample.position.x),y:CGFloat(sample.position.y))
        opacity = sample.opacity * sample.reveal
        let pop = CGFloat(0.72 + 0.28*sample.reveal + 0.1*sin(.pi*sample.reveal))
        setAffineTransform(CGAffineTransform(scaleX:pop,y:pop))
        isHidden = false
        setNeedsDisplay()
    }

    override func draw(in ctx: CGContext) {
        guard let actor else { return }
        switch actor.kind {
        case .bowl: drawBowl(actor,in:ctx)
        case .none, .litter, .bird, .yarn: break
        }
    }

    private func drawBowl(_ bowl: WorldActor, in c: CGContext) {
        c.scaleBy(x:bounds.width/100,y:bounds.height/136)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        let cream = CGColor(red:1,green:0.975,blue:0.91,alpha:1)
        let teal = CGColor(red:0.11,green:0.53,blue:0.53,alpha:1)
        let mint = CGColor(red:0.42,green:0.84,blue:0.77,alpha:1)
        let food = CGFloat(bowl.progress)
        c.setStrokeColor(cream)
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
        if food > 0 {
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
}
