import Foundation
import simd

// Only the resident has a day, a keyboard, a user identity and an agent
// connection. The guest borrows the same foot, gaze, hover and tail solvers.
struct VisitBeat {
    var guide: Excursion
    var art = ActivityPose()
    var face = Expression()
    var blink: Float = 0
}

struct VisitFrame {
    let center: V2
    let pose: Pose
    let options: Options
}

struct GuestVisit {
    enum Part: CaseIterable { case hello, rally, chase, groom, nap, goodbye }
    static let duration: Float = 300

    // Indirection breaks the recursive Motion size. Copy on write keeps
    // branched simulations independent without allocating a motor per tick.
    private final class Driver {
        var cat: Motion
        init(_ cat: Motion) { self.cat = cat }
    }
    private var driver = Driver(Motion(live:true))
    private var guest: Options
    let residentID: String
    var guestID: String { guest.appearanceIdentity }
    private(set) var part = Part.hello
    private(set) var remaining = duration
    private(set) var ball: WorldActor?
    private(set) var returns = 0
    private var court: V4?
    private var middle = V2.zero
    private var side: Float = 1
    private var span: Float = 0
    private var visible: Float = 0
    private var age: Float = 0
    private var seated = false
    private var leg: Float = 0
    private var throwFrom: Float = 0
    private var toGuest = true
    private var ready = true
    private var lap = 0
    var observingTip: Bool { part == .groom && seated && age > 4.93 && age < 7.21 }

    init(guest: Options, resident: Options) {
        self.guest = guest
        residentID = resident.appearanceIdentity
        self.guest.top.scope = .desktopOnly
        self.guest.habits.mode = .follow
        self.guest.stumbles = false
        self.guest.rolls = false
    }

    var frame: VisitFrame? {
        guard visible > 0 else { return nil }
        var pose = driver.cat.pose
        pose.opacity *= smooth(0,0.43,visible)*smooth(0,0.75,remaining)
        return VisitFrame(center:driver.cat.center,pose:pose,options:guest)
    }

    mutating func pause() {
        visible = 0
        court = nil
        ball = nil
    }

    mutating func tick(_ seconds: Float) {
        remaining -= seconds
        if remaining < 4 && part != .goodbye { change(.goodbye) }
    }

    private mutating func change(_ next: Part) {
        part = next
        seated = false
        age = 0
        leg = 0
        ready = true
        toGuest = lap.isMultiple(of:2)
        ball = nil
    }

    private mutating func exchange(_ s: PlaySpace, radius: Float, a: inout VisitBeat,
                                   b: inout VisitBeat, cue: inout Cue?) {
        // The ball stays on one axis. A deliberate pass can reverse it once,
        // even if the pointer crossed the whole ball between samples.
        let limit = max(0.47,radius-1.31)
        if leg == 0 { throwFrom = toGuest ? -limit : limit }
        leg += s.dt
        let target = toGuest ? limit : -limit
        let t = smooth(0.20,1.06,leg)
        let x = lerp(throwFrom,target,t)
        let point = middle+V2(x*side,-0.81+0.18*sin(.pi*t))*s.unit
        let show = smooth(0,0.25,age)*(1-smooth(8.32,8.86,age))
        let item = WorldActor(kind:.yarn,position:point,reveal:show,phase:-x*side*2.32,scale:s.unit)
        ball = show > 0.001 ? item : nil
        let tap = window(leg,0,0.18,0.23,0.58)*show
        a.art.side = -side
        b.art.side = side
        a.art.performance.bat = toGuest ? tap : 0
        b.art.performance.bat = toGuest ? 0 : tap
        a.art.performance.focused = show
        b.art.performance.focused = show
        a.guide.look = (x/limit)*side*0.19
        b.guide.look = a.guide.look
        if leg >= 0.2 && leg-s.dt < 0.2 && age > 0.4 { cue = .toy }
        if !ready && simd_distance(s.mouse,point) > 1.26*s.unit { ready = true }
        if ready && leg > 0.28 && leg < 1, let sweep = s.sweep(at:point,radius:0.69,minimum:2.1),
           (toGuest ? -side : side)*sweep.x > 0.44 {
            returns += 1
            ready = false
            toGuest.toggle()
            throwFrom = x
            leg = 0.20
            cue = .toy
        } else if leg > 1.34 {
            toGuest.toggle()
            leg = 0
        }
    }

