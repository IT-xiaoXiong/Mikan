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
        let fixedCamera = demo.topScene != nil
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
            guard let loop, let pet, let window = pet.window, window.isVisible else { return }
            #if !MIKAN_QA
            // QA 只采集本进程窗口，即使被其他窗口遮挡也需要完整预览帧。
            guard window.occlusionState.contains(.visible) else { return }
            #endif
            let t=Float(CACurrentMediaTime()-loop.begin)
            let p=loop.cycle.sample(t)
            if fixedCamera {
                // 让道具和猫共用预览相机。追逐时同时容纳两个物件，疯跑时拉远到全宽。
                let n = PreviewCycle.notch
                let center = loop.cycle.motion.center
                var actor = loop.cycle.motion.worldActor
                let zoom: CGFloat, focus: Float
                switch loop.cycle.demo {
                case .topPeek: zoom = 4.25; focus = n.x - 4
                case .topJump: zoom = 1.10; focus = 156
                case .topBird, .topButterfly:
                    let target = actor?.position.x ?? center.x
                    let maxZoom: CGFloat = loop.cycle.demo == .topButterfly ? 4.25 : 2.65
                    zoom = min(maxZoom,182/CGFloat(abs(center.x-target)+36))
                    focus = (center.x+target)/2
                case .topFish: zoom = 3.65; focus = 100
                case .topBox: zoom = 3.42; focus = (actor?.position.x ?? center.x)-7
                case .topYarn: zoom = 1.95; focus = 86
                case .topLitter where actor == nil: zoom = 0.77; focus = 156
                case .topLitter: zoom = 3.65; focus = 285
                case .topEat: zoom = 3.65; focus = 281
                default: zoom = 3.65; focus = center.x
                }
                let width = CGFloat(n.z-n.x)*zoom, height = CGFloat(n.w-n.y)*zoom
                let x = pet.bounds.midX + CGFloat(n.x-focus)*zoom
                let rect = CGRect(x:x,y:pet.bounds.midY-height/2,width:width,height:height)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                bezel.isHidden = [.topEat,.topBox,.topSleep].contains(loop.cycle.demo) ||
                    (loop.cycle.demo == .topLitter && actor != nil)
                bezel.frame = CGRect(x:pet.bounds.midX-120,y:rect.minY-9,width:240,height:height+15)
                bezel.sublayers?.first?.frame = bezel.bounds.insetBy(dx:6,dy:0).offsetBy(dx:0,dy:-6)
                notch.frame = rect.offsetBy(dx:-bezel.frame.minX,dy:-bezel.frame.minY)
                notch.sublayers?.first?.position = CGPoint(x:width/2,y:height*0.68)
                CATransaction.commit()
                let side = CGFloat((p.renderSize / 3.55 * canvasSpan).rounded()) * zoom
                let frame = CGRect(x:rect.minX+CGFloat(center.x-n.x)*zoom-side/2,
                                   y:rect.minY+CGFloat(center.y-n.y)*zoom-side/2,width:side,height:side)
                if var prop = actor {
                    prop.position = V2(Float(rect.minX),Float(rect.minY)) + (prop.position-V2(n.x,n.y))*Float(zoom)
                    prop.scale *= Float(zoom)
                    actor = prop
                }
                pet.draw(p,options:loop.cycle.options,frame:frame,clip:pet.bounds,actor:actor)
                return
            }
            let span = canvasSpan - (loop.cycle.options.size - Options().size) / 160
            pet.draw(p,options:loop.cycle.options,span:span)
        }
        RunLoop.main.add(timer, forMode:.common)
        loop.timer=timer
        return pet
    }
    func updateNSView(_ view:PetView, context:Context) {
        let loop=context.coordinator
        if loop.cycle.demo != demo || loop.cycle.options.coat != options.coat ||
            loop.cycle.options.customCatID != options.customCatID {
            loop.cycle = PreviewCycle(options:options,demo:demo)
            loop.begin = CACurrentMediaTime()
        }
        loop.cycle.options=options
    }
    static func dismantleNSView(_ nsView:PetView, coordinator:Loop) {
        coordinator.timer?.invalidate()
    }
}
