import AppKit
import SwiftUI
import QuartzCore

struct PreviewPet: NSViewRepresentable {
    let renderer: Renderer
    var options: Options
    var demo: Demo
    let practice: KeyboardPractice
    var topPreview: TopScenario?
    var suspended: () -> Bool = { false }

    final class Loop {
        var timer: Timer?
        var begin=CACurrentMediaTime()
        var cycle=PreviewCycle()
        deinit { timer?.invalidate() }
    }
    func makeCoordinator() -> Loop { Loop() }
    func makeNSView(context: Context) -> PetView {
        let fixedCamera = topPreview != nil || demo.topScene != nil
        let pet=PetView(renderer,onDesktop:fixedCamera)
        let loop=context.coordinator
        let notch = CAGradientLayer()
        let bezel = CAGradientLayer()
        let icon = CALayer()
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
            icon.contents = NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:nil)?
                .withSymbolConfiguration(.init(paletteColors:[.darkGray]))
            icon.contentsGravity = .resizeAspect
            bezel.addSublayer(icon)
            pet.layer?.insertSublayer(bezel,at:0)
        }
        let timer=Timer(timeInterval:1.0/60,repeats:true) { [weak loop,weak pet,practice,suspended] _ in
            guard let loop, let pet, let window=pet.window, window.isVisible else { return }
            // 工坊打开时保留设置页最后一帧，避免两个预览同时占用主线程。
            if !window.isKeyWindow && suspended() { return }
            #if !MIKAN_QA
            guard window.occlusionState.contains(.visible) else { return }
            #endif
            let t=Float(CACurrentMediaTime()-loop.begin)
            let p=practice.active && loop.cycle.demo == .keyboard ? practice.sample(t) : loop.cycle.sample(t,live:true)
            if let scene = loop.cycle.previewScene {
                // 让道具和猫共用预览相机。追逐时同时容纳两个物件，疯跑时拉远到全宽。
                let n = loop.cycle.stageNotch
                let center = loop.cycle.motion.center
                var actor = loop.cycle.motion.worldActor
                let zoom: CGFloat, focus: Float
                if loop.cycle.customTopPreview {
                    let target = actor?.position.x ?? center.x
                    focus = (center.x+target)/2
                    // 小尺寸略放大便于观察。大尺寸仍随滑块连续变化，道具较远时再拉远镜头。
                    zoom = min(1.6-0.0028*CGFloat(p.renderSize),244/CGFloat(abs(target-center.x)+1.15*p.renderSize))
                } else {
                    switch scene {
                    case .notchPeek: zoom = 4.25; focus = n.x - 4
                    case .vaultJump: zoom = 1.10; focus = 156
                    case .bird, .butterfly, .birdWatch, .flutter:
                        let target = actor?.position.x ?? center.x
                        let maxZoom: CGFloat = scene == .butterfly ? 4.25 : 2.65
                        zoom = min(maxZoom,182/CGFloat(abs(center.x-target)+36))
                        focus = (center.x+target)/2
                    case .fish: zoom = 3.65; focus = 100
                    case .boxHide: zoom = 3.42; focus = (actor?.position.x ?? center.x)-7
                    case .yarn: zoom = 1.95; focus = 86
                    case .litter where actor == nil: zoom = 0.77; focus = 156
                    case .litter:
                        let tray = actor?.position.x ?? center.x
                        let gap = abs(tray-center.x)
                        zoom = min(3.65,208/CGFloat(gap+5.3*p.renderSize/3.55))
                        focus = (tray+center.x)*0.5
                    case .topEat, .drink: zoom = 3.65; focus = 281
                    default: zoom = 3.65; focus = center.x
                    }
                }
                let width = CGFloat(n.z-n.x)*zoom, height = CGFloat(n.w-n.y)*zoom
                let x = pet.bounds.midX + CGFloat(n.x-focus)*zoom
                let y = loop.cycle.customTopPreview ? CGFloat(center.y-n.y)*zoom : height/2
                let rect = CGRect(x:x,y:pet.bounds.midY-y,width:width,height:height)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                bezel.isHidden = [.topEat,.drink,.boxHide,.topSleep].contains(scene) ||
                    (scene == .litter && actor != nil)
                // 探头时着色器一直遮到肩背下方，虚拟刘海也需覆盖相同的遮挡面。
                var glass = rect
                if loop.cycle.customTopPreview && scene == .notchPeek {
                    let depth = max(height,CGFloat(p.renderSize)*zoom*1.06)
                    let edge = center.x < (n.x+n.z)/2 ? rect.minX : rect.maxX-106
                    glass = CGRect(x:edge,y:rect.maxY-depth,width:106,height:depth)
                }
                bezel.frame = CGRect(x:pet.bounds.midX-120,y:glass.minY-9,width:240,height:glass.height+15)
                bezel.sublayers?.first?.frame = bezel.bounds.insetBy(dx:6,dy:0).offsetBy(dx:0,dy:-6)
                notch.frame = glass.offsetBy(dx:-bezel.frame.minX,dy:-bezel.frame.minY)
                notch.sublayers?.first?.position = CGPoint(x:glass.width/2,y:glass.height*0.68)
                icon.isHidden = scene != .tapIcon
                if scene == .tapIcon {
                    let box = loop.cycle.stageIcon
                    let iconX = pet.bounds.midX + CGFloat((box.x+box.z)/2-focus)*zoom
                    icon.frame = CGRect(x:iconX-bezel.frame.minX-22,y:bezel.bounds.midY-22,width:44,height:44)
                }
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
            var item = loop.cycle.previewItem
            if var prop = item {
                let scale = Float(pet.bounds.width)/loop.cycle.span
                prop.scale *= scale
                prop.position = V2(Float(pet.bounds.midX),Float(pet.bounds.midY)) + prop.position*scale
                item = prop
            }
            pet.draw(p,options:loop.cycle.options,span:loop.cycle.span,actor:item)
        }
        RunLoop.main.add(timer, forMode:.common)
        loop.timer=timer
        return pet
    }
    func updateNSView(_ view:PetView, context:Context) {
        let loop=context.coordinator
        if loop.cycle.demo != demo || loop.cycle.topPreview != topPreview || loop.cycle.options.coat != options.coat ||
            loop.cycle.customTopPreview != (topPreview != nil && options.top.sizeMode == .custom) ||
            loop.cycle.options.customCatID != options.customCatID ||
            loop.cycle.options.habits.bubbles != options.habits.bubbles {
            loop.cycle = PreviewCycle(options:options,demo:demo,topPreview:topPreview)
            loop.begin = CACurrentMediaTime()
        }
        loop.cycle.options=options
    }
    static func dismantleNSView(_ nsView:PetView, coordinator:Loop) {
        coordinator.timer?.invalidate()
    }
}

