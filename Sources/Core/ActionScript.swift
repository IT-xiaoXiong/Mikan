import Foundation

// 顺序直接用于编辑器和提示词。只有 catalog 中的动作能从外部剧本进入引擎。
struct ScriptPoseSpec {
    enum Animation {
        case peek, sit, hop, pat, roll, stretch, keyboard, sleep, console, dazed, listen
        case activity(Pastime)
    }
    typealias Fit = (floor: Float, height: Float, headroom: Float)

    let key: String
    let name: String
    let animation: Animation
    let topFit: Fit
    let defaultDuration: Float

    private init(_ key: String, _ name: String, _ animation: Animation, duration: Float = 2, fit: Fit = (1.60,3.42,1.62)) {
        self.key = key
        self.name = name
        self.animation = animation
        defaultDuration = (duration * 10).rounded() / 10
        topFit = fit
    }

    // 共享姿态沿用乐园的动作映射和投影尺寸，预留足够的大号净空。
    private init(_ key: String, _ scene: TopScenario, name: String? = nil, duration: Float? = nil) {
        let spec = scene.spec
        let action = spec.pastime!
        self.init(key,name ?? spec.name,.activity(action),duration:duration ?? action.duration,
                  fit:(spec.fit.floor,spec.fit.height,spec.headroom.large))
    }

    private static let keyboardFloor = -KeyLayout.grid.z + 2.5*KeyLayout.grid.y + 0.093 + 0.051 + 0.064 + 0.15
    private static let consoleFloor = -WorkPanel.bottom + 0.15
    static let peek = ScriptPoseSpec("peek","探头",.peek,duration:2.4)
    static let sit = ScriptPoseSpec("sit","坐下",.sit)
    static let hop = ScriptPoseSpec("hop","跳跃",.hop,duration:1.2,fit:(1.51,4.18,2.64))
    static let stretch = ScriptPoseSpec("stretch","伸懒腰",.stretch,duration:2.2,fit:(1.68,3.52,1.75))
    static let puff = ScriptPoseSpec("puff",.topPuff,name:"炸毛")
    static let keyboard = ScriptPoseSpec("keyboard","跟打",.keyboard,duration:3.2,fit:(keyboardFloor,keyboardFloor+1.82,1.62))
    static let console = ScriptPoseSpec("console","工作光屏",.console,duration:3.2,fit:(consoleFloor,consoleFloor+1.94,1.80))
    static let dazed = ScriptPoseSpec("dazed","晃晕",.dazed,duration:3.1,fit:(2.15,4,1.85))
    // 等待审批时的搭档姿势只供内部状态使用。
    static let listen = ScriptPoseSpec("listen","侧耳听",.listen,fit:puff.topFit)

    static let catalog: [ScriptPoseSpec] = [
        peek,sit,hop,.init("pat","拍爪",.pat,duration:1.6),.init("roll","打滚",.roll,duration:1.2,fit:(2.15,4,1.85)),
        stretch,puff,.init("wash","洗脸",.activity(.wash),duration:Pastime.wash.duration),keyboard,.init("sleep","打盹",.sleep,duration:3.5),
        console,dazed,.init("loaf",.loaf,duration:3.5),.init("nuzzle",.nuzzle),.init("caress",.caress),
        .init("knead",.knead),.init("belly",.belly,duration:3.2),.init("beg",.beg),.init("pray",.pray),
        .init("shake",.shake),.init("scratch",.scratch),.init("tail",.tail),.init("blep",.blep),
        .init("sneeze",.sneeze,name:"打喷嚏"),.init("hiss",.hiss),.init("sploot",.sploot,duration:4.0),
        .init("yawn",.yawn),.init("startle",.startle)
    ]
    static let byKey = Dictionary(uniqueKeysWithValues:catalog.map { ($0.key,$0) })
    var step: ScriptStep { .pose(kind:key,duration:defaultDuration) }
}

struct ScriptPropSpec {
    let key: String
    let name: String
    let kind: WorldActorKind
    // 模型单位，横向随朝向镜像。大型纸箱缩到猫咪身边，避免挡住脸和前爪。
    let offset: V2
    let bob: Float
    let scale: Float

    private init(_ key: String, _ name: String, _ kind: WorldActorKind, _ offset: V2,
                 bob: Float = 0.08, scale: Float = 1) {
        self.key = key
        self.name = name
        self.kind = kind
        self.offset = offset
        self.bob = bob
        self.scale = scale
    }

