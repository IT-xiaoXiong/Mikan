import Foundation
import simd

// Rehearse a normal pointer gesture in a private copy of Motion. No scripted
// trick requests: if the recognizer changes, the lesson must still work.
enum PlayLesson: Int, CaseIterable {
    case stroke, overhead, lure, surprise
    var action: Pastime { [.caress,.beg,.chase,.puff][rawValue] }
    var hint: String {
        switch self {
        case .stroke: return "在额头上轻轻左右来回两次。"
        case .overhead: return "移到两只耳朵上方，停约 0.7 秒。"
        case .lure: return "在前爪前慢慢横移，再迅速抽走。"
        case .surprise: return "快速掠过脸前两次，移到旁边停一下。"
        }
    }

    func cursor(_ t: Float, heading: Float) -> V2 {
        switch self {
        case .stroke: return V2(0.66*sin(heading)+0.41*sin(min(1.69,t)*5.64),0.78)
        case .overhead: return V2(0.55*sin(heading),1.68)
        case .lure: return V2(min(3.02,-1+min(0.52,t)*3+max(0,t-0.52)*18),-0.82)
        case .surprise: return V2(-2.3*cos(min(t,1)*tau),0.23)
        }
    }
}

struct LessonPlayer {
    private var cat = Motion(companionSeed:5)
    private var heading: Float = 0
    private var start = V2.zero
    private var pointer = V2.zero
    private var frame = -1
    private var previous: PlayLesson?
    private var size: Float = 0
    var result: Pastime? { cat.pastime }

    mutating func sample(_ lesson: PlayLesson, time: Float, options: Options) -> Pose {
        let seconds = time.truncatingRemainder(dividingBy:7.92)
        let target = Int(seconds*60)
        let area = V4(0,0,1512,982)
        var o = options
        o.habits = CompanionOptions()
        o.sleepDelay = 30
        if previous != lesson || target < frame || size != o.size {
            cat = Motion(companionSeed:5)
            previous = lesson
            pointer = V2(750,510)
            for _ in 0..<40 { cat.step(0.1,mouse:pointer,bounds:area,options:o) }
            start = cat.center
            heading = cat.pose.yaw
            size = o.size
            frame = -1
        }
        while frame < target {
            frame += 1
            let t = Float(frame)/60 - 0.35
            if t >= 0 { pointer = start+lesson.cursor(t,heading:heading)*o.unit }
            cat.step(1/60,mouse:pointer,bounds:area,options:o)
        }
        var pose = cat.pose
        let spot = (pointer-cat.center)/o.unit
        let opacity = window(seconds,0.34,0.45,1.55,1.86)
        let pulse: Float = lesson == .overhead ? 0.025*sin(seconds*13) : 0
        // Negative alpha is reserved for an isolated teaching pointer.
        pose.clearanceScale = 1
        pose.clearance = V4(spot.x,spot.y,0.115+pulse,-opacity)
        return pose
    }
}
