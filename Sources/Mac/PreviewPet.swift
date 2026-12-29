import AppKit
import SwiftUI
import QuartzCore

struct PreviewPet: NSViewRepresentable {
    let renderer: Renderer
    var options: Options
    var demo: Demo

    final class Loop {
        var timer: Timer?
        var begin=CACurrentMediaTime()
        var cycle=PreviewCycle()
        deinit { timer?.invalidate() }
    }
    func makeCoordinator() -> Loop { Loop() }
    func makeNSView(context: Context) -> PetView {
        let fixedCamera = demo == .topPeek || demo == .topJump
        let pet=PetView(renderer,onDesktop:fixedCamera)
        let loop=context.coordinator
        let notch = CAGradientLayer()
        let bezel = CAGradientLayer()
        if fixedCamera {
            let graphite = CGColor(gray:0.16,alpha:1)
            bezel.colors = [CGColor(gray:0.16,alpha:0),graphite,graphite]
            bezel.locations = [0,0.8,1]
            bezel.cornerRadius = 15
            bezel.masksToBounds = true
            let glass = CAGradientLayer()
            glass.colors = [CGColor(gray:0.95,alpha:1),CGColor(gray:0.88,alpha:1)]
            glass.cornerRadius = 10
            bezel.addSublayer(glass)
            notch.colors = [CGColor(gray:0.10,alpha:1),graphite]
            notch.cornerRadius = 13
            notch.cornerCurve = .continuous
            notch.maskedCorners = [.layerMinXMinYCorner,.layerMaxXMinYCorner]
            let lens = CALayer()
            lens.backgroundColor = CGColor(gray:0.08,alpha:1)
            lens.borderColor = CGColor(gray:0.32,alpha:1)
            lens.borderWidth = 1
            lens.cornerRadius = 4
            lens.bounds = CGRect(x:0,y:0,width:8,height:8)
            notch.addSublayer(lens)
            bezel.addSublayer(notch)
            pet.layer?.insertSublayer(bezel,at:0)
        }
        let timer=Timer(timeInterval:1.0/60,repeats:true) { [weak loop,weak pet] _ in
            guard let loop, let pet, pet.window?.occlusionState.contains(.visible)==true else { return }
            let t=Float(CACurrentMediaTime()-loop.begin)
            let p=loop.cycle.sample(t)
            if fixedCamera {
                // 固定虚拟刘海，让跨越位移和藏在边缘的部分都能在预览中看清。
                let n = PreviewCycle.notch
                let zoom: CGFloat = loop.cycle.demo == .topPeek ? 3.8 : 1.48
                let width = CGFloat(n.z-n.x)*zoom, height = CGFloat(n.w-n.y)*zoom
                let x = loop.cycle.demo == .topPeek ? pet.bounds.midX+34 : pet.bounds.midX-width/2
                let rect = CGRect(x:x,y:pet.bounds.midY-height/2,width:width,height:height)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                bezel.frame = CGRect(x:pet.bounds.midX-120,y:rect.minY-9,width:240,height:height+15)
                bezel.sublayers?.first?.frame = bezel.bounds.insetBy(dx:6,dy:0).offsetBy(dx:0,dy:-6)
                notch.frame = rect.offsetBy(dx:-bezel.frame.minX,dy:-bezel.frame.minY)
                notch.sublayers?.first?.position = CGPoint(x:width/2,y:height*0.68)
                CATransaction.commit()
                let center = loop.cycle.motion.center
                let side = CGFloat((p.renderSize / 3.55 * canvasSpan).rounded()) * zoom
                let frame = CGRect(x:rect.minX+CGFloat(center.x-n.x)*zoom-side/2,
                                   y:rect.minY+CGFloat(center.y-n.y)*zoom-side/2,width:side,height:side)
                pet.draw(p,options:loop.cycle.options,frame:frame)
                return
            }
            let span = canvasSpan - (loop.cycle.options.size - Options().size) / 160
            var actor = loop.cycle.motion.worldActor
            if var bowl = actor {
                let factor = Float(pet.bounds.width) / span / bowl.scale
                let middle = V2(Float(pet.bounds.midX),Float(pet.bounds.midY))
                bowl.position = middle + (bowl.position-loop.cycle.motion.center)*factor
                bowl.scale *= factor
                actor = bowl
            }
            pet.draw(p,options:loop.cycle.options,span:span,actor:actor)
        }
        RunLoop.main.add(timer, forMode:.common)
        loop.timer=timer
        return pet
    }
    func updateNSView(_ view:PetView, context:Context) {
        let loop=context.coordinator
        if loop.cycle.demo != demo || loop.cycle.options.coat != options.coat {
            loop.cycle = PreviewCycle(options:options,demo:demo)
            loop.begin = CACurrentMediaTime()
        }
        loop.cycle.options=options
    }
    static func dismantleNSView(_ nsView:PetView, coordinator:Loop) {
        coordinator.timer?.invalidate()
    }
}
