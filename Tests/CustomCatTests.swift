import Foundation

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
        expect((fields?["properties"] as? [String:Any])?.count == 11,"识图提示词包含 11 个配方字段的 JSON Schema")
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
