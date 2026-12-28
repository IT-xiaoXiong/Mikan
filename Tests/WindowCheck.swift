import AppKit
import ScreenCaptureKit

// QA-only, compiled out of the desktop app. Only the test process's two known windows are eligible.
@available(macOS 14.4, *)
func captureOurWindows(_ windows: [Int:String]) {
    Task { @MainActor in
        do {
            let content = try await SCShareableContent.currentProcess
            for w in content.windows {
                guard let name=windows[Int(w.windowID)], w.owningApplication?.processID == getpid() else { continue }
                let filter=SCContentFilter(desktopIndependentWindow:w)
                let configuration=SCStreamConfiguration()
                configuration.width=Int(w.frame.width*2)
                configuration.height=Int(w.frame.height*2)
                configuration.showsCursor=false
                configuration.ignoreShadowsSingleWindow=true
                let img=try await SCScreenshotManager.captureImage(contentFilter:filter, configuration:configuration)
                let rep=NSBitmapImageRep(cgImage:img)
                let path=URL(fileURLWithPath:".build/\(name).png")
                try rep.representation(using:.png,properties:[:])?.write(to:path)
                print("sampled",name,img.width,img.height)
            }
        } catch { print("Window check",error) }
    }
}

// Feed AppKit's own queue only. Do not post to the session or change the system pointer.
@MainActor
func verifyEvents(_ pet:Desktop) {
    // Measure spacing from the preceding post. A slow application launch
    // must not put multiple independent clicks on the very same frame.
    @MainActor func post(_ i:Int) {
        DispatchQueue.main.asyncAfter(deadline:.now() + (i == 0 ? 0.95 : 0.71)) {
            print("posting",i,"after frames",pet.framesSubmitted)
            let pair: [(CGEventType,CGEventType,CGMouseButton)] = [
                (.leftMouseDown,.leftMouseUp,.left),(.rightMouseDown,.rightMouseUp,.right),
                (.otherMouseDown,.otherMouseUp,.center)
            ]
            if i<3 {
                let (down,up,button)=pair[i]
                for type in [down,up] {
                    let e=CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:.zero,mouseButton:button)!
                    NSApp.postEvent(NSEvent(cgEvent:e)!,atStart:false)
                }
            } else {
                let wheel=CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:1,wheel1:39,wheel2:0,wheel3:0)!
                NSApp.postEvent(NSEvent(cgEvent:wheel)!,atStart:false)
            }
            if i < 3 { post(i + 1) }
            else { DispatchQueue.main.asyncAfter(deadline:.now()+1.07) { checkResults() } }
        }
    }
    @MainActor func checkResults() {
        print("AppKit inputs",pet.observed.sorted(),"pose responses",pet.responses.sorted())
        guard pet.observed==[0,1,2,3] && pet.responses==pet.observed else { pet.stop(); exit(4) }
        for cue:Cue in [.pat,.hop,.dazed,.rumble,.wake] {
            guard let sound=NSSound(data:Foley.wave(cue)), sound.duration>0.06 else { pet.stop(); exit(5) }
        }
        print("5 synthesized cues loaded")
        NSApp.terminate(nil)
    }
    post(0)
}
