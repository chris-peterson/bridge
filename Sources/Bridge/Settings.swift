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
        var source: String?
        if let name = config.fontName {
            source = "font \"\(name)\"" + (config.fontSize.map { " size=\(KDL.literal(.number($0)))" } ?? "")
        } else if let size = config.fontSize {
            source = "font size=\(KDL.literal(.number(size)))"
        }
        return SettingsSnapshot(
            path: url.path,
            rows: [
                .init(label: "Terminal font", value: "\(font.displayName ?? font.fontName), \(KDL.literal(.number(Double(font.pointSize)))) pt", source: source),
                .init(label: "Calendar page (⌘J)", value: config.calendarOn ? "On" : "Off", source: config.calendar.map { "calendar \($0)" }),
            ],
            error: problem
        )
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
