import Foundation
import simd

// Independent Motion with no system input. A nap or an available ball
// may be staged, but the response must come from the live recognizer.
enum PlayLesson: Int, CaseIterable {
    case stroke, overhead, lure, surprise, cuddle, nap, pass, patience, ambush, statue, paper
    static let basic: [PlayLesson] = [.stroke,.overhead,.lure,.surprise]
    var action: Pastime? { [.caress,.beg,.chase,.puff,.belly,.nap,.yarn,nil,.box,nil,nil][rawValue] }
    var title: String {
        switch self {
        case .cuddle: return "翻肚皮与兔子蹬"
        case .nap: return "睡梦轻抚"
        case .pass: return "把球拨回去"
        case .ambush: return "箱口捉迷藏"
        case .statue: return "一二三木头猫"
        case .paper: return "拨纸团"
        default: return action?.name ?? "闹别扭"
        }
    }
    var hint: String {
        switch self {
        case .stroke: return "在额头上轻轻左右来回两次。"
        case .overhead: return "移到两只耳朵上方，停约 0.7 秒。"
        case .lure: return "在前爪前慢慢横移，再迅速抽走。"
        case .surprise: return "快速掠过脸前两次，移到旁边停一下。"
        case .cuddle: return "摸头后顺着背往下，翻身后轻揉肚皮。"
        case .nap: return "睡熟时慢慢划过背部，留意耳朵。"
        case .pass: return "迎着滚来的毛线球，朝小猫轻轻一拨。"
        case .patience: return "让它连续追不上几秒，看它甩尾走开。"
        case .ambush: return "等它露爪，沿箱口划过。再从同一侧试试。"
        case .statue: return "停住等它靠近，朝它一转，再移开。"
        case .paper: return "等纸团滚过来，沿想送出的方向快速扫过。"
        }
    }

