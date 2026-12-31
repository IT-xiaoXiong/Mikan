import Foundation
import simd

extension Checks {
    static func testRecipes() throws {
        let importCat = RecipeShareCode.importDraft
        let text = """
        识图结果 {参考}，请复制
        ```json
        {"name":" 花}卷 ","pattern":"奶牛猫","baseColor":"#eee","stripe":"#0123ab",
         "longHair":true,"socks":false,"hat":"耳机","neck":"scarf","personality":
         {"preset":"粘人精","appetite":2,"playfulness":-1,"shyness":"NaN"}}
        ```
        祝你开心！{}
        """
        let cat = try importCat(text)
        expect(cat.name == "花}卷" && cat.pattern == .bicolor && cat.longHair && !cat.socks &&
               cat.hat == .headphones && cat.neck == .scarf && cat.fur.hex == "#EEEEEE" &&
               cat.pat1.hex == "#0123AB","识别聊天代码块、颜色缩写和中英别名")
        expect(cat.personality.appetite == 1 && cat.personality.playfulness == 0 &&
               cat.personality.shyness == 0.2 && cat.personality.affection == 0.95,"模板上微调，钳制越界值并忽略 NaN")
        let prompt = CustomCatRecipe.aiPromptTemplate.components(separatedBy:"示例")
        let schema = prompt[0].components(separatedBy:"JSON Schema").last!
        let fields = try JSONSerialization.jsonObject(with:Data(schema.utf8)) as? [String:Any]
        let properties = fields?["properties"] as? [String:Any]
        let patterns = properties?["pattern"] as? [String:Any]
        expect(patterns?["enum"] as? [String] == CatPattern.allCases.map { String(describing:$0) } &&
               CatPattern.lihua.rawValue == 6, "识图花纹列表与旧分享码编号保持一致，末尾追加狸花")
        let classic = CustomCatRecipe.lihua
        for label in ["狸花","狸花猫","中华狸花猫","Li Hua","lihua","Dragon Li"] {
            let recipe = try importCat(#"{"pattern":"\#(label)"}"#)
            let back = try importCat(RecipeShareCode.encode(recipe))
            expect(recipe.pattern == .lihua && back.pattern == .lihua && back.fur == classic.fur &&
                   back.pat1 == classic.pat1 && back.eye == classic.eye && !back.socks,
                   "中英文狸花名称和默认配色经过分享码往返 \(label)")
        }
        var o = Options(coatIndex:Coat.roll.rawValue)
        o.activeCustomCat = try importCat(##"{"pattern":"lihua","longHair":true,"socks":true,"eye2":"#589ADD","pat1":"#241E15"}"##)
        let packed = Rig(Pose(),options:o).pack(o,pixels:184)
        expect(o.isLongHair && !o.resolvedTraits.bobtail && o.resolvedTraits.pattern == .lihua &&
               packed[60].x == 13 && packed[63].x == 6 && packed[63].y == 1 && packed[64].w == 1 &&
               packed[66].w == 1 && o.activeCustomCat?.pat1.hex == "#241E15","工坊狸花可搭配长毛、白袜、异瞳并保留自选纹色")
        let tail = properties?["tailLength"] as? [String:Any]
        expect(properties?.count == 17 && properties?["whiteChin"] != nil && tail?["enum"] as? [String] == ["short","standard","long"] &&
               prompt[0].contains("省略 tailLength"),"识图提示词声明可选尾长，看不清时允许留空")
        let legacy = try JSONDecoder().decode(CustomCatRecipe.self,from:JSONEncoder().encode(cat))
        expect(legacy.earStyle == .straight && legacy.legStyle == .standard && legacy.bodyBuild == .standard &&
               legacy.eye2 == nil,"无基因字段的旧档案使用原有骨架")
        var genes = try importCat(##"{"earStyle":"fold","legStyle":"munchkin","bodyBuild":"slim","oddEye":"#abc"}"##)
        expect(genes.earStyle == .folded && genes.legStyle == .short && genes.bodyBuild == .slim &&
               genes.eye2?.hex == "#AABBCC","识图别名和异瞳简写")
        for build in CatBuild.allCases {
            for tail in TailStyle.allCases {
                genes.bodyBuild = build
                genes.tailStyle = tail
                let copy = try importCat(RecipeShareCode.encode(genes))
                genes.id = copy.id
                let restored = try JSONDecoder().decode(CustomCatRecipe.self,from:JSONEncoder().encode(genes))
                expect(copy == genes && restored == genes,"体型、尾长、折耳、矮脚和异瞳无损往返 \(build) \(tail)")
            }
        }
        for (socks,chin,flag) in [(false,false,0),(true,true,1),(true,false,2),(false,true,3)] {
            var recipe = try importCat(##"{"socks":\##(socks),"whiteChin":\##(chin),"eye2":"#ABC"}"##)
            let code = try RecipeShareCode.encode(recipe)
            let copy = try importCat(code)
            recipe.id = copy.id
            o.activeCustomCat = recipe
            let rig = Rig(Pose(),options:o)
            let local = try JSONDecoder().decode(CustomCatRecipe.self,from:JSONEncoder().encode(recipe))
            expect(copy == recipe && local == recipe && copy.socks == socks && copy.whiteChin == chin &&
                   (copy.chin == nil) == (socks == chin) && code.hasPrefix(flag < 2 ? "MIKAN1-" : "MIKAN2-") &&
                   rig.pack(o,pixels:112)[63].y == Float(flag),"白袜与白下巴的旧值、分享与投影 \(flag)")
        }
        do {
            _ = try importCat("MIKAN99-abcdef")
            fatalError("错误接受未知猫咪分享码")
        } catch RecipeShareCode.Failure.unsupported {}
        // MIKAN2 扩展对象省略 whiteChin 时保持跟随 socks，类型错误拒收，未知扩展版本报 unsupported。
        let futureV2 = try importCat("MIKAN2-i1Z6vnHz802TlHSU9PVDsswLPLWDQgydC5LNghzLHR0dA21tlXSiDfRMddBwrE61UpmSlZGOUlppSWlRqpJVSVFpam0sAPIwgcc")
        expect(futureV2.name == "米粒" && futureV2.socks && futureV2.whiteChin && futureV2.chin == nil,
               "MIKAN2 允许省略 whiteChin 以便后续扩展新基因")
        expect((try? importCat("MIKAN2-i1Z6vnHz802TlHSU9PVDsswLPLWDQgydC5LNghzLHR0dA21tlXSiDfRMddBwrE61UpmSlZGOUnlGZkmqc0ZmnpKVUmVqsVJtLACts8Io")) == nil,
               "MIKAN2 拒绝非法类型的 whiteChin")
        do {
            _ = try importCat("MIKAN2-i1Z6vnHz802TlHSU9PVDsswLPLWDQgydC5LNghzLHR0dA21tlXSiDfRMddBwrE61UpmSlbGOUlppSWlRqpJVSVFpam0sAK92Ofc")
            fatalError("错误接受 MIKAN2 中未知的扩展版本 v3")
        } catch RecipeShareCode.Failure.unsupported {}
        var normalized = CustomCatRecipe(id:"norm",socks:true)
        normalized.whiteChin = false
        normalized.socks = false
        let fresh = CustomCatRecipe(id:"norm",socks:false)
        expect(normalized.chin == nil && !normalized.whiteChin && normalized == fresh,
               "修改 socks 后自动归一化 chin，保持等价比较一致")
        normalized.whiteChin = true
        normalized.styleFlags = fresh.styleFlags
        expect(normalized.chin == nil && normalized == fresh,
               "通过 styleFlags 覆盖基础标志时清除残留的独立 chin 状态")
        try testTailChoices()
        let example = try importCat(prompt.last!)
        expect(example.name == "布丁" && example.personality == PersonalityPreset.clingy.personality,"识图提示词示例可直接导入")
        var sizes = [Int]()
        for preset in PersonalityPreset.allCases {
            var draft = cat
            draft.personality = preset.personality
            let code = try RecipeShareCode.encode(draft)
            sizes.append(code.count)
            let copy = try importCat("分享「\(code)」")
            guard copy.id != draft.id, code.hasPrefix("MIKAN1-"), !code.contains("=") else { fatalError("分享码格式") }
            draft.id = copy.id
            expect(copy == draft,"离线分享往返 \(preset.rawValue)")
        }
        expect(sizes.allSatisfy { (60...100).contains($0) },"常用配方分享码保持在 60–100 字符")
        let code = try RecipeShareCode.encode(cat)
        let bad = ["普通文字","{","{}","{\"error\":1}","MIKAN1-?","MIKAN1-bad",String(code.dropLast(4)),code+"aaa"]
        expect(bad.allSatisfy { (try? importCat($0)) == nil },"拒绝无关文本和校验损坏的分享码")
        let partial = try importCat(##"{"fur":"#bad!","personality":"干饭王","name":" "}"##)
        expect(partial.fur == CustomCatRecipe().fur && !partial.name.isEmpty &&
               partial.personality == PersonalityPreset.foodie.personality,"缺字段和无效颜色回退，兼容字符串性格")
        let plain = try importCat(##"{"fur":"#363943"}"##)
        let two = try importCat(##"{"fur":"#FEFEF0","pat1":"#323333"}"##)
        let duplicate = try importCat(##"{"fur":"#fff","pat1":"#ffffff","pat2":"#123"}"##)
        expect(duplicate.pattern == .bicolor && duplicate.pat1.hex == "#112233","重复底色不占用双色猫的可见斑纹")
        let point = try importCat(##"{"pattern":"color-point","fur":"#FFEEBC","pat1":"#62443D"}"##)
        expect(plain.pattern == .solid && !plain.socks && plain.fur.hex == "#363943" && two.pattern == .bicolor &&
               point.pattern == .colorpoint && !point.socks,"AI 回复缺花纹时按色数起稿，兼容连字符名称")
        let restored = try JSONDecoder().decode(CustomCatRecipe.self,from:JSONEncoder().encode(cat))
        expect(restored == cat,"本机配方保留 ID 及完整外观")
        var options = Options(coatIndex:5)
        options.activeCustomCat = cat
        let data = try JSONEncoder().encode(options)
        let saved = try JSONDecoder().decode(Options.self,from:data)
        expect(saved.customCatID == cat.id && saved.activeCustomCat == nil &&
               !String(decoding:data,as:UTF8.self).contains("personality"),"偏好仅保存自定义猫 ID")
        options.select(.apricot)
        expect(options == Options() && options.resolvedPersonality == CatPersonality(),"切回官方猫清除配方与 ID")
    }

    static func testTailChoices() throws {
        let source = RecipeShareCode.importDraft
        var selected = Options(coatIndex:Coat.roll.rawValue)
        selected.coatTail = .long
        selected.select(.cloud)
        selected.coatTail = .short
        selected.select(.roll)
        let saved = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(selected))
        expect(saved.resolvedTail == .long && saved.tailChoices?[Coat.cloud.rawValue] == .short,
               "内置猫切换与偏好往返保留各自尾长")
        // Produced by the Windows codec, including its short exponent spelling for traits.
        let extended = try source("MIKAN2-AV0Aov9bIuS4i-W3tCIsIi8vVGo3cEkrUlQxQ3BjNlJBd0FBQVArNlNBPT0iLFs1ZS0xLDVlLTEsNWUtMSw1ZS0xLDVlLTFdLHsidiI6Miwid2hpdGVDaGluIjp0cnVlfV2y1M2Y")
        expect(extended.whiteChin && !extended.socks && extended.eye2?.hex == "#FFBA48","Windows MIKAN2 异瞳与独立白下巴")
        let windows = try source("MIKAN1-AUMAvP9bIuWwj-WbouWtkCIsIi8vVGo3cEkrUlQxQ3BjNlJBd0FBRFE9PSIsWzVlLTEsNWUtMSw1ZS0xLDVlLTEsNWUtMV1dyYd4Xw")
        expect(windows.pattern == .calico && windows.tailStyle == .long,"Windows 分享码跨端保留长尾")
        let implicit = try source(#"{"pattern":"calico","longHair":true}"#)
        let unclear = try source(#"{"pattern":"calico","tailLength":"unknown"}"#)
        let old = try JSONEncoder().encode(implicit)
        let legacy = try JSONDecoder().decode(CustomCatRecipe.self,from:old)
        selected.activeCustomCat = legacy
        expect(legacy.tailLength == nil && unclear.tailLength == nil && selected.resolvedTail == .original &&
               !String(decoding:old,as:UTF8.self).contains("tailLength") && !selected.rigCoat.traits.bobtail,
               "未指定的长毛三花不继承先前的尾长，也不自动缩尾")
        for style in TailStyle.allCases {
            var cat = try source(#"{"name":"米粒","pattern":"calico","tailLength":"\#(style.rawValue)"}"#)
            let code = try RecipeShareCode.encode(cat)
            let copy = try source(code)
            let restored = try JSONDecoder().decode(CustomCatRecipe.self,from:JSONEncoder().encode(cat))
            cat.id = copy.id
            expect(cat.tailStyle == style && cat == copy && restored.tailStyle == style,
                   "导入、保存和分享尾长 \(style)")
        }
        func length(_ rig: Rig) -> Float {
            var sum: Float = 0
            for i in 1..<rig.tail.count {
                let v = rig.tail[i]-rig.tail[i-1]
                sum += simd_length(V3(v.x,v.y,v.z))
            }
            return sum
        }
        var seated = Pose(), asleep = Pose(), sprint = Pose(), edge = Pose()
        seated.sit = 1
        asleep.sit = 1; asleep.sleep = 1
        sprint.walk = 1; sprint.run = 1; sprint.yaw = -1.47; sprint.phase = 0.43
        edge.sit = 1; edge.tailRest.y = 1
        var roll = ActivityPreview()
        var samples = [Pose(),seated,asleep,sprint,edge]
        for i in 0...126 {
            let f = roll.sample(.belly,time:Float(i)/30)
            if i%9==0 { samples.append(f) }
        }
        for coat in Coat.allCases {
            var lengths = true, sane = true
            for (index,pose) in samples.enumerated() {
                let short = Rig(pose,coat:coat,tailStyle:.short)
                let normal = Rig(pose,coat:coat,tailStyle:.standard)
                let extended = Rig(pose,coat:coat,tailStyle:.long)
                let original = Rig(pose,coat:coat)
                let common = coat == .roll ? short : normal
                lengths = lengths && original.tail == common.tail && length(short)<length(normal)*0.66 &&
                    length(extended)>length(normal)*1.09 && length(extended)<length(normal)*1.27
                sane = sane && extended.tail[0] == normal.tail[0] && extended.limbs[0].toe == normal.limbs[0].toe
                for i in 1..<extended.tail.count {
                    let p = extended.tail[i]
                    sane = sane && p.w == normal.tail[i].w && p.x.isFinite && p.y.isFinite && p.z.isFinite
                    if pose.tailRest.y == 0 && p.y < min(normal.tail[i].y,p.w)-0.002 {
                        print("tail below floor",coat,index,i,p.y,normal.tail[i].y,p.w)
                        sane = false
                    }
                }
                if !lengths { print("tail arc lengths",coat,index,length(short),length(normal),length(extended)) }
            }
            expect(lengths && sane,"\(coat.name) 短尾、标准、长尾在站立、坐卧、奔跑、翻身和窗沿姿态保持尾根、脚点与地面约束")
        }
    }

    static func testPhotoCoats() throws {
        let n = 72, pale = RGBColor(0xF2F1E9).vector, dark = RGBColor(0x262127).vector
        let orange = RGBColor(0xEE923E).vector, cream = RGBColor(0xE8CBAB).vector
        func photo(_ pixel: (Int,Int) -> V3?) -> CatPhotoCoat {
            let pixels = (0..<(n*n)).map { pixel($0%n,$0/n) }
            return CatPhotoCoat.classify(pixels,side:n)!
        }
        let solid = photo { x,_ in x < 6 ? nil : dark }
        let tuxedo = photo { x,_ in x < 30 ? dark : pale }
        let calico = photo { x,_ in x < 25 ? orange : x < 50 ? pale : dark }
        let tabby = photo { x,_ in (x/3)%2 == 0 ? orange : orange*0.48 }
        let point = photo { x,y in abs(x-36) < 15 && abs(y-24) < 13 ? dark : cream }
        let shaded = photo { _,y in pale*(0.58 + 0.41*Float(y)/Float(n)) }
        let brown = photo { x,_ in (x/3)%3 == 0 ? Coat.lihua.palette.stripe : Coat.lihua.palette.fur }
        let photos = [tabby,solid,tuxedo,calico,point,shaded,brown]
        expect(photos.map(\.pattern) == CatPattern.allCases,"七种颜色分布与条带分别得到对应的花纹")
        expect(solid.fur.hex == "#262127" && !solid.socks && tuxedo.fur.hex == "#F2F1E9" &&
               tuxedo.stripe.hex == "#262127" && tuxedo.socks && calico.stripe.hex == "#EE923E" &&
               calico.stripe2.hex == "#262127","纯色保留底毛，双色与三花分别采集浅底和真实斑块色")
        var draft = CustomCatRecipe(name:"小卷",longHair:true,hat:.orange,neck:.bell,personality:PersonalityPreset.shy.personality)
        draft.tailStyle = .long
        draft.whiteChin = false
        let original = draft
        calico.apply(to:&draft)
        expect(draft.socks == calico.socks && draft.whiteChin == calico.socks && draft.chin == nil,
               "照片采样同步重置白下巴，不受先前独立下巴开关残留影响")
        solid.apply(to:&draft)
        expect(draft.id == original.id && draft.tailStyle == .long && draft.name == original.name &&
               draft.personality == original.personality &&
               draft.eye == original.eye && draft.hat == .orange && draft.neck == .bell && draft.longHair &&
               draft.pattern == .solid && !draft.socks && !draft.whiteChin && draft.chin == nil && draft.pat2 == solid.stripe2,
               "连续换图更新全部毛色字段并保留其余草稿")
        let code = try RecipeShareCode.encode(draft)
        let copy = try RecipeShareCode.importDraft(from:code)
        expect(copy.pattern == draft.pattern && copy.fur.hex == draft.fur.hex && copy.pat1.hex == draft.pat1.hex &&
               copy.pat2.hex == draft.pat2.hex && copy.socks == draft.socks,"照片毛色和花纹可通过 MIKAN1 往返")
        expect(CatPhotoCoat.classify([nil],side:1) == nil,"全透明照片不生成虚假花色")
    }

    static func testPersonality() {
        let eager = CatPersonality(appetite:1,playfulness:1,laziness:1,affection:1,shyness:1)
        let calm = CatPersonality(appetite:0,playfulness:0,laziness:0,affection:0,shyness:0)
        var fast = PetDrives(), slow = PetDrives()
        fast.advance(1,scene:.topRoam,pose:Pose(),personality:eager)
        slow.advance(1,scene:.topRoam,pose:Pose(),personality:calm)
        expect(fast.fullness < slow.fullness && fast.energy < slow.energy && fast.playfulness > slow.playfulness,
               "干饭欲、懒度和爱玩度改变生物钟速率")
        func interact(_ p: CatPersonality) -> (Bool,Bool) {
            var input = TopInteraction()
            for x: Float in [0,25,0,25,0] { input.advance(0.1,teaserX:x,affection:p.affection) }
            let teased = input.teasing
            for _ in 0..<4 { input.key() }
            input.advance(1.9,teaserX:nil,affection:p.affection)
            return (teased,input.cheerPending)
        }
        expect(interact(eager) == (true,true) && interact(calm) == (false,false),"粘人度改变逗猫和停笔送爱心的阈值")
        let influenced: [TopScenario] = [.topEat,.litter,.topSleep,.topStretch,.bird,.butterfly,.fish,
                                         .yarn,.topHunt,.notchPeek,.boxHide,.topPuff]
        expect(influenced.allSatisfy { TopStage.weight($0,personality:eager) > TopStage.weight($0,personality:calm) &&
               TopStage.weight($0,personality:CatPersonality()) == 1 },"场景权重响应性格，中性权重恒为 1")
        func nudges(_ p: CatPersonality) -> Int {
            var options = Options()
            options.activeCustomCat = CustomCatRecipe(personality:p)
            var count = 0
            for seed: UInt64 in 1...240 {
                var cat = Companion(seed:seed)
                _ = cat.guide(0.1,now:100,mouse:V2(520,320),center:V2(480,380),yaw:0,bounds:V4(0,0,1512,982),
                              options:options,idle:10,safe:true,sleeping:false,waking:false)
                if cat.action == .nuzzle { count += 1 }
            }
            return count
        }
        expect(nudges(eager) > nudges(calm),"相同随机种子下粘人猫更常主动来蹭光标")
    }
}
