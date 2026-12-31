import Foundation

extension Checks {
    // MCP 单文件需能脱离应用目录运行。清单变动时生成可直接替换的脚本，防止手抄两份。
    static func checkScriptCatalog() throws {
        let mcp = try String(contentsOfFile:"scripts/mikan_mcp.py",encoding:.utf8)
        let export = """
        POSES = "\(ScriptStep.poses.joined(separator:" "))".split()
        PROPS = "\(ScriptStep.props.joined(separator:" "))".split()
        """
        if !mcp.contains(export) {
            let updated = mcp.replacingOccurrences(of:#"(?m)^POSES = .*\nPROPS = .*$"#,with:export,options:.regularExpression)
            try updated.write(toFile:".build/mikan_mcp.py",atomically:true,encoding:.utf8)
        }
        expect(mcp.contains(export),"MCP 与 Swift 短剧清单一致，若有变化请同步 .build/mikan_mcp.py")
    }

    // A v1 record from a previous format must decode without losing any settings.
    static func testContracts() throws {
        let demoIDs: [Demo] = [
            .play,.reach,.roll,.nap,.keyboard,.grooming,.hunt,.puff,.loaf,
            .nuzzle,.topPeek,.topJump,.topEat,.topSleep,.topLitter,.topBird,.topYarn,.topButterfly,
            .topFish,.topBox,.caress,.knead,.belly,.beg,.chase,.yarn,.box,
            .edge,.perch,.shake,.scratch,.tail,.blep,.sneeze,.pray,.hiss,
            .meal,.drink,.litter,.fish,.yawn,.birdWatch,.flutter,.birdHunt,.guideStroke,
            .guideOverhead,.guideLure,.guideSurprise,.guideCuddle,.guideNap,.guidePass,.guidePatience,.sploot,.lounge,
            .tailTuck,.guideBox,.guideStatue,.guidePaper,
        ]
        expect(Demo.allCases == demoIDs && demoIDs.map(\.rawValue) == Array(0..<58),"Demo 跨端原始编号快照")
        let pastimeIDs: [Pastime] = [
            .aside,.nap,.wander,.keyboard,.wash,.loaf,.nuzzle,.hunt,.puff,
            .caress,.knead,.belly,.beg,.chase,.yarn,.box,.edge,.perch,
            .shake,.scratch,.tail,.blep,.sneeze,.pray,.hiss,.meal,.drink,
            .litter,.fish,.yawn,.birdWatch,.flutter,.birdHunt,.sploot,.lounge,.tailTuck,
        ]
        expect(Pastime.allCases == pastimeIDs && pastimeIDs.map(\.rawValue) == Array(0..<36),"Pastime 跨端原始编号快照")
        let topScenarioIDs: [TopScenario] = [
            .notchPeek,.topSleep,.topRoam,.vaultJump,.notchTunnel,.topEat,.dodgeOpposite,.notchHide,.litter,
            .bird,.yarn,.topWash,.topHunt,.tapIcon,.topStretch,.butterfly,.fish,.boxHide,
            .topPuff,.loaf,.nuzzle,.caress,.knead,.belly,.beg,.pray,.shake,
            .scratch,.blep,.sneeze,.hiss,.tail,.chase,.drink,.sploot,.startle,
            .yawn,.birdWatch,.flutter,
        ]
        expect(TopScenario.allCases == topScenarioIDs && topScenarioIDs.map(\.rawValue) == Array(0..<39),"TopScenario 跨端原始编号快照")
        let legacy = #"{"size":116,"coatIndex":5,"cursor":2,"energy":1,"sleepDelay":12,"rolls":false,"stumbles":true,"outline":false,"sounds":true,"volume":0.4}"#
        let options = try JSONDecoder().decode(Options.self, from: Data(legacy.utf8))
        expect(options == Options(size:116, coatIndex:5, cursor:2, energy:1, sleepDelay:12,
                                  rolls:false, stumbles:true, outline:false, sounds:true, volume:0.4),
               "restore all v1 options without migration")
        let oldRecord = try JSONEncoder().encode(options)
        expect(options.customCatID == nil && options.activeCustomCat == nil &&
               !String(decoding:oldRecord,as:UTF8.self).contains("customCat"),"旧偏好不写入自定义猫字段")
        expect(options.showDockIcon && options.dockIcon == nil &&
               !String(decoding:oldRecord,as:UTF8.self).contains("dockIcon"),"旧偏好默认显示程序坞图标，不回写新字段")
        expect(options.topPlay == nil && options.top == TopPlayOptions() &&
               !String(decoding:oldRecord,as:UTF8.self).contains("topPlay"),
               "读取旧偏好不写入顶部默认值")
        var updated = options
        updated.showDockIcon = false
        updated.habits.letters = true
        updated.top = TopPlayOptions(scope:.topOnly, sizeMode:.keepSize, avoidance:.fade,
                                     hideInNotchOnChase:false, freeRoam:false, notchZone:false,
                                     trayZone:false, dailyLife:false, chaseAndToys:false, hideInFullscreen:false)
        let saved = try JSONEncoder().encode(updated)
        let decoded = try JSONDecoder().decode(Options.self, from:saved)
        expect(decoded == updated && !decoded.showDockIcon && decoded.top.scope.rawValue == 2 && !decoded.top.hasZone,
               "顶部偏好和桌面设置一起无损往返")
        let modes = try JSONDecoder().decode([TopSizeMode].self,from:Data("[0,1,2]".utf8))
        expect(modes == [.fitNotch,.keepSize,.cozy],"保留原来两个体型编号，舒适大号追加到 2")
        expect(decoded.top.savedCustomSize == nil && decoded.top.customSize == 64 &&
               !String(decoding:saved,as:UTF8.self).contains("savedCustomSize"),"旧顶部偏好保持原样，独立体型默认 64 pt")
        var barOptions = decoded
        barOptions.top.sizeMode = .custom
        for (input,expected): (Float,Float) in [(-2,32),(185,184),(.nan,64),(32,32),(64,64),(120,120),(184,184)] {
            barOptions.top.customSize = input
            let copy = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(barOptions))
            expect(copy.top.sizeMode.rawValue == 3 && copy.top.customSize == expected && copy.size == decoded.size,
                   "顶部独立体型钳制和 JSON 往返 \(input) → \(expected)")
        }
        barOptions.top.sizeMode = .cozy
        barOptions.top.sizeMode = .custom
        expect(barOptions.top.customSize == 184,"切换档位保留自定义尺寸")
        updated.top.sizeMode = .cozy
        let cozy = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(updated))
        expect(cozy == updated && !cozy.top.chaseAndToys,"大号体型与追逐开关持久化")
        let table = try JSONDecoder().decode([String:String].self,from:Data(contentsOf:URL(fileURLWithPath:"Resources/Interface.json")))
        var keys = Demo.allCases.map(\.name) + PlayLesson.allCases.map(\.hint)
        keys += Coat.allCases.flatMap { [$0.name,$0.description] }
        keys += Pastime.toys.map(\.name) + Pastime.menu.map(\.title).filter { !$0.isEmpty }
        keys += Lure.allCases.map(\.name) + Accessory.allCases.map(\.name) + Invitation.allCases.map(\.name)
        keys += Temperament.allCases.map(\.name) + Company.allCases.flatMap { [$0.name,$0.help] }
        keys += Bubbles.allCases.map(\.name) + ChaseSpeed.allCases.map(\.name) + StepSize.allCases.map(\.name)
        keys += TopScenario.activities.map(\.name) + TopScenario.groups.map(\.title)
        keys += ScriptPoseSpec.catalog.map(\.name) + ScriptPropSpec.catalog.map(\.name)
        try checkScriptCatalog()
        keys += ["自定义","顶部大小","编辑","剪切","复制","粘贴","全选","撤销","重做"]
        keys += ["外观","动作与声音","小心思","顶部乐园","提醒与协同","办公"]
        keys += CustomCatRecipe.inspirations.map(\.name) + CatPattern.allCases.map(\.name)
        keys += ["立耳","折耳","标准","短腿","体型","苗条","圆润","开启异瞳","右眼"]
        let missing = Set(keys.filter { table[$0]?.isEmpty != false })
        expect(missing.isEmpty,"English labels for both platforms, missing \(missing.sorted())")
        expect(Demo.guides.compactMap(\.lesson) == PlayLesson.allCases && Demo.guides.count==11 &&
               Demo.guides.map(\.rawValue) == Array(44...51)+[55,56,57] &&
               Demo.desktop.count==37 && Set(Pastime.toys).count==33 && Pastime.toys.count==33 &&
               Demo.desktop[33] == .birdHunt && Demo.guideStroke.rawValue == 44 &&
               Demo.desktop.suffix(3).map(\.pastime) == [.sploot,.lounge,.tailTuck],
               "shared Windows IDs and Mac guide entries cover eleven lessons, 37 previews and 33 games")
        let cues: [Cue] = [.pat,.hop,.rumble,.dazed,.wake,.yowl,.munch,.scratch,.chirp,.purr,.click,.toy,.hiss,.lap,.sneeze,.rustle,.chatter,.yawn,.huff,.chime]
        expect(Cue.allCases == cues && cues.map(\.rawValue) == Array(1...20),
               "Swift 桥接和 WAV 导出保留十九个音效编号，末尾追加轻提醒")
        expect(Demo.topSleep.rawValue == 13 && Demo.top.map(\.topScene) ==
               [.notchPeek,.topEat,.litter,.butterfly,.fish,.boxHide],"保留蜷睡预览编号并按顺序展示六种精选场景")
        let catalog = TopActionSpec.catalog
        let menuIDs = [0,5,33,8,1,14,11,19,20,21,22,26,27,28,29,34,36,
                       15,16,17,9,10,12,18,23,24,25,32,31,30,13,2,35,37,38]
        expect(catalog.count == TopScenario.allCases.count && Set(catalog.map(\.scene)) == Set(TopScenario.allCases) &&
               TopScenario.activities.map(\.rawValue) == menuIDs && TopScenario.groups.flatMap(\.scenes) == TopScenario.activities &&
               TopScenario.games == [.butterfly,.fish,.bird,.yarn,.boxHide,.tapIcon,.chase,.tail],
               "静态清单覆盖全部场景，保留菜单与游戏顺序")
        let mapped = Set(TopScenario.activities.compactMap(\.pastime))
        let excluded = TopScenario.desktopOnlyPastimes
        expect(mapped.isDisjoint(with:excluded) && mapped.union(excluded) == Set(Pastime.allCases),
               "每个桌面动作必须有顶部场景或明确豁免，遗漏 \(Set(Pastime.allCases).subtracting(mapped.union(excluded)))")
        let original: [Coat] = [.apricot, .milkTea, .smoke, .midnight, .rose, .ginkgo, .cloud, .sesame, .roll,
                                .cocoa, .opal, .toast, .lilac, .lihua]
        expect(Coat.allCases == original && original.enumerated().allSatisfy { $0.element.rawValue == $0.offset } &&
               Coat.allCases.map(\.rawValue) == Array(Coat.allCases.indices),
               "preserve stored cat IDs and portrait order")
        expect(Options(coatIndex: -1).coat == .apricot && Options(coatIndex: 999).coat == .apricot,
               "unknown ID falls back to Mikan")
        var chestnut = Options(coatIndex:Coat.lihua.rawValue)
        chestnut.nature = .reserved
        chestnut = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(chestnut))
        let tabbyFrame = Rig(Pose(),options:chestnut).pack(chestnut,pixels:184)
        expect(chestnut.coat == .lihua && chestnut.nature == .reserved && !chestnut.isLongHair &&
               tabbyFrame[60].x == 13 && tabbyFrame[64].w == 0,"栗子保留独立的编号、短毛骨架、性格和狸花纹")
        var combined = Options(coatIndex:Coat.roll.rawValue)
        combined.nature = .shy
        combined.chaseSpeed = .swift
        combined.stepSize = .compact
        combined.habits.mode = .roam
        combined.habits.bubbles = .off
        combined.hoverStyle = .outline
        combined.hoverDelay = .patient
        combined.decoration = .bow
        let official = combined
        let draft = CustomCatRecipe(pattern:.solid)
        combined.activeCustomCat = draft
        let record = try JSONEncoder().encode(combined)
        var reopened = try JSONDecoder().decode(Options.self,from:record)
        expect(reopened.customCatID == draft.id && reopened.activeCustomCat == nil &&
               reopened.chaseSpeed == .swift && reopened.stepSize == .compact &&
               reopened.habits.mode == .roam && reopened.habits.bubbles == .off,
               "自定义猫 ID 与 2.2 陪伴模式、气泡、速度和步幅一起往返")
        reopened.activeCustomCat = draft
        expect(reopened.hoverStyle == .outline && reopened.hoverDelay == .patient && reopened.decoration == .bow,
               "自定义猫与内置配饰、遮挡样式和停留时长分别保存")
        expect(reopened == combined && reopened.rigCoat == .apricot && !reopened.isLongHair,
               "从花卷切到短毛配方不继承短尾和官方花纹")
        reopened.select(.roll)
        expect(reopened == official && reopened.nature == .shy,"切回官方猫恢复独立性格")
        let cats = Coat.allCases
        let genes = try RecipeShareCode.importDraft(from:##"{"earStyle":"folded","legStyle":"short","longHair":true,"tailLength":"short","bodyBuild":"chubby","eye2":"#00AABB"}"##)
        var trial = Options()
        trial.activeCustomCat = genes
        let traits = trial.resolvedTraits
        let right = Rig(Pose(),options:trial).pack(trial,pixels:112)[66]
        trial.activeCustomCat?.bodyBuild = .slim
        for coat in cats {
            let t = coat.traits
            let coverage: [(Bool,String,Bool)] = [
                (t.fold > 0,"earStyle",traits.fold == 1), (t.legs < 0.9,"legStyle",traits.legs == 0.70),
                (t.mane > 0,"longHair",traits.mane > 0), (t.bobtail,"tailLength",traits.bobtail),
                (t.pattern == .oddEye,"eye2",right == V4(RGBColor(0x00AABB).vector,1)),
                (t.width != 1,"bodyBuild",traits.width > 1 && trial.resolvedTraits.width < 1)
            ]
            for (present,key,supported) in coverage where present {
                expect(supported && CustomCatRecipe.aiPromptTemplate.contains("\"\(key)\":"),
                       "\(coat.name) 的 \(key) 可由工坊和识图配方还原")
            }
        }
        expect(Set(cats.map(\.name)).count == cats.count &&
               Set(cats.map(\.englishName)).count == cats.count,
               "unique Chinese and English cat names")

        let suite = "local.mikan.names.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        var names = CatNames(defaults:defaults)
        expect(names[.ginkgo] == "银杏" && names.subtitle(for:.ginkgo) == "Ginkgo",
               "fresh settings use catalog names")
        names.rename(.ginkgo,to:"  松饼  ")
        expect(defaults.string(forKey:"mikan.catName.v1.5") == "松饼" &&
               CatNames(defaults:defaults)[options.coat] == "松饼" &&
               names.subtitle(for:.ginkgo).lowercased() == "songbing" &&
               names[.midnight] == Coat.midnight.name,
               "nicknames follow stable IDs, including old selections and the subtitle")
        for bad in [" ", "A\nB", "123456789"] { names.rename(.ginkgo,to:bad) }
        expect(names[.ginkgo] == "松饼", "invalid input leaves a valid nickname intact")
        var preview = CatNames(defaults:defaults,persist:false)
        preview.rename(.ginkgo,to:"星星")
        expect(preview[.ginkgo] == "星星" && CatNames(defaults:defaults)[.ginkgo] == "松饼",
               "preview changes stay in memory")
        names.rename(.apricot,to:"星星")
        names.restore(.ginkgo)
        let restored = CatNames(defaults:defaults)
        expect(restored[.ginkgo] == Coat.ginkgo.name && restored[.apricot] == "星星" &&
               defaults.object(forKey:"mikan.catName.v1.5") == nil,
               "restore only the chosen cat's catalog name")

        // Read the PNG header directly so these checks run without a graphical session.
        let icons = try Data(contentsOf: URL(fileURLWithPath: "Resources/Cats.png"))
        expect(icons.count >= 24 && icons.starts(with: [137,80,78,71,13,10,26,10]),
               "portrait strip is a PNG")
        let width = icons[16..<20].reduce(0) { $0 * 256 + Int($1) }
        let height = icons[20..<24].reduce(0) { $0 * 256 + Int($1) }
        expect(height > 0 && width == height * cats.count, "one square portrait per cat")

        let atlas = try Data(contentsOf:URL(fileURLWithPath:"Resources/Workmates.rgba"))
        let sizes = [256,128,64,32,16]
        expect(atlas.count == sizes.reduce(0) { $0+4*$1*$1 }, "five RGBA8 workmate mip levels")
        var offset = 0
        for side in sizes {
            var coverage = [0,0,0,0]
            for y in 0..<side {
                for x in 0..<side {
                    let i=offset+4*(side*y+x)
                    let alpha=atlas[i+3]
                    precondition(max(atlas[i],atlas[i+1],atlas[i+2]) <= alpha)
                    if alpha>127 { coverage[(y*2/side)*2+x*2/side]+=1 }
                }
            }
            expect(coverage.allSatisfy { $0>side*side/24 && $0<side*side/4 },
                   "four separate transparent illustrations at \(side) px")
            offset+=4*side*side
        }

        // Slot 46 normally carries keyboard pitch. The two workmate forms
        // only take over while the keyboard is hidden.
        var guest = Pose()
        let o = Options()
        func grid() -> V4 { Rig(guest,options:o).pack(o,pixels:128)[46] }
        expect(grid() == KeyLayout.grid && grid().x > 0,"ordinary poses keep the original grid")
        guest.activity.workmates = .party
        expect(grid() == V4(-1,0,0,0),"party shader tag")
        for friend in Workmate.allCases {
            guest.activity.workmates = .solo(friend,.highFive,show:0.9,beat:0.75)
            expect(grid() == V4(-2-Float(friend.rawValue),3,0.9,0.75),"one workmate and hand contact")
        }
        guest.activity.keyboard.advance(0.1,reveal:1)
        expect(grid() == KeyLayout.grid,"even a partially revealed keyboard owns its grid")

        // Verify the Metal declaration too. Equal total byte counts alone miss field swaps.
        let metal = try String(contentsOfFile: "Resources/Mikan.metal", encoding: .utf8)
        let compact = metal.replacingOccurrences(of: #"//[^\n]*|/\*[\s\S]*?\*/|\s+"#,
                                                 with: "", options: .regularExpression)
        func matches(_ type: String, _ fields: [String], _ end: String = "") -> Bool {
            let body = fields.map { "float4\($0);" }.joined()
            return compact.contains("struct\(type){\(body)\(end)};")
        }
        let header = [
            "view", "counts", "fur", "stripe", "rim", "eye", "pupil", "lid",
            "fx0", "fx1", "fx2", "earTips", "headCenter", "headInv0", "headInv1",
            "headInv2", "headFwd", "headUp", "headRight", "backDir", "fxPos0",
            "fxPos1", "spine[5]", "legOut[4]", "shadow[8]", "sAlpha[2]", "tailInfo",
            "earBase[2]", "mouthInfo", "keyboard", "grid", "rows[4]", "strikes", "bubbles[5]",
            "mood","ball","props","traits","clearance","notchClip","coatStyle","stripe2","neckAnchor","eye2","workPanel","expression"
        ]
        let shapes = "Cap2Dcaps[\(Rig.capsuleCapacity)];Ellip2Dellips[\(Rig.ellipsoidCapacity)];"
        expect(matches("Cap2D", ["ab","rz","meta","box"]) &&
               matches("Ellip2D", ["c","q","w","box"]) &&
               matches("CatParams", header, shapes), "Metal field order and array capacities")
        expect(Rig.primitiveStride == 4 && Rig.headerCount == 69 && Rig.uniformCount == 373 &&
               Rig.uniformBytes == 5968 && Rig.uniformBytes == (69 + 4 * (Rig.capsuleCapacity + Rig.ellipsoidCapacity)) * 16,
               "Swift buffer matches Metal float4 stride")
        var peek = Pose()
        peek.renderSize = 31
        peek.notchClip = V4(-1,-2,3,2)
        let clip = Rig(peek,options:options).pack(options,pixels:112)[62]
        let side = peek.renderSize / 3.55 * canvasSpan
        expect(clip == peek.notchClip * (side / side.rounded()), "裁切框使用顶部画布实际比例")
        var custom = options
        let recipe = CustomCatRecipe(pattern:.calico,longHair:true,socks:true,hat:.crown,neck:.bell)
        custom.activeCustomCat = recipe
        let rig = Rig(peek,options:custom)
        let packed = rig.pack(custom,pixels:112)
        expect(packed[63] == V4(3,1,3,1) && packed[64] == V4(recipe.pat2.vector,1) &&
               packed[65] == V4(project3D(rig.worldPt(rig.chest)),packed[65].w) &&
               packed[65].w.isFinite && packed[41].w > 0 &&
               V3(packed[2].x,packed[2].y,packed[2].z) == recipe.fur.vector,"自定义花纹、配色、长毛与胸颈锚点按约定打包")
        for cat in cats {
            var o = options
            o.coatIndex = cat.rawValue
            let data = Rig(Pose(), coat:cat).pack(o, pixels:316, fieldRes:160)
            var diy = o
            diy.decoration = .bow
            diy.activeCustomCat = recipe
            let fromCatalog = Rig(peek,options:diy).pack(diy,pixels:112)
            expect(fromCatalog == packed && packed[44].w == recipe.palette.innerEar.x && diy.strideFactor == custom.strideFactor,"自定义长毛猫渲染不受上次官方猫影响 \(cat.name)")
            expect(data.count == Rig.uniformCount && data[0].x == 316 && data[62...67].allSatisfy({ $0 == .zero }) &&
                   data[1].z == 160 && data[1].w == Float(cat.rawValue) &&
                   data[1].x <= Float(Rig.capsuleCapacity) && data[1].y <= Float(Rig.ellipsoidCapacity),
                   "buffer header and shape limits for \(cat.englishName)")
        }
    }
}
