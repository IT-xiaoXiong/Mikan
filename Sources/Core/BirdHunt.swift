import Foundation
import simd

// The bird, the takeoff mark and the empty patch of ground all live on the
// desktop. Once the cat commits, neither the mouse nor the bird steers it.
struct BirdHunt {
    static let flight: Float = 0.865
    static let duration: Float = 4.63
    let direction: Float
    let approach, landing, perch: V2
    let yaw: Float
    private let unit: Float
    private let lookout: V2
    private let escape: V2
    private let sidestep: Float
    private var pause: Float = 0
    private var secondRun: Float = 0
    private var stalk: Float = 0
    private var watch: Float = 0
    private var dart: Float = 0
    private static let observe: Float = 0.78

    init(from start: V2, near spot: V2, low: V2, high: V2, screen: V4, unit u: Float) {
        unit = u
        // Leave room to show the leap in profile and the bird above it.
        // Work in the local monitor's coordinates, including negative origins.
        let room = high-low
        var end = spot
        let longer: Float = start.x < (low.x+high.x)*0.5 ? 1 : -1
        let gap = min(10*u,room.x*0.38)
        if abs(end.x-start.x)<gap {
            end.x = longer>0 ? high.x-0.08*room.x : low.x+0.08*room.x
        }
        let sign: Float = end.x >= start.x ? 1 : -1
        direction = sign
        let drift = min(7*u,abs(end.x-start.x)*0.34)
        let ceiling = max(low.y,high.y-min(2.7*u,room.y*0.30))
        // A perfectly horizontal track stacks all four legs. Where the
        // desktop has space, approach a little diagonally, like a cat
        // cutting in from the flank. Keep the body aligned with its feet.
        let shallow = abs(end.y-start.y) < 0.41*drift
        let offset = shallow ? (start.y-low.y >= 0.5*drift ? -0.59 : 0.49)*drift : end.y-start.y
        end.y = min(ceiling,max(low.y,start.y+min(drift,max(-drift,offset))))
        end = simd_clamp(end,low,high)
        let delta = end-start
        let distance = simd_length(delta)
        let axis = distance>0.001 ? delta/distance : V2(sign,0)
        let jump = min(2.96*u,0.37*distance)
        landing = end
        // The cat may have started outside the inset after a resize.
        approach = simd_clamp(end-axis*jump,low,high)
        yaw = atan2(axis.x,-axis.y/floorProjection)
        // Stay far enough away to dash a second time. Shrink the two
        // stretches together on the small desktop in the settings preview.
        let lastDash = min(5.45*u,simd_distance(start,approach)*0.46)
        lookout = simd_clamp(approach-axis*lastDash,low,high)
        let pad = simd_min(V2(0.88,0.74)*u, V2(screen.z-screen.x,screen.w-screen.y)*0.45)
        let minPt=V2(screen.x,screen.y)+pad, maxPt=V2(screen.z,screen.w)-pad
        perch = simd_clamp(end+V2(1.24*sign,-0.72)*u,minPt,maxPt)
        let roomAhead = sign>0 ? maxPt.x-perch.x : perch.x-minPt.x
        let out: Float = roomAhead>3.15*u ? sign : -sign
        sidestep = sign*min(0.57*u,roomAhead)
        escape = simd_clamp(perch+V2(4.05*out,5.84)*u,minPt,maxPt)-perch
    }

    // Use a braking distance instead of easing the remaining distance
    // every frame. Each stop has a moment with *zero* velocity.
    func pace(from center: V2, normal: Float) -> Float {
        let left = simd_distance(center,approach)/unit
        let sprint = min(7.4,normal)
        let firstStep = lerp(2.55,sprint,smooth(0.39,0.54,secondRun))
        return min(firstStep,sqrt(2*45*left))*smooth(0,0.09,secondRun)
    }

    mutating func pursue(_ dt: Float, age: Float, center: V2, facing: Float,
                         normal: Float) -> Excursion? {
        let gap = simd_distance(center,lookout)/unit
        let remaining = simd_distance(center,approach)/unit
        let aligned = 1-smooth(0.37,1.28,abs(wrap(yaw-facing)))
        let holding = gap < 0.014 || pause > 0
        if holding { pause += dt }
        let second = pause >= Self.observe
        let speed: Float
        if second {
            secondRun += dt
            speed = pace(from:center,normal:normal)
        } else {
            speed = holding ? 0 : min(normal,sqrt(2*76*gap))*smooth(0.05,0.32,age)
        }
        // Drop below the shoulder line as the paws brake, keep looking
        // straight at the prey, then unweight the body for the short dash.
        let lowering = holding ? 1 : 1-smooth(0.12,2.85,gap)
        // Shift weight just before the first push, then load the wrists
        // to absorb the stop. Feet follow the same distance-based solver.
        dart = second ? smooth(0.32,0.48,secondRun)*smooth(0.02,0.58,remaining) : 0
        let low = lowering*(1-0.30*dart)
        stalk += (low-stalk)*damp(25,dt)
        let first = smooth(0,0.12,pause)*(1-smooth(Self.observe-0.12,Self.observe,pause))
        let last: Float = second ? 1-smooth(0.02,0.55,remaining) : 0
        watch += (max(first,last)-watch)*damp(26,dt)
        guard !second || remaining>0.013 else {
            watch=1
            stalk=1
            dart=0
            return nil
        }
        let mark = second ? approach : holding ? center : lookout
        return Excursion(goal:mark,heading:yaw,pace:speed*aligned)
    }

