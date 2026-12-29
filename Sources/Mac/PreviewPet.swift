import AppKit
import SwiftUI
import QuartzCore

struct PreviewPet: NSViewRepresentable {
    let renderer: Renderer
    var options: Options
    var demo: Demo
    let practice: KeyboardPractice

    final class Loop {
        var timer: Timer?
        var begin=CACurrentMediaTime()
        var cycle=PreviewCycle()
        deinit { timer?.invalidate() }
    }
    func makeCoordinator() -> Loop { Loop() }
    func makeNSView(context: Context) -> PetView {
        let pet=PetView(renderer)
        let loop=context.coordinator
        let timer=Timer(timeInterval:1.0/60,repeats:true) { [weak loop,weak pet,practice] _ in
            guard let loop, let pet, let window=pet.window, window.isVisible else { return }
            #if !MIKAN_QA
            guard window.occlusionState.contains(.visible) else { return }
            #endif
            let t=Float(CACurrentMediaTime()-loop.begin)
            let p=practice.active && loop.cycle.demo == .keyboard ? practice.sample(t) : loop.cycle.sample(t)
            pet.draw(p,options:loop.cycle.options,span:loop.cycle.span)
        }
        RunLoop.main.add(timer, forMode:.common)
        loop.timer=timer
        return pet
    }
    func updateNSView(_ view:PetView, context:Context) {
        let loop=context.coordinator
        if loop.cycle.demo != demo || loop.cycle.options.coat != options.coat ||
            loop.cycle.options.habits.bubbles != options.habits.bubbles {
            loop.cycle = PreviewCycle(options:options,demo:demo)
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
            title = "试按中 · Esc"
        }
        @objc func stop() {
            practice?.setActive(false)
            title = "试按键"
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
        let button = Button(title:"试按键",target:nil,action:#selector(Button.toggle))
        button.target=button
        button.controlSize = .small
        button.bezelStyle = .rounded
        button.practice = practice
        return button
    }
    func updateNSView(_ view: Button, context: Context) {}
    static func dismantleNSView(_ view: Button, coordinator: ()) { view.stop() }
}
