import Foundation
import simd

// Each pair lands in a different part of the bound. Keep these contacts
// separate from the diagonal walk so the flight phases stay completely free.
struct SprintContacts {
    // Do not let the largest pet spend half a second on one bound.
    static func stride(_ unit: Float, scale: Float) -> Float {
        min(5*scale,(152 + 54*(scale-1))/unit)
    }
    struct Landing {
        var anchor: V2?
        var offset = V2.zero
        var influence: Float = 0
    }
    private(set) var legs = [Landing](repeating:Landing(),count:4)
    private var active = false

    mutating func translate(_ offset: V2) {
        for i in legs.indices {
            if let anchor=legs[i].anchor { legs[i].anchor=anchor+offset }
        }
    }

    mutating func advance(center: V2, unit: Float, phase: Float, yaw: Float, velocity: V2, stride: Float, weight: Float) {
        let strength = smooth(0.48,0.86,weight)
        guard strength > 0 else {
            if active { self = SprintContacts() }
            return
        }
        active = true
        let direction = velocity/max(0.1,simd_length(velocity))
        let c = cos(yaw), s = sin(yaw)
        for i in 0...3 {
            let sign: Float = i.isMultiple(of:2) ? 1 : -1
            let front = i<2
            let mid: Float = front ? 0.58 : 0.177
            let t = phase+sign*0.045-mid
            let blend = 1-smooth(0.112,0.182,abs(t))
            guard blend > 0 else { legs[i] = Landing(); continue }
            let x = sign * 0.38
            let z: Float = front ? 0.74 : -0.56
            let neutral = V2(x*c+z*s,-0.9365-(z*c-x*s)*floorProjection)
            if legs[i].anchor == nil {
                legs[i].anchor = center + (neutral-direction*(stride*t))*unit
            }
            let offset = ((legs[i].anchor ?? center)-center)/unit
            // A hard reversal releases this paw instead of stretching a leg.
            legs[i].influence = strength * blend * (1-smooth(0.85,1.21,simd_distance(offset,neutral)))
            legs[i].offset = offset
        }
    }
}

// Orthographic ground plane used by the IK solver. During stance the target is
// an absolute point on the desktop. Only a swinging foot gets a new target.
struct PawTarget {
    var offset: V2
    var lift: Float
    var planted: Bool
}

struct Footsteps {
    private struct Paw {
        var ground: V2
        var takeoff: V2
        var lifted = false
        var height: Float = 0
        var lastNeutral: V2
        var speed = V2.zero
        init(_ at: V2) { ground = at; takeoff = at; lastNeutral = at }
    }
    private var paws: [Paw] = []
    private var lastUnit: Float = 0
    private var diagonal = 0
    private var progress: Float = 1
    private var previousCenter = V2.zero
    private var previousYaw: Float = 0
    private var reversing = false
    private var amplitude: Float = 0
    private var strideRate: Float = 3
    private var cycleDistance: Float = 0
    private var weight: Float = 0

    mutating func translate(_ offset: V2) {
        previousCenter += offset
        for i in paws.indices {
            paws[i].ground += offset
            paws[i].takeoff += offset
            paws[i].lastNeutral += offset
        }
    }

