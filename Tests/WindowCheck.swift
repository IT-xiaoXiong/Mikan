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

// Verify the displayed overlay in screen coordinates. The desktop, other
// apps and real pointer are excluded. Keep samples in memory only.
@available(macOS 14.4, *)
@MainActor
func verifyDesktopClearance(_ pet: Desktop, style: HoverStyle) {
    Task { @MainActor in
        do {
            let (target,frame)=pet.hoverTarget()
            let content=try await SCShareableContent.currentProcess
            guard let w=content.windows.first(where:{
                Int($0.windowID)==pet.windowNumber && $0.owningApplication?.processID == getpid()
            }) else { exit(20) }
            let filter=SCContentFilter(desktopIndependentWindow:w)
            let config=SCStreamConfiguration()
            config.width=Int(frame.width*2)
            config.height=Int(frame.height*2)
            config.showsCursor=false
            config.ignoreShadowsSingleWindow=true
            config.shouldBeOpaque=false
            func counts(_ delay: UInt64 = 350_000_000) async throws -> (inside:Int, outside:Int) {
                try await Task.sleep(nanoseconds:delay)
                let image=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
                let x=(target.x-frame.minX)*2, y=(frame.maxY-target.y)*2
                let sample=CGRect(x:round(x)-128,y:round(y)-128,width:256,height:256)
                guard let region=image.cropping(to:sample),region.width==256,region.height==256,
                      let c=CGContext(data:nil,width:256,height:256,bitsPerComponent:8,bytesPerRow:1024,
                          space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
                else { exit(21) }
                c.clear(CGRect(origin:.zero,size:sample.size))
                c.draw(region,in:CGRect(origin:.zero,size:sample.size))
                let bytes=c.data!.assumingMemoryBound(to:UInt8.self)
                var inside=0, outside=0
                for i in 0..<256*256 {
                    let dx=i%256-128, dy=i/256-128, r=dx*dx+dy*dy
                    if r<26*26 && bytes[4*i+3]>0 { inside+=1 }
                    if r>72*72 && bytes[4*i+3]>40 { outside+=1 }
                }
                return (inside,outside)
            }
            let before=try await counts()
            pet.testPointer=target
            let passing=try await counts(175_000_000)
            let over=try await counts(460_000_000)
            pet.testPointer=NSPoint(x:frame.midX-173,y:frame.midY)
            let after=try await counts()
            print("Own overlay pixels, before / passing / sustained / restored",before,passing,over,after)
            guard before.inside>1600, passing.inside>1600, after.inside>1600 else { exit(22) }
            switch style {
            case .solid: guard over.inside>1600 && over.outside>400 else { exit(22) }
            case .eraser: guard over.inside==0 && over.outside>400 else { exit(22) }
            case .outline:
                guard over.inside==0 && over.outside>80 && over.outside*3<before.outside else { exit(22) }
            }
            NSApp.terminate(nil)
        } catch { print("Own overlay check",error); exit(23) }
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
        for byte in UInt8.min...UInt8.max {
            let glyph = Typing.letter(byte)
            let latin = (65...90).contains(byte) || (97...122).contains(byte)
            guard (latin && (1...26).contains(glyph)) || (!latin && glyph == 0) else { exit(11) }
        }
        print("Only Latin keys can map to a letter")
        let positions: [(UInt16,UInt8)] = [(49,KeyLayout.space),(36,KeyLayout.enter),(76,KeyLayout.enter),
            (51,KeyLayout.erase),(117,KeyLayout.erase),(48,KeyLayout.tab),(123,KeyLayout.left),
            (124,KeyLayout.right),(125,KeyLayout.down),(126,KeyLayout.up),(18,49),(29,48),(47,46)]
        guard positions.allSatisfy({ Typing.nonLetter($0.0) == $0.1 }),
              Typing.nonLetter(0) == nil, Typing.nonLetter(55) == nil else { exit(12) }
        print("Extended keyboard positions passed")
        guard Typing.physical.count == 26, Set(Typing.physical.values) == Set(UInt8(1)...26),
              Typing.resolve(code:12,characters:"拼") == 17,
              Typing.resolve(code:0,characters:nil) == 1,
              Typing.resolve(code:6,characters:"") == 26,
              Typing.resolve(code:12,characters:"w") == 23,
              Typing.resolve(code:36,characters:nil) == KeyLayout.enter,
              Typing.resolve(code:55,characters:nil) == 0 else { exit(13) }
        print("26 physical letter positions, IME fallback, layout override and Return passed")
        // Test only synthetic events in this process. A marked word or
        // empty characters must not change a cross-app A–Z key position.
        for text in ["", "喵", "miao", "M", " "] {
            for (code,id) in Typing.physical {
                let e=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                    windowNumber:0,context:nil,characters:text,charactersIgnoringModifiers:text,
                    isARepeat:false,keyCode:code)!
                precondition(Typing.liveKey(code:e.keyCode)==id)
            }
        }
        precondition(Typing.liveKey(code:49)==KeyLayout.space && Typing.liveKey(code:0xffff)==0)
        precondition(Typing.classify(role:kAXTextAreaRole,subrole:nil)==nil)
        precondition(Typing.classify(role:kAXTextAreaRole,subrole:kAXSecureTextFieldSubrole) == .password)
        precondition(Typing.classify(role:kAXTextFieldRole,subrole:kAXSecureTextFieldSubrole,geometryOnly:true) == .password)
        precondition(Typing.classify(role:kAXTextFieldRole,subrole:nil) == .unsupported)
        precondition(Typing.classify(role:nil,subrole:nil) == .unsupported)
        for (code,id) in Typing.physical {
            precondition(Typing.singleHeldLetter(flags:[],isDown:{ $0==code })==id)
        }
        for chord in [[UInt16](), [46,34], [0,49], [49], [36], [0,36], [0,48], [8,51], [0,123]] {
            precondition(Typing.singleHeldLetter(flags:[],isDown:chord.contains)==nil)
        }
        for modifier: NSEvent.ModifierFlags in [.command,.option,.control,.function] {
            precondition(Typing.singleHeldLetter(flags:modifier,isDown:{ _ in preconditionFailure() }) == nil)
        }
        let editor=AXUIElementCreateApplication(getpid())
        let other=AXUIElementCreateSystemWide()
        precondition(Typing.sameEditor(editor,editor) && !Typing.sameEditor(editor,other))
        precondition(!Typing.sameEditor(editor,nil) && !Typing.sameEditor(nil,nil))
        func pending(_ previous: UInt32?,_ total: UInt32,_ field: AXUIElement?,_ flags: NSEvent.ModifierFlags = []) -> Typing.PendingBeat? {
            Typing.PendingBeat(at:12,previous:previous,total:total,field:field,flags:flags)
        }
        precondition(pending(nil,1,editor)==nil && pending(1,1,editor)==nil && pending(1,3,editor)==nil)
        precondition(pending(1,2,nil)==nil && pending(1,2,editor,.command)==nil)
        let tick=pending(1,2,editor,.shift)!
        precondition(tick.maySample(at:12.028,focus:editor,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.008,focus:editor,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.100,focus:editor,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.028,focus:editor,sameApp:false,secure:false))
        precondition(!tick.maySample(at:12.028,focus:editor,sameApp:true,secure:true))
        precondition(!tick.maySample(at:12.028,focus:other,sameApp:true,secure:false))
        precondition(!tick.maySample(at:12.028,focus:nil,sameApp:true,secure:false))
        print("Missed beat: same editor only, app switch, lost focus, secure, latency and count guards passed")
        var timing = Typing.CallbackWindow()
        precondition(timing.accept(4) && !timing.accept(4))
        timing.deferRhythm(at:5,total:20)
        precondition(!timing.due(at:5.06,total:20) && timing.accept(5.02))
        precondition(!timing.due(at:5.1,total:20))
        timing.deferRhythm(at:6,total:21)
        precondition(!timing.due(at:6.1,total:22))
        timing.deferRhythm(at:7,total:23)
        precondition(timing.due(at:7.11,total:23) && !timing.due(at:7.12,total:23))
        timing.deferRhythm(at:8,total:24)
        precondition(!timing.due(at:8.2,total:24))
        timing.recovered(at:9.05)
        precondition(!timing.accept(9.02) && timing.accept(9.07))
        print("Delayed, repeated, superseded and recovered callback timing passed")
        var timeout = AXError.cannotComplete
        precondition(Typing.roleFailure(AXValueCreate(.axError,&timeout)!) == .timeout)
        print("130 IME / Latin events, 26 held keys, ambiguous keys, timeouts and field protection passed")
        for cue in Cue.allCases {
            guard let sound=NSSound(data:Foley.wave(cue)), sound.duration>0.06 else { pet.stop(); exit(5) }
            if cue == .scratch && abs(sound.duration-0.20) > 0.001 { exit(18) }
            if cue == .chirp && abs(sound.duration-0.19) > 0.001 { exit(19) }
        }
        print(Cue.allCases.count,"synthesized cues loaded")
        NSApp.terminate(nil)
    }
    post(0)
}

