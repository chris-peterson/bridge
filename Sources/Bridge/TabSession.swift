import AppKit
import SwiftTerm

/// The terminal a tab draws in. The window moves when dragged by its background, and AppKit
/// counts any view that isn't opaque as background, SwiftTerm's included, so a drag to select
/// text would carry the window with it (TAB-13).
final class BridgeTerminalView: LocalProcessTerminalView {
    override var mouseDownCanMoveWindow: Bool { false }
}

/// One sidebar tab: a terminal view running a zellij client attached to the tab's own session.
@MainActor
final class TabSession: NSObject, LocalProcessTerminalViewDelegate {
    enum State: Equatable {
        case pending
        case running
        /// The client left but the session lives (the user detached): Return reattaches.
        case detached
        case ended
    }

    let id: String
    let sessionName: String
    let terminal: BridgeTerminalView

    var customTitle: String? { didSet { if customTitle != oldValue { changed() } } }
    var customSubtitle: String? { didSet { if customSubtitle != oldValue { changed() } } }
    var lastTitle: String?
    var lastSubtitle: String?
    var beacon: BeaconTabState? { didSet { if beacon != oldValue { changed() } } }
    private(set) var paneTitle = "" { didSet { if paneTitle != oldValue { changed() } } }
    var pane: PaneInfo? { didSet { if pane != oldValue { changed() } } }
    private(set) var state: State = .pending { didSet { if state != oldValue { changed() } } }

    var onChange: ((TabSession) -> Void)?
    /// The client exited; the owner decides between detached and ended.
    var onClientExit: ((TabSession) -> Void)?

    init(id: String, sessionName: String, style: TerminalStyle) {
        self.id = id
        self.sessionName = sessionName
        self.terminal = BridgeTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        super.init()
        style.apply(to: terminal)
        terminal.processDelegate = self
    }

    convenience init(entry: AppState.Tab, style: TerminalStyle) {
        self.init(id: entry.id, sessionName: entry.session, style: style)
        customTitle = entry.customTitle
        customSubtitle = entry.customSubtitle
        lastTitle = entry.lastTitle
        lastSubtitle = entry.lastSubtitle
    }

    var stateEntry: AppState.Tab {
        AppState.Tab(id: id, session: sessionName, customTitle: customTitle, customSubtitle: customSubtitle, lastTitle: title, lastSubtitle: subtitle)
    }

    // MARK: Display

    var title: String {
        if let customTitle, !customTitle.isEmpty { return customTitle }
        return ownTitle
    }

    /// The title the tab shows without a name of the user's: beacon's project, else the pane's.
    var ownTitle: String {
        if let beacon, !beacon.primary.project.isEmpty { return beacon.primary.project }
        if let headline = pane?.headline { return headline }
        if !paneTitle.isEmpty { return paneTitle }
        return lastTitle ?? "New Tab"
    }

    var subtitle: String {
        if let customSubtitle, !customSubtitle.isEmpty { return customSubtitle }
        return ownSubtitle
    }

    /// The subtitle the tab shows without one of the user's: beacon's task, else the pane's.
    var ownSubtitle: String {
        if let beacon { return beacon.primary.line2 }
        if state == .detached { return "detached · ⏎ to reattach" }
        if let pane { return pane.detail }
        if customTitle != nil, !paneTitle.isEmpty { return paneTitle }
        return lastSubtitle ?? ""
    }

    var lead: String { beacon?.primary.lead ?? "" }

    // MARK: Lifecycle

    func start(with zellij: Zellij, in directory: String? = nil) {
        state = .running
        terminal.startProcess(
            executable: zellij.binary,
            args: Zellij.attachArguments(session: sessionName, keys: zellij.keys),
            environment: zellij.clientEnvironment(tabID: id),
            execName: "zellij",
            currentDirectory: directory ?? FileManager.default.homeDirectoryForCurrentUser.path
        )
    }

    func markDetached() {
        state = .detached
        terminal.feed(text: "\r\n\u{1b}[2m[bridge] detached from \(sessionName) · press Return to reattach, ⌘W to close\u{1b}[0m\r\n")
    }

