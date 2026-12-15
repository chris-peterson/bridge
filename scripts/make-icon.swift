// Draws Bridge's app icon: a terminal card with the stacked tab sidebar beside it, the tabs in
// beacon's colors. Usage: swift scripts/make-icon.swift <out.png> [--dev]
// With --dev, a "DEV" band across the bottom tells Bridge Dev from Bridge in the Dock.
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
        green: CGFloat((hex >> 8) & 0xff) / 255,
        blue: CGFloat(hex & 0xff) / 255,
        alpha: alpha
    )
}

let size: CGFloat = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// The macOS icon grid: an 824pt body inset 100pt, with a soft drop shadow.
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let squircle = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
color(0x1b1c25).setFill()
squircle.fill()
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.saveGraphicsState()
squircle.addClip()
NSGradient(starting: color(0x34364a), ending: color(0x181922))!.draw(in: body, angle: -90)

// Terminal card.
let card = NSRect(x: 392, y: 172, width: 460, height: 680)
color(0x282a36).setFill()
NSBezierPath(roundedRect: card, xRadius: 44, yRadius: 44).fill()
color(0xffffff, 0.07).setStroke()
let cardOutline = NSBezierPath(roundedRect: card.insetBy(dx: 2, dy: 2), xRadius: 42, yRadius: 42)
cardOutline.lineWidth = 4
cardOutline.stroke()

// A prompt and a few lines of output.
let prompt = NSBezierPath()
prompt.move(to: NSPoint(x: 444, y: 772))
prompt.line(to: NSPoint(x: 486, y: 742))
prompt.line(to: NSPoint(x: 444, y: 712))
prompt.lineWidth = 20
prompt.lineCapStyle = .round
prompt.lineJoinStyle = .round
color(0x50fa7b).setStroke()
prompt.stroke()
color(0xf8f8f2).setFill()
NSBezierPath(roundedRect: NSRect(x: 512, y: 732, width: 84, height: 20), xRadius: 10, yRadius: 10).fill()
let lines: [(CGFloat, CGFloat, UInt32)] = [(640, 300, 0x6272a4), (590, 240, 0x6272a4), (540, 330, 0x6272a4), (490, 180, 0x8be9fd)]
for (y, width, hex) in lines {
    color(hex, 0.85).setFill()
    NSBezierPath(roundedRect: NSRect(x: 444, y: y, width: width, height: 18), xRadius: 9, yRadius: 9).fill()
}

// Stacked tabs, each with its beacon status dot: selected, working, blocked, idle.
let tabs: [(fill: UInt32, dot: UInt32, selected: Bool)] = [
    (0x44475a, 0xbd93f9, true),
    (0x423730, 0xffb86c, false),
    (0x2e334a, 0xff5555, false),
    (0x2b2d3a, 0x8b8fa0, false),
]
var y: CGFloat = 724
for tab in tabs {
    let rect = NSRect(x: 172, y: y, width: 188, height: 112)
    color(tab.fill).setFill()
    let pill = NSBezierPath(roundedRect: rect, xRadius: 26, yRadius: 26)
    pill.fill()
    if tab.selected {
        color(0xbd93f9, 0.8).setStroke()
        pill.lineWidth = 6
        pill.stroke()
    }
    color(tab.dot).setFill()
    NSBezierPath(ovalIn: NSRect(x: rect.minX + 24, y: rect.midY + 6, width: 24, height: 24)).fill()
    color(0xf8f8f2, tab.selected ? 0.95 : 0.7).setFill()
    NSBezierPath(roundedRect: NSRect(x: rect.minX + 62, y: rect.midY + 8, width: 96, height: 18), xRadius: 9, yRadius: 9).fill()
    color(0xa9adc1, 0.55).setFill()
    NSBezierPath(roundedRect: NSRect(x: rect.minX + 62, y: rect.midY - 26, width: 70, height: 14), xRadius: 7, yRadius: 7).fill()
    y -= 136
}

if CommandLine.arguments.contains("--dev") {
    let band = NSRect(x: body.minX, y: body.minY, width: body.width, height: 150)
    color(0xffb86c).setFill()
    band.fill()
    let label = NSAttributedString(string: "DEV", attributes: [
        .font: NSFont.systemFont(ofSize: 96, weight: .heavy),
        .foregroundColor: color(0x1b1c25),
        .kern: 12,
    ])
    let labelSize = label.size()
    label.draw(at: NSPoint(x: band.midX - labelSize.width / 2, y: band.midY - labelSize.height / 2 + 4))
}
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.restoreGraphicsState()
let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first(where: { !$0.hasPrefix("--") }) ?? "AppIcon.png")
try! rep.representation(using: .png, properties: [:])!.write(to: out)
print("wrote \(out.path)")
