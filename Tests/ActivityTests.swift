import Foundation
import simd

extension Checks {
    static func testTopStage() {
        let bounds = V4(0,0,1512,982)
        let bar = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                             leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        let plain = PerchZones(barMinY:957,barMaxY:982,barHeight:25,notch:nil,
                               leftZone:V4(0,957,983,982),trayZone:V4(983,957,1512,982))
        let work = V2(220,380), left = V2(220,928), right = V2(1240,975)
        var o = Options()
        o.top.scope = .topOnly
        var pet = Motion()
        func advance(_ count: Int, _ mouse: V2, _ z: PerchZones) {
            for _ in 0..<count { pet.step(1/60,mouse:mouse,bounds:bounds,options:o,perch:z) }
        }
        pet.triggerTop(.notchPeek)
        advance(90,work,bar)
        expect(pet.pose.peekSide == -1 && pet.pose.peekTilt > 0.3 && pet.pose.look < 0 &&
               abs(pet.pose.notchClip.x - 0.08) < 0.001 && pet.fps == 30,"从左侧歪头扒边，中心贴住刘海边缘")
        advance(2,V2(1250,400),bar)
        expect(pet.pose.look > 0 && pet.pose.peekSide == -1,"眼神跟随工作区光标，不换边")
        advance(7,left,bar)
        expect(pet.topStage.peekSwitching && pet.topStage.peekExtend == 0,"感应带边界立即缩回")
        advance(31,left,bar)
        expect(pet.pose.peekSide == 1 && pet.topStage.peekExtend == 1,"偷看等 0.15 秒后换到右侧")
        advance(3,right,bar)
        expect(pet.topStage.scenario == .notchHide && pet.pose.opacity == 0,"连追两次藏进刘海")
        advance(53,work,bar)
        expect(pet.topStage.scenario == .notchHide,"离开不足 0.9 秒仍隐藏")
        advance(20,work,bar)
        expect(pet.topStage.scenario == .notchPeek && pet.pose.opacity == 1,"离开 0.9 秒后恢复探头")

        for scenario: TopScenario in [.topRoam,.topEat] {
            pet = Motion()
            pet.triggerTop(scenario)
            advance(12,work,bar)
            advance(1,left,bar)
            expect(pet.topStage.scenario == .dodgeOpposite && pet.fps == 60,"左侧\(scenario)立即跳飞")
            advance(25,left,bar)
            let landed = pet.center
            expect(landed.x > bar.midX && pet.worldActor == nil,"避让落地并收起物件")
            advance(180,left,bar)
            expect(pet.center == landed && pet.topStage.scenario == .topRoam,"光标停留时不走回原侧")
        }
        pet.triggerTop(.topSleep)
        advance(100,work,bar)
        expect(pet.pose.sleep == 1 && pet.center.x > 1450 && pet.fps == 12,"右侧角落蜷睡并降频")
        advance(38,right,bar)
        expect(pet.center.x < 60 && pet.pose.sleep == 1,"避让后换到左侧角落继续睡")
        advance(10,left,bar)
        expect(pet.pose.sleep == 1,"落地保护期间不重复追赶")

        pet = Motion()
        pet.triggerTop(.topEat)
        var remaining: Float = 1
        var jumped = false, licked = false, ran = false, munches = 0
        var drained = true
        for _ in 0..<600 {
            advance(1,work,bar)
            if let bowl = pet.worldActor, bowl.kind == .bowl {
                drained = drained && bowl.position.x > bar.trayZone.x &&
                          bowl.progress <= remaining && bowl.progress >= 0
                remaining = bowl.progress
            }
            ran = ran || pet.pose.run > 0
            jumped = jumped || pet.topStage.scenario == .vaultJump
            licked = licked || pet.pose.activity.lick > 0.5
            if pet.cue == .munch { munches += 1; pet.cue = nil }
            if pet.topStage.scene != .topEat { break }
        }
        expect(ran && jumped && licked && munches == 6 && drained && remaining == 0 &&
               pet.worldActor?.kind != .bowl && pet.onTop && pet.topStage.scene != .topEat,
               "跨刘海干饭，六拍咀嚼、舔嘴、收碗后继续轮换")

        pet = Motion()
        pet.triggerTop(.notchPeek)
        advance(180,work,plain)
        expect(pet.center.x < bounds.z && bounds.z-pet.center.x < 8 && pet.pose.notchClip == .zero,"普通屏从右边缘探头")
        advance(50,right,plain)
        expect(pet.center.x > bounds.x && pet.center.x-bounds.x < 8 && pet.pose.peekSide == 1,"普通屏换到对面边缘")
        pet.triggerTop(.notchTunnel)
        advance(1,work,plain)
        expect(pet.topStage.scenario == .topRoam,"普通屏地道降级巡逻")
        o.top.sizeMode = .keepSize
        advance(1,work,bar)
        expect(pet.effectiveSize == o.size && pet.pose.renderSize == o.size,"保持桌面原尺寸")
        o.top.sizeMode = .custom
        for size: Float in [32,64,120,184] {
            o.top.customSize = size
            advance(1,work,bar)
            expect(pet.effectiveSize == size && pet.pose.renderSize == size && pet.topStage.effectiveSize(options:o,perch:bar) == size,
                   "自定义顶部体型实时生效 \(size) pt")
            var preview = PreviewCycle(options:o,topPreview:.notchPeek)
            let pose = preview.sample(0.4)
            expect(pose.renderSize == size && preview.motion.onTop,"乐园预览使用自定义体型 \(size) pt")
        }
        var tall = bar
        tall.barHeight = 38
        tall.barMinY = tall.barMaxY - 38
        o.top.sizeMode = .cozy
        advance(20,work,tall)
        expect(abs(pet.effectiveSize-62.7) < 0.01,"38 pt 刘海使用舒适大号")
        o.top.sizeMode = .fitNotch
        advance(20,work,tall)
        let fitted = pet.effectiveSize
        let v1 = floor(38 * canvasSpan / 4.2) / canvasSpan * 3.55
        expect((1.4...1.45).contains(fitted/v1),"贴合刘海的走跑体型放大 40% 至 45%")
        pet.triggerTop(.notchPeek)
        advance(120,work,tall)
        expect(abs(pet.effectiveSize/fitted-1.12) < 0.015,"偷看时进一步放大圆脸")
        o.top.sizeMode = .keepSize
        o.top.avoidance = .fade
        pet.triggerTop(.topSleep)
        advance(180,V2(1440,957),bar)
        expect(abs(pet.pose.opacity-0.18) < 0.001 && pet.pose.sleep == 1,"靠近原地淡出")
        o.top.avoidance = .none
        advance(60,V2(1440,957),bar)
        expect(pet.pose.opacity > 0.99 && pet.center.x > bar.midX,"关闭视觉避让")

        var hidden = plain
        hidden.menuBarHidden = true
        hidden.barHeight = 0
        hidden.barMinY = hidden.barMaxY
        advance(20,work,hidden)
        expect(pet.topStage.paused && pet.pose.opacity == 0,"仅顶部遇全屏淡出暂停")
        advance(36,work,bar)
        expect(!pet.topStage.paused && pet.pose.opacity > 0.99,"退出全屏恢复")
        o.top.scope = .both
        advance(2,work,hidden)
        expect(!pet.onTop && pet.pose.renderSize == 0 && pet.center.y < 600,"双模式遇全屏退回桌面")
        advance(2,work,bar)
        expect(pet.onTop,"退出全屏继续顶部场景")
        o.top = TopPlayOptions(freeRoam:false,notchZone:false,trayZone:false)
        pet.triggerTop(.topEat)
        advance(20,work,bar)
        expect(!pet.onTop && pet.worldActor == nil,"区域全关不再触发顶部活动")
        o.top.scope = .desktopOnly
        pet = Motion(companionSeed:11)
        var classic = Motion(companionSeed:11)
        pet.triggerTop(.notchPeek)
        for i in 0..<600 {
            let point = work + V2(sin(Float(i)*0.03)*200,0)
            advance(1,point,bar)
            classic.step(1/60,mouse:point,bounds:bounds,options:Options())
        }
        expect(pet.center == classic.center && pet.pose.yaw == classic.pose.yaw && !pet.onTop,
               "仅桌面保持原跟随轨迹")

        pet = Motion(companionSeed:11)
        o = Options()
        var visitFrames = 0
        for _ in 0..<(60*150) {
            advance(1,work,bar)
            if pet.onTop { visitFrames += 1 }
            else if visitFrames > 0 { break }
        }
        expect((44.95...46).contains(Float(visitFrames)/60) && !pet.onTop,"双模式空闲时自主上楼，约 45 秒后下楼")
        o.top.scope = .topOnly
        for hz in [30,60,120] {
            var kinds = Set<TopScenario>()
            for seed: UInt64 in [1,2] {
                pet = Motion(companionSeed:seed)
                pet.triggerTop(.topRoam)
                for _ in 0..<(hz * 10) {
                    pet.step(1/Float(hz),mouse:work,bounds:bounds,options:o,perch:bar)
                    precondition(pet.topStage.scene == .topRoam)
                    if let kind = pet.topStage.scenario { kinds.insert(kind) }
                }
                for _ in 0..<3 { pet.step(1/Float(hz),mouse:work,bounds:bounds,options:o,perch:bar) }
                precondition(pet.topStage.scene != .topRoam)
            }
            expect(kinds.contains(.vaultJump) && kinds.contains(.notchTunnel),"固定种子巡逻混用跳跃和地道 @\(hz)")
        }
        pet = Motion()
        o.top.hideInNotchOnChase = false
        pet.triggerTop(.notchPeek)
        advance(90,work,bar)
        advance(60,left,bar)
        advance(60,right,bar)
        expect(pet.pose.peekSide == -1 && pet.topStage.scenario == .notchPeek,"关闭连追隐藏仍正常换边")
        o.top.hideInFullscreen = false
        advance(60,work,hidden)
        expect(!pet.topStage.paused && pet.effectiveSize > 0 && pet.center.y < hidden.barMaxY,
               "全屏不暂停时沿屏幕顶边活动")
        o.top = TopPlayOptions(scope:.topOnly)
        pet.triggerTop(.topEat)
        advance(20,work,bar)
        let external = PerchZones(barMinY:675,barMaxY:700,barHeight:25,notch:nil,
                                  leftZone:V4(-1440,675,-504,700),trayZone:V4(-504,675,0,700),
                                  ownStatusIcon:V4(-32,675,0,700))
        pet.step(1/60,mouse:V2(-800,400),bounds:V4(-1440,-200,0,700),options:o,perch:external)
        expect(pet.center.x < 0 && pet.center.y > 675 && pet.center.y < 700 && pet.pose.notchClip == .zero &&
               (pet.worldActor?.position.x ?? 0) < -32,"跨屏重定位猫和碗，避开自身图标并清除旧刘海框")
        o.top = TopPlayOptions(scope:.topOnly,freeRoam:false,notchZone:false,trayZone:false)
        advance(20,work,bar)
        expect(pet.topStage.paused && pet.pose.opacity == 0 && pet.worldActor?.opacity == 0,
               "仅顶部关闭所有区域时猫和碗一起暂停")
        o.top = TopPlayOptions(scope:.topOnly,dailyLife:false,chaseAndToys:false)
        advance(120,work,bar)
        expect(pet.topStage.scenario == .topRoam && pet.worldActor == nil,"关闭生活起居和追逐玩耍后仅巡逻")

        // 直接量投影包围盒。去掉 SDF 搜索余量，再加回贴纸描边和画布取整。
        for coat in [Coat.apricot,.ginkgo] {
            o = Options(size:184,coatIndex:coat.rawValue)
            o.top.scope = .topOnly
            for side: Float in [-1,1] {
                pet = Motion()
                pet.triggerTop(.notchPeek)
                advance(90,V2(756 + side*440,400),bar)
                let rig = Rig(pet.pose,coat:coat)
                let data = rig.pack(o,pixels:128)
                let edge = side < 0 ? data[62].x : data[62].z
                let paw = rig.projectedToe(side < 0 ? 1 : 0)
                let skull = Rig.headerCount + Rig.capsuleCapacity * Rig.primitiveStride
                let earsVisible = (1..<15).allSatisfy { i in
                    let box = data[skull + i*4 + 3]
                    return side < 0 ? box.z - 0.425 < edge : box.x + 0.425 > edge
                }
                let shoulderHidden = (data[26].x-edge)*side + data[26].w < 0
                expect(earsVisible && abs((data[12].x-edge)*side-0.77) < 0.09 &&
                       (paw.x-edge)*side > 0.3 && shoulderHidden && (data[22].x-edge)*side < 0,
                       "\(coat) 侧边 \(side) 露出歪头、双耳与扒边爪，肩背藏在刘海后")
            }
            pet = Motion()
            pet.triggerTop(.topSleep)
            advance(280,work,bar)
            var desktopNap = pet.pose
            desktopNap.renderSize = 0
            expect(pet.pose.tailCurl == 0 && pet.pose.tailRise == 1 &&
                   pet.pose.sprawl == (coat.longHair ? 1 : 0) &&
                   Rig(pet.pose,coat:coat).tail == Rig(desktopNap,coat:coat).tail,
                   "\(coat) 顶部和桌面自然睡姿使用相同尾部关节")
            var fits = true
            for scene in TopScenario.activities + [.vaultJump,.notchTunnel] {
                pet = Motion()
                pet.triggerTop(scene)
                for i in 0..<400 {
                    let z = i < 360 ? bar : plain
                    pet.step(1/30,mouse:work,bounds:bounds,options:o,perch:z)
                    let data = Rig(pet.pose,coat:coat).pack(o,pixels:96)
                    let unit = (pet.effectiveSize / 3.55 * canvasSpan).rounded() / canvasSpan
                    for j in stride(from:Rig.headerCount+3,to:Rig.uniformCount,by:4) where data[j] != .zero {
                        let minY = pet.center.y + (data[j].y + 0.55 - 0.125)*unit
                        let maxY = pet.center.y + (data[j].w - 0.55 + 0.125)*unit
                        fits = fits && minY >= z.barMinY && maxY <= z.barMaxY
                    }
                }
            }
            expect(fits,"\(coat) 切换菜单栏高度时所有关节和描边均在走廊内")
        }
    }

