// Renders docs/img/og.png, the 1200×630 social preview, from docs/img/popup.jpg.
// Usage: swift scripts/render-og.swift
import AppKit

let W: CGFloat = 1200, H: CGFloat = 630
let bg = NSColor(red: 0.02, green: 0.02, blue: 0.024, alpha: 1)
let image = NSImage(size: NSSize(width: W, height: H))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// Near-black background with a green glow top right and a faint grid.
bg.setFill()
NSRect(x: 0, y: 0, width: W, height: H).fill()
let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                      colors: [NSColor(red: 0.37, green: 0.82, blue: 0.48, alpha: 0.32).cgColor, NSColor.clear.cgColor] as CFArray,
                      locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 980, y: 640), startRadius: 0, endCenter: CGPoint(x: 980, y: 640), endRadius: 700, options: [])
NSColor.white.withAlphaComponent(0.035).setFill()
for x in stride(from: CGFloat(0), to: W, by: 48) { NSRect(x: x, y: 0, width: 1, height: H).fill() }
for y in stride(from: CGFloat(0), to: H, by: 48) { NSRect(x: 0, y: y, width: W, height: 1).fill() }

// The triangle and a usage gauge, as in the menu bar.
let tri = NSBezierPath()
tri.move(to: NSPoint(x: 72, y: H - 112)); tri.line(to: NSPoint(x: 96, y: H - 70)); tri.line(to: NSPoint(x: 120, y: H - 112)); tri.close()
NSColor.white.setFill(); tri.fill()

/// Draws text whose top edge sits at `top` (measured from the bottom, as AppKit does).
func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, _ x: CGFloat, _ top: CGFloat, width: CGFloat = 640) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let style = NSMutableParagraphStyle(); style.lineHeightMultiple = 0.92
    let string = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style, .kern: -size * 0.03])
    let height = ceil(string.boundingRect(with: NSSize(width: width, height: 1000), options: .usesLineFragmentOrigin).height)
    string.draw(in: NSRect(x: x, y: top - height, width: width, height: height))
}
let ink = NSColor(red: 0.96, green: 0.96, blue: 0.96, alpha: 1)
let muted = NSColor(red: 0.63, green: 0.63, blue: 0.67, alpha: 1)
let green = NSColor(red: 0.56, green: 0.90, blue: 0.63, alpha: 1)
text("Vercel Status", 32, .semibold, ink, 138, H - 72)
text("See the bill", 70, .heavy, ink, 68, H - 190, width: 740)
text("before it's a bill.", 70, .heavy, green, 68, H - 262, width: 740)

// The popup, fading at the bottom.
if let popup = NSImage(contentsOfFile: "docs/img/popup.jpg") {
    let w: CGFloat = 380, h = w * popup.size.height / popup.size.width
    ctx.saveGState()
    ctx.translateBy(x: 780, y: H - 40)
    let rect = NSRect(x: 0, y: -h, width: w, height: h)
    let path = NSBezierPath(roundedRect: rect, xRadius: 18, yRadius: 18)
    ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 60, color: NSColor.black.withAlphaComponent(0.85).cgColor)
    NSColor.black.setFill(); path.fill()
    ctx.setShadow(offset: .zero, blur: 0)
    path.addClip()
    popup.draw(in: rect)
    ctx.restoreGState()
}
let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                      colors: [bg.cgColor, bg.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(fade, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 170), options: [])
text("Usage credit, pace, spending movers, traffic and\ndeployments, in your Mac's menu bar.", 25, .regular, muted, 72, H - 400)
text("Free · macOS 14+ · Unofficial, not affiliated with Vercel", 18, .medium, NSColor(red: 0.42, green: 0.42, blue: 0.45, alpha: 1), 72, 78)

image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
rep.draw(in: NSRect(x: 0, y: 0, width: W, height: H))
NSGraphicsContext.restoreGraphicsState()
try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/img/og.png"))
print("wrote docs/img/og.png \(out.pixelsWide)x\(out.pixelsHigh)")
