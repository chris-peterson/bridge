import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: alpha
        )
    }
}

/// Dracula, the palette beacon paints with (THEME-01), so a tab here and a tab in iTerm2 read alike.
enum Theme {
    static let background = NSColor(hex: 0x282a36)
    static let currentLine = NSColor(hex: 0x44475a)
    static let foreground = NSColor(hex: 0xf8f8f2)
    static let secondaryText = NSColor(hex: 0xa9adc1)
    static let tertiaryText = NSColor(hex: 0x6f7390)

    /// The window around the terminal, sidebar included: one flat surface. The chrome's only
    /// color is beacon's, so a session that wants you is the loudest thing on screen.
    static let chrome = NSColor(hex: 0x1e1f29)
    /// The selected tab's row, a highlighted search result's, and a hovered tab's.
    static let selectedWash = NSColor.white.withAlphaComponent(0.14)
    static let wash = NSColor.white.withAlphaComponent(0.065)
    /// Around the selected tab, open where it runs into the terminal: Dracula's comment blue,
    /// quieter than text and no session's state.
    static let selectedOutline = NSColor(hex: 0x6272a4)
    static let selectedOutlineWidth: CGFloat = 1.5
    static let hoverWash = NSColor.white.withAlphaComponent(0.035)
    /// A meeting joined now would be joined late, as on the calendar page.
    static let late = NSColor(hex: 0xffb86c)
    static let hairline = NSColor.white.withAlphaComponent(0.07)
    /// Bridge Dev's mark (BUILD-05), in the window as on its icon's DEV band. It is beacon's
    /// working orange too; Dev's marks are the window's frame and stripes, never a tab's dot.
    static let dev = NSColor(hex: 0xffb86c)
    static let devInk = NSColor(hex: 0x1b1c25)
    /// Bridge Dev's window surface: the chrome washed with Dev's orange, so the sidebar and
    /// gutters read as Dev at a glance (BUILD-05).
    static let devChrome = NSColor(hex: 0x2e2620)

    /// The 16 ANSI colors, normal then bright.
    static let ansi: [UInt32] = [
        0x21222c, 0xff5555, 0x50fa7b, 0xf1fa8c, 0xbd93f9, 0xff79c6, 0x8be9fd, 0xf8f8f2,
        0x6272a4, 0xff6e6e, 0x69ff94, 0xffffa5, 0xd6acff, 0xff92df, 0xa4ffff, 0xffffff,
    ]
}

/// beacon's logical color states (BADGE-09). The hues are beacon's `COLOR_PALETTE`; the
/// logical name is the contract.
enum BeaconColor: String, CaseIterable {
    case idle, working, blocked

    var hue: NSColor {
        switch self {
        case .idle: return NSColor(hex: 0x8b8fa0)
        case .working: return NSColor(hex: 0xffb86c)
        case .blocked: return NSColor(hex: 0xff5555)
        }
    }

    /// Higher wants the user more: a tab holding several sessions shows its most urgent.
    var urgency: Int {
        switch self {
        case .idle: return 0
        case .working: return 1
        case .blocked: return 2
        }
    }
}