    static func testTopRotation(perch z: PerchZones, mouse work: V2) {
        // 跨越和穿刘海是途中阶段，只按常驻场景统计出场顺序。
        for top in [TopPlayOptions(scope:.topOnly),TopPlayOptions(scope:.both),TopPlayOptions(scope:.topOnly,dailyLife:false)] {
            var options = Options()
            options.top = top
            if !top.dailyLife { options.activeCustomCat = CustomCatRecipe(personality:PersonalityPreset.zoomies.personality) }
            let allowed = Set(TopScenario.activities.filter(top.allows))
            var stage = TopStage(seed:44), pose = Pose(), cue: Cue?
            var order = [TopScenario](), openings = [TopScenario]()
            var visits = [Float](), visitFrames = 0
            for frame in 0..<(60*400) {
                let previous = stage.scene
                if top.scope == .both && previous != nil && frame % 10 == 0 { stage.onKeyBeat() }
                let active = stage.step(1/60,mouse:work,startX:work.x,options:options,perch:z,
                                        visit:top.scope == .both && previous == nil,pose:&pose,cue:&cue)
                if !active {
                    visits.append(Float(visitFrames)/60)
                    visitFrames = 0
                    continue
                }
                visitFrames += 1
                if let scene = stage.scene, scene != previous {
                    if previous == nil { openings.append(scene) }
                    order.append(scene)
                    if order.count == 2*allowed.count { break }
                }
            }
            let seeded: [Int]
            if top.scope == .both {
                seeded = [21,0,10,16,1,14,5,35,38,9,20,17,18,13,29,32,34,36,23,22,19,27,31,2,11,8,15,25,26,28,37,30,24,33,12,1,14,5,0,37,33,16,21,15,36,12,38,22,20,19,31,30,8,10,23,35,32,27,29,24,17,2,18,13,26,34,25,11,28,9]
            } else if top.dailyLife {
                seeded = [21,5,10,1,14,11,17,35,38,9,20,16,18,13,29,32,34,36,23,22,19,27,31,2,8,28,25,33,26,37,30,12,15,24,0,1,14,5,18,37,0,36,15,9,35,20,19,21,31,30,33,17,12,38,25,26,28,23,34,2,22,24,13,11,16,32,27,29,10,8]
            } else {
                seeded = [9,15,32,31,24,38,37,18,17,23,25,2,12,10,13,16,30,35,31,37,13,17,16,9,12,30,10,18,38,2,32,24,15,25,35,23]
            }
            expect(order.map(\.rawValue) == seeded,"固定种子 44 保留两轮实际播放顺序")
            expect(order.count == 2*allowed.count && Set(order.prefix(allowed.count)) == allowed &&
                   Set(order.suffix(allowed.count)) == allowed,
                   "\(top.scope) 连续两轮，每轮不重复演完全部 \(allowed.count) 个允许动作")
            if top.scope == .both {
                expect(visits.count >= 3 && visits.allSatisfy { (44.95...46).contains($0) } && Set(openings.prefix(3)).count == 3,
                       "双模式连续打字仍约 45 秒下楼，下次接着轮播，前三次开场各不相同")
            }
        }

        // 普通抽签也能抽到如厕或洗脸，合计应略高于直接衔接的 25%。
        var options = Options()
        options.top.scope = .topOnly
        var afterMeal = [TopScenario]()
        for seed: UInt64 in 1...120 {
            var stage = TopStage(seed:seed), pose = Pose(), cue: Cue?
            stage.trigger(.topEat)
            for _ in 0..<100 {
                _ = stage.step(0.1,mouse:work,startX:1400,options:options,perch:z,visit:false,pose:&pose,cue:&cue)
                if let scene = stage.scene, scene != .topEat { afterMeal.append(scene); break }
            }
        }
        let routines = afterMeal.filter { $0 == .litter || $0 == .topWash }.count
        expect(afterMeal.count == 120 && (24...48).contains(routines) && Set(afterMeal).count >= 20,
               "120 个固定种子饭后共 \(routines) 次如厕或洗脸，其余回到多种动作")
    }

