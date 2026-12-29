import Foundation

/// What Bridge restores on launch: every workspace, open or closed, and its tabs. Written on
/// every change, so a crash restores too.
struct AppState: Equatable {
    struct Tab: Equatable {
        var id: String
        var session: String
        var customTitle: String?
        /// The subtitle the user gave the tab on its session page, shown in place of beacon's
        /// task or the pane's directory (TAB-08).
        var customSubtitle: String? = nil
        /// What the tab last showed, so it reads right before its session answers.
        var lastTitle: String?
        var lastSubtitle: String?
    }

    struct Workspace: Equatable {
        var id: String
        var name: String
        /// True once the user named it; until then Bridge numbers it (WORKSPACE-04).
        var named = false
        /// False once its window closed: its sessions run on, detached, and the
        /// Workspace menu reopens it.
        var isOpen = true
        var selectedIndex = 0
        var sidebarPinned = true
        var sidebarWidth: Double = 248
        /// The width the side panel was dragged to; nil while it fits each page.
        var panelWidth: Double?
        /// The window's frame, as `NSWindow.frameDescriptor` writes it: out of full screen, the
        /// frame it returns to.
        var frame: String?
        var fullScreen = false
        var tabs: [Tab] = []

        var window: Window? { frame.map { Window(frame: $0, fullScreen: fullScreen) } }
    }

    /// Where a window sat: its frame out of full screen, and whether it was in full screen.
    struct Window: Equatable {
        var frame: String
        var fullScreen = false

        /// Where a workspace's window opens: where it last was, or, with no frame of its own and
        /// no other window open, where the last window was (WORKSPACE-06). Nil fills the screen.
        static func opening(own: Window?, last: Window?, othersOpen: Bool) -> Window? {
            own ?? (othersOpen ? nil : last)
        }
    }

    var workspaces: [Workspace] = []
    /// The window last moved, resized, or closed, kept after its workspace goes, so a launch
    /// that starts fresh still opens where Bridge last was.
    var lastWindow: Window?
}

/// A tab ⌘W closed, and when, so ⇧⌘T can reopen the latest across windows (SHORTCUT-03). Kept in
/// memory only: quitting deletes its session.
struct ClosedTab {
    var entry: AppState.Tab
    var closed: Date
}

/// `state.kdl`: AppState as KDL.
///
///     version 1
///     window "0 0 3840 2130 0 0 3840 2160" full-screen=true
///     workspace "Clients" id="k3m9qa" open=true selected=1 named=true {
///         window "100 100 1280 820 0 0 3840 2130"
///         sidebar pinned=true width=248
///         tab "abc234" session="bridge-abc234" title="logs" last-title="bridge"
///     }
enum StateFile {
    static let version = 1
    static let header = ["Bridge's workspaces and tabs. Bridge rewrites this file on every change."]

    static func encode(_ state: AppState) -> String {
        var nodes = [KDLNode("version", [.number(Double(version))])]
        if let window = state.lastWindow { nodes.append(windowNode(window)) }
        for workspace in state.workspaces {
            var children: [KDLNode] = []
            if let window = workspace.window { children.append(windowNode(window)) }
            children.append(KDLNode("sidebar", properties: [
                KDLProperty(key: "pinned", value: .bool(workspace.sidebarPinned)),
                KDLProperty(key: "width", value: .number(workspace.sidebarWidth)),
            ]))
            if let width = workspace.panelWidth {
                children.append(KDLNode("panel", properties: [KDLProperty(key: "width", value: .number(width))]))
            }
            for tab in workspace.tabs {
                var properties = [KDLProperty(key: "session", value: .string(tab.session))]
                if let title = tab.customTitle { properties.append(KDLProperty(key: "title", value: .string(title))) }
                if let subtitle = tab.customSubtitle { properties.append(KDLProperty(key: "subtitle", value: .string(subtitle))) }
                if let title = tab.lastTitle, !title.isEmpty { properties.append(KDLProperty(key: "last-title", value: .string(title))) }
                if let subtitle = tab.lastSubtitle, !subtitle.isEmpty { properties.append(KDLProperty(key: "last-subtitle", value: .string(subtitle))) }
                children.append(KDLNode("tab", [.string(tab.id)], properties: properties))
            }
            nodes.append(KDLNode("workspace", [.string(workspace.name)], properties: [
                KDLProperty(key: "id", value: .string(workspace.id)),
                KDLProperty(key: "open", value: .bool(workspace.isOpen)),
                KDLProperty(key: "selected", value: .number(Double(workspace.selectedIndex))),
                KDLProperty(key: "named", value: .bool(workspace.named)),
            ], children: children))
        }
        return KDL.serialize(nodes, header: header)
    }

