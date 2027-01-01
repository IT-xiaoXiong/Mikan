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

    static func start(_ socket: V3, on torso: V3) -> V3 {
        blend(socket,torso,0.22)
    }
}

// 3D-posed cute chunky feline rig projected analytically into 2D capsule + ellipsoid primitives
// for liquid metaball SDF rendering on Metal.
struct Rig {
    let appearance: ResolvedAppearance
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
        return transform * local + V3(pose.framingX, 0.90, 0) + root
    }

    // Position used by the rendered foot ellipsoid, before adding the screen origin.
    func projectedToe(_ leg: Int) -> V2 {
        let p = project3D(worldPt(limbs[leg].toe))
        return V2(p.x, p.y)
    }

    // Injected by the live hosts. Motion itself stays independent of Geometry.
    static func projectTail(_ p: Pose, _ o: Options) -> TailSample {
        let rig = Rig(p,options:o)
        return TailSample(point:rig.projectedTailTip(),links:rig.tail)
    }

    func projectedTailTip() -> V2 {
        let tip = tail[12]
        let p = project3D(worldPt(V3(tip.x,tip.y,tip.z)))
        return V2(p.x,p.y)
    }

    init(_ p: Pose, options: Options) {
        self.init(p,appearance:options.resolvedAppearance)
    }

    init(_ p: Pose, coat: Coat = .apricot, tailStyle: TailStyle = .original) {
        var options = Options(coatIndex:coat.rawValue)
        options.coatTail = tailStyle
        self.init(p,appearance:options.resolvedAppearance)
    }

    init(_ p: Pose, appearance: ResolvedAppearance) {
        self.appearance = appearance
        let traits = appearance.anatomy, tailStyle = appearance.tailStyle
        pose = p
        longHair = traits.mane > 0
        let details = p.expression.rest
        sprawl = max(p.sprawl,details.side)
        let a = p.activity
        var act = a.performance
        if p.bedtime > 0.001 && act.knead < p.bedtime {
            let cycle = 0.5+0.5*sin(p.time*7.42)
            act.knead = p.bedtime
            act.paws = V2(smooth(0.24,0.91,cycle),smooth(0.24,0.91,1-cycle))*p.bedtime
        }
        let repose = act.repose
        let press = act.paws.y-act.paws.x
        let rollSide = a.side
        let stride = TurningStride(p,cat:appearance)
        let shoulderRoll = act.rollChest*(2.58+0.15*act.rock)
        let hipRoll = act.rollHip*(2.55-0.14*act.rock+0.083*(act.kick.x-act.kick.y))
        let compact = p.renderSize > 0 && p.renderSize < 66
        let peeking = p.peekSide != 0
        let pad = a.keyboard
        let hands = smooth(0.26,0.93,pad.reveal)
        let strike = pad.press, hover = pad.lift
        let console = a.workPanel
        let guiding = smooth(0.05,0.94,console.reveal)
        var keyLook = pad.gaze * hands
        if guiding > 0 {
            keyLook = V2(0.55*console.focus.x,0.52-0.32*(console.focus.y+1.08))*guiding
        }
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
        let seatedWidth = (1-0.69*repose.flank)*(1-0.47*repose.tuck)
        loaf = max(sit*(1-0.48*act.beg)*(1-0.87*act.belly)*seatedWidth, nap)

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
        breath = pant * (0.024 + 0.015 * nap) + p.expression.breath

        let lidT = (t + 0.18 * sin(t * 0.84)).truncatingRemainder(dividingBy: 4.55)
        let quick = window(lidT, 2.35, 2.43, 2.46, 2.57)
        let double = window(lidT, 2.71, 2.77, 2.80, 2.89) * smooth(0, 0.42, sin(t * 0.61))
        let hunting = max(act.prowl,act.catchBird)
        blink = max(p.sleep, p.renderSize > 0 ? 0.76*p.drowsy : 0, curl, quick, double, p.stretch * 0.92,p.slowBlink,
                    a.wipe, a.rub, a.lick*0.82, a.loaf*(0.26 + 0.15*sin(t*1.41)),
                    0.29*repose.ease*(1-repose.lift),act.content,act.sneeze,act.shake*0.95,0.66*act.knead,0.30*p.flinch,0.30*act.sulk,0.29*act.regret) * (1-hunting)
        let flick = t.truncatingRemainder(dividingBy: 6.9)
        earTwitch = sin(flick * 32) * window(flick, 0.85, 0.95, 1.1, 1.36) * 0.13 - run * gait * 0.07
                    + 0.135*a.peek - 0.08*a.wipe + 0.030*tap
                    + 0.17*act.shiver + 0.15*p.dream - 0.11*act.focused
                    + p.boxDepth*0.09*sin(t*15) + 0.18*act.yawnGap

        let rebound: Float = act.verticalJump ? 1-0.058*act.startle-0.085*act.land : 1
        let sq = min(1.30, max(0.75, p.squash * rebound * (compact ? 0.94 + 0.06*p.sleep : 1)))
        let kxz = 1.0 / sqrt(sq)
        squashVec = V3(kxz, sq, kxz)

        let lean = p.turn * (0.07 + 0.04 * play)
        // Wind the active shoulder back while loading the opposite foot. The
        // shoulder line sweeps forward, but neither the pelvis nor the feet spin.
        let rake = p.wheelPaw
        let swat = p.left - p.right
        let wind = swat * liftPaw, drive = swat * pat
        let twist = 0.42 * wind - 0.49 * drive - loading + 0.061*tap + 0.14*press + act.shiver*0.18
        let bank = 0.275 * wind - 0.205 * drive - 0.10*tap + loading
        let shoulder = rot(twist - 0.23*rake.sway*rake.reach, Y) * rot(bank + 0.156*rake.sway*rake.lift, Z)
        let wobble = sin(p.time * 14) * p.dazed * (1 - p.fall)
        // On a tumble/fall, flop sideways onto the flank with face toward viewer and chubby paws kicking!
        let tilt = p.fall * 1.48 + wobble * 0.19 - lean * 0.44
        let facing = guiding > 0 ? lerp(p.yaw,0.022*console.focus.x,guiding) : p.yaw
        transform = rot(facing - 0.661 * flank - 0.17*rollSide*act.belly, Y) * rot(tilt, Z) * rot(p.roll + rake.incline, X)
        let rollLift = (0.27 * (1-cos(p.roll)) + 0.25*sin(p.roll)) * curl
        let floorLift: Float = compact ? 0.05 + 0.30 * nap + rollLift : 0
        let reachUp = act.catchBird*(0.36-0.12*smooth(0,0.54,-cos(p.yaw)))
        root = V3(0.36*a.side*a.spring, (0.255-0.142*rake.direction.sign)*rake.slope + floorLift + spring + 0.05 * curl + 0.08 * p.fall + 0.25*a.spring, 0)
             + V3(act.counter,(0.80+reachUp)*act.leap+0.71*act.startle-0.13*act.hide,-0.055*act.startle)
             + (stride?.offset ?? .zero)
             + V3(p.tailSide*0.36,0.16,0)*details.shadow

        // Keep the waist flexible, with a longer line of action in flight.
        let shift = lerp(gait * sin(beat) * 0.036, 0.079 * p.weightShift, weight) * (1 - run)
        // Lengthen the back and open both pairs of legs during flight.
        // The planted paw targets below remain fixed in screen coordinates.
        let strideGain = p.stepScale-1
        let extend = push * bound * (1 + 0.52*strideGain)
        let bend = p.bend * (1 - nap) * (1 - sit)
        // Short legs lower the torso and shorten the IK chains together.
        // Keep all planted toe targets and the height of props unchanged.
        let fullReach = max(loaf,reach,curl,p.eating,act.belly,act.beg,act.hide,a.loaf,act.crouch,p.fall)
        let shortLegs = (1-traits.legs)*(1-fullReach)*(1-0.48*bound)
        let rearY = 0.95 - 0.62*shortLegs + bounce - 0.075 * bound * sin(beat + 0.60) - 0.07 * p.brake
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
        let pedal = act.kick.x+act.kick.y
        let tuckHip = V3(rollSide*(0.14-0.073*act.rock),0.535+0.046*pedal,-0.78-0.066*pedal)
        hind = blend(hind,tuckHip,act.rollHip)
        hind = blend(hind,V3(0,0.80,-0.21),act.beg)
        hind += V3(0.185*act.wiggle+0.074*act.shake*sin(t*31.5-2.3),
                   -0.084*act.crouch-0.12*act.land,-0.17*act.launch)
        hind += V3(0,0.405*act.haunch-0.22*act.coil-0.104*act.rearImpact,
                   -0.11*act.haunch+0.17*act.coil)
        if act.prowl > 0 {
            // The hips rock above two folded hocks. Keep the head still as
            // the pelvis changes sides, even when seen in pure profile.
            let load = 0.70 - 0.086*act.flatten + 0.45*act.haunch - 0.074*act.coil
            let roll = 0.087*abs(act.wiggle) + 0.056*act.wiggle
            hind.y = lerp(hind.y,load+roll+0.28*liftBody,act.prowl)
            hind.x += 0.093*act.wiggle
            hind.z += 0.073*act.wiggle - 0.025*act.prowl
        }
        hind.y -= 0.147*act.catchBird
        hind.x += 0.26*act.spin*rollSide
        if let phase = act.pursuit {
            hind.x += 0.077*sin(phase*25)*window(phase,0.08,0.23,0.53,0.72)*rollSide*act.alert
        }
        hind.x -= p.peekSide * 0.95
        // Roll the hips over the grounded rear paw before flicking the other.
        let sway = act.hipShift
        hind += V3(0.18*sway,0.10*abs(sway)+0.04*act.flick,0.08*abs(sway))

        if rake.slope > 0 {
            let shift = rake.hipShift()
            hind = blend(hind,V3(shift,0.956+0.23*abs(shift),-0.728+0.051*rake.weight*rake.reach),rake.slope)
        }
        let frontY = 1.075 - 0.69*shortLegs + bounce + 0.09 * bound * sin(beat - 0.38) - 0.08 * p.brake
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
        let onSide = act.belly - act.rollChest
        fore = blend(fore,V3(rollSide*(0.062+0.18*onSide+0.076*act.rock),
                             0.545+breath-0.071*onSide,0.631+0.062*act.rock),act.belly)
        fore = blend(fore,V3(act.counter,1.77 + 0.084*(act.reach.x+act.reach.y),0.047),act.beg)
        fore += V3(0.078*press + 0.074*act.shiver,0.056*act.pet-0.18*act.knead,0.135*act.knead)
        fore.y -= 0.11*act.regret
        if act.prowl > 0 {
            let low = 0.63 - 0.103*act.flatten + 0.19*liftBody + 0.35*breath
            fore.y = lerp(fore.y,low,act.prowl)
            fore.z += 0.19*act.prowl + 0.073*act.flatten
            fore.x -= 0.049*act.wiggle
        }
        fore.y += 0.17*act.catchBird
        fore.y -= 0.39*act.crouch + 0.225*act.land + 0.079*act.sneeze + 0.088*p.flinch
        fore.z += 0.19*act.crouch + 0.21*act.launch
        fore.y += 0.14*act.launch - 0.45*act.hide
        fore.y += 0.06*act.prayer-0.109*act.bow-0.066*act.haunch
        // The planted paw carries the chest as the opposite shoulder reaches out.
        fore.x -= 0.088*rake.sway
        fore.y -= 0.127*rake.focus + 0.069*rake.weight*rake.plant
        fore.z += 0.075*rake.focus + 0.128*rake.reach*rake.weight
        fore.x -= rollSide*(0.10*act.scratch+0.24*act.spin)
        fore.y -= 0.074*(stride?.weight ?? 0)
        fore += V3(0.052*sway,-0.06*abs(sway),0.085*abs(sway))
        fore.x += 0.104*keyLook.x + 0.045*tap
        fore.z -= 0.21*keyLook.y
        if peeking {
            // 肩背退回黑块内，给歪向屏幕外侧的脸和长毛胸襟留出纵深。
            fore.x -= p.peekSide * 1.14
            fore.z -= 0.24
        }
        if compact {
            fore.y += 0.21*pat + 0.045*bound + 0.07*max(p.left,p.right) + 0.21*p.stretch
            fore.y += longHair ? 0.30*a.rub+0.10*act.crouch : 0.10*a.rub
        }

        fore = blend(fore,V3(-0.023*rake.sway,0.97+breath,0.653+0.147*rake.weight*rake.reach),rake.slope)
        if repose.active { repose.body(&hind,&fore,breath:breath,side:rollSide) }
        let face = p.expression
        // A heavy chest yields onto the surface. Neither supporting foot
        // nor the skull scales when the fur spreads around them.
        hind.y -= 0.048*face.melt
        fore.y -= 0.077*face.melt+0.177*face.drape
        fore.x += face.chest-0.081*face.paw
        fore.z += 0.123*face.drape
        details.body(&hind,&fore,near:p.tailSide)
        let spineDir = simd_normalize(fore - hind)
        let upFrac = smooth(0.05, 0.85, spineDir.y)
        // Dorsal markings turn with the rib cage as the belly is exposed.
        var bDir = V3(0, 1 - upFrac * 0.85, -upFrac * 0.85)
        bDir = bDir - spineDir * simd_dot(bDir, spineDir)
        let up = simd_length(bDir) > 1e-4 ? simd_normalize(bDir) : Y
        let roll = rollSide*(0.57*shoulderRoll+0.43*hipRoll+0.36*repose.flank) - p.tailSide*2.29*details.supine
        backDir = roll != 0 ? rot(roll,spineDir)*up : up

        let spineLen = simd_distance(hind, fore)
        let arch = min(0.26, max(-0.08, 0.06 + (1.12 - spineLen) * 0.28 - extend * 0.15 + breath * 0.8))
        let flex = V3(rollSide*(0.12+0.09*act.rock),0.045+breath-0.076*pedal,0)*act.rollChest
        let spineLift: Float = arch + 0.76 * a.puff + 0.36 * p.gather - 0.112 * p.stretch
        let raisedMidpoint: V3 = (hind + fore) * 0.5 + up * spineLift
        let sideBend = V3(-0.08 * bend - 0.09 * wind, 0, 0)
        let strideOffset: V3 = X * (0.165 * rollSide * (stride?.weight ?? 0))
        midCtl = raisedMidpoint + sideBend + flex + strideOffset
        hip = hind
        chest = fore
        belly = midCtl

        // Counterbalance the raised paw, keeping the eyes on the target.
        let lift = max(p.left, p.right)
        let headPull: Float = 0.85
        let baseHead = V3(p.look * 0.18 - 0.24 * wind + 0.073 * drive, 1.828 - 0.56*shortLegs, 0.90)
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
        targetHead.x += a.side*(0.051*a.lick - 0.10*a.wipe + 0.18*a.rub) + tap * 0.033 + keyLook.x * 0.117
        targetHead.z += 0.14*a.lick + 0.11*hands + 0.15*a.rub
        let doze = act.perch*act.content*(1-act.belly)
        targetHead += V3(0.075*rollSide,-0.32 + 0.035*sin(3.2*t),0.28)*doze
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
        let cheek = V3(rollSide*(0.13+0.13*onSide+0.058*act.rock),
                       0.803+0.42*breath+0.039*act.rock,1.391+0.067*act.rock)
        targetHead = blend(targetHead,cheek,act.belly)
        targetHead = blend(targetHead,V3(act.counter*0.64,2.55+breath,0.33),act.beg)
        targetHead += V3(0.25*act.shiver+0.095*press + 0.12*act.pet*sin(4.35*t),
                         0.203*act.chin - 0.163*act.knead,0.21*act.pet)
        targetHead.y += 0.17*act.inhale-0.38*act.sneeze-0.444*act.crouch-0.212*act.land
        targetHead.y -= 0.166*act.bow+0.108*act.haunch
        targetHead += V3(-0.085*sway,-0.054*abs(sway),0.06*abs(sway))
        targetHead.y -= 0.89*act.hide + 0.18*p.flinch + 0.09*act.scratch
        targetHead.y -= 0.125*act.regret
        targetHead.y -= 0.187*rake.focus + 0.043*rake.weight*rake.plant
        targetHead.z += 0.092*rake.focus
        if act.prowl > 0 {
            let low = 0.965 - 0.142*act.flatten + 0.22*breath - 0.047*act.coil
            targetHead.y = lerp(targetHead.y,low,act.prowl)
            targetHead.z = lerp(targetHead.z,1.35+0.073*act.flatten-0.12*act.coil,act.prowl)
        }
        targetHead.y += 0.16*act.catchBird
        targetHead.z += 0.30*act.crouch+0.22*act.launch+0.25*act.sneeze
        targetHead.x += rollSide*(0.22*act.scratch+0.03*act.itch-0.39*act.spin)
        if act.pursuit != nil {
            targetHead += V3(-0.06*rollSide,-0.054,-0.10)*act.spin
        }
        targetHead.x += 0.28*act.peek*rollSide
        targetHead += V3(p.peekOffset.x,p.peekOffset.y,0)
        targetHead.z += act.hiss*0.212
        // 走路时收颈，腾空时屈身，给耳尖留出空间，头部本身保留圆形。
        if compact {
            // A cheek rub on a narrow ledge needs clearance for the bib.
            targetHead.y += 0.23*a.rub
            let duck = 0.25 + 0.56*p.hop + 0.31*gait*(1-run) + 0.14*bound
            let highPaw = 0.38*a.peek + 0.24*liftPaw + 0.32*abs(p.turn)
            let seated: Float = peeking ? 0 : 0.18*sit
            targetHead.y -= (duck + highPaw + seated) * (1-nap) * (1-p.stretch)
        }
        let shy = smooth(0.05,0.88,p.coverEyes)
        targetHead += V3(0,-0.145,0.055)*shy
        let high = rake.direction == .up
        let wheelHead = V3(-0.062*rake.sway,1.463 + breath, (high ? 0.482 : 1.156) + 0.065*rake.reach*rake.weight)
        targetHead = blend(targetHead,wheelHead,rake.slope)
        if repose.active { repose.face(&targetHead,breath:breath,side:rollSide) }
        if act.cup > 0 {
            targetHead = blend(targetHead,hind+V3(-0.47*rollSide,0.81,1.07),act.cup)
        } else if act.cup < 0 { targetHead.y += 0.24*act.cup }
        targetHead.y -= 0.054*face.melt+0.23*face.drape+0.32*face.nod
        targetHead.y -= 0.144*details.sink+0.088*details.skid
        targetHead.z += 0.097*details.sink-0.21*details.slouch
        head = blend(fore, targetHead, headPull)
        neckCtl = fore + spineDir * 0.22

        let nod = -0.10 + bound * 0.11 + 0.05 * pendulum * gait + 0.10 * p.brake + lift * 0.05 + p.grip * 0.12 + p.sleep * 0.059 - p.gather * 0.15 + curl * 0.85 - p.fall * 0.18
        let cock = 0.05 * sin(t * 1.65) + p.turn * 0.14 + 0.15 * wind - 0.143 * drive + wobble * 0.26 + p.sleep * p.tailSide * 0.246 - p.fall * 0.28
        let glance = longHair && !peeking ? p.tailSide * (0.174 * sit + 0.05 * nap) : 0
        let faceYaw = (peeking ? p.look*0.56 : p.look) + nap * p.tailSide * 0.076 + 0.41 * twist + glance
        let interest = 0.36*a.wash + 0.19*a.wipe + 0.63*a.peek - 0.31*a.rub - 0.39*a.watch
        // The desktop bowl is lower and faces us more directly. Keep the
        // steeper nod on the narrow bar so the cheek tufts clear its edge.
        let deskBowl: Float = p.renderSize > 0 ? 0 : p.eating
        let bow = (0.44-0.13*deskBowl)*a.sniff - 0.15*a.call + 0.093*a.chew + (0.28-0.12*deskBowl)*a.lick + 0.085*a.wash + 0.168*hands + 0.17*keyLook.y + 0.042*dip - 0.43*a.peek + 0.13*p.typingCheer
        let tiltHead = a.side*(0.24*a.wipe - 0.14*a.peek + 0.42*a.rub + 0.18*a.watch)
        let lookAt = faceYaw + a.side*(interest + 0.82*a.puff + 0.62*a.chew*(1-a.puff)*(1-p.eating)*(1-act.focused)) + 0.17*keyLook.x + 0.025*tap - glance*max(hands,shy)
        let headTurn = -0.11*rollSide*act.sulk + rollSide*(0.61*act.belly+0.41*act.rollChest-0.74*act.spin+0.54*act.chin+0.66*act.bat-0.32*act.hiss)
        let chinUp = 0.41*act.chin + 0.39*act.beg + 0.19*act.inhale + 0.20*p.interest
        var pitch = 0.47*act.sneeze + 0.18*act.knead + 0.15*act.land - 0.31*act.belly - 0.12*act.alert + 0.232*act.bow
        let headRoll = rollSide*(0.41*act.belly+0.61*act.rollChest+0.15*act.rock - 0.29*act.scratch + 0.27*act.peek) + 0.33*act.shiver
        let rakePitch: Float = high ? 0.695 : -0.51
        let aim = 0.15*act.prowl - 0.33*act.catchBird + 0.23*rake.focus+0.049*rake.plant*rake.weight + (rakePitch-0.23)*rake.slope
        let restAim = repose.aim(side:rollSide)
        let restingGaze = lerp(lookAt,p.look, max(repose.lounge,repose.listen,repose.sploot))
        let gaze = lerp(restingGaze, 1.02 * p.tailSide, sprawl)+0.078*rake.sway+headTurn-0.144*act.prowl*sin(p.yaw)
        var tracking = guiding > 0 ? lerp(gaze,0.080*console.focus.x,guiding) : gaze
        if let phase = act.pursuit, !appearance.shortTail {
            // Keep the gaze on the inside of the turn. The locomotion solver's
            // anticipation otherwise adds a second head turn on the desktop.
            let focus = 2.04 + 0.07*sin(5.4*phase)
            pitch += 0.43*act.spin
            tracking = lerp(tracking,-rollSide*focus,act.spin)
        }
        if act.cup > 0 {
            tracking = lerp(tracking,-rollSide*2.14,act.cup)
            pitch = lerp(pitch,0.47,act.cup)
        }
        tracking -= 0.68*p.tailSide*details.supine
        headBasis = rot(tracking+restAim.x+face.head, Y)
                  * rot(nod + 0.17 * pat + 0.18 * attentive - sprawl * 0.198 + bow+pitch-chinUp+0.24*shy+aim+restAim.y+face.nod, X)
                  * rot(cock + 0.105 * attentive + flank * 0.48 + tiltHead+headRoll+0.21*p.tilt - p.peekSide*p.peekTilt+restAim.z, Z)

        // Four short chubby legs with 2-bone IK.
        for i in 0..<4 {
            let front = i < 2
            let s: Float = i % 2 == 0 ? 1 : -1
            let attach = front ? fore : hind
            let socketOffset = front
                ? V3(s * (0.33 + 0.19*rake.slope), -0.05, 0.08 + 0.10 * upFrac)
                : V3(s * (0.35 + 0.08 * loaf), -0.14, -0.04)
            let socketRoll = rollSide*(front ? shoulderRoll : hipRoll) - flank*(front ? 0.54 : 0.76)
                           - p.tailSide*(front ? 1.78 : 1.62)*details.supine
            let limbBasis = rot(socketRoll, Z)
            let socket = attach + limbBasis * (front ? shoulder * socketOffset : socketOffset)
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
            let z = lerp(advance * strideZ, takeoff.x * (front ? 1.27 : 1.24) * (1 + 0.73*strideGain), run)
            let y = lerp(arc * (1 - p.backing * 0.21), max(0, takeoff.y) * (1.09 + 0.21*strideGain), run)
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
            let landing = p.gallop.legs[i]
            if landing.influence > 0 || (weight > 0 && p.feet.count == 4) {
                let target = landing.influence > 0
                    ? PawTarget(offset:landing.offset,lift:0,planted:true) : p.feet[i]
                let toeDirection = simd_normalize(V3(s * 0.06, 0, 1))
                let pad = act.stalkPad(front:front)
                let neutral = V3(s * (0.38 + pad.x), 0.17, (front ? 0.70 : -0.57)+pad.y)
                let world = transform * ((neutral - V3(0,0.90,0)) * squashVec) + root + V3(0,0.90,0)
                let projection = project3D(world)
                let delta = target.offset - V2(projection.x,projection.y)
                // Restore floor height along the camera ray without moving the
                // projected toe. Bound depth corrections on steep turns.
                let alongRay = min(0.30, max(-0.30, (0.17 - world.y - delta.y * camCos) / camSin))
                let error = V3(delta.x, delta.y * camCos + alongRay * camSin + target.lift,
                               -delta.y * camSin + alongRay * camCos)
                let toe = neutral + (transform.transpose * error) / squashVec
                foot = blend(foot, toe - toeDirection * 0.05, landing.influence > 0 ? landing.influence : weight)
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
                if rake.direction.horizontal && rake.weight > 0 && rake.side == s {
                    let padY = 0.90 + (0.165 - 0.90)/sq
                    let target = V3(s*(0.445+0.28*rake.lift-0.098*rake.plant),
                                    padY+0.67*rake.lift+0.285*rake.curl,0.716+1.37*rake.reach+0.126*rake.lift)
                    foot = blend(foot,target,rake.weight)
                    let wrist = V3(-s*(0.11+0.28*rake.curl),0.76*rake.lift-0.52*rake.curl,1)
                    footDir = blend(footDir,wrist,rake.weight)
                }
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
                if case let .solo(friend,.highFive,_,reach) = a.workmates, s == friend.side, reach > 0 {
                    let pivot = V3(0,0.90,0)
                    let palm = unproject(V2(s*1.07,0.30),depthZ:1.30)
                    let local = pivot + (transform.transpose * (palm - pivot - root)) / squashVec
                    foot = blend(foot,local,reach)
                    footDir = blend(footDir,V3(s*0.64,0.72,0.26),reach)
                }
                if hands > 0 || guiding > 0 {
                    // Undo yaw and breathing so the paw follows the surface
                    // in screen space. A console swipe leads with the wrist.
                    let point = guiding > 0 ? console.paw(i) : pad.paw(i)
                    let z = guiding > 0 ? 1.34 - 0.32*(point.y+0.62) :
                        1.45 - 1.30 * pad.targets[i].y * strike[i] - 0.09 * hover[i]
                    let world = unproject(point,depthZ:z)
                    let pivot = V3(0,0.90,0)
                    let toe = pivot + (transform.transpose * (world - pivot - root)) / squashVec
                    let direction = guiding > 0 ? simd_normalize(V3(point.x-0.58*s,-0.39,1)) :
                        simd_normalize(V3(s*0.08,-0.12 - 0.26*strike[i],1))
                    foot = blend(foot,toe - direction * 0.05,max(hands,guiding))
                    footDir = blend(footDir,direction,max(hands,guiding))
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
                    rest = near ? V3(s*0.59,0.181,-1.594) :
                        V3(s*0.204,1.547+breath-0.042*p.dream,-1.412+0.043*p.dream)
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
            if i == 0 { foot.y += 0.052*p.dream }
            act.positionLimb(i,side:rollSide,foot:&foot,direction:&footDir)
            let gather = front ? act.pullPaws.x : act.pullPaws.y
            if gather > 0 {
                // A small stagger lets the nearer paw curl below the bib,
                // while its partner is already folding back into the chest.
                let near = s == a.side
                let tucked = front
                    ? V3(s*0.49, near ? 0.50 : 0.65, near ? 0.92 : 1.10)
                    : V3(s*0.52, near ? 0.38 : 0.55, near ? -0.63 : -0.80)
                let curl = front ? V3(-s*0.23,-0.95,0.16) : V3(s*0.31,-0.77,0.58)
                foot = blend(foot,tucked,gather)
                footDir = blend(footDir,curl,gather)
            }
            let hold = front ? act.frontPlant : act.beg
            if hold > 0 {
                // The forepaws take weight on the upper surface while the
                // hips are still rising. Lock in screen space until the
                // rear pads settle, then hand contact back to walking IK.
                // On hind legs the shoulders and hips sway during a bow,
                // but both weight-bearing pads must keep their anchors.
                let pad = rot(p.yaw,Y)*V3(s*0.38,0.17,front ? 0.70 : 0.32)
                let atRest = project3D(pad)
                let target = V2(atRest.x,atRest.y)+(front ? act.landingOffset : .zero)
                let point = unproject(target,depthZ:pad.z)
                let pivot = V3(0,0.90,0)
                let toe = pivot + (transform.transpose*(point-pivot-root))/squashVec
                foot = blend(foot,toe-simd_normalize(footDir)*0.05,hold)
            }
            // Track the surface of the skull, so the pads stay over the
            // eyelids as the head dips, turns and breathes. Lead with the
            // wrist and scoop out in front of the cheeks on the way up.
            var shield: Float = 0
            if i == 1 && face.visor > 0 {
                // The other paw owns the first screen tap. Slide up the
                // outside of the cheek to the lower rim of the visor.
                let lift = face.visor
                let pad = head + headBasis*V3(-0.73,-0.055,0.591)
                footDir = blend(footDir,headBasis*V3(0.35,0.92,0.09),lift)
                foot = blend(foot,pad-simd_normalize(footDir)*0.05,lift)
                     + V3(-0.17,0,0.20)*sin(.pi*lift)
            }
            if front && p.coverEyes > 0 {
                let lag: Float = i == 0 ? 0 : 0.11
                shield = smooth(0.12+lag,0.87+lag,p.coverEyes)
                let reach = sin(.pi*shield)
                let x: Float = longHair ? 0.403 : 0.439
                let pad = head + headBasis*V3(s*x,0.028,0.747)
                foot = blend(foot,pad,shield) + V3(s*0.14,0.04,0.27)*reach
                footDir = blend(footDir,headBasis*V3(-s*0.36,0.92,-0.05),shield)
            }
            if !front && act.rearLift[i-2] > 0 {
                let lift = act.rearLift[i-2]
                // Flex the knee first. The ankle sweeps behind the tail root,
                // the toes uncurl on the two kicks, then plant on the floor.
                let back = V3(s*0.56,0.57,-1.23)
                foot = blend(foot,back,lift) + V3(s*0.10,0.23,-0.38)*act.flick
                let toes = V3(0.24*s,-0.84+0.69*act.flick,-0.47-0.44*act.flick)
                footDir = blend(footDir,toes,lift)
            }
            if front && face.paw*s > 0 {
                let strike = face.reach
                let point = face.raisedPaw(side:s)
                foot = blend(foot,point,abs(face.paw))
                footDir = blend(footDir,V3(s*0.43,-0.36+strike*0.47,0.88),abs(face.paw))
            }
            if front && face.tapAt.z > 0 && face.tapAt.x*s > 0 {
                let base = V3(p.framingX,0.90,0)
                let pt = unproject(V2(face.tapAt.x,face.tapAt.y),depthZ:0.29)
                let contact = (transform.transpose*(pt-base-root))/squashVec+V3(0,0.90,0)
                footDir = blend(footDir,V3(-s*0.24,-0.61,0.78),face.tapAt.z)
                foot = blend(foot,contact-simd_normalize(footDir)*0.05,face.tapAt.z)
            }
            if front && act.ending == .check && s == -rollSide {
                foot = blend(foot,V3(s*0.70,0.56,0.08),act.brace)
                footDir = blend(footDir,V3(0.65*s,0.53,-0.62),act.brace)
            }
            if front && face.guardTail.z > 0 && s == -p.tailSide {
                foot = blend(foot,V3(0.17*s,0.33,0.91),face.guardTail.z)
                footDir = blend(footDir,V3(-0.68*s,-0.32,0.78),face.guardTail.z)
            }
            if front && act.cup < 0 {
                foot = blend(foot,V3(s*0.295,0.25,1.01),-act.cup)
                footDir = blend(footDir,V3(-0.61*s,0,0.67),-act.cup)
            }
            details.leg(front,sign:s,near:p.tailSide,head:head,basis:headBasis,foot:&foot,dir:&footDir)
            stride?.plant(front:front,leg:s,transform:transform,root:root,squash:squashVec,
                          direction:footDir,foot:&foot)
            if compact && front && !peeking {
                // 顶部拍击沿菜单栏向前伸，爪垫最低点贴住走廊底线。
                let forward = foot.z * cos(p.yaw) - foot.x * sin(p.yaw)
                let floor = 0.90 + (0.41*forward*kxz - 0.91 - floorLift)/sq
                foot.y = max(foot.y,floor)
            }
            if rake.slope > 0 { rake.climbingFoot(i,socket:socket,foot:&foot,wrist:&footDir) }
            let ankle = foot - simd_normalize(footDir) * 0.09
            let extensionScale = 1 - 0.69*shortLegs + (0.15+0.32*strideGain) * bound + (front ? 0.35 * max(reach, pat) : 0)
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
            if front && rake.side == s { hint.x += s*rake.weight*0.35 }
            if front { hint.x += s * (i == 0 ? p.left : p.right) * 0.58 }
            let hintN = simd_normalize(hint)
            var knee = socket + dir * along + hintN * perpLen
            if act.prowl > 0 {
                // The elbow folds backwards, the hind knee forward. Keep
                // them slightly outside the ribcage and clear of the floor.
                let fold = front ? V3(s*0.746,0.218,0.515) : V3(s*0.633,0.343,-0.33)
                let follow = (ankle.z - (front ? 1.53 : -0.97))*0.23
                let bend = fold + V3(0,0.41*(ankle.y-0.17),follow)
                let rising = front ? 0 : 0.89*act.haunch
                let amount = act.prowl*(0.54+0.46*act.flatten)*(1-rising)
                knee = blend(knee,bend,amount)
            }
            if shield > 0 {
                knee = blend(knee,head + headBasis*V3(s*0.59,-0.54,0.59),shield)
            }
            if sprawl > 0 {
                let near = s == p.tailSide
                let folded: V3
                if front {
                    folded = near ? V3(s * 0.677,0.244,0.659) : V3(-s * 0.418,1.034,0.525)
                } else {
                    folded = near ? V3(s*0.47,0.27,-1.161) : V3(s*0.205,1.208,-0.989)
                }
                knee = blend(knee,folded,sprawl)
            }
            if front && s == a.side {
                knee = blend(knee,V3(s*0.58,0.72 + 0.48*a.wipe,0.81),a.wash)
            }
            if front { knee = blend(knee,V3(0.31*s,0.36,0.68),a.loaf) }
            if front && hands > 0 {
                // Follow a lateral reach with the elbow. The contact itself
                // remains at the inverse-projected key, even on the far row.
                knee.x += hands*(0.135*(pad.paw(i).x-s*0.45)+0.067*s*hover[i])
            }
            if front && guiding > 0 {
                knee = blend(knee,(socket+ankle)*0.5+V3(0.118*s,-0.06,-0.106),guiding)
            }
            let toe = ankle + simd_normalize(footDir) * 0.14
            if front && rake.slope > 0 {
                // Align the elbow to the rendered shoulder, which begins
                // inside the chest. A small flex remains as the wrist lifts.
                let shoulderStart = Limb.start(socket,on:attach)
                let flex = V3(0.02*s, -0.028-0.035*rake.lift*rake.amount(i), 0)
                knee = blend(knee,(shoulderStart+ankle)*0.5+flex,rake.slope)
            }
            var limb = Limb(socket: socket, bend: knee, ankle: ankle, toe: toe,
                            footDir: simd_normalize(footDir), side: s, front: front)
            if act.belly > 0 {
                act.rollLimb(&limb,around:attach,basis:limbBasis,side:rollSide)
            }
            if repose.active { repose.restLimb(&limb,side:rollSide) }
            if front && face.drape > 0 {
                let sag = s == rollSide ? 0.49*details.hanging.x+0.13*details.slip : 0.34*details.hanging.y
                limb.bend.z += 0.32*sag
                limb.ankle += V3(0,-sag,0.47*sag)
                limb.footDir = simd_normalize(limb.footDir+V3(0,-3*sag,0))
                limb.toe = limb.ankle+limb.footDir*0.14
            }
            limbs.append(limb)
        }

        // Long sweeping 12-segment tail (total ~2.05 units), grounded cleanly when sitting/sleeping.
        var point = hind + V3(0, 0.12 - 0.08 * loaf, -0.34 - 0.04 * loaf)
        let seat = p.simulatedTail ? p.tailRest.x : sit
        let side: Float = p.tailSide
        let short = tailStyle == .short || (tailStyle == .original && traits.bobtail)
        let lowTail = compact && p.sleep < 1
        let segCount = 12
        for i in 0...segCount {
            let u = Float(i) / Float(segCount)
            let seated = lerp(sit,seat,0.32+0.68*u)
            let low = smooth(0.02,0.99,sat(seated+nap))
            let radius: Float
            if short {
                radius = 0.184 + 0.118*smooth(0.14,0.74,u) - 0.052*smooth(0.84,1,u)
            } else if longHair {
                let plume = 0.236 + 0.106 * smooth(0.03,0.58,u) - 0.123 * smooth(0.75,1,u)
                radius = plume * (1 - 0.17 * curl)
            } else {
                radius = lerp(0.202, 0.139, smooth(0.11, 0.98, u)) + 0.008 * smooth(0.81,1,u)
            }
            var joint = point
            if longHair && seated > 0 {
                // Fan the plume out beside the haunch instead of pointing
                // straight at the camera. Ease the tip over the front edge.
                let wave = 0.10 * sin(t * 1.74 - 2.3 * u)
                var drape = qbez(hind + V3(0,0.045,-0.23),V3(side * 2.19,0.31,-1.31),
                                 V3(side * (2.21 + wave),0.253,0.181 + wave),u)
                drape.y = max(drape.y,radius+0.01)
                joint = blend(joint,drape,seated)
            }
            if a.loaf > 0 {
                let snuggle = qbez(hind + V3(0,0.04,-0.32),V3(p.tailSide*2.06,0.21,-0.26),
                                   V3(p.tailSide*0.59,0.23,1.01+0.048*sin(t*1.68)),u)
                joint = blend(joint,snuggle,a.loaf)
            }
            let bristle = a.puff * smooth(0.12,0.82,a.puff + 0.30 - 0.29*u)
            let brush = qbez(hind + V3(0,0.055,-0.31),V3(0.08,2.67,-1.04),
                             V3(0.14,1.89+0.075*sin(t*13),-2.16),u)
            joint = blend(joint,brush,bristle)
            // The tip lags the launch and whips up as the hips descend.
            joint.y -= (0.67*act.startle + 0.18*act.pullPaws.x - 0.28*act.pullPaws.y)*u*u
            joint = act.tailJoint(joint,hip:hind,u:u,side:side,time:t)
            joint.x += sway*0.26*u
            joint.y += abs(sway)*u*(compact ? 0.05 : 0.32)
            if short {
                let base = hind+V3(0,0.067,-0.26)
                let lean = lerp(-sin(p.yaw-p.tailLag[3]),side,low)
                let out = V3(lean*(0.23+0.40*low),0.45-0.53*low,-0.55)
                let wag = V3(lean*0.18*sin(5*t)+p.turn*0.09,0.08*cos(6*t),0.17)
                joint = qbez(base,base+out*0.75,base+out+wag,u)
                joint.x += 0.38*act.tailSwish(u)
            } else if p.boxDepth > 0 {
                let tip = V3(side*1.41 + 0.12*sin(t*7),2.23,0.11)
                let upright = qbez(hind,V3(side*1.62,0.92,-0.5),tip,u)
                joint = blend(joint,upright,p.boxDepth)
            }
            joint.x += u*u*(face.lag+face.tip*smooth(0.61,1,u))
            let extra = bristle*(0.105 + 0.109*sin(.pi*u) + 0.026*cos(27*u))
            if compact { joint.y += u*u*(0.24*sit - 0.45*(1-loaf)) }
            else if p.renderSize > 0 {
                // 大体型保留竖尾，起跳时让尾尖滞后于尾根，抵消整体腾空位移。
                joint.y -= u*u*spring
            }
            if compact && curl > 0 && !short {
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
            let pitch = lerp(walking, running, trail) + reach * 0.16 + 0.22 * p.brake * u
            // A low curve through the middle, then a small hook at the
            // tip. Preserve the arc length while stalking in profile.
            let lowPitch = -0.28 + 1.53*smooth(0.26,0.99,u) + 0.10*slow
            let elevation = lerp(pitch,lowPitch,act.prowl)
            let wave = (0.14 + 0.24 * u) * slow + tipFlick + 0.15 * sin(beat - 2.1 * u) * gait
            let fan = cos(p.yaw)
            // In a head-on view lead the tail out beside the hip before lifting
            // it, so its tip doesn't visually grow out of the ear.
            let sideArc = 0.16 + 1.94 * (1 - smooth(0.22, 0.84, u))
            let fanOut = fan > 0 ? fan * fan * sideArc : -0.39 * fan * fan
            let curve = wave * play * (1 - 0.68 * trail) + fanOut * (1 - 0.78 * trail) + 0.45 * p.hop * side
            let radial = cos(elevation)
            var lifted = V3(-sin(lag) * max(0.32, abs(radial)) + curve,
                            sin(elevation), -cos(lag) * radial)
            if act.prowl > 0 {
                let sweep = side * (0.74*sin(3.57*u)+0.13*slow*u)
                let tangent = V3(sin(sweep)*radial,sin(elevation),-cos(sweep)*radial)
                lifted = blend(lifted,tangent,0.85*act.prowl)
            }
            if act.sulk > 0 {
                // An annoyed tail sweeps low beside the hip. Direct its
                // tangent around the flank, with recoil reaching the tip last.
                let swat = act.tailSwish(u)*a.side
                let arc = 0.41+0.82*sin(2.44*u)+0.82*swat
                let height = 0.24+0.29*smooth(0.58,1,u)-0.52*swat
                let sideways = V3(a.side*sin(arc),height,-cos(arc))
                lifted = blend(lifted,sideways,act.sulk)
            }
            let sweep = longHair ? -0.26 + 1.87 * smooth(0.17,0.965,u) + 0.14 * slow
                                 : -0.95 + 1.48 * u + 0.22 * slow
            let settle = -1.25 * smooth(0.08, 0.40, point.y)
            let tucked = V3(side * cos(sweep), settle + 0.10 * slow * u, sin(sweep))
            var dir = blend(lifted, tucked, low)
            // Swing behind the rump rather than reversing through zero
            // when the raised and tucked tangents point in opposite directions.
            if low>0 && low<1 {
                dir.z -= 2.88*low*(1-low)*smooth(0.06,0.95,-simd_dot(lifted,tucked))
            }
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
            let segLen = longHair ? length * (0.946 + 0.054 * nap + 0.115 * sit * (1-nap)) : length
            var step = dir * (segLen / max(0.001, simd_length(dir)))
            if nap>0 && point.y+step.y < radius+0.02 {
                // Redirect the part of the link that would go below the
                // floor along its tangent. A height clamp alone shortens it.
                let rise = min(segLen,radius+0.02-point.y)
                let run = sqrt(max(0,segLen*segLen-rise*rise))
                let tangent = V3(step.x,0,step.z)
                let flat = tangent*(run/max(0.0001,simd_length(tangent))) + Y*rise
                step = blend(step,flat,smooth(0,0.73,nap))
            }
            point += step
            if curl > 0.2 {
                // Keep rolled tail wrapped neatly along the body sphere.
                point.y = max(point.y, 0.52)
            } else if p.fall > 0.2 {
                point.y = max(point.y, 0.30)
            } else {
                point.y = max(point.y, radius + 0.02)
            }
        }
        if max(sprawl,act.rollHip,act.perch,p.tailRest.y)>0.0001 {
            settleTail(short:short)
        }
        if repose.active { reposeTail(repose,short:short,rail:max(act.perch,p.tailRest.y)) }
        if let phase = act.pursuit, !short && act.spin > 0 {
            pursueTail(phase,side:rollSide,weight:act.spin)
        }
        if tailStyle == .long {
            extendTail(rail:max(act.perch,p.tailRest.y),compact:compact,wrap:max(curl,a.loaf))
        }
        if face.offered != 0 && !short {
            guardTip(V3(0,abs(face.offered),0),side:face.offered > 0 ? -1 : 1,short:false)
        }
        if face.guardTail != .zero {
            guardTip(face.guardTail,side:side,short:short)
        }
        if !short && act.cup != 0 { gatherTail(side:rollSide,cup:act.cup) }
        if rake.slope > 0 { rake.trail(&tail,from:hip,short:short,long:tailStyle == .long,time:t) }
        if let release = face.release { releaseTail(release) }
        if tailStyle == .long && p.renderSize == 0 { foldLongTip() }
    }
}
