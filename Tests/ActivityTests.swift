import Foundation
import simd

extension Checks {
    static func testActivities() throws {
        let origin = V2(550,440)
        let bounds = V4(0,0,1512,982)
        var o = Options()
        o.coatIndex = Coat.ginkgo.rawValue
        let dt: Float = 1/60
        let unit = o.unit
        func frame(_ motion: inout Motion, point: V2, options: Options, count: Int = 1) {
            for _ in 0..<count { motion.step(dt,mouse:point,bounds:bounds,options:options) }
        }
        var solo = Motion(companionSeed:11)
        frame(&solo,point:origin,options:o,count:180)
        solo.key(caret:nil)
        frame(&solo,point:origin,options:o,count:45)
        solo.key(caret:nil)
        frame(&solo,point:origin,options:o,count:60)
        expect(!solo.independent,"isolated shortcuts do not invite the cat")
        var fixed = o
        fixed.habits.independent = false
        let restore = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(fixed))
        expect(!restore.habits.independent && restore.coat == .ginkgo && !restore.habits.letters,
               "save classic mode without enabling letter input")
        for _ in 0..<60 { solo.key(caret:origin); frame(&solo,point:origin,options:fixed) }
        expect(!solo.independent && solo.pose.opacity == 1,"classic mode keeps following")

        // Tests below intentionally inject letter IDs through the opted-in path.
        o.habits.bubbles = .letters
        var seen = Set<Pastime>()
        var smallest: Float = 1, maxSpeed: Float = 0
        var hadBoard = false, emitted = false, sawNap = false, reverse = false
        for seed: UInt64 in [0,5,10,19,24,37,48,63,99,104,125] {
            var pet = Motion(companionSeed:seed)
            frame(&pet,point:origin,options:o,count:200)
            var first: Pastime?
            for i in 0..<690 {
                if i%12 == 0 { pet.key(caret:origin,glyph:13) }
                if pet.independent {
                    pet.scroll(12,enabled:true)
                    pet.button(0,down:true,at:origin)
                    pet.drag(to:origin + V2(200,20))
                    pet.button(0,down:false,at:origin)
                }
                // Reversals large enough to cause a stun during normal follow.
                let x: Float = (30...130).contains(i) ? (i%2==0 ? 134 : -119) : 0
                frame(&pet,point:origin+V2(x,0),options:o)
                if let activity = pet.pastime {
                    if first == nil { first = activity; seen.insert(activity) }
                    precondition(first == activity,"a typing burst must keep the same plan")
                }
                let p = pet.pose
                precondition(p.tuck == 0 && p.left == 0 && p.grip < 0.01 && p.dazed == 0 && p.roll == 0)
                smallest = min(smallest,p.opacity)
                maxSpeed = max(maxSpeed,simd_length(pet.velocity)/unit)
                reverse = reverse || p.backing > 0.8
                if p.activity.keyboard.reveal > 0.95 {
                    hadBoard = true
                    emitted = emitted || p.activity.keyboard.bubbles.contains { $0.glyph == 13 && $0.age > 0 }
                    precondition(p.sit > 0.85 && p.sleep == 0 && p.activity.keyboard.bubbles.count <= 5,"typing posture \(p.sit) \(p.sleep) \(p.activity.keyboard.bubbles.count)")
                }
                sawNap = sawNap || p.sleep > 0.95
            }
            precondition(abs(pet.center.y-origin.y)>unit*3.15 && abs(pet.center.x-origin.x)>unit*4.0)
            pet.hideLetters()
            precondition(pet.pose.activity.keyboard.bubbles.allSatisfy { $0.glyph == 0 })
            pet.recall()
            frame(&pet,point:origin,options:o,count:330)
            precondition(!pet.independent && pet.pose.tuck == 0 && pet.pose.left == 0)
            pet.scroll(16,enabled:true)
            frame(&pet,point:origin,options:o,count:17)
            precondition(pet.pose.tuck > 0.8)
        }
        expect(seen == [.aside,.nap,.keyboard,.wander], "four distinct stable typing choices")
        expect(hadBoard && emitted && sawNap && reverse && smallest < 0.25 && maxSpeed < 4.1,
               "make space on foot, imitate keys, settle without rolling, and respond after recall")

