import Foundation
import simd

// Time spent together at the target. A pointer left still elsewhere
// cannot immediately dim a moving animal or toy passing underneath it.
struct HoverDwell {
    private var start: V2?
    private var position = V2.zero
    private(set) var age: Float = 0

    mutating func update(_ dt: Float, cursor: V2, target: V2, near: Bool, unit: Float) {
        guard near else { self = HoverDwell(); return }
        if let start, simd_distance(cursor,start) <= 3,
           simd_distance(target,position) <= max(3,0.34*unit) {
            age += dt
        } else {
            start = cursor
            position = target
            age = 0
        }
    }
}

// A hover can expose the target after a deliberate pause. A press alone
// never starts an aperture, a whole-body fade or a gesture.
struct PointerSpace {
    enum Reaction: Int, CaseIterable { case tilt, peek, blink, sniff }
    private var seed: UInt64?
    private var stop: V2?
    private var near: V2?
    private var still: Float = 0
    private var next: Float = 0
    private var started: Float = -10
    private var side: Float = 1
    private var dim: Float = 1
    private var tappedUntil: Float = -1
    private var hover = HoverDwell()
    private var aimed = false
    private var previousRole: PointerRole = .arrow
    mutating func press(at time: Float) {
        tappedUntil = time + 0.46
        hover = HoverDwell()
        still = 0
    }
    private(set) var reaction: Reaction?
    private(set) var roomy = false

    init(_ seed: UInt64?) { self.seed = seed }
    mutating func reset() { self = PointerSpace(seed) }

    mutating func observe(_ dt: Float, time: Float, cursor: V2, center: V2, bounds: V4,
                          unit: Float, role: PointerRole, react: Bool) {
        guard var rng=seed else { return }
        let distance=simd_distance(cursor,center)/unit
        if distance<1.20 { near=cursor }
        if let near, simd_distance(near,cursor)>max(22,unit) { self.near=nil }
        let controls=role != .arrow || bounds.w-cursor.y<92
        roomy=controls || near != nil
        if stop.map({ simd_distance($0,cursor)>max(4,0.19*unit) }) ?? true {
            aimed = stop != nil && distance<2.65
            stop=cursor
            still=0
        }
        still+=dt
        // Reading or aiming with a precision tool may need a wider view.
        // A fly-by, a hand over a link, or stroking the cat never dims it.
        if role != previousRole { hover = HoverDwell(); previousRole = role }
        // A moving pointer that deliberately stops here can keep aiming
        // while the cat steps aside. A pet crossing a stationary pointer
        // still has to stop on it before any pixels become transparent.
        if distance>=2.65 { aimed=false }
        hover.update(dt,cursor:cursor,target:aimed ? cursor : center,near:distance<2.65 && role != .drag,unit:unit)
        let deliberateTool = role.needsSpace && time < tappedUntil
        let obscures = role.needsSpace && hover.age > (deliberateTool ? 0.10 : 0.52)
        let opacity: Float = obscures ? 0.32 : 1
        dim += (opacity-dim)*damp(obscures ? 15 : 24,dt)
        if abs(dim-opacity)<0.001 { dim=opacity }
        guard react, roomy, !role.needsSpace, role != .drag, time>=next,
              still>0.32, still<5.5, distance<4.5 else { return }
        rng = rng &* 6364136223846793005 &+ 1442695040888963407
        let previous = reaction?.rawValue ?? -1
        // WASI's Int is signed 32-bit even in the x64 and ARM64 hosts.
        var index=Int((rng >> 32) % UInt64(Reaction.allCases.count))
        if index == previous { index=(index+1)%Reaction.allCases.count }
        reaction=Reaction(rawValue:index)
        side=cursor.x>=center.x ? 1 : -1
        started=time
        next=time+6.5+Float((rng >> 8)&255)/56
        seed=rng
    }

    static func outerRadius(inner: Float, unit: Float) -> Float {
        inner+min(23,max(13,unit*0.73))
    }

    func apply(to pose: inout Pose, cursor: V2, center: V2, unit: Float, role: PointerRole,
               pressed: Bool, busy: Bool, teasing: Bool = false) {
        guard seed != nil else { return }
        let p=(cursor-center)/unit
        let tapping = pressed || pose.time < tappedUntil
        let inner: Float = tapping || roomy ? 16 : 12
        let outer=Self.outerRadius(inner:inner,unit:unit)
        pose.clearance=V4(p.x,p.y,inner/unit,outer/unit)
        let interacting = tapping || (teasing && role == .arrow) || role == .drag
        if interacting && !role.needsSpace { pose.clearanceScale = 0 }
        else if tapping { pose.clearanceScale = smooth(0.09,0.20,hover.age) }
        else { pose.clearanceScale = smooth(0.38,0.53,hover.age) }
        pose.opacity=min(pose.opacity,dim)
        guard let reaction, !busy, !pressed, !role.needsSpace, role != .drag else { return }
        let t=pose.time-started
        let blend=window(t,0,0.32,0.86,1.46)*(1-max(pose.sleep,pose.stretch,pose.walk,pose.dazed,pose.tuck))
        guard blend>0 else { return }
        // Look at the target without revolving the body around the pointer.
        let yaw=atan2(p.x,-p.y/floorProjection)
        pose.look += min(0.43,max(-0.43,wrap(yaw-pose.yaw)))*blend
        pose.interest=max(pose.interest,blend*0.78)
        switch reaction {
        case .tilt: pose.tilt += 1.42*side*blend
        case .peek: pose.peekOffset=V2(0.23*side,0.14)*blend
        case .blink: pose.slowBlink=max(pose.slowBlink,blend*window(t,0.12,0.38,0.60,0.91))
        case .sniff: pose.peekOffset=V2(0.12*side,-0.14+0.052*cos(16*t))*blend
        }
    }
}