// Hit only our own NSButton, synchronously, with synthetic test data.
@MainActor
func verifyPractice(in window:NSWindow) {
    func locate(_ v:NSView) -> PracticeButton.Button? {
        if let button = v as? PracticeButton.Button { return button }
        for child in v.subviews {
            if let button = locate(child) { return button }
        }
        return nil
    }
    guard let root=window.contentView, let button=locate(root),
          let practice=button.practice, !practice.active else { exit(14) }
    func send(_ code:UInt16, _ character:String) {
        let e=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
              windowNumber:window.windowNumber,context:nil,characters:character,
              charactersIgnoringModifiers:character,isARepeat:false,keyCode:code)!
        button.keyDown(with:e)
    }
    let examples:[(UInt16,String,UInt8)] = [(12,"q",17),(0,"拼",1),(6,"z",26),(35,"p",16),
        (49," ",KeyLayout.space),(36,"\r",KeyLayout.enter)]
    for (code,character,id) in examples {
        button.toggle()
        guard practice.active, window.firstResponder === button else { exit(15) }
        _=practice.sample(0)
        send(code,character)
        let p=practice.sample(TinyKeyboard.contact)
        let board=p.activity.keyboard
        let hand = KeyLayout.key(id)?.paw ?? 0
        guard board.press[hand] == 1, board.targets[hand] == (KeyLayout.key(id)?.center ?? KeyLayout.bar)
            else { exit(16) }
        send(53,"")
        guard !practice.active && practice.sample(0).activity.keyboard.bubbles.isEmpty else { exit(17) }
    }
    print("Focused practice Q/A/Z/P/Space/Return, composition and Esc passed")
}
