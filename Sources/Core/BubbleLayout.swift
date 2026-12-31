import Foundation

extension ActivityPose {
    var hasBottomPanel: Bool { keyboard.reveal > 0.05 || workPanel.reveal > 0.05 }
}

// 坐标向上，矩形为左、下、右、上。cardSize 已含尖角，visibleFrame 已扣除屏幕边距。
struct BubbleClearance {
    enum Tail: Int { case none, bottom, top, left, right }
    let catBounds: V4
    let cardOrigin: V2
    let tail: Tail
    let tip: Float
    let bottomGap: Float

    init(catCenter c: V2, effectiveSize size: Float, hasHat: Bool, hasBottomPanel: Bool,
         onTop: Bool, pinned: Bool,
         cardSize card: V2, visibleFrame frame: V4, topLimitY: Float) {
        // 面板展开时为五行键帽、底座和描边留出空间，收起时按脚掌下沿停靠。
        bottomGap = hasBottomPanel ? 8 : 6
        let bottom = c.y - (hasBottomPanel ? 0.72 : 0.48)*size
        let cat = V4(c.x-0.78*size,bottom,c.x+0.78*size,c.y+(hasHat ? 0.92 : 0.80)*size)
        catBounds = cat
        let right = max(frame.x,frame.z-card.x)
        let upper = max(frame.y,min(frame.w,topLimitY)-card.y)
        let x = min(right,max(frame.x,c.x-card.x/2))
        let y = min(upper,max(frame.y,c.y-card.y/2))
        let above = cat.w+8, below = cat.y-bottomGap-card.y
        if pinned {
            cardOrigin = V2(right,upper)
            tail = .none
        } else if onTop {
            cardOrigin = V2(x,max(frame.y,min(upper,below)))
            tail = .top
        } else if above <= upper {
            cardOrigin = V2(x,above)
            tail = .bottom
        } else if below >= frame.y {
            cardOrigin = V2(x,below)
            tail = .top
        } else if cat.z+8 <= right {
            cardOrigin = V2(cat.z+8,y)
            tail = .left
        } else if cat.x-8-card.x >= frame.x {
            cardOrigin = V2(cat.x-8-card.x,y)
            tail = .right
        } else {
            // 四面均不足时，角落中选重叠面积最小的位置，不画误导性的尖角。
            func overlap(_ p: V2) -> Float {
                let width = max(0,min(p.x+card.x,cat.z)-max(p.x,cat.x))
                return width*max(0,min(p.y+card.y,cat.w)-max(p.y,cat.y))
            }
            let corners = [V2(frame.x,upper),V2(right,upper),V2(frame.x,frame.y),V2(right,frame.y)]
            cardOrigin = corners.min { overlap($0) < overlap($1) }!
            tail = .none
        }
        tip = min(card.x-36,max(28,c.x-cardOrigin.x))
    }
}
