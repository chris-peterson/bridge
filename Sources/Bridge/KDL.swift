import Foundation

/// A KDL v1 reader and writer, the dialect zellij's config uses, so Bridge's files read the same.
/// It covers what Bridge writes and what a person editing by hand is likely to type: comments,
/// slashdash, raw strings, escapes, type annotations (read and ignored), and v2's `#true`.
enum KDLValue: Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    var string: String? { if case .string(let s) = self { return s } else { return nil } }
    var number: Double? { if case .number(let n) = self { return n } else { return nil } }
    var bool: Bool? { if case .bool(let b) = self { return b } else { return nil } }
}

struct KDLProperty: Equatable {
    var key: String
    var value: KDLValue
}

struct KDLNode: Equatable {
    var name: String
    var arguments: [KDLValue] = []
    var properties: [KDLProperty] = []
    var children: [KDLNode] = []

    init(_ name: String, _ arguments: [KDLValue] = [], properties: [KDLProperty] = [], children: [KDLNode] = []) {
        self.name = name
        self.arguments = arguments
        self.properties = properties
        self.children = children
    }

    /// A property's value; the last one wins when a key repeats, as the spec says.
    subscript(key: String) -> KDLValue? { properties.last { $0.key == key }?.value }

    func child(_ name: String) -> KDLNode? { children.first { $0.name == name } }
    func children(named name: String) -> [KDLNode] { children.filter { $0.name == name } }
}

struct KDLError: Error, CustomStringConvertible {
    let line: Int
    let message: String
    var description: String { "line \(line): \(message)" }
}

enum KDL {
    static func parse(_ text: String) throws -> [KDLNode] {
        var parser = Parser(Array(text.unicodeScalars))
        return try parser.document()
    }

    static func serialize(_ nodes: [KDLNode], header: [String] = []) -> String {
        var out = header.map { "// \($0)\n" }.joined()
        for node in nodes { write(node, indent: 0, into: &out) }
        return out
    }

    private static func write(_ node: KDLNode, indent: Int, into out: inout String) {
        out += String(repeating: "    ", count: indent) + identifier(node.name)
        for argument in node.arguments { out += " " + literal(argument) }
        for property in node.properties { out += " \(identifier(property.key))=\(literal(property.value))" }
        if !node.children.isEmpty {
            out += " {\n"
            for child in node.children { write(child, indent: indent + 1, into: &out) }
            out += String(repeating: "    ", count: indent) + "}"
        }
        out += "\n"
    }

    static func identifier(_ name: String) -> String {
        isBareIdentifier(name) ? name : quote(name)
    }

    static func literal(_ value: KDLValue) -> String {
        switch value {
        case .string(let s): return quote(s)
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        case .number(let n):
            if n.rounded() == n, abs(n) < 1e15 { return String(Int64(n)) }
            return String(n)
        }
    }