        // An isolated beat must not consume the start of a later burst.
        var rolling = Companion(seed:11)
        rolling.invite(true)
        for t: Float in [0,1.1,1.34,1.55] {
            rolling.key(at:t,caret:origin)
            _ = rolling.guide(dt,now:t,mouse:origin,center:origin,yaw:0,bounds:bounds,
                              options:o,idle:1,safe:true,sleeping:false,waking:false)
            if t < 1.55 { precondition(!rolling.busy) }
        }
        expect(rolling.action == .keyboard,"detect three recent beats across a window boundary")

        for coat in Coat.allCases {
            var options = o
            options.coatIndex = coat.rawValue
            var pet = Motion(companionSeed:11)
            pet.invite(true)
            let far = V2(1410,790)
            frame(&pet,point:origin,options:options,count:210)
            let seat = pet.center
            func type(_ point: V2, for frames: Int) {
                for i in 0..<frames {
                    if i%12 == 0 { pet.key(caret:point,glyph:17) }
                    frame(&pet,point:origin,options:options)
                    precondition(simd_length(pet.velocity) < unit*4.1)
                }
            }
            type(far,for:200)
            expect(pet.wantsKeys && simd_distance(seat,pet.center)<1 && pet.pose.opacity > 0.99,
                   "\(coat) opens the keyboard in place when already clear")
            type(seat,for:18)
            precondition(pet.pose.opacity < 0.25)
            type(far,for:60)
            expect(pet.wantsKeys && pet.pose.opacity > 0.98 && simd_distance(seat,pet.center)<1,
                   "\(coat) yields briefly to a passing caret without getting up")
            type(seat,for:72)
            precondition(!pet.wantsKeys && pet.pose.activity.keyboard.reveal < 0.01)
            type(seat,for:390)
            let gap = abs(seat - pet.center) / unit
            expect(pet.wantsKeys && pet.pose.opacity > 0.99 && gap.x > 4.0 && gap.y > 3.15 &&
                   !pet.invited && pet.pose.activity.keyboard.bubbles.contains { $0.glyph == 17 },
                   "\(coat) moves aside on foot and resumes the same keyboard session")
        }

        // A stationary cat should not start an outing on every idle timer,
        // and gestures cannot take over when she starts one.
        var games = Set<Pastime>()
        for seed: UInt64 in 0..<192 {
            var cat = Companion(seed:seed)
            var actionCount = 0
            var first: Float = 0
            for i in 0..<2000 {
                let t = Float(i)*0.1
                let active = cat.busy
                _ = cat.guide(0.1,now:t,mouse:origin,center:origin+V2(1.03,1.70)*unit,
                              yaw:-0.67,bounds:bounds,options:o,idle:15,safe:true,sleeping:true,waking:false)
                if !active, let action = cat.action {
                    games.insert(action)
                    precondition(t>=48)
                    if actionCount>0 { precondition(t-first>=144) }
                    actionCount += 1
                    first = t
                }
            }
        }
        expect(games == [.nuzzle,.loaf,.hunt,.wander,.wash,.puff,.knead,.belly,.beg,.chase,.yarn,
                         .box,.edge,.shake,.scratch,.tail,.blep,.sneeze,.pray],
               "all autonomous activities without a window are reachable, including rare surprises")

