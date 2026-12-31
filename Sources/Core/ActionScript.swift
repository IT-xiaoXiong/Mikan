import Foundation

enum ScriptStep: Codable, Equatable {
    case move(side: String)
    case pose(kind: String, duration: Float)
    case prop(kind: String, duration: Float)
    case say(text: String, duration: Float)
    case wait(seconds: Float)

    var duration: Float {
        switch self {
        case .move: return 1
        case let .pose(_,t), let .prop(_,t), let .say(_,t), let .wait(t): return t
        }
    }

    static let sides = ["left","right","notch","pointer"]
    static let poses = ["peek","sit","hop","pat","roll","stretch","puff","wash","keyboard","sleep"]
    static let props = ["cup","pill","heart","bowl"]

    var valid: Bool {
        guard duration.isFinite, duration > 0 else { return false }
        switch self {
        case let .move(side): return Self.sides.contains(side)
        case let .pose(kind,_):
            return Self.poses.contains(kind)
        case let .prop(kind,_): return Self.props.contains(kind)
        case let .say(text,_): return text.contains { !$0.isWhitespace } && text.count <= 240
        case .wait: return true
        }
    }

    private enum Key: CodingKey { case op, side, kind, text, duration, seconds }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy:Key.self)
        let op = try fields.decode(String.self,forKey:.op)
        switch op {
        case "move": self = .move(side:try fields.decode(String.self,forKey:.side))
        case "pose","prop":
            let kind = try fields.decode(String.self,forKey:.kind)
            let duration = try fields.decode(Float.self,forKey:.duration)
            self = op == "pose" ? .pose(kind:kind,duration:duration) : .prop(kind:kind,duration:duration)
        case "say":
            self = .say(text:try fields.decode(String.self,forKey:.text),
                        duration:try fields.decode(Float.self,forKey:.duration))
        case "wait": self = .wait(seconds:try fields.decode(Float.self,forKey:.seconds))
        default: throw ActionScript.Invalid.step
        }
    }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy:Key.self)
        switch self {
        case let .move(side):
            try fields.encode("move",forKey:.op)
            try fields.encode(side,forKey:.side)
        case let .pose(kind,duration), let .prop(kind,duration):
            if case .pose = self { try fields.encode("pose",forKey:.op) }
            else { try fields.encode("prop",forKey:.op) }
            try fields.encode(kind,forKey:.kind)
            try fields.encode(duration,forKey:.duration)
        case let .say(text,duration):
            try fields.encode("say",forKey:.op)
            try fields.encode(text,forKey:.text)
            try fields.encode(duration,forKey:.duration)
        case let .wait(seconds):
            try fields.encode("wait",forKey:.op)
            try fields.encode(seconds,forKey:.seconds)
        }
    }
}

struct ActionScript: Codable, Equatable {
    enum Invalid: Error { case step, length }
    let steps: [ScriptStep]

    init(steps: [ScriptStep]) throws {
        guard (1...16).contains(steps.count),
              steps.reduce(0.0,{ $0 + Double($1.duration) }) <= 30 else { throw Invalid.length }
        guard steps.allSatisfy(\.valid) else { throw Invalid.step }
        self.steps = steps
    }

    private enum CodingKeys: CodingKey { case steps }
    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy:CodingKeys.self)
        try self.init(steps:data.decode([ScriptStep].self,forKey:.steps))
    }
}

struct ActionScriptRunner {
    private var steps: ArraySlice<ScriptStep> = []
    private(set) var elapsed: Float = 0
    var current: ScriptStep? { steps.first }

    mutating func play(_ script: ActionScript) {
        steps = script.steps[...]
        elapsed = 0
    }

    mutating func advance(_ dt: Float) {
        elapsed += dt
        while let step = current, elapsed >= step.duration {
            elapsed -= step.duration
            steps.removeFirst()
        }
    }

    mutating func cancel() {
        self = ActionScriptRunner()
    }
}