    static func testTopActivities() {
        let bounds = V4(0,0,1512,982)
        let z = PerchZones(barMinY:944,barMaxY:982,barHeight:38,notch:V4(660,944,852,982),
                           leftZone:V4(0,944,660,982),trayZone:V4(852,944,1512,982),
                           ownStatusIcon:V4(1310,946,1336,980))
        var o = Options()
        o.top.scope = .topOnly
        let work = V2(280,320)
        let life = TopPlayOptions(chaseAndToys:false)
        let toys = TopPlayOptions(dailyLife:false)
        let tray = TopPlayOptions(freeRoam:false,notchZone:false)
        let lifeScenes: Set<TopScenario> = [.notchPeek,.topRoam,.topSleep,.topEat,.litter,.topWash,.topStretch,
            .drink,.loaf,.nuzzle,.caress,.knead,.shake,.scratch,.blep,.sneeze,.sploot,.yawn]
        let playScenes: Set<TopScenario> = [.topRoam,.bird,.yarn,.topHunt,.tapIcon,.butterfly,.fish,.boxHide,.topPuff,
            .belly,.beg,.pray,.chase,.tail,.hiss,.startle,.birdWatch,.flutter]
        let trayScenes: Set<TopScenario> = [.topSleep,.topEat,.litter,.topWash,.topHunt,.tapIcon,.topStretch,.fish,
            .boxHide,.topPuff,.drink,.loaf,.nuzzle,.caress,.knead,.shake,.scratch,.blep,.sneeze,.belly,.beg,.pray,.hiss,.sploot,.yawn,.startle,.birdWatch,.flutter]
        expect(Set(TopScenario.activities.filter(life.allows)) == lifeScenes &&
               Set(TopScenario.activities.filter(toys.allows)) == playScenes &&
               Set(TopScenario.activities.filter(tray.allows)) == trayScenes,
               "生活、玩耍和区域开关共同限制菜单与调度候选")
        testTopRotation(perch:z,mouse:work)
        for (demo,kind) in [(Demo.topEat,WorldActorKind.bowl),(.topLitter,.litter),(.topBird,.bird),(.topYarn,.yarn),
                            (.topButterfly,.butterfly),(.topFish,.fish),(.topBox,.box)] {
            var cycle = PreviewCycle(options:Options(),demo:demo)
            for i in 0...54 { _ = cycle.sample(Float(i)/60) }
            expect(cycle.motion.worldActor?.kind == kind && cycle.motion.worldActor?.reveal == 1,
                   "\(demo.name) 预览中显示对应道具")
        }
        for scene: TopScenario in [.litter,.bird,.yarn,.topWash,.topHunt,.tapIcon,
                                   .butterfly,.fish,.boxHide,.topPuff,.topStretch] {
            var pet = Motion()
            pet.triggerTop(scene)
            var sounds = [Cue]()
            var stages = Set<Float>()
            var departed = false, returned = false, jumped = false, rolled = false
            var washed = false, batted = false, happy = false, bounced = false
            var previous: WorldActor?
            var perched = 0, hiding = 0
            var grabbed = false, popped = false, puffed = false, stretched = false
            let extra = scene == .litter ? 60*12 : 0
            for frame in 0..<(900+extra) {
                if frame == 900 { precondition(pet.worldActor == nil && departed) }
                pet.step(1/60,mouse:work,bounds:bounds,options:o,perch:z)
                if pet.topStage.scenario != scene && pet.topStage.scenario != .vaultJump { break }
                if let cue = pet.cue { sounds.append(cue); pet.cue = nil }
                let p = pet.pose
                if p.boxDepth > 0.99 { hiding += 1 }
                popped = popped || (p.hop > 0.8 && p.mouthOpen > 0.5 && p.happy > 0.9)
                puffed = puffed || (p.activity.puff > 0.9 && p.activity.call > 0.7)
                stretched = stretched || p.stretch > 0.95
                jumped = jumped || pet.topStage.scenario == .vaultJump
                washed = washed || (p.activity.wipe > 0.8 && p.sit == 1)
                batted = batted || (p.activity.bat > 0.8 && p.activity.peek > 0.8)
                happy = happy || (p.happy == 1 && abs(pet.center.x-1323) < 30)
                rolled = rolled || (p.tuck > 0.9 && abs(p.roll) > 1)
                if let actor = pet.worldActor {
                    if actor.kind == .butterfly && actor.progress == 1 && p.look == 0 &&
                       p.attention == 1 && p.sit == 1 && simd_length(pet.velocity) < 0.01 { perched += 1 }
                    if actor.kind == .fish && actor.progress == 0 && p.activity.chew > 0.5 && p.happy == 1 {
                        grabbed = true
                    }
                    if actor.kind == .litter { stages.insert(actor.progress) }
                    if let prev = previous, actor.kind == .yarn && prev.velocity.x > 0 && actor.velocity.x < 0 {
                        bounced = bounced || (abs(actor.position.x-660) < actor.scale &&
                                              abs(actor.velocity.x/prev.velocity.x+0.84) < 0.02)
                    }
                    previous = actor
                } else if scene == .litter && p.run == 1 {
                    if pet.center.x < 90 { departed = true }
                    if departed && pet.center.x > 1400 { returned = true }
                }
            }
            expect(pet.topStage.scenario != scene && (previous == nil || pet.worldActor?.kind != previous?.kind),
                   "\(scene) 完成后交还调度并收起原道具")
            switch scene {
            case .litter:
                expect(stages.isSuperset(of:[0,0.3,0.6,0.9]) && sounds.filter { $0 == .scratch }.count >= 6 &&
                       returned,"刨砂、蹲下、埋砂后收盆并跨刘海往返")
            case .bird:
                expect(jumped && sounds == [.chirp,.chirp,.hop],"小鸟两次鸣叫，猫跨越刘海飞扑")
            case .yarn:
                expect(rolled && bounced && (3...4).contains(sounds.filter { $0 == .pat }.count),
                       "球撞刘海弹回，猫追拍并翻滚抱球")
            case .topWash: expect(washed,"顶部坐下抹脸")
            case .topHunt: expect(batted,"顶部坐定扑星")
            case .tapIcon: expect(happy && sounds == [.pat,.pat],"抵达自身爪印，拍两下后眯眼")
            case .butterfly: expect(perched >= 60 && jumped && sounds == [.pat],"蝴蝶停鼻尖一秒，起飞后跨刘海轻扑")
            case .fish: expect(grabbed && sounds == [.hop,.hop,.munch,.munch],"两跳扯下鱼干后开心嚼两下")
            case .boxHide: expect(hiding >= 84 && popped && sounds == [.hop],"藏在箱中至少 1.4 秒后弹出")
            case .topStretch: expect(stretched && sounds == [.wake],"原地伸展并播放一次唤醒声")
            case .topPuff: expect(puffed && sounds == [.yowl],"炸毛喊老吴并播放一次叫声")
            default: break
            }

            pet = Motion()
            pet.triggerTop(scene)
            for _ in 0..<20 { pet.step(1/60,mouse:work,bounds:bounds,options:o,perch:z) }
            let x = pet.worldActor?.position.x ?? pet.center.x
            for _ in 0..<12 { pet.step(1/60,mouse:V2(x,965),bounds:bounds,options:o,perch:z) }
            expect(pet.topStage.scenario == .dodgeOpposite && pet.worldActor == nil,
                   "\(scene) 鼠标靠近猫或道具，立即腾空并收起道具")
        }
        var plain = z
        plain.notch = nil
        plain.ownStatusIcon = nil
        plain.leftZone.z = 983
        plain.trayZone.x = 983
        for action: TopScenario in [.litter,.bird,.yarn,.tapIcon] {
            var pet = Motion()
            pet.triggerTop(action)
            var entered = false, finished = false, crossed = false
            let extra = action == .litter ? 30*12 : 0
            for frame in 0..<(450+extra) {
                if frame == 450 { precondition(entered && !crossed && pet.worldActor == nil) }
                pet.step(1/30,mouse:work,bounds:bounds,options:o,perch:plain)
                if pet.topStage.scenario == action { entered = true }
                if pet.topStage.scenario == .vaultJump || pet.topStage.scenario == .notchTunnel { crossed = true }
                if entered && pet.topStage.scenario != action { finished = true; break }
            }
            expect(entered && finished && !crossed,"无刘海且无自身图标时 \(action) 正常结束")
        }

        // 原尺寸追鸟时的纵身一扑会抬升尾根。检查最大体型下耳尖和尾尖都不出屏。
        o.size = 184
        o.energy = 1
        o.coatIndex = Coat.ginkgo.rawValue
        for mode: TopSizeMode in [.cozy,.keepSize] {
            o.top.sizeMode = mode
            var pet = Motion()
            pet.triggerTop(.bird)
            var jumped = false, inside = true
            for _ in 0..<300 {
                pet.step(1/60,mouse:work,bounds:bounds,options:o,perch:z)
                if pet.pose.hop <= 0 { continue }
                jumped = true
                let unit = (pet.effectiveSize/3.55*canvasSpan).rounded()/canvasSpan
                let data = Rig(pet.pose,coat:o.coat).pack(o,pixels:128)
                for j in stride(from:Rig.headerCount+3,to:Rig.uniformCount,by:4) where data[j] != .zero {
                    inside = inside && pet.center.y + (data[j].w-0.55+0.125)*unit <= z.barMaxY
                }
            }
            expect(jumped && inside,"\(mode) 大体型扑鸟时尾尖和耳尖都在屏内")
        }
    }