// This button, not a global or window event monitor, receives the trial.
struct PracticeButton: NSViewRepresentable {
    let practice: KeyboardPractice
    final class Button: NSButton {
        var practice: KeyboardPractice?
        override var acceptsFirstResponder: Bool { true }
        @objc func toggle() {
            guard practice?.active != true else { stop(); return }
            guard window?.makeFirstResponder(self) == true else { return }
            practice?.setActive(true)
            title = tr("试按中 · Esc")
        }
        @objc func stop() {
            practice?.setActive(false)
            title = tr("试按键")
        }
        @objc func windowResigned(_ note: Notification) { stop() }
        override func resignFirstResponder() -> Bool {
            stop()
            return super.resignFirstResponder()
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let hub = NotificationCenter.default
            hub.removeObserver(self,name:NSWindow.didResignKeyNotification,object:nil)
            if let window {
                hub.addObserver(self,selector:#selector(windowResigned(_:)),name:NSWindow.didResignKeyNotification,object:window)
            } else { stop() }
        }
        override func keyDown(with event: NSEvent) {
            guard practice?.active == true, window?.firstResponder === self else {
                super.keyDown(with:event)
                return
            }
            if event.keyCode == 53 { stop(); return }
            guard !event.isARepeat, event.modifierFlags.intersection([.command,.option,.control]).isEmpty else { return }
            let key = Typing.resolve(code:event.keyCode,characters:event.charactersIgnoringModifiers)
            practice?.press(key,shifted:event.modifierFlags.contains(.shift))
        }
    }
    func makeNSView(context: Context) -> Button {
        let button = Button(title:tr("试按键"),target:nil,action:#selector(Button.toggle))
        button.target=button
        button.controlSize = .small
        button.bezelStyle = .rounded
        button.practice = practice
        return button
    }
    func updateNSView(_ view: Button, context: Context) { view.title = practice.active ? tr("试按中 · Esc") : tr("试按键") }
    static func dismantleNSView(_ view: Button, coordinator: ()) { view.stop() }
}
