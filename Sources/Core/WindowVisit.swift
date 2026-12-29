import Foundation

// Once the walk is complete, the paws stay on the same surface. The scene
// supplies only the schedule and stance. The gesture is the usual one.
struct WindowVisit {
    static let games: [Pastime] = [.aside,.nap,.wash,.loaf,.nuzzle,.hunt,.puff,.caress,
                                   .knead,.belly,.beg,.pray,.shake,.scratch,.blep,.sneeze,.hiss,.yawn,.birdWatch,.flutter,.lounge]
    private(set) var activity: Pastime
    private var start: Float = 6.18
    private var pending: Pastime?
    private var changeAt: Float = 0

    init(_ activity: Pastime = .aside) { self.activity=activity }

    mutating func request(_ next: Pastime, at time: Float) {
        if time <= start { activity=next; pending=nil; return }
        pending=next
        changeAt=time
    }

    mutating func advance(_ time: Float) {
        if let pending, time>=changeAt+0.36 {
            activity=pending
            self.pending=nil
            start=time+0.42
        }
    }

    private var length: Float {
        if activity == .nap { return 10.5 }
        if activity == .aside { return 3.62 }
        return activity.duration
    }
    var duration: Float { pending != nil ? changeAt+1 : start+length+0.68 }

    func naps(at time: Float) -> Bool {
        activity == .nap && time>=start && pending == nil
    }
    func lying(at time: Float) -> Bool {
        time>=start && (activity == .nap || activity == .belly || activity == .lounge)
    }
    func localTime(_ time: Float) -> Float { time-start }
    func blend(_ time: Float) -> Float {
        window(time-start,0,0.27,length-0.32,length+0.12)*fade(time)
    }
    private func fade(_ time: Float) -> Float {
        pending == nil ? 1 : 1-smooth(changeAt,changeAt+0.35,time)
    }

    func arrange(_ guide: inout Excursion, at time: Float, sleepDelay: Float) {
        let elapsed=time-start
        guard elapsed > -0.5 else { return }
        let turn = smooth(-0.48,0.45,elapsed)*fade(time)
        // Lie parallel to the edge, keep both paws visible when begging.
        let angle: Float
        switch activity {
        case .lounge: angle=activity.startingHeading
        case .nap,.belly,.puff: angle=1.10
        case .pray,.beg: angle=0.14
        case .nuzzle,.shake: angle=0.66
        default: angle=0.32
        }
        guide.heading *= lerp(1,angle/0.32,turn)
        if naps(at:time) { guide.rest=sleepDelay-1.70+elapsed }
        else if activity == .nap && pending != nil { guide.rest=0 }
        else if activity.standing && elapsed > -0.26 { guide.rest=0 }
    }

    func perform(_ art: inout ActivityPose, time: Float, dt: Float, weight: Float, side: Float) {
        let t=time-start
        guard t>=0 else { return }
        let w=weight*blend(time)
        if activity == .aside {
            art.performance.content=w*window(t,0,0.58,2.43,3.42)
            return
        }
        // A roll changes which flank bears weight, not the edge below it.
        let freeTail=activity.standing || activity == .beg || activity == .pray
        let drape=art.performance.perch*(freeTail ? 1-w : 1)
        art.play(activity,age:t,dt:dt,weight:w,side:side)
        art.performance.perch=drape
        if activity == .nap {
            art.performance.turnOver=w*window(t,2.04,3.32,length-1.62,length-0.17)
        }
    }
}
