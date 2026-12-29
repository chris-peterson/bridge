import AppKit

/// A short message over the bottom of the terminal card, centered in a pill. When the message
/// is a hint toward an action with a shortcut, the shortcut follows it as a keycap, so the hint
/// also teaches the key. Drawn at twice the size, it names the tab or pane a key switched to.
@MainActor
final class ToastView: NSView {
    private let scale: CGFloat
    var height: CGFloat { 32 * scale }
    private var paddingX: CGFloat { 14 * scale }
    private var keyGap: CGFloat { 8 * scale }

    private let label = NSTextField(labelWithString: "")
    private let keycap = NSTextField(labelWithString: "")
    private let keycapBox = NSView()

    private(set) var text = ""
    /// The keycap before the message rather than after it, as the tab-jump overlay reads
    /// (`⌘1  beacon`).
    var keyFirst = false

    /// It only shows, so a click goes to the terminal under it, faded out or not.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init(scale: CGFloat = 1) {
        self.scale = scale
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Theme.currentLine.cgColor
        layer?.cornerRadius = height / 2
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.hairline.cgColor

        label.font = .systemFont(ofSize: 12 * scale, weight: .medium)
        label.textColor = Theme.foreground
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)

        keycapBox.wantsLayer = true
        keycapBox.layer?.cornerRadius = 5 * scale
        keycapBox.layer?.cornerCurve = .continuous
        keycapBox.layer?.borderWidth = 1
        keycapBox.layer?.borderColor = Theme.secondaryText.withAlphaComponent(0.35).cgColor
        keycapBox.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        keycap.font = .systemFont(ofSize: 11.5 * scale, weight: .semibold)
        keycap.textColor = Theme.foreground
        keycap.alignment = .center
        keycapBox.addSubview(keycap)
        addSubview(keycapBox)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Sets the message and the shortcut it names, if any, and returns the width it needs.
    @discardableResult
    func show(_ text: String, key: String?) -> CGFloat {
        self.text = text
        label.stringValue = text
        keycap.stringValue = key ?? ""
        keycapBox.isHidden = key == nil
        needsLayout = true
        return idealWidth
    }

    var idealWidth: CGFloat {
        // Measured from the string itself: a label's intrinsic width comes up short of what
        // it draws and truncated the hint's last words. A few points of slack cover the
        // cell's own inset.
        let textWidth = (label.stringValue as NSString).size(withAttributes: [.font: label.font as Any]).width
        var width = ceil(textWidth) + 6 + paddingX * 2
        if !keycapBox.isHidden { width += keyGap + keycapWidth }
        return ceil(width)
    }

    private var keycapWidth: CGFloat { max(22 * scale, keycap.intrinsicContentSize.width + 10 * scale) }

    override func layout() {
        super.layout()
        // Centered on the pill's midline, measured from the label's own height rather than
        // pinned to the top of a fixed frame.
        let labelHeight = label.intrinsicContentSize.height
        let keyWidth = keycapBox.isHidden ? 0 : keycapWidth + keyGap
        let labelWidth = max(0, bounds.width - paddingX * 2 - keyWidth)
        let labelX = keyFirst ? paddingX + keyWidth : paddingX
        label.frame = NSRect(x: labelX, y: (bounds.height - labelHeight) / 2, width: labelWidth, height: labelHeight)
        guard !keycapBox.isHidden else { return }
        let capHeight = 20 * scale
        let capX = keyFirst ? paddingX : label.frame.maxX + keyGap
        keycapBox.frame = NSRect(x: capX, y: (bounds.height - capHeight) / 2, width: keycapWidth, height: capHeight)
        let keyHeight = keycap.intrinsicContentSize.height
        keycap.frame = NSRect(x: 0, y: (capHeight - keyHeight) / 2, width: keycapWidth, height: keyHeight)
    }
}

/// The workspace's name at the top center of the terminal card while the sidebar, which would
/// otherwise name it, is hidden (WORKSPACE-05): a quiet pill over the terminal's first row that
/// passes every click through.
@MainActor
final class WorkspaceNameOverlay: NSView {
    static let height: CGFloat = 20
    private static let paddingX: CGFloat = 10
    private static let font = NSFont.systemFont(ofSize: 11, weight: .medium)

    private let label = NSTextField(labelWithString: "")

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = Theme.chrome.withAlphaComponent(0.92).cgColor
        layer?.cornerRadius = Self.height / 2
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.hairline.cgColor
        label.font = Self.font
        label.textColor = Theme.secondaryText
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var text: String {
        get { label.stringValue }
        set { label.stringValue = newValue; needsLayout = true }
    }

    var idealWidth: CGFloat {
        let width = NSAttributedString(string: text, attributes: [.font: Self.font]).size().width
        return ceil(width) + 8 + Self.paddingX * 2
    }

    override func layout() {
        super.layout()
        let labelHeight = label.intrinsicContentSize.height
        label.frame = NSRect(x: Self.paddingX, y: ((bounds.height - labelHeight) / 2).rounded(),
                             width: max(0, bounds.width - Self.paddingX * 2), height: labelHeight)
    }
}