    static func testChoreography() {
        let bounds = V4(0,0,1512,982)
        let z = PerchZones(barMinY:950,barMaxY:982,barHeight:32,notch:V4(660,950,852,982),
                           leftZone:V4(0,950,660,982),trayZone:V4(852,950,1512,982))
        var o = Options()
        o.top.scope = .topOnly
        var pet = Motion()
        func advance(_ frames: Int, x: Float = 540) {
            for _ in 0..<frames {
                pet.step(1/60,mouse:V2(x,480),bounds:bounds,options:o,perch:z)
            }
        }
        pet.triggerTop(.notchPeek)
        advance(90)
        let start = pet.center
        pet.triggerTop(.topSleep)
        var continuous = true, awake = false, stretched = false, washed = false
        var previous = start
        for _ in 0..<1320 {
            advance(1)
            continuous = continuous && abs(pet.center.x-previous.x) < 42 && pet.pose.opacity == 1
            previous = pet.center
            if pet.cue == .wake {
                awake = pet.topStage.scenario == .topStretch && pet.center.x > 1400
                pet.cue = nil
            }
            if awake && pet.pose.stretch > 0.9 { stretched = true }
            if stretched && pet.pose.activity.wash > 0.9 { washed = true }
        }
        expect(continuous && pet.center.x != start.x,"从刘海走向右侧睡觉及醒来全程无瞬移、无换场淡出")
        expect(awake && stretched && washed,"自然睡醒先在原地伸懒腰，再洗脸")
        let drives = pet.topStage.drives
        expect(drives.energy > 0.78 && drives.fullness < 0.72 && (0...1).contains(drives.playfulness),
               "生物钟随休息、消耗和玩耍变化")

        pet = Motion()
        pet.triggerTop(.notchPeek)
        advance(90)
        for x: Float in [470,640,470,640,470] { advance(2,x:x) }
        var grabs = 0, happy = false
        for _ in 0..<100 {
            advance(1)
            if pet.cue == .pat { grabs += 1; pet.cue = nil }
            happy = happy || (pet.pose.teaserResponse > 0.7 && pet.pose.happy > 0.7)
        }
        expect(grabs == 2 && happy && pet.pose.peekSide == -1,"工作区快速折返三次，兴奋虚抓两次而不逃跑")
        for x: Float in [530,535,530,535,530,535] { advance(2,x:x) }
        advance(20)
        expect(pet.cue == nil && pet.pose.teaserResponse == 0,"轻微光标抖动不触发逗猫")

        pet.triggerTop(.topRoam)
        advance(6)
        for _ in 0..<8 { pet.key(caret:nil); advance(10) }
        expect(pet.topStage.scene == .topRoam && pet.pose.walk == 1,"连续打字不打断正在进行的巡逻")
        advance(120)
        pet.triggerTop(.loaf)
        advance(30)
        expect(pet.worldActor == nil,"巡逻时的停笔爱心不会延迟到下一个动作")
        for _ in 0..<8 { pet.key(caret:nil); advance(5) }
        expect(pet.topStage.scene == .loaf && pet.pose.typingCheer > 0.5,"揣手静坐时原地按节拍点头")
        advance(110)
        expect(pet.topStage.scene == .loaf && pet.worldActor?.kind == .heart,"静坐时停笔也能收到爱心")

        pet = Motion()
        pet.triggerTop(.notchPeek)
        advance(90)
        var nodded = false
        for _ in 0..<8 {
            pet.key(caret:V2(50,100),glyph:17,shifted:true)
            advance(5)
            nodded = nodded || pet.pose.typingCheer > 0.5
            advance(5)
        }
        expect(nodded && pet.topStage.scenario == .notchPeek && !pet.wantsKeys &&
               pet.pose.activity.keyboard.bubbles.isEmpty,"偷看时按节拍点头且不接收字母")
        advance(94)
        expect(pet.worldActor == nil,"停笔不足 1.8 秒不提前出爱心")
        advance(12)
        expect(pet.worldActor?.kind == .heart && (pet.worldActor?.reveal ?? 0) > 0,"停笔后爱心上浮")
        advance(90)
        expect(pet.worldActor == nil,"鼓励爱心自动收起")
        o.habits.typing = false
        for _ in 0..<8 { pet.key(caret:nil); advance(5) }
        advance(110)
        expect(pet.worldActor == nil && pet.pose.typingCheer == 0,"关闭打字后不响应顶部节拍")
        o.habits.typing = true
        pet = Motion()
        pet.triggerTop(.notchPeek)
        advance(90)
        for _ in 0..<48 { pet.key(caret:nil); advance(10) }
        expect(pet.topStage.scene == .notchPeek,"持续打字可以短暂延长偷看")
        for _ in 0..<42 { pet.key(caret:nil); advance(10) }
        expect(pet.topStage.scene != .notchPeek,"持续打字时偷看最多多陪约七秒")
        var returned = false
        for _ in 0..<78 {
            pet.key(caret:nil)
            advance(10)
            if pet.topStage.scene == .notchPeek { returned = true }
        }
        expect(!returned,"持续打字不会在同一轮反复抽回偷看")
        for hz in [30,60,120] {
            var route = Motion(companionSeed:8)
            var last: V2?
            var continuous = true
            for scene in TopScenario.activities {
                route.triggerTop(scene)
                for _ in 0..<(hz*6) {
                    route.step(1/Float(hz),mouse:V2(580,400),bounds:bounds,options:o,perch:z)
                    if let last {
                        let speed = abs(route.center.x-last.x)*Float(hz)
                        continuous = continuous && speed < 2200 && route.pose.opacity == 1
                    }
                    last = route.center
                }
            }
            expect(continuous,"\(hz) Hz 顺序触发全部场景，位置连续且不淡出")
        }
    }

