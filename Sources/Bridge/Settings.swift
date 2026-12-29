import AppKit

/// Bridge's settings, read from config.kdl and read again whenever the file changes. A file that
/// doesn't parse keeps the settings Bridge had, and says why on the settings page.
@MainActor
final class SettingsStore {
    let url: URL
    private(set) var config = BridgeConfig()
    private(set) var problem: String?
    private var modified: Date?
    private var timer: Timer?
    /// Called after a change to the file was read, cleanly or not.
    var onChange: (() -> Void)?

    init(url: URL = Paths.config) {
        self.url = url
        read()
    }

    func watch() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    var style: TerminalStyle { TerminalStyle.load(config: config) }


    var snapshot: SettingsSnapshot {
        let font = style.font
        let source = config.line(for: "font")
        let options = Self.fontOptions(chosen: config.fontName, ligatures: config.ligatures != false)
        let size = Double(TerminalStyle.load(config: config).font.pointSize)
        let inactive = InactivePanes(config), inactiveSource = config.line(for: "inactive-panes")
        return SettingsSnapshot(
            path: url.path,
            rows: [
                .init(label: "Terminal font", value: font.familyName ?? font.fontName, source: source,
                      control: .init(kind: "fonts", key: "fontName", value: .string(config.fontName == TerminalFonts.defaultFace ? "" : config.fontName ?? ""), options: options)),
                .init(label: "Font size", value: "\(KDL.literal(.number(size))) pt", source: source,
                      control: .init(kind: "stepper", key: "fontSize", value: .number(size),
                                     min: Double(TerminalStyle.minimumSize), max: Double(TerminalStyle.maximumSize))),
            ] + (Ligatures.supported(by: font) ? [
                .init(label: "Ligatures", value: config.ligatures == false ? "Off" : "On", source: source,
                      control: .init(kind: "toggle", key: "ligatures", value: .bool(config.ligatures != false))),
            ] : []) + [
                .init(label: "Interface scale", value: Interface.percent(Interface.scale(config.interfaceScale)), source: config.line(for: "interface"),
                      control: .init(kind: "slider", key: "interfaceScale", value: .number(Interface.scale(config.interfaceScale)),
                                     min: Interface.minimumScale, max: Interface.maximumScale, step: Interface.scaleStep,
                                     marks: Interface.marks)),
                .init(label: "Inactive pane dimming", value: Interface.percent(inactive.dim), source: inactiveSource,
                      control: .init(kind: "stepper", key: "inactiveDim", value: .number(inactive.dim),
                                     min: 0, max: InactivePanes.maximumDim, step: InactivePanes.dimStep)),
                .init(label: "Inactive pane blur", value: inactive.blur == 0 ? "Off" : "\(KDL.literal(.number(inactive.blur))) pt", source: inactiveSource,
                      control: .init(kind: "stepper", key: "inactiveBlur", value: .number(inactive.blur),
                                     min: 0, max: InactivePanes.maximumBlur, step: InactivePanes.blurStep)),
                .init(label: "Inactive pane outline", value: inactive.outline ? "On" : "Off", source: inactiveSource,
                      control: .init(kind: "toggle", key: "inactiveOutline", value: .bool(inactive.outline))),
                .init(label: "Calendar page (⌘J)", value: config.calendarOn ? "On" : "Off", source: config.calendar.map { "calendar \($0)" },
                      control: .init(kind: "toggle", key: "calendar", value: .bool(config.calendarOn))),
                .init(label: "Editor (⌘-click)", value: config.editorCommand, source: config.line(for: "editor"),
                      control: .init(kind: "text", key: "editor", value: .string(config.editorCommand))),
            ],
            error: problem
        )
    }

