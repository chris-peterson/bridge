import AppKit

/// What Bridge asks of zellij's own search (SHORTCUT-13): zellij holds the scrollback, so it
/// finds the matches, highlights them, and scrolls to each, while Bridge draws the field.
///
/// Each is a key Bridge binds in its preset (`ZellijKeys`) and sends down the tab's terminal,
/// as a keyboard would. That way it reaches this tab's client in order with the text around it,
/// where a `zellij action` is a process of its own that can land in the middle of the typing.
/// The bindings hold in every mode and put zellij in search first, so what follows one is
/// always search text and never reaches the program, whatever mode a scroll or a click left.
enum FindKey: Int, CaseIterable {
    /// Forgets the search text.
    case restart = 5
    /// More typing for the text already there, or backspaces.
    case resume
    case older
    case newer
    /// Clears the search and goes back to the bottom of the pane, locked again.
    case finish
    /// Clears the search and stays where it scrolled to, locked again.
    case leave
    /// Ignores case and wraps around. zellij sets both back whenever the text changes.
    case options

    /// The function key, held with Ctrl, Option, and Shift: a combination no program expects.
    private var functionKey: String { "Ctrl Alt Shift F\(rawValue)" }

    /// The key as a terminal sends it: `CSI <code>;8~`, 8 being those three modifiers.
    var bytes: [UInt8] {
        let codes = [5: 15, 6: 17, 7: 18, 8: 19, 9: 20, 10: 21, 11: 23]
        return Array("\u{1b}[\(codes[rawValue]!);8~".utf8)
    }

    private var actions: String {
        switch self {
        case .restart: #"SwitchToMode "EnterSearch"; SearchInput 0;"#
        case .resume: #"SwitchToMode "EnterSearch";"#
        case .older: #"SwitchToMode "EnterSearch"; Search "up";"#
        case .newer: #"SwitchToMode "EnterSearch"; Search "down";"#
        case .finish: #"SwitchToMode "EnterSearch"; SearchInput 0; ScrollToBottom; SwitchToMode "Locked";"#
        case .leave: #"SwitchToMode "EnterSearch"; SearchInput 0; SwitchToMode "Locked";"#
        case .options: #"SearchToggleOption "CaseSensitivity"; SearchToggleOption "Wrap";"#
        }
    }

    /// The preset's block binding them all.
    static var bindings: [String] {
        ["    shared {"] + allCases.map { #"        bind "\#($0.functionKey)" { \#($0.actions) }"# } + ["    }"]
    }

    /// The search text without the control characters a paste can bring, which zellij would take
    /// for keys.
    static func text(_ typed: String) -> String {
        String(String.UnicodeScalarView(typed.unicodeScalars.filter { $0.properties.generalCategory != .control }))
    }

    /// What turns the search for `old` into one for `new`; nil starts a search. Text typed or
    /// deleted at the end is sent alone, since zellij searches again at every character.
    static func edit(from old: String?, to new: String) -> [UInt8] {
        let before = Array((old ?? "").unicodeScalars), after = Array(new.unicodeScalars)
        var bytes: [UInt8]
        if !before.isEmpty, after.starts(with: before) {
            bytes = resume.bytes + Array(String(String.UnicodeScalarView(after.dropFirst(before.count))).utf8)
        } else if !after.isEmpty, before.starts(with: after) {
            // zellij deletes a Unicode scalar at a time, not a character.
            bytes = resume.bytes + [UInt8](repeating: 0x7f, count: before.count - after.count)
        } else {
            bytes = restart.bytes + Array(new.utf8)
        }
        if !after.isEmpty { bytes += options.bytes }
        return bytes
    }
}

/// The mode of each client on a session, read from `zellij events`. zellij puts a client in
/// scroll mode as its pane scrolls back and locks it again at the bottom, the only sign it
/// gives of where a pane is scrolled to.
struct ClientModes: Equatable {
    private var modes: [Int: String] = [:]

    /// With another client on the session too, zellij doesn't say which is Bridge's, so all of
    /// them have to be scrolled back.
    var scrolledBack: Bool { !modes.isEmpty && modes.values.allSatisfy { $0 == "scroll" } }