    static func testActivities() throws {
        testTopStage()
        testSharedActions()
        testTopActivities()
        testChoreography()
        let origin = V2(550,440)
        let bounds = V4(0,0,1512,982)
        var o = Options()
        o.coatIndex = Coat.ginkgo.rawValue
        let dt: Float = 1/60
        let unit = o.unit
        func frame(_ motion: inout Motion, point: V2, options: Options, count: Int = 1) {
            for _ in 0..<count { motion.step(dt,mouse:point,bounds:bounds,options:options) }
        }
        var solo = Motion(companionSeed:11)
        frame(&solo,point:origin,options:o,count:180)
        solo.key(caret:nil)
        frame(&solo,point:origin,options:o,count:45)
        solo.key(caret:nil)
        frame(&solo,point:origin,options:o,count:60)
        expect(!solo.independent,"isolated shortcuts do not invite the cat")
        var fixed = o
        fixed.habits.independent = false
        let restore = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(fixed))
        expect(!restore.habits.independent && restore.coat == .ginkgo && !restore.habits.letters,
               "save classic mode without enabling letter input")
        for _ in 0..<60 { solo.key(caret:origin); frame(&solo,point:origin,options:fixed) }
        expect(!solo.independent && solo.pose.opacity == 1,"classic mode keeps following")