    func animateBird(_ p: inout WorldActor, t: Float, elapsed: Float, dt: Float, cue: inout Cue?) {
        let fly = t-Self.flight
        let face: Float = escape.x<0 ? -1 : 1
        p.facing = face
        p.scale = unit*0.78
        p.reveal *= 1-smooth(0.75,1.06,fly)
        if fly<0 {
            let beat = elapsed.truncatingRemainder(dividingBy:1.96)
            let peck = window(beat,0.44,0.61,0.65,0.80) + 0.78*window(beat,0.84,0.96,1.02,1.17)
            // When the bird glances up, freeze before closing the gap.
            let listen = window(pause,0,0.18,0.50,0.77)
            p.peck = peck*(1-listen)*(1-smooth(0.27,0.55,t))
            p.phase = 0
            if elapsed>=0.39 && elapsed-dt<0.39 { cue = .chirp }
        } else {
            // A quick upward burst clears the leading paw before banking.
            p.peck = nil
            let u = sat(fly/1.04)
            // Clear the paws vertically on the first downstroke. Turn
            // away only after lifting, especially near a screen edge.
            let glide = (1-u)*(1-u)
            let rise = 0.89*(1-glide*glide*glide)+0.11*u
            let dodge = sidestep*smooth(0,0.143,u)
            let bank = lerp(dodge,escape.x,smooth(0.14,1,u))
            p.position = perch + V2(bank,escape.y*rise)
            p.phase = 1.24*fly+0.14*smooth(0,0.23,fly)-0.029
            if fly<dt { cue = .rustle }
            if t>=3.23 && t-dt<3.23 { cue = .huff }
        }
    }

    func steer(_ g: inout Excursion, t: Float, from takeoff: V2) {
        g.goal = takeoff+(landing-takeoff)*PlayMotion.jumpProgress(t)
        g.heading = yaw
        g.pace = 12
        let bank: Float = escape.x<0 ? -1 : 1
        g.look = 0.45*bank*window(t,1.42,1.87,2.42,2.91)
        // Turn the chest just enough to let the viewer see the ears drop.
        g.heading += wrap(direction*0.62-yaw)*smooth(1.54,2.58,t)
        g.rest = 2.90*smooth(2.22,2.92,t)
    }

    func style(_ a: inout ActivityPose, t: Float, elapsed: Float, fade: Float) {
        let attention = smooth(0.07,0.40,elapsed)*fade
        let prowl = stalk*attention*(1-smooth(0.73,0.92,t))
        let still = watch*prowl
        a.play(.chase,age:t,dt:0,weight:fade,side:-direction)
        a.performance.crouch = 0 // Keep walking contacts through both brakes.
        a.performance.prowl = prowl
        a.performance.flatten = still
        a.performance.dart = dart*attention
        a.performance.focused = attention*(1-smooth(1.61,2.65,t))
        a.performance.alert = attention*(1-smooth(2.38,2.85,t))
        a.performance.tailTap = prowl*(0.36+0.27*sin(7*elapsed))*(1-smooth(0.45,0.69,t))
        a.performance.haunch = still*window(t,0.045,0.24,0.58,0.74)
        a.performance.wiggle = still*window(t,0.10,0.24,0.56,0.71)*sin(23*t-2.42)
        a.performance.coil = fade*window(t,0.57,0.72,0.751,0.858)
        a.performance.launch = fade*window(t,0.77,0.95,1.14,1.39)
        a.performance.catchBird = fade*window(t,0.77,0.95,1.11,1.36)
        a.performance.gatherLegs = fade*window(t,1.07,1.24,1.29,1.43)*0.53
        a.performance.rearImpact = fade*window(t,1.32,1.43,1.49,1.68)
        a.performance.tongue = 0
        // Check the empty paws, follow the departing bird, then sag on
        // the exhale. Leave a beat before looking down a second time.
        a.sniff = fade*(0.62*window(t,1.32,1.52,1.66,1.94) + 0.47*window(t,3.02,3.38,3.95,4.52))
        let listening = still*window(pause,0.20,0.36,0.48,0.66)
        a.performance.chin = 0.135*listening+fade*window(t,1.68,1.97,2.59,3.02)*0.81
        a.performance.inhale = fade*window(t,2.70,3.07,3.14,3.55)*0.76
        a.performance.regret = fade*window(t,2.62,3.29,4.04,4.63)
        a.watch = attention*window(t,1.61,1.89,2.45,2.70)
    }
}
