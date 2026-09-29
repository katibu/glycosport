import AppKit
import CoreText
// app-icon <out.png> <width> <height> 0 <roundness>: opaque app icon (no alpha, as the App Store requires)
let a = CommandLine.arguments
let W = Double(a[2])!, H = Double(a[3])!, withName = a[4] == "1"
let fonts = "/Users/victor/Documents/Glycosport/ios/App/Glycosport/Fonts/"
for f in ["IBMPlexSans-SemiBold.ttf", "IBMPlexSans-Medium.ttf"] {
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: fonts + f) as CFURL, .process, nil)
}
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// Work top-down like the sketch.
ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)
ctx.setFillColor(CGColor(srgbRed: 0x0E/255, green: 0x13/255, blue: 0x11/255, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
let clay = CGColor(srgbRed: 0xC2/255, green: 0x7A/255, blue: 0x56/255, alpha: 1)
// arg 6: which parts of the name are clay: "none", "glyco" or "glyco+bar"
let tint = a.count > 6 ? a[6] : "none"
ctx.setFillColor(white)
let u = W / 1024   // unit: 1/1024 of the width
// The bar sits exactly at mid-height of the mark's square; plenty of air above.
let barW = 500 * u, barH = 54 * u
let midY = withName ? W / 2 + 60 * u : H / 2
let bar = CGRect(x: (W - barW) / 2, y: midY - barH / 2, width: barW, height: barH)
ctx.addPath(CGPath(roundedRect: bar, cornerWidth: 10 * u, cornerHeight: 10 * u, transform: nil)); ctx.fillPath()
// Fulcrum drop: a triangle standing on its base, apex holding the bar.
// roundness 0 = crisp triangle, 1 = very soft base corners.
let roundness = a.count > 5 ? Double(a[5])! : 0.5
let s = 112 * u, cx = W / 2, tip = bar.maxY
let h = 3.0 * s, w = 1.3 * s
let apex = CGPoint(x: cx, y: tip)
let left = CGPoint(x: cx - w, y: tip + h), right = CGPoint(x: cx + w, y: tip + h)
let corner = (14 + 96 * roundness) * u
let drop = CGMutablePath()
drop.move(to: CGPoint(x: cx, y: tip + h))
drop.addArc(tangent1End: right, tangent2End: apex, radius: corner)
drop.addArc(tangent1End: apex, tangent2End: left, radius: 3 * u)
drop.addArc(tangent1End: left, tangent2End: right, radius: corner)
drop.closeSubpath()
ctx.addPath(drop); ctx.fillPath()
let cy = tip + 1.9 * s
if withName {
    // SPORT large; GLYCO smaller and top-aligned with it; under GLYCO a bar
    // that ends on SPORT's baseline, echoing the beam of the mark.
    func font(_ size: Double) -> CTFont { CTFontCreateWithName("IBMPlexSans-SmBld" as CFString, size, nil) }
    func line(_ text: String, _ f: CTFont, kern: Double, color: CGColor) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .init(kCTFontAttributeName as String): f, .init(kCTForegroundColorAttributeName as String): color,
            .kern: kern]))
    }
    let big = font(150 * u), small = font(92 * u)
    let bigCap = CTFontGetCapHeight(big), smallCap = CTFontGetCapHeight(small)
    let sport = line("SPORT", big, kern: 8 * u, color: tint == "text" ? clay : white)
    let glyco = line("GLYCO", small, kern: 6 * u, color: tint == "none" ? white : clay)
    let sportW = CTLineGetTypographicBounds(sport, nil, nil, nil), glycoW = CTLineGetTypographicBounds(glyco, nil, nil, nil) - 6 * u
    let gap = 14 * u
    let totalW = glycoW + gap + sportW
    let x0 = (W - totalW) / 2
    let baseline = cy + 1.1 * s + 250 * u              // SPORT's baseline
    let capTop = baseline - bigCap                       // shared top line
    let glycoBaseline = capTop + smallCap
    ctx.saveGState(); ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    ctx.textPosition = CGPoint(x: x0, y: glycoBaseline); CTLineDraw(glyco, ctx)
    ctx.textPosition = CGPoint(x: x0 + glycoW + gap, y: baseline); CTLineDraw(sport, ctx)
    ctx.restoreGState()
    let barTop = glycoBaseline + 16 * u
    ctx.setFillColor(tint == "glyco+bar" ? clay : white)
    ctx.fill(CGRect(x: x0, y: barTop, width: glycoW, height: baseline - barTop))
}
try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[1]))
