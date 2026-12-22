import AppKit

/// Files dragged onto a tab's terminal, as the text the drop pastes (TAB-15).
enum FileDrop {
    /// The full paths of the files and folders on a drag's pasteboard.
    static func paths(on pasteboard: NSPasteboard) -> [String] {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        // Finder can hand over file reference URLs (`/.file/id=…`), which `filePathURL` turns into paths.
        return urls.compactMap { ($0 as NSURL).filePathURL?.path }
    }

    /// The paths as the shell reads them, with a space after each so typing goes on from there.
    static func text(for paths: [String]) -> String {
        paths.map { ShellPath.escape($0) + " " }.joined()
    }
}

/// A path written as one word of a shell command: `/tmp/My\ File.png`.
enum ShellPath {
    /// ASCII no shell reads as anything but itself in the middle of a word.
    private static let plain = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/._-+,:@%=~".unicodeScalars)

    static func escape(_ path: String) -> String {
        // A backslash can't escape a newline, and a control character sent as itself could end
        // the paste early and run what follows it. `$'…'` spells them out.
        if path.unicodeScalars.contains(where: isControl) {
            let body = path.unicodeScalars.map { scalar -> String in
                if isControl(scalar) { return String(scalar).utf8.map { String(format: "\\%03o", $0) }.joined() }
                return scalar == "'" || scalar == "\\" ? "\\\(scalar)" : String(scalar)
            }
            return "$'\(body.joined())'"
        }
        var escaped = String.UnicodeScalarView()
        for scalar in path.unicodeScalars {
            if scalar.isASCII, !plain.contains(scalar) { escaped.append("\\") }
            escaped.append(scalar)
        }
        return String(escaped)
    }

    private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.generalCategory == .control
    }

    /// A word on a row of the terminal that has a backslash in it.
    struct Word: Equatable {
        let columns: Range<Int>
        /// As it is printed.
        let raw: String
        /// With its escapes read.
        let path: String
    }

    /// The escaped words on a row, one string for each column (empty for the second half of a
    /// wide character). Lines drawn between panes end a word as a space does.
    static func words(in cells: [String]) -> [Word] {
        var words: [Word] = []
        var start = 0, raw = "", path = "", escaping = false
        func end(at column: Int) {
            if raw.contains("\\"), !path.isEmpty { words.append(Word(columns: start..<column, raw: raw, path: path)) }
            (start, raw, path, escaping) = (column + 1, "", "", false)
        }
        for (column, cell) in cells.enumerated() {
            if isLine(cell) || (cell == " " && !escaping) {
                end(at: column)
                continue
            }
            raw += cell
            if cell == "\\", !escaping {
                escaping = true
            } else {
                path += cell
                escaping = false
            }
        }
        end(at: cells.count)
        return words
    }

    /// Box-drawing characters, which zellij draws its dividers with.
    private static func isLine(_ cell: String) -> Bool {
        cell.unicodeScalars.first.map { (0x2500...0x257F).contains($0.value) } ?? false
    }
}
