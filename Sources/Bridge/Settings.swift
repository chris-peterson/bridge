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

    var tabsTextSize: CGFloat {
        min(TabCardView.maximumTextSize, max(TabCardView.minimumTextSize, config.tabsSize.map { CGFloat($0) } ?? TabCardView.defaultTextSize))
    }

    var snapshot: SettingsSnapshot {
        let font = style.font
        var source: String?
        if let name = config.fontName {
            source = "font \"\(name)\"" + (config.fontSize.map { " size=\(KDL.literal(.number($0)))" } ?? "")
        } else if let size = config.fontSize {
            source = "font size=\(KDL.literal(.number(size)))"
        }
        let fonts = NSFontManager.shared.availableFontNames(with: .fixedPitchFontMask) ?? []
        let named = fonts.compactMap { name in NSFont(name: name, size: 12).map { (name: name, shown: $0.displayName ?? name) } }
            .sorted { $0.shown.localizedStandardCompare($1.shown) == .orderedAscending }
        var options = [SettingsSnapshot.Option(value: "", label: "Default (PT Mono)")]
        options += named.map { .init(value: $0.name, label: $0.shown) }
        if let name = config.fontName, !fonts.contains(name) { options.append(.init(value: name, label: name)) }
        let size = Double(TerminalStyle.load(config: config).font.pointSize)
        return SettingsSnapshot(
            path: url.path,
            rows: [
                .init(label: "Terminal font", value: font.displayName ?? font.fontName, source: source,
                      control: .init(kind: "choice", key: "fontName", value: .string(config.fontName ?? ""), options: options)),
                .init(label: "Font size", value: "\(KDL.literal(.number(size))) pt", source: source,
                      control: .init(kind: "stepper", key: "fontSize", value: .number(size),
                                     min: Double(TerminalStyle.minimumSize), max: Double(TerminalStyle.maximumSize))),
                .init(label: "Tab text size", value: "\(KDL.literal(.number(Double(tabsTextSize)))) pt", source: config.line(for: "tabs"),
                      control: .init(kind: "stepper", key: "tabsSize", value: .number(Double(tabsTextSize)),
                                     min: Double(TabCardView.minimumTextSize), max: Double(TabCardView.maximumTextSize))),
                .init(label: "Calendar page (⌘J)", value: config.calendarOn ? "On" : "Off", source: config.calendar.map { "calendar \($0)" },
                      control: .init(kind: "toggle", key: "calendar", value: .bool(config.calendarOn))),
            ],
            error: problem
        )
    }

    /// Writes one setting the settings page changed into config.kdl, in place, and applies it.
    /// The rest of the file, comments and all, stays as the user wrote it (SETTINGS-08).
    func set(_ key: String, to value: Any) {
        guard problem == nil else { return }
        var next = config
        switch key {
        case "fontName":
            let name = (value as? String) ?? ""
            next.fontName = name.isEmpty ? nil : name
        case "fontSize":
            guard let size = (value as? NSNumber)?.doubleValue else { return }
            let clamped = min(Double(TerminalStyle.maximumSize), max(Double(TerminalStyle.minimumSize), size))
            next.fontSize = clamped == 15 && next.fontName == nil ? nil : clamped
        case "tabsSize":
            guard let size = (value as? NSNumber)?.doubleValue else { return }
            let clamped = min(Double(TabCardView.maximumTextSize), max(Double(TabCardView.minimumTextSize), size))
            next.tabsSize = clamped == Double(TabCardView.defaultTextSize) ? nil : clamped
        case "calendar":
            guard let on = value as? Bool else { return }
            next.calendar = on
        default:
            return
        }
        guard next != config else { return }
        let node = ["calendar": "calendar", "tabsSize": "tabs"][key] ?? "font"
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

extension BridgeConfig {
    /// The config.kdl line that says what this config holds for `node`, or nil for the default.
    func line(for node: String) -> String? {
        switch node {
        case "font":
            guard fontName != nil || fontSize != nil else { return nil }
            var parts = ["font"]
            if let fontName { parts.append(KDL.literal(.string(fontName))) }
            if let fontSize { parts.append("size=\(KDL.literal(.number(fontSize)))") }
            return parts.joined(separator: " ")
        case "tabs":
            return tabsSize.map { "tabs size=\(KDL.literal(.number($0)))" }
        case "calendar":
            return calendar.map { "calendar \($0)" }
        default:
            return nil
        }
    }
}

/// Changes one top-level node of config.kdl by its lines, so the user's comments, order, and
/// other nodes survive. The first live line for the node takes the new text and any later ones
/// go; with none, the template's commented-out line for it is replaced, and failing that the
/// line is added at the end. A nil line removes the node, back to its default.
enum ConfigEdit {
    static func set(_ node: String, to line: String?, in text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        var depth = 0
        var live: [Int] = []
        var commented: Int?
        for (index, raw) in lines.enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if depth == 0 {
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
