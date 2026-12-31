import Foundation

// 顺序就是菜单及带权抽签的顺序。途中动作没有菜单分组，不参加抽签。
struct TopActionSpec {
    enum Group: String, CaseIterable { case daily = "陪伴与起居", playful = "玩具与惊喜" }
    enum Category { case daily, playful, roam }
    enum ZoneRequirement { case any, free, edge, tray, freeOrTray, freeAndEdge, internalOnly }
    enum Duration {
        case fixed(Float), rest(Float), peek, arrival
        var base: Float { seconds(peek:TopStage.peekDuration,restScale:1) }
        func seconds(peek: Float, restScale: Float) -> Float {
            switch self {
            case let .fixed(seconds): return seconds
            case let .rest(seconds): return seconds*restScale
            case .peek: return peek
            case .arrival: return .infinity
            }
        }
    }

    let scene: TopScenario
    let pastime: Pastime?
    let usesSharedPose: Bool
    let name: String
    let taskbarName: String
    let group: Group?
    let category: Category
    let zones: ZoneRequirement
    let fit: (floor: Float, height: Float)
    let headroom: (small: Float, large: Float)
    let duration: Duration
    let previewPeriod: Float
    // 历史游戏顺序与菜单顺序不同。
    let gameOrder: Int?
    var isGame: Bool { gameOrder != nil }

    private init(_ scene: TopScenario, _ group: Group?, _ zones: ZoneRequirement,
                 _ pastime: Pastime? = nil, name: String? = nil, taskbar: String? = nil,
                 shared: Bool = false, category: Category? = nil,
                 fit: (Float,Float) = (1.51,3.02), room: (Float,Float) = (1.54,2.31),
                 duration: Duration = .fixed(12), preview: Float? = nil, game: Int? = nil) {
        self.scene = scene
        self.group = group
        self.zones = zones
        self.pastime = pastime
        self.name = name ?? pastime!.name
        taskbarName = taskbar ?? self.name
        usesSharedPose = shared
        self.category = category ?? (group == .daily ? .daily : .playful)
        self.fit = fit
        headroom = room
        self.duration = shared ? .fixed(pastime!.duration) : duration
        previewPeriod = preview ?? self.duration.base
        gameOrder = game
    }

