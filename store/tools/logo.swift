import AppKit
import CoreText
// logo <out.png> <width> <height> <icon|lockup> <rect|circle|none|opaque> <white|clay|ink> [scale]
// "opaque" is a rect without an alpha channel, as the App Store requires for app icons.
// The mark: a white beam balanced on a soft triangular drop. The lockup adds
// GLYCO (small, top-aligned) over a white bar ending on SPORT's baseline.
let a = CommandLine.arguments
let W = Double(a[2])!, H = Double(a[3])!, lockup = a[4] == "lockup", circle = a[5] == "circle", bare = a[5] == "none", opaque = a[5] == "opaque"
let clayName = a[6] == "clay", scale = a.count > 7 ? Double(a[7])! : 1
CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "ios/App/Glycosport/Fonts/IBMPlexSans-SemiBold.ttf") as CFURL, .process, nil)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast).rawValue)!
ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)
// "ink" draws the whole logo in charcoal #2A2E30 on a white ground (the web favicons).
let ground = a[6] == "ink" ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) : CGColor(srgbRed: 0x0E/255, green: 0x13/255, blue: 0x11/255, alpha: 1)
let fg = a[6] == "ink" ? CGColor(srgbRed: 0x2A/255, green: 0x2E/255, blue: 0x30/255, alpha: 1) : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
let clay = CGColor(srgbRed: 0xC2/255, green: 0x7A/255, blue: 0x56/255, alpha: 1)
ctx.setFillColor(ground)
if bare {} else if circle { ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: W, height: H)) } else { ctx.fill(CGRect(x: 0, y: 0, width: W, height: H)) }
let u = min(W, H) / 1024 * scale
// Metrics in units: beam 500×54, drop 336 tall, name baseline 250 below the drop.
let barW = 500 * u, barH = 54 * u, s = 112 * u, dropH = 3 * s, nameGap = 250 * u
let block = lockup ? barH + dropH + nameGap : 0
// The beam sits at mid-height, so all the air is above; the name follows
// right under the drawing.
let barTop = H / 2 - barH / 2
let cx = W / 2
ctx.setFillColor(fg)
let bar = CGRect(x: cx - barW / 2, y: barTop, width: barW, height: barH)
ctx.addPath(CGPath(roundedRect: bar, cornerWidth: 10 * u, cornerHeight: 10 * u, transform: nil)); ctx.fillPath()
// Soft triangle standing on its base, apex holding the beam.
let tip = bar.maxY, w = 1.3 * s, corner = 52.4 * u
let apex = CGPoint(x: cx, y: tip), left = CGPoint(x: cx - w, y: tip + dropH), right = CGPoint(x: cx + w, y: tip + dropH)
let drop = CGMutablePath()
drop.move(to: CGPoint(x: cx, y: tip + dropH))
drop.addArc(tangent1End: right, tangent2End: apex, radius: corner)
drop.addArc(tangent1End: apex, tangent2End: left, radius: 3 * u)
drop.addArc(tangent1End: left, tangent2End: right, radius: corner)
drop.closeSubpath(); ctx.addPath(drop); ctx.fillPath()
if lockup {
    func font(_ size: Double) -> CTFont { CTFontCreateWithName("IBMPlexSans-SmBld" as CFString, size, nil) }
    let nameColor = clayName ? clay : fg
    func line(_ t: String, _ f: CTFont, _ kern: Double) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [
            .init(kCTFontAttributeName as String): f, .init(kCTForegroundColorAttributeName as String): nameColor, .kern: kern]))
    }
    let big = font(150 * u), small = font(92 * u)
    let sport = line("SPORT", big, 8 * u), glyco = line("GLYCO", small, 6 * u)
    let sportW = CTLineGetTypographicBounds(sport, nil, nil, nil), glycoW = CTLineGetTypographicBounds(glyco, nil, nil, nil) - 6 * u
    let gap = 14 * u, x0 = cx - (glycoW + gap + sportW) / 2
    // The name always follows right under the drawing, at a fixed distance.
    let baseline = tip + dropH + nameGap
    let glycoBaseline = baseline - CTFontGetCapHeight(big) + CTFontGetCapHeight(small)
    ctx.saveGState(); ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    ctx.textPosition = CGPoint(x: x0, y: glycoBaseline); CTLineDraw(glyco, ctx)
    ctx.textPosition = CGPoint(x: x0 + glycoW + gap, y: baseline); CTLineDraw(sport, ctx)
    ctx.restoreGState()
    ctx.setFillColor(fg)
    let barTopName = glycoBaseline + 16 * u
    ctx.fill(CGRect(x: x0, y: barTopName, width: glycoW, height: baseline - barTopName))
}
try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[1]))