    mutating func read(_ line: String) {
        guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return }
        switch event["event"] as? String {
        case "initial_state":
            modes = [:]
            for client in event["clients"] as? [[String: Any]] ?? [] {
                if let id = client["client_id"] as? Int { modes[id] = client["mode"] as? String }
            }
        case "mode_changed":
            if let id = event["client_id"] as? Int { modes[id] = event["mode"] as? String }
        case "client_detached":
            if let id = event["client_id"] as? Int { modes[id] = nil }
        default: break
        }
    }
}

/// Follows a session's `zellij events` for as long as it's kept, starting it again if it ends:
/// whether its pane is scrolled back, and what its panes do.
@MainActor
final class SessionFeed {
    private let zellij: Zellij
    private let session: String
    private let onScroll: (Bool) -> Void
    private let onPanes: (PaneEvent) -> Void
    private var modes = ClientModes()
    private var partial = Data()
    private var process: Process?
    private var stopped = false

    static func arguments(session: String) -> [String] {
        ["--session", session, "events", "--type", "mode_changed", "client_detached"] + PaneEvent.types
    }

    init(zellij: Zellij, session: String, onScroll: @escaping (Bool) -> Void, onPanes: @escaping (PaneEvent) -> Void) {
        self.zellij = zellij
        self.session = session
        self.onScroll = onScroll
        self.onPanes = onPanes
        start()
    }

    func stop() {
        stopped = true
        process?.terminate()
        process = nil
    }

    private func start() {
        guard !stopped else { return }
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: zellij.binary)
        process.arguments = Self.arguments(session: session)
        process.environment = zellij.environment
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.received(data) } }
        }
        do { try process.run() } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            return Log.info("zellij events for \(session) did not start: \(error)")
        }
        self.process = process
    }

    /// Lines as they come; no data is the end of them, as when a new tab's session isn't up yet.
    private func received(_ data: Data) {
        guard !stopped else { return }
        let before = modes.scrolledBack
        if data.isEmpty {
            modes = ClientModes()
            partial = Data()
            process = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.start() }
        }
        partial += data
        while let end = partial.firstIndex(of: 0x0a) {
            let line = String(decoding: partial[..<end], as: UTF8.self)
            modes.read(line)
            if let event = PaneEvent(line: line) { onPanes(event) }
            partial = Data(partial[partial.index(after: end)...])
        }
        if modes.scrolledBack != before { onScroll(modes.scrolledBack) }
    }
}

/// ⌘F's field, over the terminal's top right as in editors and browsers, where a terminal's
/// lines seldom reach. Return and ⇧Return step through the matches, and Escape closes it.
@MainActor
final class FindBar: NSView, NSTextFieldDelegate {
    static let width: CGFloat = 260
    static let height: CGFloat = 32

    let field = NSTextField()
    private let icon = NSImageView()

    var onText: ((String) -> Void)?
    var onStep: ((_ older: Bool) -> Void)?
    var onFinish: (() -> Void)?
    /// The keyboard went elsewhere, as with a click in the terminal.
    var onLeave: (() -> Void)?

    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = Theme.chrome.withAlphaComponent(0.98).cgColor
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.1).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 10
        layer?.shadowOffset = CGSize(width: 0, height: -3)

        icon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
        icon.contentTintColor = Theme.secondaryText
        addSubview(icon)

        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.textColor = Theme.foreground
        field.placeholderAttributedString = NSAttributedString(
            string: "Find", attributes: [.foregroundColor: Theme.tertiaryText, .font: NSFont.systemFont(ofSize: 13)]
        )
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        addSubview(field)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        icon.frame = NSRect(x: 10, y: (bounds.height - 14) / 2, width: 14, height: 14)
        field.frame = NSRect(x: 30, y: ((bounds.height - 18) / 2).rounded(), width: bounds.width - 40, height: 18)
    }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) { onText?(field.stringValue) }

    func controlTextDidEndEditing(_ obj: Notification) { onLeave?() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            onStep?(NSApp.currentEvent?.modifierFlags.contains(.shift) != true)
        case #selector(NSResponder.cancelOperation(_:)):
            onFinish?()
        default:
            return false
        }
        return true
    }
}