    static let catalog: [TopActionSpec] = [
        .init(.notchPeek,.daily,.edge,.edge,name:"刘海偷看",taskbar:"边缘偷看",fit:(1.32,3.02),room:(1.54,1.75),duration:.peek),
        .init(.topEat,.daily,.tray,.meal,duration:.arrival,preview:10.12),
        .init(.drink,.daily,.tray,.drink,fit:(1.60,3.25),room:(1.86,2.4),duration:.arrival,preview:9.8),
        .init(.litter,.daily,.tray,.litter,duration:.arrival),
        .init(.topSleep,.daily,.tray,name:"打盹",duration:.rest(12),preview:10),
        .init(.topStretch,.daily,.any,name:"伸懒腰",fit:(1.68,3.42),room:(1.75,2.4),duration:.rest(2.2)),
        .init(.topWash,.daily,.freeOrTray,.wash,duration:.fixed(4.8)),
        .init(.loaf,.daily,.freeOrTray,.loaf,shared:true,fit:(1.95,3.62),room:(1.86,2.4)),
        .init(.nuzzle,.daily,.freeOrTray,.nuzzle,shared:true,fit:(1.76,3.36),room:(1.86,2.4)),
        .init(.caress,.daily,.freeOrTray,.caress,shared:true,fit:(1.60,3.44),room:(1.86,2.4)),
        .init(.knead,.daily,.freeOrTray,.knead,shared:true,fit:(1.60,3.44),room:(1.86,2.4)),
        .init(.shake,.daily,.freeOrTray,.shake,shared:true,fit:(1.60,3.44),room:(1.86,2.4)),
        .init(.scratch,.daily,.freeOrTray,.scratch,shared:true,fit:(1.60,3.44),room:(1.86,2.4)),
        .init(.blep,.daily,.freeOrTray,.blep,shared:true,fit:(1.60,3.44),room:(1.86,2.4)),
        .init(.sneeze,.daily,.freeOrTray,.sneeze,shared:true,fit:(1.60,3.44),room:(1.86,2.4)),
        .init(.sploot,.daily,.freeOrTray,.sploot,shared:true,fit:(2.10,3.92),room:(2,2.4)),
        .init(.yawn,.daily,.freeOrTray,.yawn,shared:true,fit:(1.72,3.72),room:(2,2.4)),

        .init(.butterfly,.playful,.free,name:"追蝴蝶",duration:.arrival,preview:5.1,game:0),
        .init(.fish,.playful,.freeOrTray,.fish,name:"小鱼干",duration:.fixed(4.25),preview:4.24,game:1),
        .init(.boxHide,.playful,.freeOrTray,.box,name:"钻纸箱",duration:.fixed(4.15),preview:4.16,game:4),
        .init(.bird,.playful,.free,name:"追鸟",duration:.arrival,preview:3.75,game:2),
        .init(.yarn,.playful,.free,.yarn,duration:.fixed(9),game:3),
        .init(.topHunt,.playful,.freeOrTray,.hunt,duration:.fixed(3.6)),
        .init(.topPuff,.playful,.any,.puff,name:"炸毛喊老吴",fit:(1.51,4.18),room:(2.64,2.64),duration:.fixed(4.4)),
        .init(.belly,.playful,.freeOrTray,.belly,shared:true,fit:(2.20,4),room:(1.86,2.4)),
        .init(.beg,.playful,.freeOrTray,.beg,shared:true,fit:(1.55,3.78),room:(2.46,2.96)),
        .init(.pray,.playful,.freeOrTray,.pray,shared:true,fit:(1.55,3.78),room:(2.46,2.96)),
        .init(.chase,.playful,.free,.chase,shared:true,fit:(1.78,4.24),room:(2.46,2.96),game:6),
        .init(.tail,.playful,.free,.tail,shared:true,fit:(1.85,3.72),room:(1.86,2.4),game:7),
        .init(.hiss,.playful,.freeOrTray,.hiss,shared:true,fit:(1.76,3.36),room:(1.86,2.4)),
        .init(.tapIcon,.playful,.tray,name:"拍爪印图标",taskbar:"拍托盘图标",duration:.arrival,preview:3.4,game:5),
        .init(.topRoam,.playful,.free,.wander,category:.roam,duration:.fixed(10)),
        .init(.startle,.playful,.freeOrTray,.tailTuck,shared:true,fit:(1.85,3.72),room:(2,2.4)),
        .init(.birdWatch,.playful,.freeOrTray,.birdWatch,name:"观鸟",shared:true,fit:(1.72,3.72),room:(2,2.4)),
        .init(.flutter,.playful,.freeOrTray,.flutter,shared:true,fit:(1.72,3.72),room:(2,2.4)),

        .init(.vaultJump,nil,.freeAndEdge,name:"跨刘海",category:.roam,preview:1.6),
        .init(.notchTunnel,nil,.freeAndEdge,name:"穿刘海",category:.roam,preview:10),
        .init(.notchHide,nil,.internalOnly,name:"藏起来",category:.roam,preview:10),
        .init(.dodgeOpposite,nil,.internalOnly,name:"换边",category:.roam,preview:10)
    ]

    static let byID = catalog.sorted { $0.scene.rawValue < $1.scene.rawValue }
}

extension TopScenario {
    var spec: TopActionSpec { TopActionSpec.byID[rawValue] }
    static let activities = TopActionSpec.catalog.filter { $0.group != nil }.map(\.scene)
    static let groups = TopActionSpec.Group.allCases.map { group in
        (title:group.rawValue,scenes:activities.filter { $0.spec.group == group })
    }
    static let daily = groups[0].scenes
    static let playful = groups[1].scenes
    static let games = activities.filter { $0.spec.isGame }.sorted { $0.spec.gameOrder! < $1.spec.gameOrder! }

    static let desktopOnlyPastimes: Set<Pastime> = [
        .aside, .nap,       // 跟随指针的让路与桌面入睡过渡
        .keyboard,          // 需要键盘与插入点
        .perch, .lounge,    // 需要真实窗沿及垂爪空间
        .birdHunt           // 需要纵向腾空的潜行扑鸟路线
    ]

    var pastime: Pastime? { spec.pastime }
    var sharedPose: Pastime? { spec.usesSharedPose ? spec.pastime : nil }
    var name: String { spec.name }
    var fit: (floor: Float, height: Float) { spec.fit }
    var desktopDemo: Demo? {
        guard let pastime else { return nil }
        return Demo.activities.first { $0.pastime == pastime }
    }
}

extension TopPlayOptions {
    func allows(_ scene: TopScenario) -> Bool {
        let spec = scene.spec
        if spec.category == .daily && !dailyLife || spec.category == .playful && !chaseAndToys { return false }
        switch spec.zones {
        case .any: return hasZone
        case .free: return freeRoam
        case .edge: return notchZone
        case .tray: return trayZone
        case .freeOrTray: return freeRoam || trayZone
        case .freeAndEdge: return freeRoam && notchZone
        case .internalOnly: return false
        }
    }
}

extension Pastime {
    var topScene: TopScenario? { TopScenario.activities.first { $0.pastime == self } }
}
