import Foundation

/// zellij starts each new tab locked (ZELLIJ-07): every key reaches the program in the pane, so
/// Ctrl keys belong to the shell and Claude Code, and ⌘ keys to Bridge. Option+G unlocks
/// zellij's own keys for one command.
///
/// zellij's default preset sends every mode back to Normal when it's done, which would leave a
/// tab unlocked after one pane command. So Bridge writes its own preset:
/// the bundled zellij's default, dumped as it runs, with every way back to Normal pointed at
/// Locked instead, except in Locked itself, which is the way in. zellij's own key for that is
/// Ctrl+G, the one key Locked would still keep from the program, and the one that opens a Claude
/// Code prompt in an editor; Option+G, which zellij leaves free, takes its place. The preset
/// also binds the keys Bridge finds text with (`FindKey`).
enum ZellijKeys {
    static let url = Paths.appSupport.appendingPathComponent("zellij-keys.kdl")

    /// Bridge's preset from zellij's default one.
    static func preset(fromDefault dump: String) -> String {
        var lines: [String] = []
        var block: String?
        var inKeybinds = false
        for line in dump.components(separatedBy: "\n") {
            // A mode's block opens four spaces in and closes at the same depth.
            if line.hasPrefix("    "), !line.hasPrefix("     "), line.hasSuffix("{") {
                block = line.trimmingCharacters(in: .whitespaces)
            } else if line == "    }" {
                block = nil
            }
            if line == "keybinds {" { inKeybinds = true }
            if line == "}", inKeybinds {
                inKeybinds = false
                lines += FindKey.bindings
            }
            if line == #"    name "Default""# {
                lines.append(#"    name "Bridge""#)
                lines.append(#"    default_mode "locked""#)
                continue
            }
            let line = line.replacingOccurrences(of: #""{primary} g""#, with: #""{secondary} g""#)
            lines.append(block == "locked {" ? line
                : line.replacingOccurrences(of: #"SwitchToMode "Normal""#, with: #"SwitchToMode "Locked""#))
        }
        return lines.joined(separator: "\n")
    }

    /// Writes the preset for `zellij` and returns its path; nil when zellij can't dump its keys,
    /// so tabs start as zellij's own config says.
    static func install(_ zellij: Zellij) -> String? {
        let result = zellij.run(["setup", "--dump-keybinds", "default"])
        guard result.status == 0, result.output.contains("keybinds {") else {
            Log.info("zellij keys: no default preset to start from")
            return nil
        }
        do {
            try preset(fromDefault: result.output).write(to: url, atomically: true, encoding: .utf8)
            return url.path
        } catch {
            Log.info("zellij keys: \(error)")
            return nil
        }
    }
}