        // Run a real idle outing with and without pointer noise. The route
        // and pose must agree until the cat decides to head back.
        var calm = Motion(companionSeed:0)
        let quietDt: Float = 1/30
        for _ in 0..<3200 {
            calm.step(quietDt,mouse:origin,bounds:bounds,options:o)
            if calm.independent { break }
        }
        expect(calm.independent,"a sleeping companion can choose an outing")
        var distracted = calm
        for i in 0..<65 {
            let pointer = origin + V2(i%2==0 ? 128 : -163,Float(i))
            distracted.scroll(-19,enabled:true)
            distracted.button(1,down:true,at:pointer)
            distracted.button(1,down:false,at:pointer)
            distracted.step(quietDt,mouse:pointer,bounds:bounds,options:o)
            calm.step(quietDt,mouse:origin,bounds:bounds,options:o)
            precondition(calm.independent && simd_distance(calm.center,distracted.center)<0.01)
            precondition(calm.pose.yaw == distracted.pose.yaw && distracted.pose.right == 0 &&
                         distracted.pose.roll == 0 && distracted.pose.dazed == 0)
        }
        expect(true,"independent play follows its own path under pointer and wheel input")

        // After typing, a stationary pointer used to keep the cat on the
        // same spot indefinitely. Both rest paths should lead to later games.
        for afterTyping in [false,true] {
            var pet = Motion(companionSeed:37)
            if afterTyping { pet.invite(true) }
            var previous: Pastime?
            var sleeps = 0, sorties = 0
            var wasAsleep = false, rose = false, sniffed = false, resumed = false
            var followed = false, released = false
            var farthest: Float = 0, nextAllowed: Float = 0
            for i in 0..<7200 {
                let t = Float(i)*0.1
                if afterTyping && i >= 20 && i < 130 && i % 2 == 0 { pet.key(caret:origin,glyph:17) }
                pet.step(0.1,mouse:origin,bounds:bounds,options:o)
                if pet.wantsKeys { followed = true; released = !pet.invited }
                let nowAsleep = pet.pose.sleep > 0.95
                if !wasAsleep && nowAsleep { sleeps += 1 }
                wasAsleep = nowAsleep
                if let activity = pet.pastime, activity != previous && t > 15 {
                    precondition(t >= nextAllowed)
                    nextAllowed = t + 144
                    sorties += 1
                }
                previous = pet.pastime
                if pet.pastime == .wander {
                    if pet.pose.activity.sniff > 0.6 { sniffed = true }
                    if sniffed && pet.pose.walk > 0.8 { resumed = true }
                    farthest = max(farthest,simd_distance(pet.center,origin)/unit)
                }
                if pet.pose.stretch > 0.7 && pet.independent && t > 20 { rose = true }
            }
            if afterTyping { expect(followed && released,"a single invitation brings out the keyboard once") }
            expect(sorties >= 3 && sorties <= 5 && sleeps >= 3 && rose && sniffed && resumed && farthest > 6,
                   "repeated naps, stretching and two-leg walks over 12 minutes, after typing \(afterTyping)")
        }