    static func decode(_ text: String) throws -> AppState {
        var state = AppState()
        for node in try KDL.parse(text) {
            switch node.name {
            case "window":
                state.lastWindow = window(from: node)
            case "workspace":
                guard let id = node["id"]?.string else { continue }
                var workspace = AppState.Workspace(id: id, name: node.arguments.first?.string ?? "Workspace")
                // A file from before `named` counts a name other than the default as the user's.
                workspace.named = node["named"]?.bool ?? !WorkspaceNaming.isDefault(workspace.name)
                workspace.isOpen = node["open"]?.bool ?? true
                workspace.selectedIndex = Int(node["selected"]?.number ?? 0)
                if let window = node.child("window").flatMap(window(from:)) {
                    workspace.frame = window.frame
                    workspace.fullScreen = window.fullScreen
                }
                if let sidebar = node.child("sidebar") {
                    workspace.sidebarPinned = sidebar["pinned"]?.bool ?? true
                    workspace.sidebarWidth = sidebar["width"]?.number ?? 248
                }
                workspace.panelWidth = node.child("panel")?["width"]?.number
                workspace.tabs = node.children(named: "tab").compactMap { tab in
                    guard let id = tab.arguments.first?.string, let session = tab["session"]?.string else { return nil }
                    return AppState.Tab(
                        id: id,
                        session: session,
                        customTitle: tab["title"]?.string,
                        customSubtitle: tab["subtitle"]?.string,
                        lastTitle: tab["last-title"]?.string,
                        lastSubtitle: tab["last-subtitle"]?.string
                    )
                }
                state.workspaces.append(workspace)
            default:
                continue
            }
        }
        return state
    }

    private static func windowNode(_ window: AppState.Window) -> KDLNode {
        KDLNode("window", [.string(window.frame)], properties: window.fullScreen ? [KDLProperty(key: "full-screen", value: .bool(true))] : [])
    }

    private static func window(from node: KDLNode) -> AppState.Window? {
        guard let frame = node.arguments.first?.string else { return nil }
        return AppState.Window(frame: frame, fullScreen: node["full-screen"]?.bool ?? false)
    }

    static func load(from url: URL = Paths.state) -> AppState? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        do {
            return try decode(text)
        } catch {
            Log.info("state.kdl unreadable, starting fresh: \(error)")
            return nil
        }
    }

    static func save(_ state: AppState, to url: URL = Paths.state) {
        try? encode(state).write(to: url, atomically: true, encoding: .utf8)
    }

    static func delete(at url: URL = Paths.state) {
        try? FileManager.default.removeItem(at: url)
    }
}

/// `config.kdl`, the settings a person edits. Bridge writes it once, with every setting at its
/// default, so the Settings menu item has something to open.
struct BridgeConfig: Equatable {
    var fontName: String?
    var fontSize: Double?
    /// False when config.kdl turns the font's ligatures off (SETTINGS-10); nil leaves them on.
    var ligatures: Bool?
    /// The calendar page (CALENDAR-01), as config.kdl sets it; nil while it doesn't.
    var calendar: Bool?
    /// Everything outside the terminal panes, as a share of the terminal's font size
    /// (SETTINGS-09); nil for the default, 1.2.
    var interfaceScale: Double?
    /// How the panes without the focus are set back (SETTINGS-13); nil for `InactivePanes.standard`'s.
    var inactiveBlur: Double?
    var inactiveDim: Double?
    var inactiveOutline: Bool?
    /// The command a ⌘-clicked file opens with (SETTINGS-12); nil for the default, VS Code's.
    var editor: String?

    /// Off unless config.kdl turns it on, since reading the calendar takes macOS's calendar access.
    var calendarOn: Bool { calendar ?? false }

    /// A blank command means the default, as clearing the settings page's field does.
    var editorCommand: String {
        let command = (editor ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return command.isEmpty ? Editor.defaultCommand : command
    }

    /// The file Bridge writes when there is none: every setting at its default, without
    /// comments, nodes and their properties in alphabetical order.
    static let template = """
        calendar false
        editor "code --goto"
        font "JetBrainsMono-Regular" ligatures=true size=15
        inactive-panes blur=0.5 dim=0.3 outline=true
        interface scale=1.2

        """

    static func parse(_ text: String) throws -> BridgeConfig {
        var config = BridgeConfig()
        for node in try KDL.parse(text) {
            switch node.name {
            case "font":
                config.fontName = node.arguments.first?.string ?? config.fontName
                config.fontSize = node["size"]?.number ?? config.fontSize
                config.ligatures = node["ligatures"]?.bool ?? config.ligatures
            case "interface":
                config.interfaceScale = node["scale"]?.number ?? config.interfaceScale
            case "inactive-panes":
                config.inactiveBlur = node["blur"]?.number ?? config.inactiveBlur
                config.inactiveDim = node["dim"]?.number ?? config.inactiveDim
                config.inactiveOutline = node["outline"]?.bool ?? config.inactiveOutline
            case "editor":
                config.editor = node.arguments.first?.string ?? config.editor
            case "calendar":
                // A bare `calendar` turns it on, as `calendar true` does.
                config.calendar = node.arguments.first?.bool ?? true
            default:
                break
            }
        }
        return config
    }

    static func load(from url: URL = Paths.config) -> BridgeConfig {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return BridgeConfig() }
        do {
            return try parse(text)
        } catch {
            Log.info("config.kdl unreadable, using defaults: \(error)")
            return BridgeConfig()
        }
    }

    /// The settings file, written from the template first if there is none.
    static func ensureFile(at url: URL = Paths.config) -> URL {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? template.write(to: url, atomically: true, encoding: .utf8)
        }
        return url
    }
}
