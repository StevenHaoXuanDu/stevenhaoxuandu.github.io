import Foundation

/// ETS2 的 config.cfg（以及 profiles/<id>/config.cfg）解析与修改。
///
/// 文件格式示例：
/// ```
/// # prism3d variable config data
///
/// uset g_traffic "1"
/// uset r_scale_x "1"
/// ```
/// 修改时**逐行保留**原始内容、注释与顺序，只替换目标变量的值；
/// 不存在的变量追加到文件末尾。
public struct ConfigFile: Equatable {
    public enum Line: Equatable {
        case variable(keyword: String, name: String, value: String)
        case raw(String)
    }

    public private(set) var lines: [Line]
    /// 原文件是否使用 CRLF 换行，写回时保持一致。
    public let usesCRLF: Bool

    public init(text: String) {
        usesCRLF = text.contains("\r\n")
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var parsed: [Line] = []
        var parts = normalized.components(separatedBy: "\n")
        // 末尾换行会产生一个空字符串，去掉，序列化时再补回。
        if parts.last == "" { parts.removeLast() }
        for raw in parts {
            parsed.append(ConfigFile.parseLine(raw))
        }
        lines = parsed
    }

    public init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw OptimizerError.unreadableFile(url.path)
        }
        self.init(text: text)
    }

    static func parseLine(_ raw: String) -> Line {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return .raw(raw) }
        // keyword name "value"
        let scanner = Scanner(string: trimmed)
        scanner.charactersToBeSkipped = .whitespaces
        guard let keyword = scanner.scanUpToCharacters(from: .whitespaces),
              keyword == "uset" || keyword == "set",
              let name = scanner.scanUpToCharacters(from: .whitespaces) else {
            return .raw(raw)
        }
        let rest = String(trimmed[scanner.currentIndex...]).trimmingCharacters(in: .whitespaces)
        let value: String
        if rest.hasPrefix("\""), rest.count >= 2, let end = rest.dropFirst().firstIndex(of: "\"") {
            value = String(rest[rest.index(after: rest.startIndex)..<end])
        } else {
            value = rest
        }
        return .variable(keyword: keyword, name: name, value: value)
    }

    // MARK: 读取

    public func value(for name: String) -> String? {
        for line in lines.reversed() {
            if case let .variable(_, n, v) = line, n == name { return v }
        }
        return nil
    }

    public func doubleValue(for name: String) -> Double? {
        value(for: name).flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
    }

    public func contains(_ name: String) -> Bool { value(for: name) != nil }

    public var variableNames: [String] {
        lines.compactMap { if case let .variable(_, n, _) = $0 { return n } else { return nil } }
    }

    // MARK: 修改

    /// 设置变量值。已存在则原位替换（所有重复项），否则追加 `uset name "value"`。
    public mutating func set(_ name: String, to value: String) {
        var found = false
        for i in lines.indices {
            if case let .variable(keyword, n, _) = lines[i], n == name {
                lines[i] = .variable(keyword: keyword, name: n, value: value)
                found = true
            }
        }
        if !found {
            lines.append(.variable(keyword: "uset", name: name, value: value))
        }
    }

    /// 删除变量（用于还原原本不存在、由本工具追加的项）。
    public mutating func remove(_ name: String) {
        lines.removeAll { if case let .variable(_, n, _) = $0 { return n == name } else { return false } }
    }

    public func serialized() -> String {
        let body = lines.map { line -> String in
            switch line {
            case let .raw(s): return s
            case let .variable(keyword, name, value): return "\(keyword) \(name) \"\(value)\""
            }
        }.joined(separator: usesCRLF ? "\r\n" : "\n")
        return body + (usesCRLF ? "\r\n" : "\n")
    }

    public func write(to url: URL) throws {
        try Data(serialized().utf8).write(to: url, options: .atomic)
    }
}

/// 把 Double 格式化成 ETS2 习惯的写法（整数不带小数点，其余最多 3 位小数）。
public func formatCfgNumber(_ v: Double) -> String {
    if v.rounded() == v, abs(v) < 1e9 { return String(Int(v)) }
    var s = String(format: "%.3f", v)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s
}
