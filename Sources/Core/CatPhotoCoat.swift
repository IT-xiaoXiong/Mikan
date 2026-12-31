import Foundation
import simd

// 照片提供可编辑的毛色草稿。保留姓名、瞳色、毛长、饰品和性格。
struct CatPhotoCoat: Equatable {
    let pattern: CatPattern
    let fur: RGBColor
    let stripe: RGBColor
    let stripe2: RGBColor
    let socks: Bool

    func apply(to cat: inout CustomCatRecipe) {
        cat.pattern = pattern
        cat.fur = fur
        cat.pat1 = stripe
        cat.pat2 = stripe2
        cat.socks = socks
        cat.whiteChin = socks
    }

    // 以亮度分位取代表色，避免把白色高光、胡须或黑色瞳孔直接当作一块花纹。
    static func classify(_ pixels: [V3?], side: Int, centered: Bool = false) -> Self? {
        guard side > 0, pixels.count == side*side else { return nil }
        func light(_ c: V3) -> Float { simd_dot(c,V3(0.25,0.60,0.15)) }
        func white(_ c: V3) -> Bool { c.min() > 0.66 && c.max()-c.min() < 0.16 }
        var samples = [V3]()
        var cuts = 0, pairs = 0, lowerWhite = 0, faceDark = 0, faceCount = 0
        for i in pixels.indices {
            guard let color = pixels[i] else { continue }
            let x = i%side, y = i/side
            if centered && (abs(x-side/2) > side/3 || abs(y-side/2) > side/3) { continue }
            samples.append(color)
            if abs(x-side/2) < side/5 && abs(y-side/3) < side/6 {
                faceCount += 1
                if color.max() < 0.34 { faceDark += 1 }
            }
            if y >= side/2 && white(color) { lowerWhite += 1 }
            // 虎斑会在多个方向反复出现明暗交替，单一色块边界不会构成峰谷。
            for step in [3,3*side] {
                if step == 3 && (x < 3 || x >= side-3) { continue }
                guard i >= step, i+step < pixels.count, let a = pixels[i-step], let b = pixels[i+step] else { continue }
                pairs += 1
                let left = light(a)-light(color), right = light(b)-light(color)
                if left*right > 0 && min(abs(left),abs(right)) > 0.105 { cuts += 1 }
            }
        }
        guard !samples.isEmpty else { return nil }
        samples.sort { light($0) < light($1) }
        let size = Float(samples.count)
        func mean(_ colors: [V3], _ low: Float, _ high: Float) -> V3 {
            let start = Int(low*Float(colors.count))
            let end = max(start+1,Int(high*Float(colors.count)))
            return colors[start..<end].reduce(V3.zero,+)/Float(end-start)
        }
        func rgb(_ value: V3) -> RGBColor { RGBColor(r:value.x,g:value.y,b:value.z) }

        let pale = samples.filter(white)
        let dark = samples.filter { $0.max() < 0.34 }
        let ginger = samples.filter { $0.x > 0.52 && $0.x-$0.z > 0.24 && $0.y-$0.z > 0.045 }
        let whiteShare = Float(pale.count)/size, darkShare = Float(dark.count)/size
        let orangeShare = Float(ginger.count)/size
        let hasWhite = whiteShare > 0.12, hasDark = darkShare > 0.09
        let mask = Float(faceDark)/Float(max(1,faceCount))
        let bands = Float(cuts)/Float(max(1,pairs))
        let shade = mean(samples,0.06,0.20)
        let mid = mean(samples,0.32,0.68)
        let highlight = mean(samples,0.74,0.92)
        let contrast = light(highlight)-light(shade)
        let pattern: CatPattern
        var base = mid, first = shade
        var second: V3?
        if hasWhite && hasDark && orangeShare > 0.12 && bands < 0.10 {
            pattern = .calico
            base = mean(pale,0.3,0.9)
            first = mean(ginger,0.2,0.8)
            second = mean(dark,0.12,0.75)
        } else if contrast < 0.16 || (darkShare > 0.50 && !hasWhite && orangeShare < 0.1) {
            pattern = .solid
        } else if light(mid) > 0.58 && hasDark && mask > 0.56 && mask > 2*darkShare {
            // 重点色的深色集中在脸部，双色猫的大块深色也会分布在身体上。
            pattern = .colorpoint
            base = mean(samples,0.55,0.85)
            first = mean(dark,0.1,0.75)
        } else if whiteShare > 0.84 {
            pattern = .solid
        } else if whiteShare < 0.60 && (bands > 0.09 || (bands > 0.065 && orangeShare > 0.4)) {
            // Use the Li Hua pattern only for repeated dark bands over a
            // brown-grey coat. Orange and low-contrast tabbies keep their style.
            let brown = highlight.x > highlight.y && highlight.y > highlight.z &&
                highlight.x-highlight.z > 0.066 && highlight.x-highlight.z < 0.245
            if brown && hasDark && bands > 0.09 && contrast > 0.24 {
                pattern = .lihua
                base = highlight
                first = mean(dark,0.17,0.68)
            } else {
                pattern = .tabby
                base = orangeShare > 0.4 ? mean(ginger,0.55,0.91) : mean(samples,0.49,0.78)
            }
        } else if hasWhite && (hasDark || contrast > 0.45) {
            pattern = .bicolor
            base = mean(pale,0.42,0.98)
            first = mean(samples,0.03,0.19)
        } else {
            pattern = .shaded
            base = highlight
            first = mean(samples,0.17,0.32)
        }
        if simd_distance(base,first) < 0.13 {
            first = light(base) > 0.4 ? base*0.62 : blend(base,V3(repeating:1),0.3)
        }
        return CatPhotoCoat(pattern:pattern,fur:rgb(base),stripe:rgb(first),stripe2:rgb(second ?? first*0.62),
                            socks:hasWhite && Float(lowerWhite)/size > 0.05)
    }
}