    func cursor(_ t: Float, heading: Float) -> V2 {
        switch self {
        case .stroke: return V2(0.66*sin(heading)+0.41*sin(min(1.69,t)*5.64),0.78)
        case .overhead: return V2(0.55*sin(heading),1.68)
        case .lure: return V2(min(3.02,-1+min(0.52,t)*3+max(0,t-0.52)*18),-0.82)
        case .surprise: return V2(-2.3*cos(min(t,1)*tau),0.23)
        case .cuddle:
            var spot = PlayLesson.stroke.cursor(t,heading:heading)
            spot.y -= 1.21*smooth(1.58,2.41,t)
            spot.x = lerp(spot.x,0.60*sin(max(0,t-2.46)*8),smooth(2.23,2.75,t))
            return spot
        case .nap,.pass,.patience,.ambush,.statue,.paper: return .zero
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
    private var bedside = V2.zero
    private var pan: Float = 0
    private var lostAt: Float?
    private var sulkSpot = V2.zero
    private(set) var chaseSpan: Float = 16
    var breakPart: ChaseBreak.Part? { cat.breakPart }
    var location: V2 { cat.center }
    var targetPoint: V2 { pointer }
    private(set) var item: WorldActor?
    var result: Pastime? { cat.pose.sleep>0.96 ? .nap : cat.pastime }
    var passes: Int { cat.rallyCount }
    var responded: Bool { cat.ambushCount > 0 || cat.dailyScene?.responded == true }

    mutating func sample(_ lesson: PlayLesson, time: Float, options: Options) -> Pose {
        let seconds = time.truncatingRemainder(dividingBy:lesson == .patience ? 19 : 7.92)
        let target = Int(seconds*60)
        let area = V4(0,0,1512,982)
        var o = options
        o.habits = CompanionOptions()
        o.sleepDelay = lesson == .nap ? 7 : 30
        if lesson == .patience {
            // Stage the last part of a long chase. Use the actual detector
            // with a fixed exercise pace, independent of user preferences.
            o = Options(size:100,coatIndex:options.coatIndex)
            o.nature = .curious
        }
        let live = lesson == .ambush || lesson == .statue || lesson == .paper
        if live { o.top.scope = .desktopOnly; o.nature = .curious; o.chaseSpeed = .brisk }
        if lesson == .pass || live { o.size = 86 }
        if previous != lesson || target < frame || size != o.size {
            cat = Motion(companionSeed:5,live:live)
            cat.context.isLesson = true
            previous = lesson
            pointer = V2(750,510)
            for _ in 0..<40 { cat.step(0.1,mouse:pointer,bounds:area,options:o) }
            if lesson == .nap {
                for _ in 0..<44 { cat.step(0.1,mouse:pointer,bounds:area,options:o) }
            } else if lesson == .ambush {
                cat.play(.box)
                for _ in 0..<360 {
                    cat.step(1/30,mouse:pointer,bounds:area,options:o)
                    if cat.pose.boxDepth > 0.97 { break }
                }
                if let box = cat.worldActor { pointer = box.position+V2(-2.1,1.12)*o.unit }
            } else if lesson == .statue || lesson == .paper {
                cat.together(lesson == .statue ? .statue : .paper)
            } else if lesson == .pass {
                cat.play(.yarn)
                for _ in 0..<240 {
                    cat.step(1/30,mouse:pointer,bounds:area,options:o)
                    if cat.pose.activity.performance.alert>0.2 { break }
                }
            }
            item = nil
            pan = 0
            bedside = pointer
            start = cat.center
            heading = cat.pose.yaw
            size = o.size
            frame = lesson == .patience ? -283 : -1
            lostAt = nil
        }
        while frame < target {
            frame += 1
            let t = Float(frame)/60 - 0.35
            if lesson == .patience {
                let now=Float(frame)/60
                if let lostAt {
                    let age=now-lostAt
                    if age < 0.21 { sulkSpot = cat.center }
                    let slide=smooth(0.1,0.72,age)
                    let ask = V2(3.42+0.56*sin(3.42*age),-0.50+0.56*cos(2.46*age))
                    pointer = bedside + (sulkSpot+ask*o.unit-bedside)*slide
                } else {
                    let angle=(now-1.73)*3.51-0.32
                    pointer=cat.center+V2(cos(angle),sin(angle))*(6.99*o.unit)
                }
            } else if lesson == .ambush {
                let x = -2.1+3.88*window(t,0.93,1.42,1.67,2.07)+3.72*window(t,2.57,3.12,3.49,4.03)
                pointer = bedside+V2(x+2.1,0)*o.unit
            } else if lesson == .statue {
                let lean = window(t,1.61,1.98,3.31,3.69)
                pointer = bedside+(cat.center-bedside)*lean*0.56
                pan = (cat.center.x-pointer.x)/o.unit*0.40
            } else if lesson == .paper, let ball = cat.worldActor {
                let side: Float = ball.position.x > cat.center.x ? 1 : -1
                let x = side*(1.12-2.91*smooth(1.44,1.82,t))
                if t < 1.82 {
                    pointer = ball.position+V2(x,0.12)*o.unit
                }
                pan = min(2.2,max(-2.2,(cat.center.x-ball.position.x)/o.unit*0.47))
            } else if lesson == .nap {
                let end = start + V2(0.85,-0.45)*o.unit
                pointer = bedside+(end-bedside)*smooth(0,2.48,t)
            } else if lesson == .pass, let ball = cat.worldActor {
                let d: Float = ball.position.x >= cat.center.x ? 1 : -1
                if cat.rallyCount == 0 {
                    let off = V2(d*2.61,0)*o.unit
                    if ball.velocity.x*d<=0 { pointer = ball.position+off }
                    else { pointer.x -= d*o.unit*0.13 }
                } else if cat.rallyCount == 1 {
                    let outbound = ball.velocity.x*d>0 && abs(ball.position.x-cat.center.x)>2.77*o.unit
                    let goal = outbound ? ball.position-V2(d*0.24,0)*o.unit :
                        V2(cat.center.x+d*5.19*o.unit,ball.position.y)
                    let diff = goal-pointer
                    pointer += diff*min(1,0.15*o.unit/max(0.001,simd_length(diff)))
                }
                let offset = (ball.position.x-cat.center.x)/o.unit
                pan += (max(-4,min(4,-offset*0.45))-pan)*damp(11,1/60)
            } else if t >= 0 { pointer = start+lesson.cursor(t,heading:heading)*o.unit }
            cat.step(1/60,mouse:pointer,bounds:area,options:o)
            if lesson == .patience && lostAt == nil && cat.breakPart != nil {
                lostAt = Float(frame)/60
                sulkSpot = cat.center
                bedside = pointer
            }
        }
        var pose = cat.pose
        if lesson == .patience {
            let age = seconds-(lostAt ?? 100)
            chaseSpan = lerp(16,6.94,smooth(0.23,0.89,age))
            let pos = (pointer-cat.center)/o.unit
            let alpha = smooth(0,0.24,seconds)*(1-smooth(0.33,0.62,age))
            pose.clearanceScale = 1
            pose.clearance = V4(pos.x,pos.y,0.020*chaseSpan,-alpha)
            return pose
        }
        pose.framingX = pan
        if var ball = cat.worldActor {
            ball.position = (ball.position-cat.center)/o.unit + V2(pan,0)
            ball.scale /= o.unit
            item = ball
        } else { item = nil }
        let spot = (pointer-cat.center)/o.unit + V2(pan,0)
        let hold: Float = live ? (lesson == .paper ? 2.32 : 4.54) : lesson == .cuddle ? 4.86 : lesson == .nap ? 2.85 : lesson == .pass ? 2.64 : 1.55
        let opacity = window(seconds,0.34,0.45,hold,hold+0.31)
        let pulse: Float = lesson == .overhead ? 0.025*sin(seconds*13) : 0
        // Negative alpha is reserved for an isolated teaching pointer.
        pose.clearanceScale = 1
        pose.clearance = V4(spot.x,spot.y,0.115+pulse,-opacity)
        return pose
    }
}