    func markEnded() { state = .ended }

    /// Ends the client only; the session stays for the next launch to reattach.
    func detachForQuit() {
        guard state == .running else { return }
        state = .ended
        terminal.terminate()
    }

    private func changed() { onChange?(self) }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        paneTitle = Zellij.paneTitle(fromTerminalTitle: title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard state == .running else { return }
        onClientExit?(self)
    }

    func processFailedToStart(source: TerminalView, error: LocalProcessError) {
        Log.info("zellij for \(sessionName) failed to start: \(error)")
        state = .ended
    }
}

/// How every terminal looks: Dracula, the user's font, Option as Meta for zellij's Alt keys.
struct TerminalStyle {
    let font: NSFont

    static func load(config: BridgeConfig) -> TerminalStyle {
        let size = CGFloat(config.fontSize ?? 15)
        let candidates = [config.fontName, TerminalFonts.defaultFace, "PTMono-Regular", "SFMono-Regular", "Menlo-Regular"].compactMap { $0 }
        let font = candidates.lazy.compactMap { NSFont(name: $0, size: size) }.first
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        return TerminalStyle(font: config.ligatures == false ? Ligatures.off(font) : font)
    }

    static let minimumSize: CGFloat = 8
    static let maximumSize: CGFloat = 40

    /// The same font `points` larger (or smaller, when negative), kept between 8 and 40 points.
    func resized(by points: CGFloat) -> TerminalStyle {
        let size = min(Self.maximumSize, max(Self.minimumSize, font.pointSize + points))
        guard size != font.pointSize else { return self }
        return TerminalStyle(font: NSFont(descriptor: font.fontDescriptor, size: size) ?? font)
    }

    @MainActor
    func apply(to view: LocalProcessTerminalView) {
        view.font = font
        view.nativeBackgroundColor = Theme.background
        view.nativeForegroundColor = Theme.foreground
        view.caretColor = Theme.foreground
        view.selectedTextBackgroundColor = Theme.currentLine
        view.optionAsMetaKey = true
        view.installColors(Self.ansiColors)
    }

    /// Dracula's 16 ANSI colors as SwiftTerm takes them.
    static let ansiColors: [Color] = Theme.ansi.map { hex in
        Color(
            red: UInt16((hex >> 16) & 0xff) * 257,
            green: UInt16((hex >> 8) & 0xff) * 257,
            blue: UInt16(hex & 0xff) * 257
        )
    }
}

/// A font's ligatures, which join sequences like `->` and `!=` into one glyph (SETTINGS-10).
/// Whether a font has them is found by shaping those sequences, not by its name.
enum Ligatures {
    /// Sequences coding fonts join, and `fi`, which text fonts do.
    static let samples = ["->", "=>", "!=", "==", "<=", ">=", "::", "</", "www", "fi"]

    /// Whether `font`, as its file draws it with no feature settings, joins any of `samples`.
    static func supported(by font: NSFont) -> Bool {
        guard let plain = NSFont(name: font.fontName, size: font.pointSize) else { return false }
        return samples.contains { sample in
            glyphs(plain, sample) != sample.flatMap { glyphs(plain, String($0)) }
        }
    }

    /// `font` with its common ligatures and contextual alternates turned off. The settings
    /// ride on the font's descriptor, so the bold and italic faces SwiftTerm derives keep them.
    static func off(_ font: NSFont) -> NSFont {
        let settings: [[NSFontDescriptor.FeatureKey: Int]] = [
            [.typeIdentifier: kLigaturesType, .selectorIdentifier: kCommonLigaturesOffSelector],
            [.typeIdentifier: kContextualAlternatesType, .selectorIdentifier: kContextualAlternatesOffSelector],
        ]
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: settings]), size: font.pointSize) ?? font
    }

    static func glyphs(_ font: NSFont, _ text: String) -> [CGGlyph] {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return (CTLineGetGlyphRuns(line) as? [CTRun] ?? []).flatMap { run in
            var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            return glyphs
        }
    }
}
