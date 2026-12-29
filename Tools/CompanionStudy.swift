import AppKit

extension StudioMain {
    static func activities(movie: Bool) throws {
        let actions: [Pastime] = [.keyboard,.wash,.hunt,.puff,.loaf,.nuzzle]
        let studio = try Studio(560)
        var options = Options()
        options.coatIndex = Coat.ginkgo.rawValue
        if !movie {
            let sheet = Canvas(5*275,6*275)
            sheet.wash(0xF9F4E9,0xD7ECE6)
            for (row,action) in actions.enumerated() {
                var preview = ActivityPreview()
                let frames = [[43,77,130,207,268],[28,52,92,118,141],[14,47,78,93,120],
                              [8,30,71,157,195],[10,36,56,87,144],[0,28,53,76,92]][row]
                for f in 0...frames.last! {
                    let p = preview.sample(action,time:Float(f)/60)
                    if let column=frames.firstIndex(of:f) {
                        sheet.cg.draw(try studio.render(p,options),in:CGRect(x:column*275,y:(5-row)*275,width:275,height:275))
                    }
                }
            }
            try png(sheet.cg.makeImage()!, ".build/activities.png")
            return
        }
        let titles = ["一起敲键盘","舔爪洗脸","扑一颗小星星","老吴！嚼两下，回满血","把小爪子藏好","蹭一蹭"]
        let canvas = Canvas(896,704)
        for (i,action) in actions.enumerated() {
            var preview = ActivityPreview()
            for f in 0..<[385,290,210,274,174,158][i] {
                try autoreleasepool {
                    let p = preview.sample(action,time:Float(f)/60)
                    canvas.wash(0xFFF9F0,0xE2F0EA)
                    canvas.text("蜜柑  /  小心思",size:21,x:46,y:644,color:0x306961)
                    canvas.text(titles[i],size:24,x:448,y:58,color:0x503B33,centered:true)
                    canvas.cg.draw(try studio.render(p,options),in:CGRect(x:168,y:75,width:560,height:560))
                    FileHandle.standardOutput.write(Data(bytesNoCopy:canvas.cg.data!,count:896*704*4,deallocator:.none))
                }
            }
        }
        try interactionMovie(studio,canvas:canvas)
    }

    // Feed only simulated input through the same director, path and paw solver
    // used on the desktop. No keyboard or pointer is sampled by Studio.
    private static func interactionMovie(_ studio: Studio, canvas: Canvas) throws {
        var options = Options()
        options.coatIndex = Coat.ginkgo.rawValue
        options.size = 147
        options.habits.bubbles = .letters
        let area = V4(0,0,896,704)
        let start = V2(318,212)
        var motion = Motion(companionSeed:10)
        for _ in 0..<195 { motion.step(1/60,mouse:start,bounds:area,options:options) }
        let letters: [UInt8] = [13,9,11,1,14,KeyLayout.space,13,5,15,23,KeyLayout.space]
        var key = 0
        for i in 0..<852 {
            try autoreleasepool {
                let t = Float(i)/60
                let mouse = start + V2(351,49)*smooth(10.8,11.67,t)
                if (36...493).contains(i) && (i-36)%18==0 {
                    motion.key(caret:start,glyph:letters[key % letters.count])
                    key += 1
                }
                if (275...368).contains(i) && i%8==0 { motion.scroll(-4,enabled:true) }
                motion.step(1/60,mouse:mouse,bounds:area,options:options)
                canvas.wash(0xFFF9F0,0xE2F0EA)
                canvas.text("蜜柑  /  打字时",size:21,x:46,y:644,color:0x306961)
                let title = t < 4 ? "留出一行，往旁边退几步" : t < 6.2 ? "滚动页面，也不打断它" :
                    t < 8.3 ? "一只爪子，一颗泡泡" : t < 10.8 ? "慢慢把小键盘收起来" : "再逗它，它才跟过来"
                canvas.text(title,size:23,x:448,y:58,color:0x503B33,centered:true)
                let cg = canvas.cg
                cg.setFillColor(canvas.color(0x52716D,0.20))
                cg.fill(CGRect(x:104,y:187,width:652,height:1.5))
                canvas.text(String("hello mikan".prefix(min(11,key))),size:27,x:114,y:205,color:0x475E59,weight:.medium)
                if t < 9.0 && i%58 < 36 {
                    cg.setFillColor(canvas.color(0x148B80))
                    cg.fill(CGRect(x:309,y:204,width:2.0,height:26))
                }
                let rect = CGRect(x:CGFloat(mouse.x)-7,y:CGFloat(mouse.y)-7,width:14,height:14)
                cg.setFillColor(canvas.color(0xFFFFFF)); cg.fillEllipse(in:rect)
                cg.setFillColor(canvas.color(0xDE7335)); cg.fillEllipse(in:rect.insetBy(dx:2,dy:2))
                let size = CGFloat(options.unit * canvasSpan)
                cg.draw(try studio.render(motion.pose, options),in:CGRect(x:CGFloat(motion.center.x)-size/2,
                         y:CGFloat(motion.center.y)-size/2,width:size,height:size))
                FileHandle.standardOutput.write(Data(bytesNoCopy:cg.data!,count:896*704*4,deallocator:.none))
            }
        }
    }
}
