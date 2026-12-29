import AppKit
import simd

// Local review materials. The teaching pointer, independent object layer,
// activity poses and cat are sampled by exactly the same code as Settings.
private struct Scene25 {
    let coat: Coat
    let decoration: Accessory
    let demo: Demo
    let ground: Int
    let accent: Int
    let caption: String
    let tip: String
    let duration: Int
    let hero: Float
    var cycle: PreviewCycle {
        var o=Options(coatIndex:coat.rawValue)
        o.decoration=decoration
        return PreviewCycle(options:o,demo:demo)
    }
}

private extension Canvas {
    func renderPet(_ studio: Studio, _ player: inout PreviewCycle, at seconds: Float,
                   center: V2, side: Float, layer: WorldPropLayer) throws {
        let pose=player.sample(seconds)
        let span=player.span
        cat(try studio.render(pose,player.options,span),center,side)
        if var item=player.previewItem {
            item.position=center+item.position*(side/span)
            item.scale *= side/span
            prop(item,layer:layer)
        }
    }

    func disc(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:Int, opacity:CGFloat=1) {
        cg.setFillColor(self.color(color,opacity))
        cg.fillEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
    }
}

func togetherStudio(movie: Bool) throws {
    let studies: [Scene25] = [
        .init(coat:.toast,decoration:.none,demo:.guidePass,ground:0xFFE7BA,accent:0xA44B21,
              caption:"再传一次！",tip:"迎着毛线球，轻轻拨回去。",duration:342,hero:1.85),
        .init(coat:.cocoa,decoration:.none,demo:.guideCuddle,ground:0xCFE9F4,accent:0x30627A,
              caption:"小心兔子蹬",tip:"顺着背摸下来，再揉揉肚皮。",duration:430,hero:3.59),
        .init(coat:.opal,decoration:.bow,demo:.birdWatch,ground:0xD3EDE1,accent:0x236657,
              caption:"窗外有只鸟",tip:"盯紧它，尾巴尖先动了。",duration:372,hero:2.41),
        .init(coat:.ginkgo,decoration:.none,demo:.flutter,ground:0xF6DEDC,accent:0xA94F56,
              caption:"落在鼻尖上",tip:"先别动，蝴蝶靠过来了。",duration:380,hero:2.58),
        .init(coat:.lilac,decoration:.mandarin,demo:.yawn,ground:0xE9DFF5,accent:0x734F87,
              caption:"有点困了",tip:"耳朵往后收，打个大哈欠。",duration:168,hero:1.20),
        .init(coat:.apricot,decoration:.none,demo:.guideNap,ground:0xFDE5D2,accent:0x9A4E2A,
              caption:"再睡一小会",tip:"慢慢摸过背，留意耳朵。",duration:252,hero:2.16)
    ]
    let s=try Studio(800), layer=WorldPropLayer()
    let cream=0xFFF9EE, cocoa=0x352D29
    try FileManager.default.createDirectory(atPath:"Preview",withIntermediateDirectories:true)
    let sheet=Canvas(1440,970)
    sheet.wash(cream,0xFFFAF3)
    sheet.text("蜜柑",size:57,x:64,y:853,color:cocoa,weight:.heavy)
    sheet.text("M I K A N     /     2.5",size:26,x:207,y:860,color:0xAC5D37,weight:.bold)
    sheet.text("陪它玩一会儿",size:28,x:1182,y:863,color:0x796050)
    let frames=Canvas(1280,720)
    for (i,study) in studies.enumerated() {
        let x=CGFloat(59+448*(i%3)), y=CGFloat(53+388*(1-i/3))
        let rect=CGRect(x:x,y:y,width:425,height:364)
        var pose=study.cycle
        sheet.cg.saveGState()
        sheet.cg.addPath(CGPath(roundedRect:rect,cornerWidth:31,cornerHeight:31,transform:nil))
        sheet.cg.clip()
        sheet.tile(rect,radius:31,color:study.ground)
        sheet.disc(x+213,y+207,130,0xFFFFFF,opacity:0.34)
        try sheet.renderPet(s,&pose,at:study.hero,center:V2(Float(x)+212,Float(y)+207),side:374,layer:layer)
        sheet.text(study.caption,size:30,x:x+31,y:y+31,color:cocoa,weight:.bold)
        sheet.text(study.coat.name,size:22,x:x+367,y:y+34,color:study.accent,centered:true)
        sheet.cg.restoreGState()
        if !movie { continue }
        var player=study.cycle
        for frame in 0..<study.duration {
            try autoreleasepool {
                let time=Float(frame)/60
                frames.wash(cream,cream)
                let g=frames.cg
                g.saveGState()
                let opacity=min(smooth(0,14,Float(frame)),smooth(0,13,Float(study.duration-frame-1)))
                g.setAlpha(CGFloat(opacity))
                g.beginTransparencyLayer(auxiliaryInfo:nil)
                frames.wash(study.ground,study.ground)
                frames.disc(915,367,278,0xFFFFFF,opacity:0.41)
                frames.sprinkle(x:705,y:541,r:19)
                frames.sprinkle(x:1136,y:194,r:14)
                frames.text("蜜柑",size:34,x:83,y:604,color:cocoa,weight:.heavy)
                frames.text("M I K A N   /   2.5",size:20,x:173,y:611,color:study.accent,weight:.bold)
                frames.text(study.coat.name+"    /    "+study.coat.description,size:24,x:86,y:457,color:study.accent)
                frames.text(study.caption,size:67,x:80,y:344,color:cocoa,weight:.heavy)
                frames.text(study.tip,size:29,x:85,y:276,color:cocoa,weight:.medium)
                if study.demo.lesson != nil {
                    frames.disc(98,216,10,0xFF8233)
                    frames.text("跟着橙点试试，不用点击",size:22,x:124,y:208,color:study.accent,weight:.medium)
                }
                let section=CGFloat(i+1)
                for k in 0..<studies.count {
                    let slot=CGRect(x:85+CGFloat(k)*71,y:97,width:60,height:6)
                    frames.tile(slot,radius:3,color:0xFFFFFF,opacity:0.83)
                    let p=k==i ? CGFloat(frame+1)/CGFloat(study.duration) : k<i ? 1 : 0
                    if p>0 { frames.tile(CGRect(x:slot.minX,y:97,width:p*60,height:6),radius:3,color:study.accent) }
                }
                frames.text("0\(Int(section)) / 06",size:18,x:524,y:94,color:study.accent,weight:.bold)
                try frames.renderPet(s,&player,at:time,center:V2(905,360),side:710,layer:layer)
                g.endTransparencyLayer()
                g.restoreGState()
                frames.emit()
            }
        }
    }
    try png(sheet.cg.makeImage()!,"Preview/Mikan-2.5.png")
}
