import Foundation
import QuartzCore
import ImageIO
import UniformTypeIdentifiers

@main
struct PropAtlas {
    static func main() throws {
        let base = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let cell = PropFrames.cell
        let columns = PropFrames.columns
        let width = cell*columns, height = cell*PropFrames.rows
        guard let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let layer = WorldPropLayer()
        for row in 0..<PropFrames.rows {
            for col in 0..<columns {
                let item = PropFrames.sample(row:row,column:col)
                let n = PropFrames.index(item)
                if (item.kind == .heart || item.kind == .sunshine) && col > 0 { continue }
                precondition(n == row*columns+col,"Frame mapping \(row),\(col) -> \(n)")
                layer.update(item,scale:1)
                ctx.saveGState()
                ctx.translateBy(x:CGFloat(col*cell+cell/2)-layer.anchorPoint.x*layer.bounds.width,
                                y:CGFloat(height-row*cell-cell/2)-layer.anchorPoint.y*layer.bounds.height)
                layer.draw(in:ctx)
                ctx.restoreGState()
            }
        }
        guard let image=ctx.makeImage(), let dest=CGImageDestinationCreateWithURL(
            base.appendingPathComponent("items.png") as CFURL,UTType.png.identifier as CFString,1,nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest,image,nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        try "#define ITEM_PX \(cell)\n#define ITEM_COLUMNS \(columns)\n#define ITEM_COUNT \(columns*PropFrames.rows)\n"
            .write(to:base.appendingPathComponent("items.h"),atomically:true,encoding:.utf8)
    }
}
