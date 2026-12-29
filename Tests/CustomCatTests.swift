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
        let example = try importCat(CustomCatRecipe.aiPromptTemplate.components(separatedBy:"示例").last!)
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
}