    mutating func advance(_ dt: Float, center: V2, unit: Float, pivot: Bool, settling: Bool, pose: inout Pose) {
        let yaw = pose.yaw
        let s = sin(yaw), c = cos(yaw)
        let travel = simd_distance(center,previousCenter) / unit
        let angle = abs(wrap(yaw - previousYaw))
        previousCenter = center
        previousYaw = yaw
        pose.feet.removeAll(keepingCapacity:true)
        pose.plantWeight = 0
        pose.weightShift = 0
        pose.footBob = 0
        // Leave leaps, grabs, rolls and sleeping poses to their own choreography.
        if pose.tuck > 0.001 || pose.dazed > 0.001 || pose.sleep > 0.1 ||
           max(pose.stretch,pose.gather,pose.drowsy) > 0.001 || pose.hop > 0.001 ||
           unit != lastUnit || travel > 0.56 || angle > 0.36 {
            paws.removeAll(keepingCapacity:true)
            progress = 1
            lastUnit = unit
            weight = 0
            cycleDistance = 0
            return
        }
        // The two diagonals alternate. Each shoulder and hip has its own
        // velocity, so the outside foot travels farther through a corner.
        func neutral(_ i: Int) -> V2 {
            let front = i < 2
            let pad = pose.activity.performance.stalkPad(front:front)
            let width = lerp(0.38, front ? 0.29 : 0.43, pose.sit) + pad.x
            let x = (i.isMultiple(of:2) ? width : -width) + (front ? 0.04 : 0.24) * sin(pose.bend)
            let z: Float = (front ? lerp(0.70,0.676,pose.sit) : lerp(-0.57,0,pose.sit)) + pad.y
            let uv = V2(x*c + z*s, -0.9365 - (z*c - x*s) * floorProjection)
            return center + uv * unit
        }
        if paws.isEmpty {
            for i in 0..<4 { paws.append(Paw(neutral(i))) }
            progress = 1
            diagonal = 0
        }
        let speed = (travel + angle * 0.38) / dt
        let walkable = pivot || speed < 5.5 || pose.backing > 0.5 || pose.activity.performance.dart > 0.1
        let desiredWeight = walkable ? (1 - smooth(0.04,0.76,pose.run)) : 0
        weight += (desiredWeight - weight) * damp(desiredWeight > weight ? 24 : 39,dt)

        var error = SIMD2<Float>.zero
        for i in paws.indices {
            let ideal = neutral(i)
            let delta = (ideal - paws[i].lastNeutral) / (dt * unit)
            paws[i].speed += (delta - paws[i].speed) * damp(27,dt)
            paws[i].lastNeutral = ideal
            let pair = i == 0 || i == 3 ? 0 : 1
            error[pair] = max(error[pair],simd_distance(ideal,paws[i].ground) / unit)
        }
        // Do not play a treadmill walk on a stationary pointer. End a step
        // even if the pointer stops mid-air, then place the trailing pair.
        let moving = speed > 0.135
        let maxError = max(error.x,error.y)
        if progress >= 1 && (maxError > 0.094 || (moving && maxError > 0.034)) {
            if error[1-diagonal] > error[diagonal] + 0.18 { diagonal = 1-diagonal }
            progress = 0
            cycleDistance = 0
            reversing = pose.backing > 0.55
            amplitude = min(1, max(maxError * 2.6, speed * 0.92))
            for i in paws.indices { paws[i].takeoff = paws[i].ground }
        }
        let inStep = progress < 1
        if inStep {
            // The lead and the time between contacts grow together. Keep
            // reverse steps and tight turns short to avoid crossing ankles.
            let reach = pivot || reversing ? 1 : 1 + 0.54*(pose.stepScale-1)*smooth(0.45,2,speed)
            // After a wheel stroke the body pivots back in place. Tuck the
            // trailing foot under it before the shoulders come to rest.
            let cadence: Float = settling ? 6.2 : 2.65 + 4.3*pose.activity.performance.prowl
            let rate = min(9.2, max(cadence, 2.25 + speed * 0.90))/reach
            strideRate += (rate - strideRate) * damp(32,dt)
            cycleDistance += travel + angle * 0.27
            // Limit the distance between changes of support, even if frame
            // intervals fluctuate or the cursor suddenly changes direction.
            progress = min(1, max(progress + strideRate * dt, cycleDistance / (0.745*reach)))
            let arc = sin(.pi * progress)
            let sign: Float = diagonal == 0 ? -1 : 1
            pose.weightShift = sign * arc * amplitude
            pose.footBob = arc * arc * amplitude
        }

        for i in paws.indices {
            let pair = i == 0 || i == 3 ? 0 : 1
            let front = i < 2
            let delay: Float = (front == reversing) ? 0.14 : 0
            let q = sat((progress - delay) / 0.86)
            let reaching = max(pose.left, pose.right) > 0.002
            let braced = reaching && front && !moving
            if braced {
                // A swat loads the other front paw. Do not lift that support
                // foot when the hind legs unfold from a sitting posture.
                let swipe = i == 0 ? pose.left : pose.right
                if swipe > 0.96 { paws[i].ground = paws[i].lastNeutral }
                paws[i].height = 0
                paws[i].lifted = false
            } else if pair == diagonal && q > 0 && (q < 1 || paws[i].lifted) {
                let stride = paws[i].speed * (0.47 / max(2.6,strideRate))
                let maxLead: Float = pivot ? 0.425 : 0.34
                let lead = stride * min(1, maxLead / max(0.0001, simd_length(stride)))
                let aim = paws[i].lastNeutral + lead * unit
                paws[i].ground = paws[i].takeoff + (aim - paws[i].takeoff) * smooth(0,1,q)
                let fold = 1-0.56*pose.activity.performance.prowl
                paws[i].height = (front ? 0.325 : 0.267) * amplitude * fold * max(0,sin(.pi*q))
                paws[i].lifted = q < 1
            }
            let deviation = simd_distance(paws[i].ground, paws[i].lastNeutral) / unit
            // A fling breaks into a run. Do not stretch an IK chain across the screen.
            if deviation > 1.18 {
                paws[i] = Paw(paws[i].lastNeutral)
                weight = 0
            }
            let offset = (paws[i].ground - center) / unit
            pose.feet.append(PawTarget(offset:offset, lift:paws[i].height, planted:!paws[i].lifted))
        }
        if inStep && progress >= 1 { diagonal = 1 - diagonal }
        pose.plantWeight = weight * (1 - smooth(0,0.10,pose.sleep)) * (1 - pose.grip)
    }
}
