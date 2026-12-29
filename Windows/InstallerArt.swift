import AppKit

// The installer uses the same icon and warm preview background as the desktop app.
// Produce uncompressed Win32 bitmaps so NSIS and the shell need no image codecs.
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let icon = NSImage(contentsOf:root.appendingPathComponent("icon.iconset/icon_256x256.png"))!

extension Data {
    mutating func le(_ value: Int, _ width: Int = 4) {
        for shift in 0..<width { append(UInt8(truncatingIfNeeded:value >> (8*shift))) }
    }
}

func bitmap(_ w: Int, _ h: Int, alpha: Bool, drawing: (CGContext) -> Void) -> Data {
    precondition(w % 32 == 0 || (!alpha && w % 4 == 0))
    let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:c,flipped:false)
    c.interpolationQuality = .high
    drawing(c)
    c.flush()
    NSGraphicsContext.restoreGraphicsState()
    var bytes = Data()
    if !alpha {
        bytes.append(contentsOf:[0x42,0x4d])
        bytes.le(54+w*h*3); bytes.le(0); bytes.le(54)
    }
    bytes.le(40); bytes.le(w); bytes.le(alpha ? 2*h : h)
    bytes.le(1,2); bytes.le(alpha ? 32 : 24,2)
    bytes.append(Data(count:24))
    let p = c.data!.assumingMemoryBound(to:UInt8.self)
    var mask = Data(count:w*h/8)
    for i in 0..<w*h {
        let offset = ((h-1-i/w)*w+i%w)*4
        let a = Int(p[offset+3])
        for ch in [2,1,0] {
            bytes.append(UInt8(clamping:(Int(p[offset+ch])*255+a/2)/max(1,a)))
        }
        if alpha {
            bytes.append(UInt8(a))
            if a==0 { mask[i/8] |= UInt8(0x80 >> (i%8)) }
        }
    }
    if alpha { bytes.append(mask) }
    return bytes
}

let sizes = [32,64,128]
var ico = Data(), images = Data()
ico.le(0,2); ico.le(1,2); ico.le(sizes.count,2)
for size in sizes {
    let dib = bitmap(size,size,alpha:true) { _ in
        icon.draw(in:NSRect(x:0,y:0,width:size,height:size))
    }
    ico.le(size,1); ico.le(size,1); ico.le(0,2); ico.le(1,2); ico.le(32,2)
    ico.le(dib.count); ico.le(6+sizes.count*16+images.count)
    images.append(dib)
}
try (ico+images).write(to:root.appendingPathComponent("Mikan.ico"))

let art = bitmap(328,628,alpha:false) { c in
    c.scaleBy(x:2,y:2)
    NSGradient(starting:NSColor(srgbRed:1,green:0.98,blue:0.94,alpha:1),
               ending:NSColor(srgbRed:1,green:0.82,blue:0.69,alpha:1))!
        .draw(in:NSRect(x:0,y:0,width:164,height:314),angle:-66)
    func track(_ x: CGFloat, _ y: CGFloat, _ turn: CGFloat) {
        c.saveGState()
        c.translateBy(x:x,y:y); c.rotate(by:turn)
        c.setFillColor(NSColor(srgbRed:0.74,green:0.30,blue:0.10,alpha:0.17).cgColor)
        c.fillEllipse(in:CGRect(x:-7,y:-6,width:14,height:9))
        for n in [-3,-1,1,3] {
            c.fillEllipse(in:CGRect(x:CGFloat(n)*2.7-2,y:abs(n)==3 ? 1:5,width:4.6,height:6.3))
        }
        c.restoreGState()
    }
    track(26,19,0.12); track(60,43,-0.5); track(54,80,0.05)
    track(119,259,-0.6); track(121,297,0.06)
    c.setFillColor(NSColor.white.withAlphaComponent(0.52).cgColor)
    c.fillEllipse(in:CGRect(x:16,y:114,width:132,height:132))
    icon.draw(in:NSRect(x:26,y:124,width:112,height:112))
    let style: [NSAttributedString.Key:Any] = [
        .font:NSFont.systemFont(ofSize:23,weight:.bold),
        .foregroundColor:NSColor(srgbRed:0.24,green:0.18,blue:0.14,alpha:1)]
    let title = "Mikan" as NSString
    title.draw(at:NSPoint(x:82-title.size(withAttributes:style).width/2,y:97),withAttributes:style)
}
try art.write(to:root.appendingPathComponent("welcome.bmp"))
