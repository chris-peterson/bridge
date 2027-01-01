import AppKit

/// A key, boxed as it is on a keyboard.
@MainActor
private final class Keycap: NSView {
    private let scale: CGFloat
    private let label = NSTextField(labelWithString: "")

    /// Hidden while nil.
    var key: String? {
        didSet {
            label.stringValue = key ?? ""
            isHidden = key == nil
            needsLayout = true
        }
    }

    init(scale: CGFloat) {
        self.scale = scale
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5 * scale
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.secondaryText.withAlphaComponent(0.35).cgColor
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        label.font = .systemFont(ofSize: 11.5 * scale, weight: .semibold)
        label.textColor = Theme.foreground
        label.alignment = .center
        addSubview(label)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var size: NSSize { NSSize(width: max(22 * scale, label.intrinsicContentSize.width + 10 * scale), height: 20 * scale) }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(x: 0, y: (bounds.height - height) / 2, width: bounds.width, height: height)
    }
}

/// A short message over the bottom of the terminal card, centered in a pill. When the message
/// is a hint toward an action with a shortcut, the shortcut follows it as a keycap, so the hint
/// also teaches the key. Drawn at twice the size, it says where a key went: the tab's key and
/// name, then which of its panes (`⌘1 beacon 2 of 3`).
@MainActor
final class ToastView: NSView {
    private let scale: CGFloat
    var height: CGFloat { 32 * scale }
    private var paddingX: CGFloat { 14 * scale }
    private var keyGap: CGFloat { 8 * scale }

    private let label = NSTextField(labelWithString: "")
    /// After the message, quieter, and never cut off for it.
    private let detail = NSTextField(labelWithString: "")
    private let leading: Keycap
    private let trailing: Keycap

    private(set) var text = ""

    /// It only shows, so a click goes to the terminal under it, faded out or not.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init(scale: CGFloat = 1) {
        self.scale = scale
        leading = Keycap(scale: scale)
        trailing = Keycap(scale: scale)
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
        detail.font = .monospacedDigitSystemFont(ofSize: 12 * scale, weight: .regular)
        detail.textColor = Theme.secondaryText
        addSubview(detail)
        addSubview(leading)
        addSubview(trailing)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Sets the message, the detail after it, and the shortcuts before and after them, if any, and
    /// returns the width it needs.
    @discardableResult
    func show(_ text: String, leadingKey: String? = nil, detail: String? = nil, key: String? = nil) -> CGFloat {
        self.text = text
        label.stringValue = text
        self.detail.stringValue = detail ?? ""
        self.detail.isHidden = detail == nil
        leading.key = leadingKey
        trailing.key = key
        needsLayout = true
        return idealWidth
    }

    private func room(for keycap: Keycap) -> CGFloat { keycap.isHidden ? 0 : keycap.size.width + keyGap }

    /// Measured from the string itself: a label's intrinsic width comes up short of what it draws
    /// and truncated the hint's last words. A few points of slack cover the cell's own inset.
    private func textWidth(of field: NSTextField) -> CGFloat {
        ceil((field.stringValue as NSString).size(withAttributes: [.font: field.font as Any]).width) + 6
    }

    private var detailRoom: CGFloat { detail.isHidden ? 0 : textWidth(of: detail) + keyGap }

    var idealWidth: CGFloat {
        ceil(textWidth(of: label) + detailRoom + paddingX * 2 + room(for: leading) + room(for: trailing))
    }

    override func layout() {
        super.layout()
        // Centered on the pill's midline, measured from the label's own height rather than
        // pinned to the top of a fixed frame.
        let labelHeight = label.intrinsicContentSize.height
        let labelX = paddingX + room(for: leading)
        label.frame = NSRect(x: labelX, y: (bounds.height - labelHeight) / 2,
                             width: max(0, bounds.width - labelX - paddingX - detailRoom - room(for: trailing)), height: labelHeight)
        let detailHeight = detail.intrinsicContentSize.height
        detail.frame = NSRect(x: label.frame.maxX + keyGap, y: (bounds.height - detailHeight) / 2, width: max(0, detailRoom - keyGap), height: detailHeight)
        for (keycap, x) in [(leading, paddingX), (trailing, label.frame.maxX + detailRoom + keyGap)] where !keycap.isHidden {
            keycap.frame = NSRect(origin: NSPoint(x: x, y: (bounds.height - keycap.size.height) / 2), size: keycap.size)
        }
    }
}

/// The workspace's name while the sidebar, which would otherwise show it, is hidden (WORKSPACE-05):
/// beside the traffic lights as the sidebar has it, or, in full screen, a quiet pill over the
/// terminal's first row. It passes every click through.
@MainActor
final class WorkspaceNameOverlay: NSView {
    static let height: CGFloat = 20
    private var paddingX: CGFloat { titled ? 0 : 10 }
    private var font: NSFont { .systemFont(ofSize: titled ? 12 : 11, weight: .medium) }

    private let label = NSTextField(labelWithString: "")

    /// Beside the traffic lights, on the window's own surface.
    var titled = false { didSet { if titled != oldValue { apply() } } }

    private func apply() {
        layer?.backgroundColor = titled ? nil : Theme.chrome.withAlphaComponent(0.92).cgColor
        layer?.borderWidth = titled ? 0 : 1
        label.font = font
        label.textColor = titled ? Theme.tertiaryText : Theme.secondaryText
        label.alignment = titled ? .left : .center
        needsLayout = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = Self.height / 2
        layer?.cornerCurve = .continuous
        layer?.borderColor = Theme.hairline.cgColor
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var text: String {
        get { label.stringValue }
        set { label.stringValue = newValue; needsLayout = true }
    }

    var idealWidth: CGFloat {
        let width = NSAttributedString(string: text, attributes: [.font: font]).size().width
        return ceil(width) + 8 + paddingX * 2
    }

    override func layout() {
        super.layout()
        let labelHeight = label.intrinsicContentSize.height
        label.frame = NSRect(x: paddingX, y: ((bounds.height - labelHeight) / 2).rounded(),
                             width: max(0, bounds.width - paddingX * 2), height: labelHeight)
    }
}
