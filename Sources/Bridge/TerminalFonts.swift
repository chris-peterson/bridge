import AppKit

/// The terminal fonts the settings page offers (SETTINGS-11): a short list, each with why it's
/// there, rather than every monospaced face on the Mac. The ones macOS or Bridge supply always
/// show; the rest only once someone has installed them.
enum TerminalFonts {
    struct Entry: Equatable {
        /// The family, as macOS names it.
        let family: String
        let maker: String
        let year: Int
        /// Why it's on the list, in a sentence.
        let why: String
        let source: Source
    }

    enum Source: Equatable {
        case macOS, bridge, installed

        var label: String {
            switch self {
            case .macOS: return "Comes with macOS"
            case .bridge: return "Comes with Bridge"
            case .installed: return "Installed"
            }
        }
    }

    /// The font Bridge draws with when config.kdl names none: it comes with Bridge, so every
    /// Mac has it, it has a true italic, and it was drawn for reading code.
    static let defaultFamily = "JetBrains Mono"
    static let defaultFace = "JetBrainsMono-Regular"

    static let catalog: [Entry] = [
        .init(family: "JetBrains Mono", maker: "JetBrains", year: 2020,
              why: "Bridge's default: a tall lowercase, even shapes, and a true italic, drawn for long hours of reading code.",
              source: .bridge),
        .init(family: "Fira Code", maker: "Nikita Prokopov", year: 2014,
              why: "Mozilla's Fira Mono with the ligatures that made them common; warmer than JetBrains Mono.",
              source: .bridge),
        .init(family: "PT Mono", maker: "ParaType", year: 2012,
              why: "Wide and calm, with open shapes; Bridge's default before JetBrains Mono. No italic.",
              source: .macOS),
        .init(family: "Menlo", maker: "Apple", year: 2009,
              why: "Xcode's font for years, from the Bitstream Vera and DejaVu line; plain and familiar.",
              source: .macOS),
        .init(family: "Cascadia Code", maker: "Microsoft", year: 2019,
              why: "Windows Terminal's default, with a cursive italic that sets comments apart.",
              source: .installed),
        .init(family: "IBM Plex Mono", maker: "IBM", year: 2017,
              why: "Slab-like serifs on i, l, and r; reads more like print than most coding fonts.",
              source: .installed),
        .init(family: "Source Code Pro", maker: "Adobe", year: 2012,
              why: "Light, open, and neutral; a widely used, safe choice.",
              source: .installed),
        .init(family: "Iosevka", maker: "Belleve Invis", year: 2015,
              why: "Narrow, so more columns fit across a split pane.",
              source: .installed),
        .init(family: "Hack", maker: "Source Foundry", year: 2015,
              why: "Tuned for small sizes on screen; sturdy and plain.",
              source: .installed),
        .init(family: "Monaspace Neon", maker: "GitHub Next", year: 2023,
              why: "Texture healing evens out crowded letters, like an m beside an i.",
              source: .installed),
    ]

    /// An entry with the face that names it in config.kdl.
    struct Offered: Equatable {
        let entry: Entry
        /// The regular face's PostScript name, which config.kdl's `font` takes.
        let postScriptName: String
    }

    /// The catalog's fonts this Mac can draw, in the catalog's order, each by its regular face.
    static func offered(resolve: (String) -> String? = regularFace) -> [Offered] {
        catalog.compactMap { entry in resolve(entry.family).map { Offered(entry: entry, postScriptName: $0) } }
    }

    /// The upright, regular-weight face of `family`, or nil when it isn't available.
    static func regularFace(_ family: String) -> String? {
        NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 15)?.fontName
    }
}

/// A few lines of terminal drawn in a font, for the settings page's font list (SETTINGS-11).
/// Drawn here rather than in the page, since the page's web view can't see the fonts Bridge
/// registers for itself.
@MainActor
enum FontPreview {
    /// Each line is its runs: text and its Dracula color, italic where `italic` says.
    private static let lines: [[(text: String, color: UInt32, italic: Bool)]] = [
        [("➜ ", 0x50fa7b, false), ("bridge ", 0x8be9fd, false), ("git:(", 0xff79c6, false), ("main", 0xffb86c, false), (") ", 0xff79c6, false), ("ls -la", 0xf8f8f2, false)],
        [("0O Il1| {}[] ", 0xf8f8f2, false), ("=> != <= ->", 0xff79c6, false)],
        [("if ", 0xff79c6, false), ("n >= ", 0xf8f8f2, false), ("1.5", 0xbd93f9, false), (" { go() } ", 0xf8f8f2, false), ("// done", 0x6272a4, true)],
    ]
    private static let size: CGFloat = 13
    private static let width: CGFloat = 300
    private static var cache: [String: String] = [:]

    /// A PNG data URL of the sample in `face`, with its ligatures on or off, or nil when the Mac
    /// doesn't have the face.
    static func dataURL(face: String, ligatures: Bool) -> String? {
        let key = "\(face)|\(ligatures)"
        if let hit = cache[key] { return hit }
        guard let base = NSFont(name: face, size: size) else { return nil }
        let upright = ligatures ? base : Ligatures.off(base)
        let italic = NSFontManager.shared.convert(upright, toHaveTrait: .italicFontMask)
        let text = NSMutableAttributedString()
        for (index, line) in lines.enumerated() {
            if index > 0 { text.append(NSAttributedString(string: "\n", attributes: [.font: upright])) }
            for run in line {
                text.append(NSAttributedString(string: run.text, attributes: [
                    .font: run.italic ? italic : upright,
                    .foregroundColor: NSColor(hex: run.color),
                ]))
            }
        }
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.15
        text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
        let inset = NSSize(width: 12, height: 9)
        let bounds = text.boundingRect(with: NSSize(width: width - inset.width * 2, height: 400), options: [.usesLineFragmentOrigin])
        let pointSize = NSSize(width: width, height: ceil(bounds.height) + inset.height * 2)
        let scale: CGFloat = 2
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(pointSize.width * scale), pixelsHigh: Int(pointSize.height * scale),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        // Drawn at twice the size for Retina; the bitmap keeps 72 dpi, and the page sizes it.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: scale, y: scale)
        Theme.background.setFill()
        NSBezierPath(roundedRect: NSRect(origin: .zero, size: pointSize), xRadius: 7, yRadius: 7).fill()
        text.draw(with: NSRect(x: inset.width, y: inset.height, width: pointSize.width - inset.width * 2, height: ceil(bounds.height)),
                  options: [.usesLineFragmentOrigin])
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else { return nil }
        let url = "data:image/png;base64," + png.base64EncodedString()
        cache[key] = url
        return url
    }
}
