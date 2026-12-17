import AppKit
let n = 1024
let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: n, height: n))
let colors: [(CGFloat, CGFloat, CGFloat)] = [(0.86,0.27,0.22),(0.95,0.62,0.2),(0.95,0.82,0.35),
    (0.25,0.62,0.4),(0.2,0.55,0.75),(0.28,0.36,0.68),(0.75,0.6,0.45),(0.6,0.6,0.62),(0.9,0.9,0.88)]
/// Pushes the chromatic tiles toward vivid; near-grays stay neutral.
func vivid(_ c: (CGFloat, CGFloat, CGFloat)) -> (CGFloat, CGFloat, CGFloat) {
    let color = NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
    var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    color.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
    guard sat > 0.15 else { return c }
    let out = NSColor(hue: h, saturation: min(sat * 1.45, 1), brightness: min(b * 1.06, 1), alpha: 1)
    return (out.redComponent, out.greenComponent, out.blueComponent)
}
for (i, c) in colors.map(vivid).enumerated() {
    let rect = CGRect(x: 152 + (i % 3) * 248, y: 152 + (2 - i / 3) * 248, width: 224, height: 224)
    ctx.setFillColor(CGColor(red: c.0, green: c.1, blue: c.2, alpha: 1))
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 36, cornerHeight: 36, transform: nil))
    ctx.fillPath()
}
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
