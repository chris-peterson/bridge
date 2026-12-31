import AppKit
import SwiftTerm

/// The terminal a tab draws in. The window moves when dragged by its background, and AppKit
/// counts any view that isn't opaque as background, SwiftTerm's included, so a drag to select
/// text would carry the window with it (TAB-12).
final class BridgeTerminalView: LocalProcessTerminalView {
    override var mouseDownCanMoveWindow: Bool { false }

    /// The focused pane's directory as last seen, for the pointer, which can't wait on zellij.
    var paneDirectory: () -> String? = { nil }
    /// Opens the file a ⌘-clicked path names, handing it back when its default application should.
    var openPath: (_ link: String, _ openDefault: @escaping @MainActor (String) -> Void) -> Void = { _, _ in }
    /// Whether the tab has a pane to drop on.
    var takesDrop: () -> Bool = { false }
    /// Pastes dropped files' paths into the pane at a cell of the terminal.
    var dropFiles: (_ paths: [String], _ column: Int, _ row: Int) -> Void = { _, _, _ in }

    /// The dividers between its panes, each under a view that moves it (TAB-21).
    var dividers: [PaneDivider] = [] { didSet { placeDividers() } }
    private(set) var dividerViews: [PaneDividerView] = []
    /// A divider is being moved, and one was let go.
    var onDividerMove: () -> Void = {}
    var onDividerEnd: () -> Void = {}

    /// A click or a drag ended, which may have moved a divider where two cross.
    var onRelease: () -> Void = {}
    /// When the pointer last pressed, in seconds since startup.
    private(set) var lastPress: TimeInterval = 0

    private var pressedCell: (column: Int, row: Int)?
    /// The escaped path a ⌘-click landed on, until it opens.
    private var clickedPath: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// SwiftTerm underlines anything shaped like a path, slash commands included, and offers no
    /// say in it, so the underline goes clear over one that names nothing (TAB-14).
    override func pointerShowsHand(overLink link: String, isExplicit: Bool) -> Bool {
        let isPath = !isExplicit && PathLink.isPath(link)
        let shows = isPath ? PathLink.resolve(link, from: paneDirectory()) != nil || isInEscapedPath(link)
            : super.pointerShowsHand(overLink: link, isExplicit: isExplicit)
        let underline: NSColor? = isPath && !shows ? .clear : nil
        if linkUnderlineColor != underline { linkUnderlineColor = underline }
        return shows
    }

