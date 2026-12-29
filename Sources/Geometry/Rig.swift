import Foundation
import simd

// Periodic Hermite spline for continuous gallop foot trajectories.
private func keyPose(_ keys: [V2], _ phase: Float) -> V2 {
    let n = keys.count
    let f = (phase - floor(phase)) * Float(n)
    let i = Int(f) % n
    let t = f - floor(f)
    let a = keys[(i + n - 1) % n], b = keys[i], c = keys[(i + 1) % n], d = keys[(i + 2) % n]
    let start = (c - a) * 0.5, end = (d - b) * 0.5
    return b + (c - b) * (t * t * (3 - 2 * t)) + (start * (1 - t) - end * t) * (t * (1 - t))
}

struct Limb {
    var socket: V3
    var bend: V3
    var ankle: V3
    var toe: V3
    var footDir: V3
    var side: Float
    var front: Bool
}

// 3D-posed cute chunky feline rig projected analytically into 2D capsule + ellipsoid primitives
// for liquid metaball SDF rendering on Metal.
struct Rig {
    let pose: Pose
    let longHair: Bool
    let sprawl: Float
    let transform: simd_float3x3
    let squashVec: V3
    let headBasis: simd_float3x3
    let root: V3
    let hip, chest, belly, head: V3
    let midCtl, neckCtl: V3
    let backDir: V3
    var limbs = [Limb]()
    var tail = [V4]()
    let blink, earTwitch, breath: Float
    let loaf: Float

    // Rounded kitten cheeks, with room below the chin for the raised forepaw.
    static let skullRadii = V3(0.864, 0.688, 0.732)
    static let upperLen: Float = 0.44
    static let foreLen: Float = 0.44
    static let thighLen: Float = 0.44
    static let shinLen: Float = 0.42

    func worldPt(_ p: V3) -> V3 {
        let local = V3(p.x * squashVec.x, (p.y - 0.90) * squashVec.y, p.z * squashVec.z)
        return transform * local + V3(0, 0.90, 0) + root
    }

    // Position used by the rendered foot ellipsoid, before adding the screen origin.
    func projectedToe(_ leg: Int) -> V2 {
        let p = project3D(worldPt(limbs[leg].toe))
        return V2(p.x, p.y)
    }

    func projectedTailTip() -> V2 {
        let tip = tail[12]
        let p = project3D(worldPt(V3(tip.x,tip.y,tip.z)))
        return V2(p.x,p.y)
    }

    init(_ p: Pose, coat: Coat = .apricot) {
        self.init(p,longHair:coat.longHair)
    }