        var saved = TinyKeyboard()
        saved.advance(dt,reveal:1)
        saved.tap(17) // Q
        saved.advance(0.046,reveal:1)
        expect(saved.lift.x>0.8 && saved.press.x==0 && saved.bubbles[0].packed.z==0,
               "raise a paw before a bubble appears")
        saved.advance(0.071,reveal:1)
        expect(saved.press.x>0.9 && saved.bubbles[0].packed.z>0,"emit a bubble on actual key contact")
        saved.advance(0.05,reveal:1)
        saved.tap(16) // P
        expect(saved.ages.y==0 && saved.bubbles.last!.side == -1,"Q then P switch paws from the cat’s perspective")
        saved.advance(2,reveal:1)
        expect(saved.bubbles.isEmpty,"remove expired glyphs")
        // Check the actual projected paw against an independent QWERTY grid.
        var caps = Set<V2>()
        for (row, letters) in ["QWERTYUIOP","ASDFGHJKL","ZXCVBNM"].enumerated() {
            for (column, byte) in letters.utf8.enumerated() {
                var board = TinyKeyboard()
                board.advance(dt,reveal:1)
                board.tap(byte-64)
                board.advance(TinyKeyboard.contact,reveal:1)
                let hand = column < 5 ? 0 : 1
                let key = board.targets[hand]
                let x = ([5.50,5.25,4.75][row] - Float(column)) * 0.235
                let y = -0.216 + Float(row) * 0.216
                let center = V2(x/(1+0.16*y), y-1.605)
                caps.insert(key)
                precondition(board.press[hand] == 1 && board.press[1-hand] == 0)
                precondition(simd_distance(key,V2(x,y)) < 0.0001)
                precondition(simd_distance(board.bubbles[0].origin,center) < 0.0001)
                for angle: Float in [-0.05,0.05] {
                    var pose = Pose()
                    pose.sit = 1
                    pose.yaw = angle
                    pose.activity.keyboard = board
                    for coat in Coat.allCases {
                        let toe = Rig(pose,coat:coat).projectedToe(hand)
                        precondition(simd_distance(toe,center + V2(0,0.235)) < 0.001)
                    }
                }
            }
        }
        expect(caps.count == 26,"all 26 letters share exact paw, keycap and bubble locations")
        var space = TinyKeyboard()
        space.advance(dt,reveal:1)
        space.tap(KeyLayout.space)
        space.advance(TinyKeyboard.contact,reveal:1)
        expect(space.bubbles[0].glyph == 0 && space.targets[0] == KeyLayout.bar &&
               caps.allSatisfy { $0.y < KeyLayout.bar.y } &&
               KeyLayout.key(17)!.center.x > KeyLayout.key(16)!.center.x,
               "space faces the cat, Q is on the viewer's right and the heart remains anonymous")
        let otherKeys = Array("`1234567890-=[]\\;',./".utf8) + [KeyLayout.enter, KeyLayout.tab,
            KeyLayout.erase, KeyLayout.left, KeyLayout.right, KeyLayout.up, KeyLayout.down]
        for id in otherKeys {
            var pad = TinyKeyboard()
            pad.advance(dt,reveal:1)
            pad.tap(id)
            pad.advance(TinyKeyboard.contact,reveal:1)
            guard let key = KeyLayout.key(id) else { preconditionFailure("missing cap") }
            precondition(pad.bubbles.isEmpty && caps.insert(key.center).inserted)
            precondition(pad.press[key.paw]==1 && pad.targets[key.paw] == key.center)
            var pose = Pose()
            pose.activity.keyboard = pad
            pose.sit = 1
            let tip = Rig(pose,coat:o.coat).projectedToe(key.paw)
            precondition(simd_distance(tip, KeyLayout.screen(key.center)+V2(0,0.235)) < 0.001)
        }
        expect(caps.count == 54,"independent caps for digits, punctuation and navigation, without text bubbles")
        expect(KeyLayout.key(KeyLayout.enter)!.center.x < KeyLayout.key(12)!.center.x &&
               KeyLayout.key(KeyLayout.tab)!.center.x > KeyLayout.key(17)!.center.x &&
               KeyLayout.key(KeyLayout.erase)!.center.y < KeyLayout.key(16)!.center.y &&
               KeyLayout.key(KeyLayout.left)!.center.x > KeyLayout.key(KeyLayout.right)!.center.x &&
               KeyLayout.key(KeyLayout.up)!.center.y < KeyLayout.key(KeyLayout.down)!.center.y,
               "Return, Tab, Delete and arrows face the cat")
        for id: UInt8 in [1,16] {
            var pad = TinyKeyboard()
            pad.advance(dt,reveal:1)
            pad.tap(id,shifted:true)
            pad.advance(TinyKeyboard.contact,reveal:1)
            let hand = KeyLayout.key(id)!.paw
            let shift = hand == 0 ? KeyLayout.rightShift : KeyLayout.leftShift
            expect(pad.press == V2(repeating:1) && pad.targets[1-hand] == KeyLayout.key(shift)!.center &&
                   pad.bubbles.count == 1 && pad.bubbles[0].glyph == id,"opposite paw holds Shift for \(id)")
        }
        var run = TinyKeyboard()
        run.advance(dt,reveal:1)
        for glyph: UInt8 in [17,2,1,20,26] {
            let before = run.paw(0)
            run.tap(glyph)
            precondition(run.ages.x == 0 && run.ages.y > 1 && simd_distance(before,run.paw(0)) < 0.001)
            run.advance(0.15,reveal:1)
        }
        expect(run.bubbles.map { $0.glyph } == [17,2,1,20,26],"same-paw runs preserve the letters and current wrist position")
        run.anonymize()
        expect(run.bubbles.allSatisfy { $0.glyph == 0 } && run.targets == KeyLayout.home,
               "clearing letters also releases the highlighted keys")
        run.tap()
        let firstHand = run.ages.x == 0
        run.advance(0.17,reveal:1)
        run.tap(255)
        expect((run.ages.x == 0) != firstHand && run.targets == KeyLayout.home,"anonymous input alternates home keys")
        // Cancel a visible key mid-stroke without inventing another heart.
        var privacy = TinyKeyboard()
        privacy.advance(0,reveal:1)
        privacy.tap(KeyLayout.space)
        privacy.advance(0.25,reveal:1)
        privacy.tap(16)
        privacy.advance(0.12,reveal:1)
        let wrist = privacy.paw(1)
        let letter = privacy.bubbles[1].packed
        privacy.anonymize()
        privacy.anonymize()
        var film = privacy.bubbles[1].packed
        expect(film.w == -1 && privacy.bubbles[1].glyph == 0 && privacy.bubbles[0].packed.w == 0,
               "cleared letters leave empty films while a space keeps its heart")
        film.w = letter.w
        expect(film == letter && privacy.press == .zero && privacy.targets == KeyLayout.home &&
               simd_distance(privacy.paw(1),wrist)<0.001,"preserve path and wrist pose, remove key highlight immediately")
        privacy.advance(0.17,reveal:1)
        expect(simd_distance(privacy.paw(1),TinyKeyboard().paw(1)) < 0.001 &&
               privacy.bubbles[1].packed.z > letter.z && privacy.bubbles[1].packed.w == -1,
               "retract smoothly while the empty bubble continues to fade")
        privacy.tap()
        privacy.advance(0.06,reveal:1)
        let anonymous = privacy.paw(0)
        privacy.anonymize()
        expect(privacy.lift.x > 0.9 && privacy.paw(0) == anonymous,"anonymous tapping survives repeated focus checks")