    mutating func advance(_ dt: Float, center: V2, yaw: Float, bounds: V4, mouse: V2,
                          brush: Brush, options o: Options, context: DesktopContext,
                          pressed: Bool, tip: V2? = nil, cue: inout Cue?) -> VisitBeat? {
        let u = o.unit
        let pad = min(3.05*u,(bounds.z-bounds.x)*0.43)
        let height = min(2.87*u,(bounds.w-bounds.y)*0.42)
        let lo = V2(bounds.x+pad,bounds.y+height)
        let hi = V2(bounds.z-pad,bounds.w-height)
        let room = (hi.x-lo.x)/(2*u)
        guard room >= 1.59 else { pause(); return nil }
        if !isKnownUniquelyReferenced(&driver) { driver = Driver(driver.cat) }
        if court != bounds || o.size != guest.size {
            court = bounds
            visible = 0
            guest.size = o.size
            side = center.x < (hi.x+lo.x)*0.5 ? 1 : -1
            span = min(room,4.26)
            let x = min(hi.x-span*u,max(lo.x+span*u,center.x+side*span*u))
            var y = min(hi.y,max(lo.y,center.y))
            if abs(y-mouse.y)<2.13*u && abs(x-mouse.x)<6*u {
                let toward: Float = y < (hi.y+lo.y)*0.5 ? 1 : -1
                y = min(hi.y,max(lo.y,mouse.y+toward*2.84*u))
            }
            middle = V2(x,y)
            let start = V2(min(hi.x,max(lo.x,x+side*7.8*u)),y)
            driver.cat = .guest(at:start,heading:-side*1.35,options:guest)
            // Rebuild the marks around the host after a job or display
            // change. Rejoin the activity instead of greeting from scratch.
            change(remaining >= 4 ? part : .goodbye)
        }
        visible += dt
        guest.hoverStyle = o.hoverStyle
        guest.hoverDelay = o.hoverDelay
        guest.outline = o.outline
        guest.sleepDelay = o.sleepDelay
        let here = PlaySpace(dt:dt,mouse:mouse,center:center,yaw:yaw,low:lo,high:hi,unit:u,brush:brush,nature:o.nature)
        let there = PlaySpace(dt:dt,mouse:mouse,center:driver.cat.center,yaw:driver.cat.pose.yaw,
                              low:lo,high:hi,unit:u,brush:nil,nature:guest.nature)
        let first = here.style, second = there.style
        var heading: Float = side*1.29
        var radius: Float = 1.66
        var pace: Float = 4.16
        var base = middle
        var duration: Float = 3.54
        var next = Part.rally
        switch part {
        case .hello: break
        case .rally:
            radius = min(3.73,span)
            heading = side*0.97
            duration = 8.88
            next = room > 5.72 ? .chase : .groom
        case .chase:
            let travel = min(8.5,room-2.02)
            let target = (lo.x+hi.x)*0.5
            let bounce = sin(age*1.42)
            base.x = lerp(middle.x,target,smooth(0,1.10,age)) + side*travel*u*bounce*smooth(0,1.10,age)
            base.x = min(hi.x-1.98*u,max(lo.x+1.98*u,base.x))
            radius = 1.98
            pace = 16
            heading = side*(cos(age*1.42)>0 ? 1.57 : -1.57)
            duration = 7.7
            next = .groom
        case .groom:
            radius = 1.31
            heading = side*0.57
            duration = 11.59
            next = .nap
        case .nap:
            // One cat takes the warm spot. Both then shuffle a paw's
            // width to share it. Keep the ordinary lane and speed guards.
            let steal = smooth(0.26,1.79,age)
            let share = smooth(1.72,3.08,age)
            radius = lerp(1.65,1.21,steal)
            base.x -= side*u*(0.43*steal-0.31*share)*(lap.isMultiple(of:2) ? 1 : -1)
            heading = side*0.39
            duration = 24+9*max(first.hesitation,second.hesitation)
            next = .rally
        case .goodbye:
            radius = min(2.86,span)
            duration = 5
            next = .goodbye
        }
        radius = min(radius,room)
        base.x = min(hi.x-radius*u,max(lo.x+radius*u,base.x))
        let hostMark = base-V2(side*radius*u,0)
        var friendMark = base+V2(side*radius*u,0)
        if part == .goodbye { friendMark.x = side > 0 ? hi.x : lo.x }
        let other = part == .chase ? heading : -heading
        var a = VisitBeat(guide:here.walk(to:hostMark,speed:pace*first.pace,facing:heading))
        var b = VisitBeat(guide:there.walk(to:friendMark,speed:pace*second.pace,facing:other))
        // Keep the lanes in order as a fast cat catches a slower one.
        // Only the inward steps are limited, so the leader can always leave.
        let gap = (there.center.x-center.x)*side/u
        let clearance = max(0,gap-min(3.48,2*radius-0.09))
        let limit = clearance*min(8,0.5/dt)
        if (hostMark.x-center.x)*side > 0 { a.guide.pace = min(a.guide.pace,limit) }
        if (friendMark.x-there.center.x)*side < 0 { b.guide.pace = min(b.guide.pace,limit) }
        let arrived = here.distance(hostMark) < 0.18 && there.distance(friendMark) < 0.18
        if arrived { seated = true }
        if seated || part == .goodbye { age += dt }
        if part == .chase {
            a.guide.racing = true
            b.guide.racing = true
        } else if seated {
            let t = age
            let ease = window(t,0,0.39,duration-0.54,duration)
            switch part {
            case .hello:
                let nose = window(t,0.41,0.83,1.14,1.51)
                let reply = window(t,1.17,1.57,1.86,2.22)
                a.art.sniff = nose*0.36
                b.art.sniff = reply*0.42
                a.face.ear.x = reply*0.33
                b.face.ear.y = nose*0.36
                a.blink = window(t,2.11,2.48,2.61,2.91)
                b.blink = window(t,2.36,2.68,2.89,3.24)
            case .rally:
                a.guide.rest = 2.86
                b.guide.rest = 2.86
                exchange(here,radius:radius,a:&a,b:&b,cue:&cue)
            case .groom:
                // Lower the hips before curling the tail after the chase.
                // A sudden sit can whip the tip past the other cat.
                a.guide.rest = lerp(1.84,2.44,sat(t/1.06))
                b.guide.rest = lerp(1.84,2.44,sat(t/1.12))
                a.art.play(.wash,age:t,dt:dt,weight:ease,side:-side)
                b.art.play(.wash,age:max(0,t-1.24),dt:dt,weight:ease,side:side)
                b.blink = ease*window(t,0.33,0.72,1.04,1.36)
                a.face.head = side*0.16*window(t,4.22,4.76,5.12,5.69)
                GuestMoments.tease(t-4.47,host:&a,visitor:&b,side:side,short:o.resolvedAppearance.shortTail,
                                   gap:(there.center-center)/u,tip:tip,style:second)
                let yawn = t-7.67
                if lap.isMultiple(of:2) {
                    GuestMoments.yawn(yawn,first:&a,next:&b,delay:1.01+0.48*second.hesitation)
                } else {
                    GuestMoments.yawn(yawn,first:&b,next:&a,delay:1.01+0.48*first.hesitation)
                }
            case .nap:
                let corner = lap.isMultiple(of:2) ? side : -side
                GuestMoments.listen(t,who:&a,side:corner,angle:heading)
                GuestMoments.listen(t-0.29,who:&b,side:corner,angle:other)
                a.guide.rest = t > 3.54 ? o.sleepDelay-1.68+t-3.54 : (arrived ? 2.86 : 0)
                b.guide.rest = t > 4.30 ? o.sleepDelay-1.68+t-4.30 : (arrived ? 2.86 : 0)
                a.face.ear.x += 0.18*window(t,9.46,9.62,9.71,9.96)
                b.face.tip = 0.26*window(t,9.12,9.42,9.65,10.07)
            default: break
            }
        }
        driver.cat.context.pointer = context.pointer
        driver.cat.step(dt,mouse:mouse,bounds:bounds,options:guest,partner:b,guestPressed:pressed)
        if age >= duration {
            if part == .nap { lap += 1 }
            change(next)
        }
        return a
    }
}
