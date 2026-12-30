import Foundation

// 一套动作，两套场地。需要走位、刘海裁切或独立道具时，顶部沿用自己的场景。
extension TopScenario {
    static let daily: [TopScenario] = [.notchPeek,.topEat,.drink,.litter,.topSleep,.topStretch,.topWash,
                                       .loaf,.nuzzle,.caress,.knead,.shake,.scratch,.blep,.sneeze,.sploot,.yawn]
    static let playful: [TopScenario] = [.butterfly,.fish,.boxHide,.bird,.yarn,.topHunt,.topPuff,
                                         .belly,.beg,.pray,.chase,.tail,.hiss,.tapIcon,.topRoam,.startle,.birdWatch,.flutter]
    static let groups = [(title:"陪伴与起居",scenes:daily),(title:"玩具与惊喜",scenes:playful)]
    static let activities = daily + playful
    static let desktopOnlyPastimes: Set<Pastime> = [
        .aside, .nap,       // 跟随指针的让路与桌面入睡过渡
        .keyboard,          // 需要键盘与插入点
        .perch, .lounge,    // 需要真实窗沿及垂爪空间
        .birdHunt           // 需要纵向腾空的潜行扑鸟路线
    ]
    static let games: [TopScenario] = [.butterfly,.fish,.bird,.yarn,.boxHide,.tapIcon,.chase,.tail]

    var pastime: Pastime? {
        switch self {
        case .notchPeek: return .edge
        case .topRoam: return .wander
        case .topEat: return .meal
        case .litter: return .litter
        case .topWash: return .wash
        case .topHunt: return .hunt
        case .topPuff: return .puff
        case .boxHide: return .box
        case .fish: return .fish
        case .yarn: return .yarn
        case .drink: return .drink
        default: return sharedPose
        }
    }

    // 无需单独道具或寻路的动作，直接复用桌面的骨骼曲线和时长。
    var sharedPose: Pastime? {
        switch self {
        case .loaf: return .loaf
        case .nuzzle: return .nuzzle
        case .caress: return .caress
        case .knead: return .knead
        case .belly: return .belly
        case .beg: return .beg
        case .pray: return .pray
        case .shake: return .shake
        case .scratch: return .scratch
        case .blep: return .blep
        case .sneeze: return .sneeze
        case .hiss: return .hiss
        case .tail: return .tail
        case .chase: return .chase
        case .sploot: return .sploot
        case .startle: return .tailTuck
        case .yawn: return .yawn
        case .birdWatch: return .birdWatch
        case .flutter: return .flutter
        default: return nil
        }
    }

    var desktopDemo: Demo? {
        guard let pastime else { return nil }
        return Demo.activities.first { $0.pastime == pastime }
    }

    var name: String {
        switch self {
        case .notchPeek: return "刘海偷看"
        case .topSleep: return "打盹"
        case .topStretch: return "伸懒腰"
        case .bird: return "追鸟"
        case .birdWatch: return "观鸟"
        case .butterfly: return "追蝴蝶"
        case .tapIcon: return "拍爪印图标"
        case .topPuff: return "炸毛喊老吴"
        case .fish: return "小鱼干"
        case .boxHide: return "钻纸箱"
        case .vaultJump: return "跨刘海"
        case .notchTunnel: return "穿刘海"
        case .notchHide: return "藏起来"
        case .dodgeOpposite: return "换边"
        default: return pastime?.name ?? String(describing:self)
        }
    }

    // 以投影后的模型单位为准，给伸爪、蹬腿和腾空留出描边空间。
    var fit: (floor: Float, height: Float) {
        switch self {
        case .notchPeek: return (1.32,3.02)
        case .topStretch: return (1.68,3.42)
        case .topPuff: return (1.51,4.18)
        case .beg,.pray: return (1.55,3.78)
        case .belly: return (2.20,4.00)
        case .chase: return (1.78,4.24)
        case .tail: return (1.85,3.72)
        case .loaf: return (1.95,3.62)
        case .nuzzle,.hiss: return (1.76,3.36)
        case .caress,.knead,.shake,.scratch,.blep,.sneeze: return (1.60,3.44)
        case .drink: return (1.60,3.25)
        case .sploot: return (2.10,3.92)
        case .startle: return (1.85,3.72)
        case .birdWatch,.flutter,.yawn: return (1.72,3.72)
        default: return (1.51,3.02)
        }
    }
}

extension Pastime {
    var topScene: TopScenario? { TopScenario.activities.first { $0.pastime == self } }
}
