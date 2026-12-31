import Foundation
import simd

// Short-lived, per-companion feelings. Only strengths and animation time
// survive the current frame. No files, app names, text or pointer samples.
struct Temper {
    enum Event { case stroke, tickle, enough, rally, pounce, fright, notice, greeting }
    private(set) var comfort: Float = 0
    private(set) var excitement: Float = 0
    private(set) var wary: Float = 0
    private(set) var curious: Float = 0
    private(set) var tired: Float = 0
    private(set) var impatient: Float = 0
    private(set) var alone: Float = 0
    private var appearanceIdentity: String?

    mutating func advance(_ dt: Float, appearanceIdentity id: String, asleep: Bool) {
        if appearanceIdentity != id { self = Temper(); appearanceIdentity = id }
        // Stable against frame rate and against time spent paused.
        let decay = exp(-dt/42)
        comfort *= decay
        excitement *= decay*decay
        wary *= exp(-dt/9)
        curious *= exp(-dt/15)
        impatient *= exp(-dt/19)
        tired *= exp(-dt/(asleep ? 6 : 125))
        alone = min(420,alone+dt)
    }

    mutating func notice(_ event: Event, nature: Temperament) {
        switch event {
        case .stroke,.greeting:
            comfort = sat(comfort+(nature == .close ? 0.90 : 0.62))
            wary *= 0.34
            alone = 0
        case .tickle:
            excitement = sat(excitement+0.35)
            alone = 0
        case .enough:
            impatient = nature == .reserved || nature == .shy ? 1 : 0.75
            comfort *= 0.27
        case .rally,.pounce:
            excitement = sat(excitement+(nature == .playful ? 0.72 : 0.50))
            tired = sat(tired+(nature == .sleepy ? 0.49 : 0.31))
            alone = 0
        case .fright:
            wary = nature == .shy ? 1 : 0.72
            excitement *= 0.18
        case .notice: curious = nature == .curious ? 1 : 0.71
        }
    }

    // Reweight the existing draw. Never run another autonomous timer.
    func favorites(_ nature: Temperament, mayApproach: Bool) -> [Pastime] {
        if impatient > 0.18 || wary > 0.24 { return [.wander,.wash,.loaf] }
        if tired > 0.26 { return [.yawn,.loaf,.yawn,.knead] }
        if excitement > 0.28 { return [.hunt,.chase,.tail] }
        if curious > 0.24 { return [.birdWatch,.flutter,.hunt] }
        if comfort > 0.22 { return [.knead,.belly,.caress] }
        if mayApproach && alone > (nature == .close ? 68 : 146) {
            return nature == .close ? [.nuzzle,.beg,.nuzzle,.pray] : [.nuzzle,.beg]
        }
        return []
    }

    func express(_ pose: inout Pose) {
        let still = 1-max(pose.sleep,pose.walk,pose.coverEyes,pose.stretch,pose.tuck,pose.fall)
        guard still>0 else { return }
        let soft = still*comfort
        pose.happy = max(pose.happy,soft*0.50)
        pose.slowBlink = max(pose.slowBlink,soft*window(pose.time.truncatingRemainder(dividingBy:6.34),2.13,2.40,2.68,3.05))
        let vigilance = still*max(wary,curious*0.64,excitement*0.52)
        pose.interest = max(pose.interest,vigilance*0.60)
        pose.activity.performance.tailTap = max(pose.activity.performance.tailTap,impatient*still)
        pose.flinch = max(pose.flinch,still*(0.21*wary+0.28*impatient))
    }
}
