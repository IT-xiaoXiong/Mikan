import Foundation

extension Checks {
    static func testSharedActions() {
        // 行顺序为开放区域位图（自由、边缘、托盘），列为四个活动档位。
        let counts = [[0,0,0,0],[29,13,17,1],[3,2,1,0],[30,14,17,1],
                      [28,16,12,0],[34,17,18,1],[29,17,12,0],[35,18,18,1]]
        for mask in 0..<8 {
            var top = TopPlayOptions(freeRoam:mask & 1 != 0,notchZone:mask & 2 != 0,trayZone:mask & 4 != 0)
            for filter in TopActivityFilter.allCases {
                top.activityFilter = filter
                expect(top.activityFilter == filter && top.dailyLife == [true,true,false,false][filter.rawValue] &&
                       top.chaseAndToys == [true,false,true,false][filter.rawValue] &&
                       top.activityCount == counts[mask][filter.rawValue],"区域 \(mask) 与档位 \(filter) 场景计数")
            }
        }
        expect(TopPlayOptions(freeRoam:false,trayZone:false,dailyLife:false).activityHint.contains("仅能炸毛") &&
               TopPlayOptions(freeRoam:false,dailyLife:false,chaseAndToys:false).activityHint.contains("原地坐着"),
               "边缘单场景与原地坐着提示")
        let scenes = TopScenario.activities
        let shared = scenes.compactMap(\.pastime)
        let previews = Set(Demo.activities.compactMap(\.pastime))
        let desktopOnly: Set<Pastime> = [.perch,.keyboard,.birdHunt,.lounge]
        expect(scenes.count == 35 && Set(scenes).count == 35 && shared.count == 30 &&
               Set(shared) == previews.subtracting(desktopOnly).union([.wander]),
               "动作库保留桌面跟打与窗沿，29 个预览和散步可在栏上播放")
        expect(Set(scenes.compactMap(\.desktopDemo)) == Set(Demo.activities).subtracting([.perch,.keyboard,.birdHunt,.lounge]) &&
               Set(Pastime.toys) == Set(shared).union(desktopOnly.subtracting([.keyboard])),"两个预览菜单和逗一逗使用相同的动作映射")
        expect(shared.allSatisfy { $0.topScene?.pastime == $0 } && TopScenario.topPuff.rawValue == 18 &&
               TopScenario.drink.rawValue == 33,"两端共享动作一一对应，旧场景编号不变")

        func checkShuffle<Item: Hashable>(_ items: [Item], startingWith first: Item) -> Bool {
            var shuffle = PreviewShuffle<Item>()
            var order = [first]
            while order.count < 2*items.count {
                let next = shuffle.next(after:order.last!,in:items)
                if next == order.last { return false }
                order.append(next)
            }
            return Set(order.prefix(items.count)) == Set(items) && Set(order.suffix(items.count)) == Set(items)
        }
        expect(checkShuffle(scenes,startingWith:.notchPeek) && checkShuffle(Demo.activities,startingWith:.keyboard),
               "换一个分别轮完顶部和小心思预览，换轮时也不连续重复")
        var peek = PreviewCycle(topPreview:.notchPeek)
        for frame in 0...600 {
            _ = peek.sample(Float(frame)/60)
            precondition(peek.motion.topStage.scene == .notchPeek)
        }
        expect(peek.lastSample < TopStage.peekDuration,"缩短偷看后固定预览仍循环播放原动作")

        let display = V4(0,0,1512,982), mouse = V2(220,380)
        let bar = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                             leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        let lower = PerchZones.taskbar(width:1512,height:982,edge:1,thickness:48)!
        var options = Options()
        for zone in [bar,lower] {
            for scope in [ActivityScope.topOnly,.both] {
                options.top.scope = scope
                for action in shared {
                    var pet=Motion(companionSeed:51)
                    pet.triggerTop(.topRoam)
                    pet.step(1/60,mouse:mouse,bounds:display,options:options,perch:zone)
                    pet.play(action)
                    pet.step(1/60,mouse:mouse,bounds:display,options:options,perch:zone)
                    precondition(pet.onTop && pet.pastime == nil && pet.topStage.scenario == action.topScene)
                }
                expect(true,"\(scope) 在\(zone.taskbar ? "任务栏" : "顶部")原地响应全部共享点名")
            }
        }
        for hz in [30,60,120] {
            var route = Motion(companionSeed:44)
            options.top.scope = .topOnly
            route.place(at:V2(1180,400),options)
            route.triggerTop(.chase)
            var landing: Float?
            var moving = false
            for frame in 0..<(hz*2) {
                route.step(1/Float(hz),mouse:mouse,bounds:display,options:options,perch:bar)
                if abs(route.velocity.x) > 5 && route.pose.activity.performance.leap > 0.5 { moving = true }
                if frame >= hz*3/2 {
                    if let landing { precondition(abs(route.center.x-landing) < 0.01) }
                    else { landing = route.center.x }
                }
            }
            expect(moving && landing != nil,"\(hz) Hz 追扑从固定起点起跳，落地后不回弹")
        }
        options.top.scope = .topOnly
        var pinned = Motion(companionSeed:11)
        pinned.triggerTop(.topRoam)
        pinned.step(1/60,mouse:mouse,bounds:display,options:options,perch:bar)
        options.top.chaseAndToys = false
        for action in [Pastime.keyboard,.perch,.belly,.chase] {
            pinned.play(action)
            pinned.key(caret:V2(50,50),glyph:18)
            pinned.step(1/60,mouse:mouse,bounds:display,options:options,perch:bar)
            precondition(pinned.onTop && pinned.topStage.scenario != .belly && pinned.topStage.scenario != .chase &&
                         !pinned.wantsKeys && pinned.pose.activity.keyboard.bubbles.isEmpty)
        }
        expect(true,"关闭玩耍或点名桌面专属动作时不下楼，顶部只处理匿名节拍")

        for scene in scenes {
            var preview = PreviewCycle(topPreview:scene)
            var performed = false
            var sounds = Set<Int32>()
            for frame in 0...150 {
                let p = preview.sample(Float(frame)/60)
                if let cue = preview.motion.cue { sounds.insert(cue.rawValue); preview.motion.cue = nil }
                let act = p.activity.performance
                precondition(p.renderSize > 0 && p.activity.keyboard.reveal == 0)
                switch scene {
                case .caress: performed = performed || act.pet > 0.8
                case .knead: performed = performed || max(act.paws.x,act.paws.y) > 0.8
                case .loaf: performed = performed || p.activity.loaf > 0.8
                case .nuzzle: performed = performed || p.activity.rub > 0.8
                case .belly: performed = performed || act.rollHip > 0.9
                case .beg: performed = performed || act.beg > 0.8
                case .pray: performed = performed || act.bow > 0.8
                case .shake: performed = performed || abs(act.shiver) > 0.8
                case .scratch: performed = performed || abs(act.itch) > 0.8
                case .blep: performed = performed || act.tongue > 0.8
                case .sneeze: performed = performed || act.sneeze > 0.8
                case .hiss: performed = performed || act.hiss > 0.8
                case .tail: performed = performed || (act.spin > 0.8 && abs(p.yaw) > 3)
                case .chase: performed = performed || (act.leap > 0.8 && abs(preview.motion.velocity.x)>1)
                case .sploot: performed = performed || act.repose.sploot > 0.9
                case .startle: performed = performed || act.repose.tuck > 0.9
                case .yawn: performed = performed || act.yawnGap > 0.9
                case .birdWatch: performed = performed || (act.focused > 0.8 && preview.motion.worldActor?.kind == .bird)
                case .flutter: performed = performed || (act.focused > 0.8 && preview.motion.worldActor?.kind == .butterfly)
                case .drink: performed = performed || (act.tongue > 0.8 && preview.motion.worldActor?.kind == .water)
                default: performed = performed || preview.motion.topStage.scenario == scene
                }
            }
            if scene == .caress || scene == .knead { precondition(sounds.contains(Cue.purr.rawValue)) }
            if scene == .hiss { precondition(sounds.contains(Cue.hiss.rawValue)) }
            if scene == .chase { precondition(sounds.contains(Cue.hop.rawValue)) }
            expect(performed,"顶部预览真实播放 \(scene.name)")
        }
    }
}