    /// The settings page's fonts (SETTINGS-11): the catalog's, each with why it's there, who made
    /// it, where it comes from, and a preview drawn with `ligatures` as the terminal would draw
    /// it; plus a font config.kdl names that the catalog doesn't. The
    /// default font has the empty value, and choosing it writes the default's name into config.kdl.
    static func fontOptions(chosen: String?, ligatures: Bool = true, offered: [TerminalFonts.Offered] = TerminalFonts.offered()) -> [SettingsSnapshot.Option] {
        var options = offered.map { font -> SettingsSnapshot.Option in
            let entry = font.entry
            var tags = [entry.source.label]
            if let face = NSFont(name: font.postScriptName, size: 15), Ligatures.supported(by: face) { tags.append("Ligatures") }
            let isDefault = entry.family == TerminalFonts.defaultFamily
            if isDefault { tags.insert("Default", at: 0) }
            return .init(value: isDefault ? "" : font.postScriptName, label: entry.family, detail: entry.why,
                         maker: "\(entry.maker), \(entry.year)", tags: tags,
                         preview: FontPreview.dataURL(face: font.postScriptName, ligatures: ligatures))
        }
        if let chosen, !chosen.isEmpty, !offered.contains(where: { $0.postScriptName == chosen }), chosen != TerminalFonts.defaultFace {
            let shown = NSFont(name: chosen, size: 15)?.displayName
            options.append(.init(value: chosen, label: shown ?? chosen,
                                 detail: shown == nil ? "Named in config.kdl, but not on this Mac." : "Named in config.kdl.",
                                 tags: [], preview: FontPreview.dataURL(face: chosen, ligatures: ligatures)))
        }
        return options
    }

    /// Writes one setting the settings page changed into config.kdl, in place, and applies it.
    /// The rest of the file, comments and all, stays as the user wrote it (SETTINGS-08). A value
    /// set back to its default stays written, so the file keeps saying what Bridge uses.
    func set(_ key: String, to value: Any) {
        guard problem == nil else { return }
        var next = config
        switch key {
        case "fontName":
            let name = (value as? String) ?? ""
            next.fontName = name.isEmpty ? TerminalFonts.defaultFace : name
        case "fontSize":
            guard let size = (value as? NSNumber)?.doubleValue else { return }
            let clamped = min(Double(TerminalStyle.maximumSize), max(Double(TerminalStyle.minimumSize), size))
            next.fontSize = clamped
        case "interfaceScale":
            guard let raw = (value as? NSNumber)?.doubleValue else { return }
            next.interfaceScale = Interface.scale(raw)
        case "inactiveDim":
            guard let dim = (value as? NSNumber)?.doubleValue else { return }
            next.inactiveDim = InactivePanes(blur: 0, dim: dim, outline: true).dim
        case "inactiveBlur":
            guard let blur = (value as? NSNumber)?.doubleValue else { return }
            next.inactiveBlur = InactivePanes(blur: blur, dim: 0, outline: true).blur
        case "inactiveOutline":
            guard let on = value as? Bool else { return }
            next.inactiveOutline = on
        case "calendar":
            guard let on = value as? Bool else { return }
            next.calendar = on
        case "editor":
            guard let command = value as? String else { return }
            next.editor = command
            next.editor = next.editorCommand
        case "ligatures":
            guard let on = value as? Bool else { return }
            next.ligatures = on
        default:
            return
        }
        guard next != config else { return }
        let node = ["calendar": "calendar", "editor": "editor", "interfaceScale": "interface",
                    "inactiveBlur": "inactive-panes", "inactiveDim": "inactive-panes", "inactiveOutline": "inactive-panes"][key] ?? "font"
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? BridgeConfig.template
        let edited = ConfigEdit.set(node, to: next.line(for: node), in: text)
        do {
            try edited.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            Log.info("couldn't write config.kdl: \(error)")
            return
        }
        read()
        onChange?()
    }

    private var currentModified: Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    private func check() {
        guard currentModified != modified else { return }
        read()
        onChange?()
    }

    private func read() {
        modified = currentModified
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            config = BridgeConfig()
            problem = nil
            return
        }
        do {
            config = try BridgeConfig.parse(text)
            problem = nil
        } catch {
            problem = "\(error)"
            Log.info("config.kdl unreadable, keeping the last settings: \(error)")
        }
    }
}

/// Everything outside the terminal panes, the sidebar's tabs and the side panel, sized as a share
/// of the terminal's one font size, so ⌘= and ⌘- move it all together (SETTINGS-09, SHORTCUT-10).
enum Interface {
    static let minimumScale = 0.5
    static let maximumScale = 2.0
    static let defaultScale = 1.2
    /// The settings page's slider stops at every tenth, and labels these.
    static let scaleStep = 0.1
    static let marks = [0.5, 1, 1.5, 2]
    /// The bounds of the interface's text, in points, which the sidebar's rows are drawn to hold:
    /// at most twice the default terminal font, so every stop up to 200% shows at that font.
    static let minimumTextSize: CGFloat = 10
    static let maximumTextSize: CGFloat = 32
    /// The side panel's body text, in points, at a page zoom of 1.
    static let panelTextSize: CGFloat = 13