    init(_ p: Pose, longHair: Bool) {
        pose = p
        self.longHair = longHair
        sprawl = longHair ? p.sprawl : 0
        let a = p.activity
        let compact = p.renderSize > 0 && p.renderSize < 66
        let peeking = p.peekSide != 0
        let pad = a.keyboard
        let hands = smooth(0.26,0.93,pad.reveal)
        let strike = pad.press, hover = pad.lift
        let keyLook = pad.gaze * hands
        let tap = (strike.x - strike.y) * hands
        let dip = (strike.x + strike.y) * hands
        let loading = a.side * (0.13*a.wash + 0.23*a.bat)
        let flank = sprawl * p.tailSide
        let t = p.time
        let nap = max(p.sleep,p.drowsy), sit = p.sit, curl = p.tuck, run = p.run
        let gait = p.walk * (1 - sit)
        let play = p.energy
        let reach = max(p.grip, p.stretch)
        let pat = p.pawPress, liftPaw = p.pawLift
        let attentive = p.attention * (1 - nap) * (1 - reach)
        loaf = max(sit, nap)

        let beat = p.phase * tau
        let bound = run * gait
        let push = -cos(beat)
        let flight = smooth(0.16, 0.92, push)
        let pendulum = sin(beat * 2 - 0.24)
        let hopArc = 0.20 * flight + 0.095 * max(-push, 0)
        let weight = p.plantWeight
        let liftBody = lerp(0.048 * pendulum * gait, (0.083 * p.footBob - 0.03 * gait), weight)
        let bounce = (liftBody * (1 - run) + hopArc * bound) * (0.75 + 0.34 * play)
        let spring = p.hop * (compact ? 0.15 : 0.34 + 0.20 * play)
        let pant = sin(t * 2.04 + sin(t * 0.88) * 0.46)
        breath = pant * (0.024 + 0.015 * nap)

        let lidT = (t + 0.18 * sin(t * 0.84)).truncatingRemainder(dividingBy: 4.55)
        let quick = window(lidT, 2.35, 2.43, 2.46, 2.57)
        let double = window(lidT, 2.71, 2.77, 2.80, 2.89) * smooth(0, 0.42, sin(t * 0.61))
        blink = max(p.sleep, p.renderSize > 0 ? 0.76*p.drowsy : 0, curl, quick, double, p.stretch * 0.92,
                    a.wipe, a.rub, a.lick*0.82, a.loaf*(0.26 + 0.15*sin(t*1.41)))
        let flick = t.truncatingRemainder(dividingBy: 6.9)
        earTwitch = sin(flick * 32) * window(flick, 0.85, 0.95, 1.1, 1.36) * 0.13 - run * gait * 0.07
                    + 0.135*a.peek - 0.08*a.wipe + 0.030*tap + p.boxDepth*0.09*sin(t*15)

        let sq = min(1.30, max(0.75, p.squash * (compact ? 0.94 + 0.06*p.sleep : 1)))
        let kxz = 1.0 / sqrt(sq)
        squashVec = V3(kxz, sq, kxz)

        let lean = p.turn * (0.07 + 0.04 * play)
        // Wind the active shoulder back while loading the opposite foot. The
        // shoulder line sweeps forward, but neither the pelvis nor the feet spin.
        let swat = p.left - p.right
        let wind = swat * liftPaw, drive = swat * pat
        let twist = 0.42 * wind - 0.49 * drive - loading + 0.061*tap
        let shoulder = rot(twist, Y) * rot(0.275 * wind - 0.205 * drive - 0.10*tap + loading, Z)
        let wobble = sin(p.time * 14) * p.dazed * (1 - p.fall)
        // On a tumble/fall, flop sideways onto the flank with face toward viewer and chubby paws kicking!
        let tilt = p.fall * 1.48 + wobble * 0.19 - lean * 0.44
        transform = rot(p.yaw - 0.661 * flank, Y) * rot(tilt, Z) * rot(p.roll, X)
        let rollLift = (0.27 * (1-cos(p.roll)) + 0.25*sin(p.roll)) * curl
        let floorLift: Float = compact ? 0.05 + 0.30 * nap + rollLift : 0
        root = V3(0.36*a.side*a.spring, floorLift + spring + 0.05 * curl + 0.08 * p.fall + 0.25*a.spring, 0)

        // Keep the waist flexible, with a longer line of action in flight.
        let shift = lerp(gait * sin(beat) * 0.036, 0.079 * p.weightShift, weight) * (1 - run)
        let extend = push * bound
        let bend = p.bend * (1 - nap) * (1 - sit)
        let rearY = 0.95 + bounce - 0.075 * bound * sin(beat + 0.60) - 0.07 * p.brake
        let rearZ = -0.654 - 0.24 * extend + 0.11 * abs(bend) - 0.08 * attentive
        var hind = V3(-shift + 0.30 * sin(bend), rearY, rearZ)
        hind = blend(hind, V3(0, 0.60, -0.44), sit)
        hind = blend(hind, V3(0,0.545,-0.58), a.loaf)
        hind = blend(hind, V3(0.066 * p.tailSide, 0.536, -0.748), nap)
        hind = blend(hind, V3(0, 0.581, -0.808), sprawl)
        hind = blend(hind, V3(0, 1.00, -0.34), curl)
        hind = blend(hind, V3(0, 0.92, -0.58), p.fall)
        hind.y += p.grip * 0.06 + attentive * 0.024
        hind = blend(hind, V3(0,1.307,-0.758), p.stretch)
        hind += V3(0,0.095,0.06) * p.gather
        hind.y += 0.20*a.puff
        hind.z += 0.12*a.puff
        hind.x -= 0.046 * wind + 0.025 * drive
        hind.x -= p.peekSide * 0.95

        let frontY = 1.075 + bounce + 0.09 * bound * sin(beat - 0.38) - 0.08 * p.brake
        var fore = V3(shift + 0.05 * sin(bend), frontY, 0.552 + 0.18 * extend)
        fore = blend(fore, V3(0, 1.256, 0.20), sit)
        fore = blend(fore, V3(0,0.635 + breath*0.46,0.48), a.loaf)
        fore.y += 0.065*a.puff
        fore.x += -loading + tap*0.051 + a.side*a.rub*0.135
        fore.y += 0.12*a.bat - 0.071*a.wash - 0.15*hands - 0.07*dip - 0.28*a.rub
        fore.z += 0.12*a.wash + 0.23*hands + 0.14*a.rub
        fore = blend(fore, V3(0, 0.455, 0.528), nap)
        fore = blend(fore, V3(0, 0.553, 0.627), sprawl)
        fore = blend(fore, V3(0, 0.64, 0.54), p.grip)
        fore = blend(fore, V3(0, 0.469, 0.919), p.stretch)
        fore += V3(0,0.16,-0.055) * p.gather
        fore.y += breath + 0.16 * p.hop + 0.085 * liftPaw - 0.21 * pat - 0.08 * attentive
        fore.z += 0.21 * pat - 0.065 * liftPaw - 0.085 * attentive
        fore.x += -0.196 * wind + 0.138 * drive
        fore = blend(fore, V3(0, 1.24, 0.18), curl)
        fore = blend(fore, V3(0, 0.96, 0.44), p.fall)
        if peeking {
            // 肩背退回黑块内，给歪向屏幕外侧的脸和长毛胸襟留出纵深。
            fore.x -= p.peekSide * 1.14
            fore.z -= 0.24
        }
        if compact { fore.y += 0.21*pat + 0.045*bound + 0.07*max(p.left,p.right) + 0.21*p.stretch }

        let spineDir = simd_normalize(fore - hind)
        let upFrac = smooth(0.05, 0.85, spineDir.y)
        // Always point backDir outward toward world +Y / away from belly (never flip sign!).
        var bDir = V3(0, 1 - upFrac * 0.85, -upFrac * 0.85)
        bDir = bDir - spineDir * simd_dot(bDir, spineDir)
        backDir = simd_length(bDir) > 1e-4 ? simd_normalize(bDir) : Y

        let spineLen = simd_distance(hind, fore)
        let arch = min(0.26, max(-0.08, 0.06 + (1.12 - spineLen) * 0.28 - extend * 0.15 + breath * 0.8))
        midCtl = (hind + fore) * 0.5 + backDir * (arch + 0.76*a.puff + 0.36 * p.gather - 0.112 * p.stretch) + V3(-0.08 * bend - 0.09 * wind, 0, 0)
        hip = hind
        chest = fore
        belly = midCtl

        // Counterbalance the raised paw, keeping the eyes on the target.
        let lift = max(p.left, p.right)
        let headPull: Float = 0.85
        let baseHead = V3(p.look * 0.18 - 0.24 * wind + 0.073 * drive, 1.828, 0.90)
        var targetHead = baseHead + V3(0, -bounce * 0.35 - 0.11 * bound + 0.06 * p.brake - 0.06 * lift + 0.06 * p.hop, 0.07 * bound)
        targetHead = blend(targetHead, V3(0, 1.996 + breath * 0.9, 0.435), sit)
        targetHead = blend(targetHead,V3(0,1.24 + breath,0.905),a.loaf)
        targetHead.y += -0.26*a.puff + 0.125*a.call - 0.038*a.chew
        targetHead.z += 0.15*a.call - 0.11*a.puff
        targetHead.y -= 0.54*a.sniff
        targetHead.z += 0.22*a.sniff
        if peeking {
            targetHead.x += p.peekSide * (1.01 + 0.02*sin(t*1.6))
            targetHead.y -= 0.23
            targetHead.z += 0.53
        }
        targetHead.y -= p.eating * 0.09
        targetHead.z += p.eating * (0.09 + 0.12 * a.sniff)
        targetHead.y += 0.17*a.peek - 0.164*a.wash - 0.115*a.lick - 0.10*hands
        targetHead.y -= 0.042*dip + 0.41*a.rub
        targetHead.x += a.side*(0.051*a.lick - 0.10*a.wipe + 0.18*a.rub) + tap * 0.02 + keyLook.x * 0.067
        targetHead.z += 0.14*a.lick + 0.11*hands + 0.15*a.rub
        let peek = nap - p.sleep
        targetHead = blend(targetHead, V3(-0.13 * p.tailSide, 0.81 + breath * 0.28 + 0.42 * peek, 1.216), nap)
        targetHead = blend(targetHead, V3(0.04 * p.tailSide, 0.657 + 0.15 * breath, 1.56), sprawl)
        targetHead = blend(targetHead, V3(0, 1.18, 0.96), p.grip)
        targetHead = blend(targetHead, V3(0, 0.941, 1.494), p.stretch)
        targetHead += V3(0,0.092,-0.116) * p.gather
        targetHead = blend(targetHead, V3(0, 1.32, 0.36), curl)
        targetHead = blend(targetHead, V3(0, 1.32, 0.88), p.fall)
        targetHead.z += 0.135 * pat - 0.09 * attentive - 0.14 * p.hop
        targetHead.y += 0.08 * p.hop - 0.205 * pat + 0.13 * liftPaw - 0.13 * attentive
        // 走路时收颈，腾空时屈身，给耳尖留出空间，头部本身保留圆形。
        if compact {
            let duck = 0.25 + 0.56*p.hop + 0.31*gait*(1-run) + 0.14*bound
            let highPaw = 0.38*a.peek + 0.24*liftPaw + 0.32*abs(p.turn)
            let seated: Float = peeking ? 0 : 0.18*sit
            targetHead.y -= (duck + highPaw + seated) * (1-nap) * (1-p.stretch)
        }
        head = blend(fore, targetHead, headPull)
        neckCtl = fore + spineDir * 0.22

        let nod = -0.10 + bound * 0.11 + 0.05 * pendulum * gait + 0.10 * p.brake + lift * 0.05 + p.grip * 0.12 + p.sleep * 0.059 - p.gather * 0.15 + curl * 0.85 - p.fall * 0.18
        let cock = 0.05 * sin(t * 1.65) + p.turn * 0.14 + 0.15 * wind - 0.143 * drive + wobble * 0.26 + p.sleep * p.tailSide * 0.246 - p.fall * 0.28
        let glance = longHair && !peeking ? p.tailSide * (0.174 * sit + 0.05 * nap) : 0
        let faceYaw = (peeking ? p.look*0.56 : p.look) + nap * p.tailSide * 0.076 + 0.41 * twist + glance
        let interest = 0.36*a.wash + 0.19*a.wipe + 0.63*a.peek - 0.31*a.rub - 0.39*a.watch
        let bow = 0.44*a.sniff - 0.15*a.call + 0.093*a.chew + 0.28*a.lick + 0.085*a.wash + 0.168*hands + 0.17*keyLook.y + 0.042*dip - 0.43*a.peek + 0.13*p.typingCheer
        let tiltHead = a.side*(0.24*a.wipe - 0.14*a.peek + 0.42*a.rub + 0.18*a.watch)
        let chatter = 0.62*a.chew*(1-a.puff)*(1-p.eating)
        let lookAt = faceYaw + a.side*(interest + 0.82*a.puff + chatter) + 0.11*keyLook.x + 0.018*tap - glance*hands
        headBasis = rot(lerp(lookAt, 1.02 * p.tailSide, sprawl), Y)
                  * rot(nod + 0.17 * pat + 0.18 * attentive - sprawl * 0.198 + bow, X)
                  * rot(cock + 0.105 * attentive + flank * 0.48 + tiltHead - p.peekSide * p.peekTilt, Z)

        // Four short chubby legs with 2-bone IK.
        for i in 0..<4 {
            let front = i < 2
            let s: Float = i % 2 == 0 ? 1 : -1
            let attach = front ? fore : hind
            let socketOffset = front
                ? V3(s * 0.33, -0.05, 0.08 + 0.10 * upFrac)
                : V3(s * (0.35 + 0.08 * loaf), -0.14, -0.04)
            let socket = attach + (front ? shoulder * socketOffset : socketOffset)
            let off: Float = [0, 0.5, 0.74, 0.24][i]
            let fraction = p.phase + off - floor(p.phase + off)
            let stance: Float = 0.59
            let swing = sat((fraction - stance) / (1 - stance))
            let inAir = sin(.pi * swing)
            let advance = fraction < stance ? 0.5 - fraction / stance : smooth(0, 1, swing) - 0.5
            let stepLength = p.stride * stance
            let arc = (0.14 + 0.06 * p.stride) * max(0, inAir) * (1.1 - 0.25 * swing)
            let boundPhase = p.phase + s * 0.045
            let takeoff = front
                ? keyPose([V2(-0.40, 0.25), V2(-0.07, 0.39), V2(0.47, 0.43), V2(0.82, 0.26),
                           V2(0.70, 0.08), V2(0.26, 0), V2(-0.29, 0), V2(-0.64, 0.12)], boundPhase)
                : keyPose([V2(0.56, 0.18), V2(0.27, 0), V2(-0.27, 0), V2(-0.72, 0.11),
                           V2(-0.82, 0.30), V2(-0.50, 0.40), V2(0.08, 0.39), V2(0.52, 0.29)], boundPhase)
            let strideZ = lerp(stepLength, p.backwardStride.y * stance, p.backing)
            let z = lerp(advance * strideZ, takeoff.x * (front ? 1.27 : 1.24), run)
            let y = lerp(arc * (1 - p.backing * 0.21), max(0, takeoff.y) * 1.09, run)
            var foot = V3(s * 0.38, 0.17 + y * gait, (front ? 0.65 : -0.62) + z * gait)
            let sidestep = max(-1.08, min(1.08, p.backwardStride.x))
            foot.x += sidestep * stance * advance * p.backing * gait
            foot.x += (front ? 0.06 : 0.35) * sin(bend)
            foot.x += p.turn * advance * gait * (front ? 0.16 : 0.38)
            foot.z -= s * p.turn * gait * (front ? 0.10 : 0.05)
            // Sitting / sleeping loaf: paws tuck snugly right under the chubby body.
            foot = blend(foot, V3(s * (front ? 0.29 : 0.43), 0.16, front ? 0.626 : -0.05), sit)
            // Invert the actual camera and current body transform. This holds
            // a planted pad still through a turn, even under lean and squash.
            if weight > 0 && p.feet.count == 4 {
                let target = p.feet[i]
                let toeDirection = simd_normalize(V3(s * 0.06, 0, 1))
                let neutral = V3(s * 0.38, 0.17, front ? 0.70 : -0.57)
                let world = transform * ((neutral - V3(0,0.90,0)) * squashVec) + root + V3(0,0.90,0)
                let projection = project3D(world)
                let delta = target.offset - V2(projection.x,projection.y)
                // Restore floor height along the camera ray without moving the
                // projected toe. Bound depth corrections on steep turns.
                let alongRay = min(0.30, max(-0.30, (0.17 - world.y - delta.y * camCos) / camSin))
                let error = V3(delta.x, delta.y * camCos + alongRay * camSin + target.lift,
                               -delta.y * camSin + alongRay * camCos)
                let toe = neutral + (transform.transpose * error) / squashVec
                foot = blend(foot, toe - toeDirection * 0.05, weight)
            }
            foot = blend(foot, V3(s * (front ? 0.31 : 0.43), 0.145, front ? 1.40 + 0.058 * s : -0.42), nap)
            if peeking {
                foot.x -= p.peekSide * (front ? 0.53 : 0.95)
                foot.z -= 0.34
                foot.y += 0.14
            }

            var footDir = V3(s * 0.06, 0, 1)
            if front {
                let swipe = i == 0 ? p.left : p.right
                let age = i == 0 ? p.leftAge : p.rightAge
                let drop = PawBeat.drop(age)
                let recoil = PawBeat.rebound(age)
                let nearSide = smooth(0.04, 0.86, -s * sin(p.yaw))
                let high = V3(s * (1.15 + 0.39 * nearSide), 1.37 + 0.595 * nearSide, 1.16 - 0.30 * nearSide)
                // Project weight through the shoulder and open the elbow on contact.
                // Compensate the body's squash to keep the pad on the floor.
                let floor = 0.90 + (0.163 - 0.90) / sq
                let plant = V3(s * (0.145 + 0.17 * nearSide), floor + 0.19 * recoil, 1.956 - 0.21 * recoil)
                // The wrist sweeps out around the supporting foreleg before the pad lands.
                let arcOut = V3(s * 0.18, 0.035, 0.34) * (4 * drop * (1 - drop))
                let strike = blend(high, plant, drop) + arcOut
                let hopTarget = V3(s * 1.20, 1.48, 1.11)
                foot = blend(foot, strike, swipe)
                foot = blend(foot, hopTarget, p.hop)
                let reachTarget = V3(s * (0.34 - 0.10 * p.grip), 0.18 + p.grip * 0.08, 1.53 + 0.71 * p.stretch)
                foot = blend(foot, reachTarget, reach)
                let pad = blend(V3(s * 0.22, 0.91, 0.36), V3(s * 0.06, -0.06, 1), drop)
                footDir = blend(footDir, pad, swipe)
                footDir = blend(footDir, V3(s * 0.45, 0.52, 0.72), p.hop)
            } else {
                foot.y += p.hop * 0.12
                foot.z -= p.hop * 0.18
            }
            // Curl the wrist after the elbow rises. The opposite paw carries
            // the cat's weight while the washing paw passes over the cheek.
            if front {
                let tuck = smooth(s > 0 ? 0.12 : 0.36, 0.94, a.loaf)
                foot = blend(foot,V3(s*0.22,0.19,0.30),tuck)
                if s == p.peekSide {
                    let hook = sat(p.peekTilt / 0.32)
                    let claw = p.teaserResponse
                    foot = blend(foot,V3(s*(0.39+0.52*claw),0.64 + 0.15*p.typingCheer + 0.33*claw,1.28),hook)
                    footDir = blend(footDir,V3(-s*0.44,0.44,0.78),hook)
                } else if !peeking && s == 1 {
                    foot.y += 0.18*p.typingCheer
                }
                if s == a.side {
                    let clean = V3(s*(0.34 + 0.30*a.wipe), 1.086 + 0.70*a.wipe + 0.09*a.lick,
                                   1.208 + 0.23*a.wipe)
                    foot = blend(foot,clean,a.wash)
                    footDir = blend(footDir,V3(-s*0.32,0.83,0.29),a.wash)
                    foot = blend(foot,V3(s*1.60,2.48,0.90),a.bat)
                    footDir = blend(footDir,V3(s*0.45,0.81,0.38),a.bat)
                }
                if hands > 0 {
                    // The keyboard stays in screen space. Undo the cat's yaw,
                    // breathing and shoulder roll to land on the moving key.
                    let point = pad.paw(i)
                    let z = 1.45 - 1.30 * pad.targets[i].y * strike[i] - 0.09 * hover[i]
                    let world = unproject(point,depthZ:z)
                    let pivot = V3(0,0.90,0)
                    let toe = pivot + (transform.transpose * (world - pivot - root)) / squashVec
                    let direction = simd_normalize(V3(s*0.08,-0.12 - 0.26*strike[i],1))
                    foot = blend(foot,toe - direction * 0.05,hands)
                    footDir = blend(footDir,direction,hands)
                }
            }
            if sprawl > 0 {
                // One arm drapes over the belly, the other lies on the floor.
                // The far hind foot is loose in the air, toes pointing out.
                let near = s == p.tailSide
                let rest: V3
                if front {
                    rest = near ? V3(s * 1.06,0.142,0.545) : V3(-s * 0.795,1.054,0.144)
                } else {
                    rest = near ? V3(s * 1.027,0.174,-1.787) : V3(s * 0.208,1.729,-1.488)
                }
                foot = blend(foot,rest,sprawl)
                let toes = near ? V3(s,0,front ? 0.245 : -0.48) : V3(-s * 0.4,0.52,-0.82)
                footDir = blend(footDir,toes,sprawl)
            }
            // Tuck legs tightly inside the spinning ball during scroll-roll!
            foot = blend(foot, V3(s * 0.26, 1.02, front ? 0.22 : -0.16), curl)
            // Cute stubby paddling legs visibly kicking out on a dizzy flop!
            if p.fall > 0.01 {
                let wave = 0.16 * sin(t * 10.5 + Float(i) * 1.6)
                let fallFoot = V3(s * 0.46, 0.05 + wave * 0.55, front ? 0.58 + wave * 0.4 : -0.52 - wave * 0.4)
                foot = blend(foot, fallFoot, p.fall)
            }

            foot.x += s * 0.136*a.puff
            foot.y += a.spring * (front ? 0.28 : 0.12)
            if compact && front && !peeking {
                // 顶部拍击沿菜单栏向前伸，爪垫最低点贴住走廊底线。
                let forward = foot.z * cos(p.yaw) - foot.x * sin(p.yaw)
                let floor = 0.90 + (0.41*forward*kxz - 0.91 - floorLift)/sq
                foot.y = max(foot.y,floor)
            }
            let ankle = foot - simd_normalize(footDir) * 0.09
            let extensionScale = 1 + 0.15 * bound + (front ? 0.35 * max(reach, pat) : 0)
            let l1 = (front ? Self.upperLen : Self.thighLen) * extensionScale
            let l2 = (front ? Self.foreLen : Self.shinLen) * extensionScale
            let toAnkle = ankle - socket
            var dist = simd_length(toAnkle)
            let maxReach = (l1 + l2) * 0.985
            let aEff = dist > maxReach ? l1 * min(dist / maxReach, 1.5) : l1
            let bEff = dist > maxReach ? l2 * min(dist / maxReach, 1.5) : l2
            dist = max(abs(aEff - bEff) + 0.02, min(dist, aEff + bEff - 0.01))
            let dir = toAnkle / max(1e-4, simd_length(toAnkle))
            let along = min(aEff, max(-aEff, (aEff * aEff - bEff * bEff + dist * dist) / (2 * dist)))
            let perpLen = sqrt(max(0.0001, aEff * aEff - along * along))
            var hint = front ? V3(0, 0, -1) : V3(0, 0, 1)
            hint -= dir * simd_dot(hint, dir)
            hint.x += s * 0.22
            if front { hint.x += s * (i == 0 ? p.left : p.right) * 0.58 }
            let hintN = simd_normalize(hint)
            var knee = socket + dir * along + hintN * perpLen
            if sprawl > 0 {
                let near = s == p.tailSide
                let folded: V3
                if front {
                    folded = near ? V3(s * 0.677,0.244,0.659) : V3(-s * 0.418,1.034,0.525)
                } else {
                    folded = near ? V3(s * 0.779,0.305,-1.208) : V3(s * 0.157,1.246,-1.134)
                }
                knee = blend(knee,folded,sprawl)
            }
            if front && s == a.side {
                knee = blend(knee,V3(s*0.58,0.72 + 0.48*a.wipe,0.81),a.wash)
            }
            if front { knee = blend(knee,V3(0.31*s,0.36,0.68),a.loaf) }
            let toe = ankle + simd_normalize(footDir) * 0.14
            limbs.append(Limb(socket: socket, bend: knee, ankle: ankle, toe: toe,
                              footDir: simd_normalize(footDir), side: s, front: front))
        }

        // Long sweeping 12-segment tail (total ~2.05 units), grounded cleanly when sitting/sleeping.
        var point = hind + V3(0, 0.12 - 0.08 * loaf, -0.34 - 0.04 * loaf)
        let low = smooth(0.02, 0.99, sat(sit + nap))
        let side: Float = p.tailSide
        let lowTail = compact && p.sleep < 1
        let segCount = 12
        for i in 0...segCount {
            let u = Float(i) / Float(segCount)
            let radius: Float
            if longHair {
                let plume = 0.236 + 0.106 * smooth(0.03,0.58,u) - 0.123 * smooth(0.75,1,u)
                radius = plume * (1 - 0.17 * curl)
            } else {
                radius = lerp(0.202, 0.139, smooth(0.11, 0.98, u)) + 0.008 * smooth(0.81,1,u)
            }
            var joint = point
            if longHair && sit > 0 {
                // Fan the plume out beside the haunch instead of pointing
                // straight at the camera. Ease the tip over the front edge.
                let wave = 0.10 * sin(t * 1.74 - 2.3 * u)
                let drape = qbez(hind + V3(0,0.045,-0.23),V3(side * 2.19,0.31,-1.31),
                                 V3(side * (2.21 + wave),0.253,0.181 + wave),u)
                joint = blend(joint,drape,sit)
            }
            if a.loaf > 0 {
                let snuggle = qbez(hind + V3(0,0.04,-0.32),V3(p.tailSide*2.06,0.21,-0.26),
                                   V3(p.tailSide*0.59,0.23,1.01+0.048*sin(t*1.68)),u)
                joint = blend(joint,snuggle,a.loaf)
            }
            if sprawl > 0 {
                // Lay the plume behind the outstretched feet, curled at the end.
                let relaxed = qbez(hind + V3(0,0.05,-0.32), V3(-0.82 * p.tailSide,0.24,-2.385),
                                   V3(0.53 * p.tailSide,0.275 + 0.035 * sin(t * 1.63),-2.22),u)
                joint = blend(point,relaxed,sprawl)
            }
            let bristle = a.puff * smooth(0.12,0.82,a.puff + 0.30 - 0.29*u)
            let brush = qbez(hind + V3(0,0.055,-0.31),V3(0.08,2.67,-1.04),
                             V3(0.14,1.89+0.075*sin(t*13),-2.16),u)
            joint = blend(joint,brush,bristle)
            if p.boxDepth > 0 {
                let tip = V3(side*1.41 + 0.12*sin(t*7),2.23,0.11)
                let upright = qbez(hind,V3(side*1.62,0.92,-0.5),tip,u)
                joint = blend(joint,upright,p.boxDepth)
            }
            let extra = bristle*(0.105 + 0.109*sin(.pi*u) + 0.026*cos(27*u))
            if compact { joint.y += u*u*(0.24*sit - 0.45*(1-loaf)) }
            else if p.renderSize > 0 {
                // 大体型保留竖尾，起跳时让尾尖滞后于尾根，抵消整体腾空位移。
                joint.y -= u*u*spring
            }
            if compact && curl > 0 {
                // 抱球翻滚时，把尾巴环在后腿外侧，随躯干一起转动。
                let wrapped = qbez(hind + V3(0,0,-0.16),V3(side*1.1,0.84,-0.59),V3(side*0.57,1,0.41),u)
                joint = blend(joint,wrapped,curl)
            }
            tail.append(V4(joint, radius + extra))
            if i == segCount { break }
            let idx = min(11, i)
            let lag = p.tailLag[idx]
            let trail = p.simulatedTail ? p.tailDrop[idx] : bound
            let slow = sin(t * 2.26 - 2.60 * u + 0.28 * sin(t * 0.93))
            let tipFlick = sin(t * 4.5 - 3.2 * u) * u * u * 0.12
            let walking = lowTail ? 0.14 + 0.34 * sin(u * 1.8) + 0.12 * slow
                : 0.62 + 1.05 * sin(u * 1.95) + 0.30 * u * u + 0.16 * slow
            let running = lowTail ? 0.06 + 0.16 * u + 0.10 * sin(beat - 3.2 * u - 0.45)
                : 0.14 + 0.34 * u + 0.18 * sin(beat - 3.2 * u - 0.45)
            let elevation = lerp(walking, running, trail) + reach * 0.16 + 0.22 * p.brake * u
            let wave = (0.14 + 0.24 * u) * slow + tipFlick + 0.15 * sin(beat - 2.1 * u) * gait
            let fan = cos(p.yaw)
            // In a head-on view lead the tail out beside the hip before lifting
            // it, so its tip doesn't visually grow out of the ear.
            let sideArc = 0.16 + 1.94 * (1 - smooth(0.22, 0.84, u))
            let fanOut = fan > 0 ? fan * fan * sideArc : -0.39 * fan * fan
            let curve = wave * play * (1 - 0.68 * trail) + fanOut * (1 - 0.78 * trail) + 0.45 * p.hop * side
            let radial = cos(elevation)
            let lifted = V3(-sin(lag) * max(0.32, abs(radial)) + curve,
                            sin(elevation), -cos(lag) * radial)
            let sweep = longHair ? -0.26 + 1.87 * smooth(0.17,0.965,u) + 0.14 * slow
                                 : -0.95 + 1.48 * u + 0.22 * slow
            let settle = -1.25 * smooth(0.08, 0.40, point.y)
            let tucked = V3(side * cos(sweep), settle + 0.10 * slow * u, sin(sweep))
            var dir = blend(lifted, tucked, low)
            let wind = -1.0 + 3.8 * u
            dir = blend(dir, V3(0.86 * cos(wind), -0.45 + u * 0.40, sin(wind)), curl)
            // After +85° Z tilt, local -X points downward toward the floor with a soft curl!
            if p.fall > 0.01 {
                let flopDir = V3(-0.62 - 0.32 * sin(u * 3.0), 0.25 * cos(u * 2.5), -0.68)
                dir = blend(dir, flopDir, p.fall)
            }
            // Fold the tail around the sleeping flank. Keep the last two
            // joints free for a small, independent twitch by the front paws.
            let wrapAngle = 0.12 + 2.045 * smooth(0.005,0.91,u)
            let curled = V3(side * cos(wrapAngle),
                            settle + 0.19 * smooth(0.77,1,u) * (1 + slow),
                            sin(wrapAngle))
            dir = blend(dir, curled, nap)
            let raise = compact ? 0 : smooth(0.18 * u, 0.82 + 0.18 * u, p.stretch)
            let tip = -0.25 + 0.56 * u + 0.19 * slow
            dir = blend(dir, V3(0.068 * side, 1, tip), raise)
            if p.tailRise < 1 {
                // Unwind around the rump, then stand the tail up. Pitch and
                // azimuth avoid interpolating through a zero-length direction.
                let up = smooth(0.025 + 0.245 * u,0.72 + 0.28 * u,p.tailRise)
                let sweep = wrapAngle * (1 - smooth(0.02 + 0.11 * u,0.64 + 0.26 * u,p.tailRise))
                let pitch = lerp(atan(curled.y),1.503,up)
                let arc = V3(side * cos(sweep) * cos(pitch), sin(pitch),
                             sin(sweep) * cos(pitch) + tip * up)
                dir = blend(dir, arc, p.tailCurl)
            }
            let length = lerp(0.169, 0.148, sat(trail)) + 0.052 * nap * (1 - raise)
            let segLen = longHair ? length * (0.946 + 0.054 * nap + 0.115 * sit) : length
            point += dir * (segLen / max(0.001, simd_length(dir)))
            if curl > 0.2 {
                // Keep rolled tail wrapped neatly along the body sphere.
                point.y = max(point.y, 0.52)
            } else if p.fall > 0.2 {
                point.y = max(point.y, 0.30)
            } else {
                point.y = max(point.y, radius + 0.02)
            }
        }
    }
}