        // Tests below intentionally inject letter IDs through the opted-in path.
        o.habits.bubbles = .letters
        var seen = Set<Pastime>()
        var smallest: Float = 1, maxSpeed: Float = 0
        var hadBoard = false, emitted = false, sawNap = false, reverse = false
        for seed: UInt64 in [0,5,10,19,24,37,48,63,99,104,125] {
            var pet = Motion(companionSeed:seed)
            frame(&pet,point:origin,options:o,count:200)
            var first: Pastime?
            for i in 0..<690 {
                if i%12 == 0 { pet.key(caret:origin,glyph:13) }
                if pet.independent {
                    pet.scroll(12,enabled:true)
                    pet.button(0,down:true,at:origin)
                    pet.drag(to:origin + V2(200,20))
                    pet.button(0,down:false,at:origin)
                }
                // Reversals large enough to cause a stun during normal follow.
                let x: Float = (30...130).contains(i) ? (i%2==0 ? 134 : -119) : 0
                frame(&pet,point:origin+V2(x,0),options:o)
                if let activity = pet.pastime {
                    if first == nil { first = activity; seen.insert(activity) }
                    precondition(first == activity,"a typing burst must keep the same plan")
                }
                let p = pet.pose
                precondition(p.tuck == 0 && p.wheelPaw.weight == 0 && p.left == 0 && p.grip < 0.01 && p.dazed == 0 && p.roll == 0)
                smallest = min(smallest,p.opacity)
                maxSpeed = max(maxSpeed,simd_length(pet.velocity)/unit)
                reverse = reverse || p.backing > 0.8
                if p.activity.keyboard.reveal > 0.95 {
                    hadBoard = true
                    emitted = emitted || p.activity.keyboard.bubbles.contains { $0.glyph == 13 && $0.age > 0 }
                    precondition(p.sit > 0.85 && p.sleep == 0 && p.activity.keyboard.bubbles.count <= 5,"typing posture \(p.sit) \(p.sleep) \(p.activity.keyboard.bubbles.count)")
                }
                sawNap = sawNap || p.sleep > 0.95
            }
            precondition(abs(pet.center.y-origin.y)>unit*3.15 && abs(pet.center.x-origin.x)>unit*4.0)
            pet.hideLetters()
            precondition(pet.pose.activity.keyboard.bubbles.allSatisfy { $0.glyph == 0 })
            pet.recall()
            frame(&pet,point:origin,options:o,count:330)
            precondition(!pet.independent && pet.pose.tuck == 0 && pet.pose.wheelPaw.weight == 0 && pet.pose.left == 0)
            pet.scroll(16,enabled:true)
            var rolled=false, reached=false
            for _ in 0..<60 {
                frame(&pet,point:origin,options:o)
                rolled = rolled || pet.pose.tuck>0.8
                reached = reached || (pet.pose.wheelPaw.weight>0.8 && pet.pose.wheelPaw.direction == .up)
            }
            precondition(rolled != reached)
        }
        expect(seen == [.aside,.nap,.keyboard,.wander], "four distinct stable typing choices")
        expect(hadBoard && emitted && sawNap && reverse && smallest < 0.25 && maxSpeed < 4.1,
               "make space on foot, imitate keys, settle without rolling, and respond after recall")

        // An isolated beat must not consume the start of a later burst.
        var rolling = Companion(seed:11)
        rolling.invite(true)
        for t: Float in [0,1.1,1.34,1.55] {
            rolling.key(at:t,caret:origin)
            _ = rolling.guide(dt,now:t,mouse:origin,center:origin,yaw:0,bounds:bounds,
                              options:o,idle:1,safe:true,sleeping:false,waking:false)
            if t < 1.55 { precondition(!rolling.busy) }
        }
        expect(rolling.action == .keyboard,"detect three recent beats across a window boundary")

        for coat in Coat.allCases {
            var options = o
            options.coatIndex = coat.rawValue
            var pet = Motion(companionSeed:11)
            pet.invite(true)
            let far = V2(1410,790)
            frame(&pet,point:origin,options:options,count:210)
            let seat = pet.center
            func type(_ point: V2, for frames: Int) {
                for i in 0..<frames {
                    if i%12 == 0 { pet.key(caret:point,glyph:17) }
                    frame(&pet,point:origin,options:options)
                    precondition(simd_length(pet.velocity) < unit*4.1)
                }
            }
            type(far,for:200)
            expect(pet.wantsKeys && simd_distance(seat,pet.center)<1 && pet.pose.opacity > 0.99,
                   "\(coat) opens the keyboard in place when already clear")
            type(seat,for:18)
            precondition(pet.pose.opacity < 0.25)
            type(far,for:60)
            expect(pet.wantsKeys && pet.pose.opacity > 0.98 && simd_distance(seat,pet.center)<1,
                   "\(coat) yields briefly to a passing caret without getting up")
            type(seat,for:72)
            precondition(!pet.wantsKeys && pet.pose.activity.keyboard.reveal < 0.01)
            type(seat,for:390)
            let gap = abs(seat - pet.center) / unit
            expect(pet.wantsKeys && pet.pose.opacity > 0.99 && gap.x > 4.0 && gap.y > 3.15 &&
                   !pet.invited && pet.pose.activity.keyboard.bubbles.contains { $0.glyph == 17 },
                   "\(coat) moves aside on foot and resumes the same keyboard session")
        }