    /// `scale` kept between 0.5 and 2, to the hundredth; 1.2 when config.kdl sets none.
    static func scale(_ scale: Double?) -> Double {
        guard let scale, scale.isFinite else { return defaultScale }
        return (min(maximumScale, max(minimumScale, scale)) * 100).rounded() / 100
    }

    /// The interface's text size for a terminal font of `terminal` points, kept to what the
    /// sidebar's rows can hold.
    static func textSize(terminal: CGFloat, scale: Double?) -> CGFloat {
        let size = (terminal * CGFloat(Self.scale(scale))).rounded()
        return min(Interface.maximumTextSize, max(Interface.minimumTextSize, size))
    }

    static func percent(_ scale: Double) -> String { "\(Int((scale * 100).rounded()))%" }
}

extension BridgeConfig {
    /// The config.kdl line that says what this config holds for `node`, its properties in
    /// alphabetical order, or nil when it holds nothing for it.
    func line(for node: String) -> String? {
        switch node {
        case "font":
            guard fontName != nil || fontSize != nil || ligatures != nil else { return nil }
            var parts = ["font"]
            if let fontName { parts.append(KDL.literal(.string(fontName))) }
            if let ligatures { parts.append("ligatures=\(ligatures)") }
            if let fontSize { parts.append("size=\(KDL.literal(.number(fontSize)))") }
            return parts.joined(separator: " ")
        case "interface":
            return interfaceScale.map { "interface scale=\(KDL.literal(.number($0)))" }
        case "inactive-panes":
            guard inactiveBlur != nil || inactiveDim != nil || inactiveOutline != nil else { return nil }
            var parts = ["inactive-panes"]
            if let inactiveBlur { parts.append("blur=\(KDL.literal(.number(inactiveBlur)))") }
            if let inactiveDim { parts.append("dim=\(KDL.literal(.number(inactiveDim)))") }
            if let inactiveOutline { parts.append("outline=\(inactiveOutline)") }
            return parts.joined(separator: " ")
        case "calendar":
            return calendar.map { "calendar \($0)" }
        case "editor":
            return editor.map { "editor \(KDL.literal(.string($0)))" }
        default:
            return nil
        }
    }
}

/// Changes one top-level node of config.kdl by its lines, so the user's comments, order, and
/// other nodes survive. The first live line for the node takes the new text and any later ones
/// go; with none, a commented-out line for it is replaced, and failing that the line goes in
/// alphabetical order among the top-level nodes. A nil line removes the node.
enum ConfigEdit {
    static func set(_ node: String, to line: String?, in text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        var depth = 0
        var live: [Int] = []
        var commented: Int?
        var later: Int?
        for (index, raw) in lines.enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if depth == 0 {
                if later == nil, !trimmed.hasPrefix("/"),
                   let name = trimmed.split(whereSeparator: { " \t{;".contains($0) }).first, name > Substring(node) {
                    later = index
                }
                if startsNode(node, trimmed) {
                    live.append(index)
                } else if trimmed.hasPrefix("//"), commented == nil,
                          startsNode(node, String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)) {
                    commented = index
                }
            }
            depth = max(0, depth + braceBalance(raw))
        }
        if let first = live.first {
            for index in live.dropFirst().reversed() { lines.remove(at: index) }
            if let line { lines[first] = line } else { lines.remove(at: first) }
        } else if let line {
            if let commented {
                lines[commented] = line
            } else if let later {
                lines.insert(line, at: later)
            } else {
                if lines.last == "" { lines.removeLast() }
                lines.append(line)
                lines.append("")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func startsNode(_ node: String, _ trimmed: String) -> Bool {
        guard trimmed.hasPrefix(node) else { return false }
        let rest = trimmed.dropFirst(node.count)
        return rest.isEmpty || rest.first == " " || rest.first == "\t" || rest.first == "{" || rest.first == ";"
    }

    /// Opening less closing braces on a line, outside strings and `//` comments.
    private static func braceBalance(_ line: String) -> Int {
        var balance = 0, quoted = false, escaped = false
        var previous: Character?
        for c in line {
            if quoted {
                if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { quoted = false }
            } else if c == "\"" {
                quoted = true
            } else if c == "/", previous == "/" {
                break
            } else if c == "{" {
                balance += 1
            } else if c == "}" {
                balance -= 1
            }
            previous = c
        }
        return balance
    }
}