        for key: UInt8 in [17,16,49,48] {
            var keys = TinyKeyboard()
            keys.advance(0,reveal:1)
            let hand = KeyLayout.key(key)!.paw
            let start = keys.paw(hand)
            keys.tap(key)
            keys.advance(0.045,reveal:1)
            expect(keys.paw(hand).y > start.y + 0.055 && keys.press == .zero &&
                   keys.gaze.x * start.x > 0,"look toward and lift before the far key \(key)")
        }
        var burst = TinyKeyboard()
        var observedBirths = 0
        for i in 0..<240 {
            let live = burst.bubbles.filter { $0.age + dt < KeyBubble.lifetime }
            if i%8==0 { burst.tap(2) }
            burst.advance(dt,reveal:1)
            precondition(burst.bubbles.count >= live.count && burst.bubbles.count <= 5)
            for (old,new) in zip(live,burst.bubbles) {
                precondition(old.side == new.side && old.drift == new.drift && old.age + dt == new.age)
            }
            observedBirths += burst.bubbles.count - live.count
        }
        expect(observedBirths > KeyBubble.capacity,"rapid typing cannot displace an unfaded bubble")
        for action in Demo.activities.compactMap(\.pastime) {
            var preview = ActivityPreview()
            var last = Rig(preview.sample(action,time:0),coat:o.coat)
            var biggest: Float = 0
            for i in 1...465 {
                let p = preview.sample(action,time:Float(i)/60)
                let r = Rig(p,coat:o.coat)
                let data = r.uniforms(o,pixels:320)
                precondition(data.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite })
                for j in 0...3 { biggest = max(biggest,simd_distance(last.projectedToe(j),r.projectedToe(j))) }
                last = r
            }
            expect(biggest<0.40,"continuous projected joints and finite GPU data for \(action)")
        }
    }
}