    static func quote(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    out += "\\u{\(String(scalar.value, radix: 16))}"
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    static func isBareIdentifier(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first, !["true", "false", "null"].contains(name) else { return false }
        if CharacterSet.decimalDigits.contains(first) { return false }
        let scalars = Array(name.unicodeScalars)
        if (first == "-" || first == "+"), scalars.count > 1, CharacterSet.decimalDigits.contains(scalars[1]) { return false }
        return scalars.allSatisfy(Parser.isIdentifierScalar)
    }

    // MARK: Parser

    struct Parser {
        let s: [Unicode.Scalar]
        var i = 0
        var line = 1

        init(_ scalars: [Unicode.Scalar]) { s = scalars }

        static let newlines: Set<Unicode.Scalar> = ["\n", "\r", "\u{85}", "\u{0C}", "\u{2028}", "\u{2029}"]
        static let nonIdentifier: Set<Unicode.Scalar> = ["\\", "/", "(", ")", "{", "}", "<", ">", ";", "[", "]", "=", ",", "\"", "#"]

        static func isSpace(_ c: Unicode.Scalar) -> Bool {
            c == " " || c == "\t" || c == "\u{FEFF}" || (CharacterSet.whitespaces.contains(c) && !newlines.contains(c))
        }

        static func isIdentifierScalar(_ c: Unicode.Scalar) -> Bool {
            c.value > 0x20 && !nonIdentifier.contains(c) && !newlines.contains(c) && !isSpace(c)
        }

        var atEnd: Bool { i >= s.count }
        var peek: Unicode.Scalar? { i < s.count ? s[i] : nil }
        func peek(_ offset: Int) -> Unicode.Scalar? { i + offset < s.count ? s[i + offset] : nil }

        mutating func advance() {
            if s[i] == "\n" || (s[i] == "\r" && peek(1) != "\n") || (Self.newlines.contains(s[i]) && s[i] != "\r") { line += 1 }
            i += 1
        }

        func error(_ message: String) -> KDLError { KDLError(line: line, message: message) }

        mutating func document() throws -> [KDLNode] {
            let nodes = try nodeList(inBlock: false)
            if !atEnd { throw error("unexpected \"\(s[i])\"") }
            return nodes
        }

        /// Nodes until EOF, or until `}` inside a children block.
        mutating func nodeList(inBlock: Bool) throws -> [KDLNode] {
            var nodes: [KDLNode] = []
            while true {
                try skipLinespace()
                guard let c = peek else { return nodes }
                if c == "}" {
                    if inBlock { return nodes }
                    throw error("unexpected \"}\"")
                }
                if c == "/", peek(1) == "-" {
                    i += 2
                    try skipNodeSpace()
                    _ = try node()
                    continue
                }
                nodes.append(try node())
            }
        }

        mutating func node() throws -> KDLNode {
            try skipTypeAnnotation()
            var node = KDLNode(try identifierOrString())
            while true {
                let hadSpace = try skipNodeSpace()
                guard let c = peek else { return node }
                if c == ";" { i += 1; return node }
                if Self.newlines.contains(c) { return node }
                if c == "}" { return node }
                if c == "/", peek(1) == "/" { skipLineComment(); return node }
                var discard = false
                if c == "/", peek(1) == "-" {
                    i += 2
                    try skipNodeSpace()
                    discard = true
                }
                if peek == "{" {
                    i += 1
                    let children = try nodeList(inBlock: true)
                    guard peek == "}" else { throw error("missing \"}\"") }
                    i += 1
                    if !discard { node.children += children }
                    continue
                }
                guard hadSpace || discard else { throw error("expected a space before \"\(c)\"") }
                try skipTypeAnnotation()
                // A property is a key (bare or quoted) followed directly by "=".
                let start = i, startLine = line
                if let key = try? identifierOrString(), peek == "=" {
                    i += 1
                    try skipTypeAnnotation()
                    let value = try value()
                    if !discard { node.properties.append(KDLProperty(key: key, value: value)) }
                    continue
                }
                i = start
                line = startLine
                let value = try value()
                if !discard { node.arguments.append(value) }
            }
        }

        mutating func identifierOrString() throws -> String {
            guard let c = peek else { throw error("expected a name") }
            if c == "\"" { return try quotedString() }
            if c == "r", peek(1) == "\"" || peek(1) == "#" { return try rawString() }
            let start = i
            while let c = peek, Self.isIdentifierScalar(c) { i += 1 }
            guard i > start else { throw error("expected a name, found \"\(c)\"") }
            return String(String.UnicodeScalarView(s[start..<i]))
        }

        mutating func value() throws -> KDLValue {
            guard let c = peek else { throw error("expected a value") }
            if c == "\"" { return .string(try quotedString()) }
            if c == "r", peek(1) == "\"" || peek(1) == "#" { return .string(try rawString()) }
            let start = i
            while let c = peek, Self.isIdentifierScalar(c) || c == "#" { i += 1 }
            let word = String(String.UnicodeScalarView(s[start..<i]))
            switch word {
            case "true", "#true": return .bool(true)
            case "false", "#false": return .bool(false)
            case "null", "#null": return .null
            default:
                if let number = Self.number(word) { return .number(number) }
                throw error(word.isEmpty ? "expected a value, found \"\(c)\"" : "\"\(word)\" is not a value; strings need quotes")
            }
        }

        static func number(_ word: String) -> Double? {
            var text = word.replacingOccurrences(of: "_", with: "")
            var sign = 1.0
            if text.hasPrefix("-") { sign = -1; text.removeFirst() } else if text.hasPrefix("+") { text.removeFirst() }
            for (prefix, radix) in [("0x", 16), ("0o", 8), ("0b", 2)] where text.hasPrefix(prefix) {
                return Int64(text.dropFirst(2), radix: radix).map { sign * Double($0) }
            }
            guard let first = text.unicodeScalars.first, CharacterSet.decimalDigits.contains(first),
                  let value = Double(text) else { return nil }
            return sign * value
        }

        mutating func quotedString() throws -> String {
            i += 1
            var out = String.UnicodeScalarView()
            while true {
                guard let c = peek else { throw error("unterminated string") }
                if c == "\"" { i += 1; return String(out) }
                if c == "\\" {
                    i += 1
                    guard let e = peek else { throw error("unterminated string") }
                    i += 1
                    switch e {
                    case "n": out.append("\n")
                    case "r": out.append("\r")
                    case "t": out.append("\t")
                    case "\\": out.append("\\")
                    case "/": out.append("/")
                    case "\"": out.append("\"")
                    case "b": out.append("\u{08}")
                    case "f": out.append("\u{0C}")
                    case "u":
                        guard peek == "{" else { throw error("bad \\u escape") }
                        i += 1
                        let start = i
                        while let h = peek, h != "}" { i += 1 }
                        guard peek == "}", let code = UInt32(String(String.UnicodeScalarView(s[start..<i])), radix: 16),
                              let scalar = Unicode.Scalar(code) else { throw error("bad \\u escape") }
                        i += 1
                        out.append(scalar)
                    default: throw error("unknown escape \\\(e)")
                    }
                    continue
                }
                advance()
                out.append(c)
            }
        }

        mutating func rawString() throws -> String {
            i += 1
            var hashes = 0
            while peek == "#" { hashes += 1; i += 1 }
            guard peek == "\"" else { throw error("bad raw string") }
            i += 1
            let start = i
            while i < s.count {
                if s[i] == "\"", (0..<hashes).allSatisfy({ peek($0 + 1) == "#" }) {
                    let text = String(String.UnicodeScalarView(s[start..<i]))
                    i += 1 + hashes
                    return text
                }
                advance()
            }
            throw error("unterminated raw string")
        }

        mutating func skipTypeAnnotation() throws {
            guard peek == "(" else { return }
            i += 1
            _ = try identifierOrString()
            guard peek == ")" else { throw error("missing \")\"") }
            i += 1
        }

        mutating func skipLineComment() {
            while let c = peek, !Self.newlines.contains(c) { i += 1 }
        }

        mutating func skipBlockComment() throws {
            i += 2
            var depth = 1
            while depth > 0 {
                guard !atEnd else { throw error("unterminated comment") }
                if peek == "/", peek(1) == "*" { depth += 1; i += 2; continue }
                if peek == "*", peek(1) == "/" { depth -= 1; i += 2; continue }
                advance()
            }
        }

        /// Spaces, block comments, and line continuations within a node.
        @discardableResult
        mutating func skipNodeSpace() throws -> Bool {
            var skipped = false
            while let c = peek {
                if Self.isSpace(c) {
                    i += 1
                } else if c == "/", peek(1) == "*" {
                    try skipBlockComment()
                } else if c == "\\" {
                    i += 1
                    while let c = peek, Self.isSpace(c) { i += 1 }
                    if peek == "/", peek(1) == "/" { skipLineComment() }
                    if let c = peek, Self.newlines.contains(c) { advance() } else if !atEnd { throw error("expected a newline after \\") }
                } else {
                    break
                }
                skipped = true
            }
            return skipped
        }

        /// Everything between nodes: spaces, newlines, semicolons, and comments.
        mutating func skipLinespace() throws {
            while let c = peek {
                if Self.isSpace(c) || c == ";" {
                    i += 1
                } else if Self.newlines.contains(c) {
                    advance()
                } else if c == "/", peek(1) == "/" {
                    skipLineComment()
                } else if c == "/", peek(1) == "*" {
                    try skipBlockComment()
                } else {
                    break
                }
            }
        }
    }
}
