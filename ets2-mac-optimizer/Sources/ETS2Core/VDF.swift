import Foundation

/// Valve 文本 KeyValues（.vdf）的最小解析/序列化实现。
/// 用于读写 Steam 的 libraryfolders.vdf 与 localconfig.vdf。
public indirect enum VDFValue: Equatable {
    case string(String)
    case object(VDFObject)

    public var stringValue: String? { if case let .string(s) = self { return s } else { return nil } }
    public var objectValue: VDFObject? { if case let .object(o) = self { return o } else { return nil } }
}

public struct VDFObject: Equatable {
    public struct Entry: Equatable {
        public var key: String
        public var value: VDFValue
    }

    public var entries: [Entry] = []

    public init(entries: [Entry] = []) { self.entries = entries }

    /// Steam 的键名大小写不敏感（例如 "apps" / "Apps"）。
    public subscript(key: String) -> VDFValue? {
        get { entries.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }?.value }
        set {
            if let i = entries.firstIndex(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) {
                if let newValue { entries[i].value = newValue } else { entries.remove(at: i) }
            } else if let newValue {
                entries.append(Entry(key: key, value: newValue))
            }
        }
    }

    public func object(_ key: String) -> VDFObject? { self[key]?.objectValue }
    public func string(_ key: String) -> String? { self[key]?.stringValue }

    /// 沿路径读取；任一级缺失返回 nil。
    public func value(at path: [String]) -> VDFValue? {
        guard let first = path.first else { return .object(self) }
        guard let v = self[first] else { return nil }
        if path.count == 1 { return v }
        return v.objectValue?.value(at: Array(path.dropFirst()))
    }

    /// 沿路径写入，自动创建缺失的中间对象。
    public mutating func setValue(_ value: VDFValue, at path: [String]) {
        guard let first = path.first else { return }
        if path.count == 1 { self[first] = value; return }
        var child = self[first]?.objectValue ?? VDFObject()
        child.setValue(value, at: Array(path.dropFirst()))
        self[first] = .object(child)
    }
}

public enum VDF {
    public static func parse(_ text: String) throws -> VDFObject {
        var p = Parser(chars: Array(text.unicodeScalars))
        let root = try p.parseEntries(topLevel: true)
        return root
    }

    public static func serialize(_ object: VDFObject) -> String {
        var out = ""
        write(object, indent: 0, into: &out)
        return out
    }

    private static func write(_ object: VDFObject, indent: Int, into out: inout String) {
        let tabs = String(repeating: "\t", count: indent)
        for e in object.entries {
            switch e.value {
            case let .string(s):
                out += "\(tabs)\"\(escape(e.key))\"\t\t\"\(escape(s))\"\n"
            case let .object(o):
                out += "\(tabs)\"\(escape(e.key))\"\n\(tabs){\n"
                write(o, indent: indent + 1, into: &out)
                out += "\(tabs)}\n"
            }
        }
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\t", with: "\\t")
    }

    struct Parser {
        let chars: [Unicode.Scalar]
        var i = 0

        init(chars: [Unicode.Scalar]) { self.chars = chars }

        enum Token: Equatable { case str(String), open, close, end }

        mutating func skipTrivia() {
            while i < chars.count {
                let c = chars[i]
                if c == " " || c == "\t" || c == "\n" || c == "\r" || c == "\u{FEFF}" {
                    i += 1
                } else if c == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                    while i < chars.count, chars[i] != "\n" { i += 1 }
                } else if c == "[" {
                    // 条件标记，例如 [$WIN32]，忽略
                    while i < chars.count, chars[i] != "]" { i += 1 }
                    i += 1
                } else {
                    return
                }
            }
        }

        mutating func next() throws -> Token {
            skipTrivia()
            guard i < chars.count else { return .end }
            let c = chars[i]
            if c == "{" { i += 1; return .open }
            if c == "}" { i += 1; return .close }
            if c == "\"" {
                i += 1
                var s = String.UnicodeScalarView()
                while i < chars.count {
                    let ch = chars[i]
                    if ch == "\\", i + 1 < chars.count {
                        let n = chars[i + 1]
                        switch n {
                        case "n": s.append("\n")
                        case "t": s.append("\t")
                        case "\\": s.append("\\")
                        case "\"": s.append("\"")
                        default: s.append(ch); s.append(n)
                        }
                        i += 2
                        continue
                    }
                    if ch == "\"" { i += 1; return .str(String(s)) }
                    s.append(ch)
                    i += 1
                }
                throw OptimizerError.vdfParse("字符串未闭合")
            }
            // 无引号的 token
            var s = String.UnicodeScalarView()
            while i < chars.count {
                let ch = chars[i]
                if ch == " " || ch == "\t" || ch == "\n" || ch == "\r" || ch == "{" || ch == "}" || ch == "\"" { break }
                s.append(ch)
                i += 1
            }
            return .str(String(s))
        }

        mutating func parseEntries(topLevel: Bool) throws -> VDFObject {
            var obj = VDFObject()
            while true {
                let t = try next()
                switch t {
                case .end:
                    if topLevel { return obj }
                    throw OptimizerError.vdfParse("缺少 }")
                case .close:
                    if topLevel { throw OptimizerError.vdfParse("多余的 }") }
                    return obj
                case .open:
                    throw OptimizerError.vdfParse("意外的 {")
                case let .str(key):
                    let v = try next()
                    switch v {
                    case let .str(value):
                        obj.entries.append(.init(key: key, value: .string(value)))
                    case .open:
                        let child = try parseEntries(topLevel: false)
                        obj.entries.append(.init(key: key, value: .object(child)))
                    case .close, .end:
                        throw OptimizerError.vdfParse("键 \(key) 缺少值")
                    }
                }
            }
        }
    }
}
