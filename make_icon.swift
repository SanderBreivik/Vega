import AppKit
let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext
let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
let bg = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
bg.addClip()
NSGradient(colors: [NSColor(red: 0.07, green: 0.10, blue: 0.30, alpha: 1),
                    NSColor(red: 0.35, green: 0.20, blue: 0.85, alpha: 1),
                    NSColor(red: 0.95, green: 0.35, blue: 0.55, alpha: 1)])!
    .draw(in: rect, angle: -55)
// top highlight
NSGradient(colors: [NSColor.white.withAlphaComponent(0.18), .clear])!
    .draw(in: CGRect(x: 100, y: 512, width: 824, height: 412), angle: -90)

// Fork in the road: one path in, three branches out
ctx.setLineCap(.round); ctx.setLineJoin(.round)
let white = NSColor.white
func path(_ pts: [(CGFloat, CGFloat)], ctrl: [(CGFloat, CGFloat)]) -> NSBezierPath {
    let p = NSBezierPath(); p.move(to: NSPoint(x: pts[0].0, y: pts[0].1))
    p.curve(to: NSPoint(x: pts[1].0, y: pts[1].1),
            controlPoint1: NSPoint(x: ctrl[0].0, y: ctrl[0].1),
            controlPoint2: NSPoint(x: ctrl[1].0, y: ctrl[1].1)); return p
}
let stem = NSBezierPath(); stem.move(to: NSPoint(x: 512, y: 215)); stem.line(to: NSPoint(x: 512, y: 470))
let left  = path([(512, 470), (305, 770)], ctrl: [(512, 600), (305, 620)])
let right = path([(512, 470), (719, 770)], ctrl: [(512, 600), (719, 620)])
let mid   = path([(512, 470), (512, 790)], ctrl: [(512, 560), (512, 700)])
white.withAlphaComponent(0.45).setStroke()
for p in [stem, left, right] { p.lineWidth = 58; p.lineCapStyle = .round; p.stroke() }
white.setStroke()
mid.lineWidth = 58; mid.lineCapStyle = .round; mid.stroke()
stem.lineWidth = 58; stem.stroke()
// end caps
for (x, y, a) in [(305.0, 770.0, 0.45), (719.0, 770.0, 0.45), (512.0, 800.0, 1.0)] {
    white.withAlphaComponent(a).setFill()
    NSBezierPath(ovalIn: CGRect(x: x - 52, y: y - 52, width: 104, height: 104)).fill()
}
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