    /// SwiftTerm would look for a relative path in Bridge's own folder, since the pane's never
    /// reaches it through zellij, and raise an alert for one it doesn't find.
    override func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        guard !request.isExplicit, PathLink.isPath(request.link) else { return request.openDefault() }
        let link = clickedPath ?? request.link
        clickedPath = nil
        openPath(link) { request.openDefault($0) }
    }

    // MARK: Escaped paths

    /// SwiftTerm ends a path at a backslash, so for `/tmp/My\ File.png` it finds `/tmp/My`, or
    /// nothing at all past the space. Bridge reads the whole word off the row (TAB-13).
    override func mouseDown(with event: NSEvent) {
        pressedCell = cell(at: convert(event.locationInWindow, from: nil))
        lastPress = ProcessInfo.processInfo.systemUptime
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        clickedPath = nil
        if event.modifierFlags.contains(.command), let cell = cell(at: convert(event.locationInWindow, from: nil)),
           let pressedCell, cell == pressedCell {
            clickedPath = escapedPath(column: cell.column, row: cell.row)
        }
        pressedCell = nil
        super.mouseUp(with: event)
        onRelease()
        guard let path = clickedPath else { return }
        clickedPath = nil
        openPath(path) { NSWorkspace.shared.open(URL(fileURLWithPath: $0)) }
    }

    private func escapedPath(column: Int, row: Int) -> String? {
        let rows = visibleRows()
        guard rows.indices.contains(row),
              let word = ShellPath.words(in: rows[row]).first(where: { $0.columns.contains(column) }) else { return nil }
        return resolves(word) ? word.path : nil
    }

    /// SwiftTerm says which link the pointer is over but not where, so any escaped path on
    /// screen with `link` in it counts.
    private func isInEscapedPath(_ link: String) -> Bool {
        visibleRows().contains { row in
            ShellPath.words(in: row).contains { $0.raw.contains(link) && resolves($0) }
        }
    }

    private func resolves(_ word: ShellPath.Word) -> Bool {
        PathLink.isPath(word.path) && PathLink.resolve(word.path, from: paneDirectory()) != nil
    }

    /// The text of each cell showing; a cell nothing was written to is a space.
    private func visibleRows() -> [[String]] {
        (terminalContentSnapshot(region: .viewport)?.rows ?? []).map { row in
            var afterWide = false
            return row.cells.map { cell in
                defer { afterWide = cell.width == 2 }
                return cell.isBlank ? (afterWide ? "" : " ") : cell.text
            }
        }
    }

    /// The cell at a point in the view. The strips past the last whole column and row count as
    /// part of them.
    private func cell(at point: NSPoint) -> (column: Int, row: Int)? {
        guard let grid = terminalInputStateSnapshot()?.dimensions, grid.cols > 0, grid.rows > 0 else { return nil }
        // SwiftTerm's only public way from a point to a cell, counted from the top left. It takes
        // the window's coordinates, where AppKit's method of the same name takes the screen's.
        let rowStart = characterIndex(for: convert(NSPoint(x: 0, y: point.y), to: nil))
        let column = characterIndex(for: convert(point, to: nil)) - rowStart
        return (min(max(0, column), grid.cols - 1), min(max(0, rowStart / grid.cols), grid.rows - 1))
    }

    /// How large a cell is, which SwiftTerm keeps to itself: the height from the frame it asks
    /// for, and the width, where that frame adds room for a scroller, from how many columns it
    /// counts to a point far off to the right.
    var cellSize: CGSize? {
        guard let grid = terminalInputStateSnapshot()?.dimensions, grid.cols > 0, grid.rows > 0 else { return nil }
        let far: CGFloat = 1_000_000, y = bounds.height - 1
        let columns = characterIndex(for: convert(NSPoint(x: far, y: y), to: nil)) - characterIndex(for: convert(NSPoint(x: 0, y: y), to: nil))
        guard columns > 0 else { return nil }
        return CGSize(width: far / (CGFloat(columns) + 0.5), height: getOptimalFrameSize().height / CGFloat(grid.rows))
    }

    /// Keeps the view of a divider that only moved, since it may be the one being dragged.
    private func placeDividers() {
        guard let cell = dividers.isEmpty ? .zero : cellSize else { return }
        var spare = dividerViews
        dividerViews = dividers.map { divider in
            let view: PaneDividerView
            if let index = spare.firstIndex(where: { $0.divider.isSame(as: divider) }) {
                view = spare.remove(at: index)
            } else {
                view = PaneDividerView(divider)
                view.send = { [weak self] in self?.send(txt: $0) }
                view.onMove = { [weak self] in self?.onDividerMove() }
                view.onEnd = { [weak self] in self?.onDividerEnd() }
                addSubview(view)
            }
            view.place(divider, cell: cell, height: bounds.height)
            return view
        }
        spare.forEach { $0.removeFromSuperview() }
    }

    // MARK: Dropped files (TAB-15)

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        takesDrop() && !FileDrop.paths(on: sender.draggingPasteboard).isEmpty ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { draggingEntered(sender) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        drop(FileDrop.paths(on: sender.draggingPasteboard), at: convert(sender.draggingLocation, from: nil))
    }

    /// The window comes forward too: Finder is in front during the drag, and typing goes on here.
    @discardableResult
    func drop(_ paths: [String], at point: NSPoint) -> Bool {
        guard takesDrop(), !paths.isEmpty, let cell = cell(at: point) else { return false }
        dropFiles(paths, cell.column, cell.row)
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
        return true
    }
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
    /// Where its panes are, as last heard; nil until zellij says.
    private(set) var layout: PaneLayout? { didSet { terminal.dividers = layout?.dividers ?? [] } }
    /// Counts what was asked or heard of the panes, so an answer overtaken by a switch is dropped.
    private(set) var layoutTurn = 0
    /// As the settings have it, for every tab.
    static var highlight = PaneHighlight.standard
    /// One batch at a time, so the last switch's colors are the last zellij is given.
    private let colorQueue = DispatchQueue(label: "bridge.pane.colors", qos: .userInteractive)
    /// Panes that opened and haven't had the focus yet.
    private var openedPanes: Set<String> = []
    /// What a pane in view closing did, until zellij says what it left: only then is the tab's
    /// title the pane that has the focus now, and not the closed one.
    private var closing: PaneChange?
    /// Whether zellij is being asked where the panes are as they're resized, and is to be asked
    /// again once it answers.
    private var isTracking = false
    private var tracksAgain = false
    private var zellij: Zellij?
    private(set) var state: State = .pending {
        didSet {
            guard state != oldValue else { return }
            followSession()
            changed()
        }
    }

    /// Whether to follow the session's scrolling and panes, which takes a process: only the tab
    /// showing does.
    var isShowing = false { didSet { if isShowing != oldValue { followSession() } } }
    private var feed: SessionFeed?
    /// The focused pane is scrolled back, as far as zellij says (`ClientModes`).
    private(set) var scrolledBack = false
    /// The text being found in the focused pane; nil while nothing is.
    private var findText: String?

    var onChange: ((TabSession) -> Void)?
    var onLayout: ((TabSession, PaneChange) -> Void)?
    /// The client exited; the owner decides between detached and ended.
    var onClientExit: ((TabSession) -> Void)?

    init(id: String, sessionName: String, style: TerminalStyle) {
        self.id = id
        self.sessionName = sessionName
        self.terminal = BridgeTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        super.init()
        style.apply(to: terminal)
        terminal.processDelegate = self
        terminal.paneDirectory = { [weak self] in self?.pane?.cwd }
        terminal.openPath = { [weak self] link, openDefault in self?.openPath(link, openDefault: openDefault) }
        // zellij says nothing of a pane resized.
        terminal.onRelease = { [weak self] in
            if let self, let layout = self.layout, layout.panes.count > 1 { self.refreshLayout() }
        }
        terminal.onDividerMove = { [weak self] in self?.trackPanes() }
        terminal.onDividerEnd = { [weak self] in self?.refreshLayout() }
        terminal.takesDrop = { [weak self] in self?.state == .running && self?.zellij != nil }
        terminal.dropFiles = { [weak self] paths, column, row in
            guard let self, let zellij = self.zellij else { return }
            let session = self.sessionName, text = FileDrop.text(for: paths)
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let target = zellij.dropTarget(session: session, column: column, row: row)
                if let target, !target.isFocused {
                    DispatchQueue.main.async { self?.terminal.send(txt: target.click) }
                }
                zellij.paste(text, session: session, pane: target?.pane)
            }
        }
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
        self.zellij = zellij
        state = .running
        terminal.startProcess(
            executable: zellij.binary,
            args: Zellij.attachArguments(session: sessionName, keys: zellij.keys),
            environment: zellij.clientEnvironment(tabID: id),
            execName: "zellij",
            currentDirectory: directory ?? FileManager.default.homeDirectoryForCurrentUser.path
        )
    }

    private func followSession() {
        let follow = isShowing && state == .running
        guard follow != (feed != nil) else { return }
        feed?.stop()
        feed = nil
        scrolledBack = false
        guard follow, let zellij else { return }
        feed = SessionFeed(
            zellij: zellij,
            session: sessionName,
            onScroll: { [weak self] in self?.scrolledBack = $0 },
            onPanes: { [weak self] in self?.received($0) }
        )
    }

    // MARK: Panes (TAB-19, TAB-20)

    private func received(_ event: PaneEvent) {
        switch event {
        case .opened(let id):
            openedPanes.insert(id)
        case .closed(let id):
            openedPanes.remove(id)
            guard layout?.panes.contains(where: { $0.id == id }) == true else { break }
            closing = .moved
            layout?.panes.removeAll { $0.id == id }
        case .focused(let id):
            let isNew = openedPanes.remove(id) != nil
            guard var next = layout, next.focused != id, next.panes.contains(where: { $0.id == id }) else { break }
            next.focused = id
            take(next)
            let change: PaneChange = isNew ? .moved : .switched
            if closing != nil { closing = change }
            onLayout?(self, closing == nil ? change : .moved)
        case .changed:
            break
        }
        refreshLayout()
    }

    /// Asks zellij where the panes are, once it has had `delay` to lay them out.
    private func refreshLayout(after delay: TimeInterval = 0.05) {
        layoutTurn += 1
        let turn = layoutTurn, session = sessionName
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.layoutTurn == turn, self.state == .running, let zellij = self.zellij else { return }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let panes = zellij.panes(session: session) else { return }
                DispatchQueue.main.async { self?.show(panes, asOf: turn) }
            }
        }
    }

    /// Keeps up with panes being resized: asks where they are as often as zellij answers. Only
    /// the focused pane's place changes, so zellij isn't asked for the focus.
    func trackPanes() {
        guard !isTracking else { return tracksAgain = true }
        guard state == .running, let zellij, let focused = layout?.focused else { return }
        isTracking = true
        tracksAgain = false
        layoutTurn += 1
        let turn = layoutTurn, session = sessionName
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            let panes = zellij.panes(session: session, client: focused)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isTracking = false
                if let panes { self.show(panes, asOf: turn) }
                if self.tracksAgain { self.trackPanes() }
            }
        }
    }

    /// Takes what zellij said of the panes when `layoutTurn` was `turn`.
    func show(_ panes: (focused: PaneInfo?, layout: PaneLayout?), asOf turn: Int) {
        guard layoutTurn == turn else { return }
        if let focused = panes.focused { pane = focused }
        guard let next = panes.layout else { return }
        take(next)
        let closed = closing
        closing = nil
        onLayout?(self, closed == nil ? .moved : next.panes.count == 1 ? .leftOne : closed ?? .moved)
    }

    /// Highlights the focused pane again, once the setting for it has changed.
    func updateHighlight() {
        if let layout { take(layout) }
    }

    /// Keeps `next`, and has zellij highlight its focused pane.
    private func take(_ next: PaneLayout) {
        var next = next
        if state == .running, let zellij {
            let colors = Array(next.recolor(for: Self.highlight)), session = sessionName
            if !colors.isEmpty {
                colorQueue.async {
                    DispatchQueue.concurrentPerform(iterations: colors.count) {
                        zellij.colorPane(session: session, pane: colors[$0].key, background: colors[$0].value)
                    }
                }
            }
        }
        layout = next
    }

    // MARK: Find (SHORTCUT-13)

    /// Whether zellij has the keys to find with, and a pane to find in.
    var canFind: Bool { state == .running && zellij?.keys != nil }

    /// Highlights `text` in the focused pane, in place of what was being found.
    func find(_ text: String) {
        guard canFind else { return }
        let text = FindKey.text(text)
        guard text != findText else { return }
        terminal.send(FindKey.edit(from: findText, to: text))
        findText = text
    }

    /// Goes to the match above the current one, or below it.
    func stepFind(older: Bool) {
        guard canFind, let findText, !findText.isEmpty else { return }
        terminal.send((older ? FindKey.older : .newer).bytes)
    }

    /// Clears the highlights and locks the tab again, at the bottom of the pane or where it is.
    func endFind(atBottom: Bool) {
        guard findText != nil else { return }
        findText = nil
        guard canFind else { return }
        terminal.send((atBottom ? FindKey.finish : .leave).bytes)
    }

    /// Opens a file in the user's editor, and a folder in its default application (TAB-13).
    private func openPath(_ text: String, openDefault: @escaping @MainActor (String) -> Void) {
        let environment = zellij?.environment ?? ProcessInfo.processInfo.environment
        currentPaneDirectory { directory in
            guard let link = PathLink.resolve(text, from: directory) else { return }
            if link.isDirectory { return openDefault(link.path) }
            Editor.open(link, environment: environment) { openDefault(link.path) }
        }
    }

    /// Asks zellij, since a click may have just moved the focus to another pane, or a `cd` not
    /// have been polled yet.
    func currentPaneDirectory(_ done: @escaping @MainActor (String?) -> Void) {
        guard let zellij, state == .running else { return done(pane?.cwd) }
        let session = sessionName
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let info = zellij.focusedPane(session: session)
            DispatchQueue.main.async {
                if let info { self?.pane = info }
                done(info?.cwd ?? self?.pane?.cwd)
            }
        }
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

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        if isShowing { refreshLayout(after: 0.15) }
    }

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