        // A stationary cat should not start an outing on every idle timer,
        // and gestures cannot take over when she starts one.
        var games = Set<Pastime>()
        for seed: UInt64 in 0..<192 {
            var cat = Companion(seed:seed)
            var actionCount = 0
            var first: Float = 0
            for i in 0..<2000 {
                let t = Float(i)*0.1
                let active = cat.busy
                _ = cat.guide(0.1,now:t,mouse:origin,center:origin+V2(1.03,1.70)*unit,
                              yaw:-0.67,bounds:bounds,options:o,idle:15,safe:true,sleeping:true,waking:false)
                if !active, let action = cat.action {
                    games.insert(action)
                    precondition(t>=48)
                    if actionCount>0 { precondition(t-first>=144) }
                    actionCount += 1
                    first = t
                }
            }
        }
        expect(games == [.nuzzle,.loaf,.hunt,.wander,.wash,.puff,.knead,.belly,.beg,.chase,.yarn,
                         .box,.edge,.shake,.scratch,.tail,.blep,.sneeze,.pray,.meal,.drink,.fish,.litter,.yawn,.birdWatch,.flutter,.birdHunt],
               "all autonomous activities without a window are reachable, including rare surprises")

        // Run a real idle outing with and without pointer noise. The route
        // and pose must agree until the cat decides to head back.
        var calm = Motion(companionSeed:0)
        let quietDt: Float = 1/30
        for _ in 0..<3200 {
            calm.step(quietDt,mouse:origin,bounds:bounds,options:o)
            if calm.independent { break }
        }
        expect(calm.independent,"a sleeping companion can choose an outing")
        var distracted = calm
        for i in 0..<65 {
            let pointer = origin + V2(i%2==0 ? 128 : -163,Float(i))
            distracted.scroll(-19,enabled:true)
            distracted.button(1,down:true,at:pointer)
            distracted.button(1,down:false,at:pointer)
            distracted.step(quietDt,mouse:pointer,bounds:bounds,options:o)
            calm.step(quietDt,mouse:origin,bounds:bounds,options:o)
            precondition(calm.independent && simd_distance(calm.center,distracted.center)<0.01)
            precondition(calm.pose.yaw == distracted.pose.yaw && distracted.pose.right == 0 &&
                         distracted.pose.roll == 0 && distracted.pose.wheelPaw.weight == 0 && distracted.pose.dazed == 0)
        }
        expect(true,"independent play follows its own path under pointer and wheel input")

        // After typing, a stationary pointer used to keep the cat on the
        // same spot indefinitely. Both rest paths should lead to later games.
        for afterTyping in [false,true] {
            var pet = Motion(companionSeed:37)
            if afterTyping { pet.invite(true) }
            var previous: Pastime?
            var sleeps = 0, sorties = 0
            var wasAsleep = false, rose = false, sniffed = false, resumed = false
            var followed = false, released = false
            var farthest: Float = 0, nextAllowed: Float = 0
            for i in 0..<7200 {
                let t = Float(i)*0.1
                if afterTyping && i >= 20 && i < 130 && i % 2 == 0 { pet.key(caret:origin,glyph:17) }
                pet.step(0.1,mouse:origin,bounds:bounds,options:o)
                if pet.wantsKeys { followed = true; released = !pet.invited }
                let nowAsleep = pet.pose.sleep > 0.95
                if !wasAsleep && nowAsleep { sleeps += 1 }
                wasAsleep = nowAsleep
                if let activity = pet.pastime, activity != previous && t > 15 {
                    precondition(t >= nextAllowed)
                    nextAllowed = t + 144
                    sorties += 1
                }
                previous = pet.pastime
                if pet.pastime == .wander {
                    if pet.pose.activity.sniff > 0.6 { sniffed = true }
                    if sniffed && pet.pose.walk > 0.8 { resumed = true }
                    farthest = max(farthest,simd_distance(pet.center,origin)/unit)
                }
                if pet.pose.stretch > 0.7 && pet.independent && t > 20 { rose = true }
            }
            if afterTyping { expect(followed && released,"a single invitation brings out the keyboard once") }
            expect(sorties >= 3 && sorties <= 5 && sleeps >= 3 && rose && sniffed && resumed && farthest > 6,
                   "repeated naps, stretching and two-leg walks over 12 minutes, after typing \(afterTyping)")
        }