    static let cup = ScriptPropSpec("cup","水杯",.cup,V2(1.46,0.12))
    static let pill = ScriptPropSpec("pill","药丸",.pill,V2(1.46,0.12))
    static let heart = ScriptPropSpec("heart","爱心",.heart,V2(1.46,0.12))
    static let catalog: [ScriptPropSpec] = [
        cup,pill,heart,.init("bowl","食碗",.bowl,V2(1.46,-0.80),bob:0),
        .init("water","水碗",.water,V2(1.55,-0.78),bob:0),
        .init("fish","小鱼干",.fish,V2(1.56,-0.23),bob:0.13),
        .init("yarn","毛线球",.yarn,V2(1.66,-0.77),bob:0.04),
        .init("box","纸箱",.box,V2(1.60,-0.68),bob:0,scale:0.66),
        .init("butterfly","蝴蝶",.butterfly,V2(1.51,0.51),bob:0.20),
        .init("bird","小鸟",.bird,V2(1.65,0.45),bob:0.13)
    ]
    static let byKey = Dictionary(uniqueKeysWithValues:catalog.map { ($0.key,$0) })
}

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
    static let poses = ScriptPoseSpec.catalog.map(\.key)
    static let props = ScriptPropSpec.catalog.map(\.key)

    // 2.6 允许非空的纯空白台词。只在恢复本机提醒时按原时长静默等待。
    static func isLegacyPause(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 240 && text.allSatisfy(\.isWhitespace)
    }

    var valid: Bool {
        guard duration.isFinite, duration > 0 else { return false }
        switch self {
        case let .move(side): return Self.sides.contains(side)
        case let .pose(kind,_): return ScriptPoseSpec.byKey[kind] != nil
        case let .prop(kind,_): return ScriptPropSpec.byKey[kind] != nil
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

    // 用能无损还原每个 Float 的十进制刻度求和。编辑器默认按十分之一秒，
    // 导入的细分时长不能直接取整或给 30 秒上限加容差。
    static func totalDuration(_ steps: [ScriptStep]) -> Double {
        let units = 1_000_000_000.0
        var total = 0.0
        for step in steps {
            let seconds = Double(step.duration)
            var scale = 10.0
            while scale <= units && Float((seconds*scale).rounded()/scale) != step.duration {
                scale *= 10
            }
            total += scale <= units ? (seconds*scale).rounded()*(units/scale) : seconds*units
        }
        return total/units
    }

    init(steps: [ScriptStep]) throws {
        guard (1...16).contains(steps.count), Self.totalDuration(steps) <= 30 else { throw Invalid.length }
        guard steps.allSatisfy(\.valid) else { throw Invalid.step }
        self.steps = steps
    }

    static let restoringReminder = CodingUserInfoKey(rawValue:"mikan.restoringReminder")!
    private enum CodingKeys: CodingKey { case steps }
    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy:CodingKeys.self)
        var steps = try data.decode([ScriptStep].self,forKey:.steps)
        if decoder.userInfo[Self.restoringReminder] as? Bool == true {
            for i in steps.indices {
                if case let .say(text,duration) = steps[i], ScriptStep.isLegacyPause(text) {
                    steps[i] = .wait(seconds:duration)
                }
            }
        }
        try self.init(steps:steps)
    }
}

struct ActionScriptRunner {
    private var steps: ArraySlice<ScriptStep> = []
    private(set) var elapsed: Float = 0
    var current: ScriptStep? { steps.first }
    private(set) var previousElapsed: Float = -1

    // 过短的积木平分入场和收势，不改变用户指定的总时长。
    var weight: Float {
        guard let step = current else { return 0 }
        let half = step.duration * 0.5
        return smooth(0,min(0.22,half),elapsed) * smooth(0,min(0.24,half),step.duration-elapsed)
    }

    // 以实际跨过的节拍为准，换步时即使带有上一帧的余时也只发声一次。
    func crossed(_ offset: Float, period: Float) -> Bool {
        let mark = floor(elapsed / period)*period + offset
        return previousElapsed < mark && elapsed >= mark
    }

    mutating func play(_ script: ActionScript) {
        previousElapsed = -1
        steps = script.steps[...]
        elapsed = 0
    }

    mutating func advance(_ dt: Float) {
        previousElapsed = elapsed
        elapsed += dt
        while let step = current, elapsed >= step.duration {
            elapsed -= step.duration
            steps.removeFirst()
            previousElapsed = -1
        }
    }

    mutating func cancel() {
        self = ActionScriptRunner()
    }
}
