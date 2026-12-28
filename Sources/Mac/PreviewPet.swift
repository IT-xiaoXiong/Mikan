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
        let pet=PetView(renderer)
        let loop=context.coordinator
        let timer=Timer(timeInterval:1.0/60,repeats:true) { [weak loop,weak pet] _ in
            guard let loop, let pet, pet.window?.occlusionState.contains(.visible)==true else { return }
            let t=Float(CACurrentMediaTime()-loop.begin)
            let p=loop.cycle.sample(t)
            let span = canvasSpan - (loop.cycle.options.size - Options().size) / 160
            pet.draw(p,options:loop.cycle.options,span:span)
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