        var saved = TinyKeyboard()
        saved.advance(dt,reveal:1)
        saved.tap(17) // Q
        saved.advance(0.046,reveal:1)
        expect(saved.lift.x>0.8 && saved.press.x==0 && saved.bubbles[0].packed.z==0,
               "raise a paw before a bubble appears")
        saved.advance(0.071,reveal:1)
        expect(saved.press.x>0.9 && saved.bubbles[0].packed.z>0,"emit a bubble on actual key contact")
        saved.advance(0.05,reveal:1)
        saved.tap(16) // P
        expect(saved.ages.y==0 && saved.bubbles.last!.side == -1,"Q then P switch paws from the cat’s perspective")
        saved.advance(2,reveal:1)
        expect(saved.bubbles.isEmpty,"remove expired glyphs")
        // Check the actual projected paw against an independent QWERTY grid.
        var caps = Set<V2>()
        for (row, letters) in ["QWERTYUIOP","ASDFGHJKL","ZXCVBNM"].enumerated() {
            for (column, byte) in letters.utf8.enumerated() {
                var board = TinyKeyboard()
                board.advance(dt,reveal:1)
                board.tap(byte-64)
                board.advance(TinyKeyboard.contact,reveal:1)
                let hand = column < 5 ? 0 : 1
                let key = board.targets[hand]
                let x = ([5.50,5.25,4.75][row] - Float(column)) * 0.235
                let y = -0.216 + Float(row) * 0.216
                let center = V2(x/(1+0.16*y), y-1.605)
                caps.insert(key)
                precondition(board.press[hand] == 1 && board.press[1-hand] == 0)
                precondition(simd_distance(key,V2(x,y)) < 0.0001)
                precondition(simd_distance(board.bubbles[0].origin,center) < 0.0001)
                for angle: Float in [-0.05,0.05] {
                    var pose = Pose()
                    pose.sit = 1
                    pose.yaw = angle
                    pose.activity.keyboard = board
                    for coat in Coat.allCases {
                        let toe = Rig(pose,coat:coat).projectedToe(hand)
                        precondition(simd_distance(toe,center + V2(0,0.235)) < 0.001)
                    }
                }
            }
        }
        expect(caps.count == 26,"all 26 letters share exact paw, keycap and bubble locations")
        var space = TinyKeyboard()
        space.advance(dt,reveal:1)
        space.tap(KeyLayout.space)
        space.advance(TinyKeyboard.contact,reveal:1)
        expect(space.bubbles[0].glyph == 0 && space.targets[0] == KeyLayout.bar &&
               caps.allSatisfy { $0.y < KeyLayout.bar.y } &&
               KeyLayout.key(17)!.center.x > KeyLayout.key(16)!.center.x,
               "space faces the cat, Q is on the viewer's right and the heart remains anonymous")
        let otherKeys = Array("`1234567890-=[]\\;',./".utf8) + [KeyLayout.enter, KeyLayout.tab,
            KeyLayout.erase, KeyLayout.left, KeyLayout.right, KeyLayout.up, KeyLayout.down]
        for id in otherKeys {
            var pad = TinyKeyboard()
            pad.advance(dt,reveal:1)
            pad.tap(id)
            pad.advance(TinyKeyboard.contact,reveal:1)
            guard let key = KeyLayout.key(id) else { preconditionFailure("missing cap") }
            precondition(pad.bubbles.isEmpty && caps.insert(key.center).inserted)
            precondition(pad.press[key.paw]==1 && pad.targets[key.paw] == key.center)
            var pose = Pose()
            pose.activity.keyboard = pad
            pose.sit = 1
            let tip = Rig(pose,coat:o.coat).projectedToe(key.paw)
            precondition(simd_distance(tip, KeyLayout.screen(key.center)+V2(0,0.235)) < 0.001)
        }
        expect(caps.count == 54,"independent caps for digits, punctuation and navigation, without text bubbles")
        expect(KeyLayout.key(KeyLayout.enter)!.center.x < KeyLayout.key(12)!.center.x &&
               KeyLayout.key(KeyLayout.tab)!.center.x > KeyLayout.key(17)!.center.x &&
               KeyLayout.key(KeyLayout.erase)!.center.y < KeyLayout.key(16)!.center.y &&
               KeyLayout.key(KeyLayout.left)!.center.x > KeyLayout.key(KeyLayout.right)!.center.x &&
               KeyLayout.key(KeyLayout.up)!.center.y < KeyLayout.key(KeyLayout.down)!.center.y,
               "Return, Tab, Delete and arrows face the cat")
        for id: UInt8 in [1,16] {
            var pad = TinyKeyboard()
            pad.advance(dt,reveal:1)
            pad.tap(id,shifted:true)
            pad.advance(TinyKeyboard.contact,reveal:1)
            let hand = KeyLayout.key(id)!.paw
            let shift = hand == 0 ? KeyLayout.rightShift : KeyLayout.leftShift
            expect(pad.press == V2(repeating:1) && pad.targets[1-hand] == KeyLayout.key(shift)!.center &&
                   pad.bubbles.count == 1 && pad.bubbles[0].glyph == id,"opposite paw holds Shift for \(id)")
        }
        var run = TinyKeyboard()
        run.advance(dt,reveal:1)
        for glyph: UInt8 in [17,2,1,20,26] {
            let before = run.paw(0)
            run.tap(glyph)
            precondition(run.ages.x == 0 && run.ages.y > 1 && simd_distance(before,run.paw(0)) < 0.001)
            run.advance(0.15,reveal:1)
        }
        expect(run.bubbles.map { $0.glyph } == [17,2,1,20,26],"same-paw runs preserve the letters and current wrist position")
        run.anonymize()
        expect(run.bubbles.allSatisfy { $0.glyph == 0 } && run.targets == KeyLayout.home,
               "clearing letters also releases the highlighted keys")
        run.tap()
        let firstHand = run.ages.x == 0
        run.advance(0.17,reveal:1)
        run.tap(255)
        expect((run.ages.x == 0) != firstHand && run.targets == KeyLayout.home,"anonymous input alternates home keys")
        // Cancel a visible key mid-stroke without inventing another heart.
        var privacy = TinyKeyboard()
        privacy.advance(0,reveal:1)
        privacy.tap(KeyLayout.space)
        privacy.advance(0.25,reveal:1)
        privacy.tap(16)
        privacy.advance(0.12,reveal:1)
        let wrist = privacy.paw(1)
        let letter = privacy.bubbles[1].packed
        privacy.anonymize()
        privacy.anonymize()
        var film = privacy.bubbles[1].packed
        expect(film.w == -1 && privacy.bubbles[1].glyph == 0 && privacy.bubbles[0].packed.w == 0,
               "cleared letters leave empty films while a space keeps its heart")
        film.w = letter.w
        expect(film == letter && privacy.press == .zero && privacy.targets == KeyLayout.home &&
               simd_distance(privacy.paw(1),wrist)<0.001,"preserve path and wrist pose, remove key highlight immediately")
        privacy.advance(0.17,reveal:1)
        expect(simd_distance(privacy.paw(1),TinyKeyboard().paw(1)) < 0.001 &&
               privacy.bubbles[1].packed.z > letter.z && privacy.bubbles[1].packed.w == -1,
               "retract smoothly while the empty bubble continues to fade")
        privacy.tap()
        privacy.advance(0.06,reveal:1)
        let anonymous = privacy.paw(0)
        privacy.anonymize()
        expect(privacy.lift.x > 0.9 && privacy.paw(0) == anonymous,"anonymous tapping survives repeated focus checks")

        for key: UInt8 in [17,16,49,48] {
            var keys = TinyKeyboard()
            keys.advance(0,reveal:1)
            let hand = KeyLayout.key(key)!.paw
            let start = keys.paw(hand)
            keys.tap(key)
            keys.advance(0.045,reveal:1)
            expect(keys.paw(hand).y > start.y + 0.055 && keys.press == .zero &&
                   keys.gaze.x * start.x > 0,"look toward and lift before the far key \(key)")
        }
        var burst = TinyKeyboard()
        var observedBirths = 0
        for i in 0..<240 {
            let live = burst.bubbles.filter { $0.age + dt < KeyBubble.lifetime }
            if i%8==0 { burst.tap(2) }
            burst.advance(dt,reveal:1)
            precondition(burst.bubbles.count >= live.count && burst.bubbles.count <= 5)
            for (old,new) in zip(live,burst.bubbles) {
                precondition(old.side == new.side && old.drift == new.drift && old.age + dt == new.age)
            }
            observedBirths += burst.bubbles.count - live.count
        }
        expect(observedBirths > KeyBubble.capacity,"rapid typing cannot displace an unfaded bubble")
        for action in Demo.activities.compactMap(\.pastime) {
            var preview = ActivityPreview()
            var last = Rig(preview.sample(action,time:0),coat:o.coat)
            var biggest: Float = 0
            for i in 1...465 {
                let p = preview.sample(action,time:Float(i)/60)
                let r = Rig(p,coat:o.coat)
                let data = r.uniforms(o,pixels:320)
                precondition(data.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite })
                for j in 0...3 { biggest = max(biggest,simd_distance(last.projectedToe(j),r.projectedToe(j))) }
                last = r
            }
            expect(biggest<0.40,"continuous projected joints and finite GPU data for \(action)")
        }
    }
}
