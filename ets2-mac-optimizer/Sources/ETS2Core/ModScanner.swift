import Foundation

public enum ModArchiveFormat: String, Equatable {
    case zip = "ZIP"
    case hashFS = "HashFS（SCS 官方打包格式）"
    case folder = "文件夹"
    case unknown = "未知"
}

public struct ModInfo: Identifiable, Equatable {
    public var id: String { url.path }
    public var url: URL
    public var displayName: String
    public var source: String          // 本地 / 创意工坊
    public var format: ModArchiveFormat
    public var compatibleVersions: [String] = []
    /// 归档内文件列表（仅 ZIP / 文件夹可读取）
    public var entries: [String] = []
    public var isGraphicsMod = false
}

public struct ModIssue: Identifiable, Equatable {
    public enum Severity: Int, Comparable {
        case info, warning, conflict
        public static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }
    }
    public var id = UUID()
    public var severity: Severity
    public var title: String
    public var detail: String

    public static func == (a: ModIssue, b: ModIssue) -> Bool {
        a.severity == b.severity && a.title == b.title && a.detail == b.detail
    }
}

public struct ModScanResult: Equatable {
    public var mods: [ModInfo] = []
    public var issues: [ModIssue] = []
    public var activeModNames: [String]?   // 来自未加密的 profile.sii
}

/// 扫描本地 mod 目录与 Steam 创意工坊，检测：
/// 1. 与当前游戏版本不兼容（manifest.sii 的 compatible_versions）
/// 2. 多个模组覆盖同一游戏文件（ZIP/文件夹格式可检测）
/// 3. 画质/天气/图形类模组可能抵消优化效果
public enum ModScanner {
    /// 文件名中出现这些关键字时视为图形类模组
    static let graphicsKeywords = ["graphic", "weather", "reshade", "realistic", "lighting", "shadow",
                                   "sky", "fog", "hdr", "texture", "4k", "8k", "画质", "天气", "光影"]
    /// 这些路径各模组普遍都有，不算冲突
    static let ignoredEntries: Set<String> = ["manifest.sii", "versions.sii", "description.txt", "mod_description.txt"]

    public static func scan(paths: GamePaths, gameInfo: GameInfo) -> ModScanResult {
        var result = ModScanResult()
        let fm = FileManager.default

        // 本地 mod/
        if let items = try? fm.contentsOfDirectory(at: paths.localModFolder, includingPropertiesForKeys: [.isDirectoryKey]) {
            for item in items where !item.lastPathComponent.hasPrefix(".") {
                if let m = inspectMod(at: item, source: "本地 mod 目录") { result.mods.append(m) }
            }
        }
        // 创意工坊：workshop/content/227300/<id>/ 下可能是 universal.scs 或按版本分的子目录
        if let ids = try? fm.contentsOfDirectory(at: paths.workshopFolder, includingPropertiesForKeys: nil) {
            for dir in ids where !dir.lastPathComponent.hasPrefix(".") {
                if let m = inspectWorkshopItem(dir, gameInfo: gameInfo) { result.mods.append(m) }
            }
        }

        result.activeModNames = readActiveMods(paths: paths)
        result.issues = analyze(result.mods, gameInfo: gameInfo)
        if result.mods.isEmpty {
            result.issues.append(ModIssue(severity: .info, title: "未发现模组", detail: "原版游戏，无冲突风险。"))
        }
        return result
    }

    static func inspectWorkshopItem(_ dir: URL, gameInfo: GameInfo) -> ModInfo? {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return nil }
        // 优先选与当前版本匹配的子目录
        var target: URL? = items.first { $0.pathExtension == "scs" || $0.pathExtension == "zip" }
        if let mm = gameInfo.majorMinor,
           let versioned = items.first(where: { $0.lastPathComponent.hasPrefix(mm) }),
           let inner = try? fm.contentsOfDirectory(at: versioned, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "scs" || $0.pathExtension == "zip" }) {
            target = inner
        }
        guard let t = target, var m = inspectMod(at: t, source: "创意工坊 #\(dir.lastPathComponent)") else { return nil }
        if m.displayName == t.deletingPathExtension().lastPathComponent {
            m.displayName = "创意工坊 \(dir.lastPathComponent)"
        }
        return m
    }

    static func inspectMod(at url: URL, source: String) -> ModInfo? {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return nil }
        var mod = ModInfo(url: url, displayName: url.deletingPathExtension().lastPathComponent, source: source, format: .unknown)

        var manifest: String?
        if isDir.boolValue {
            mod.format = .folder
            if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey]) {
                for case let f as URL in e where (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                    mod.entries.append(String(f.path.dropFirst(url.path.count + 1)))
                }
            }
            manifest = try? String(contentsOf: url.appendingPathComponent("manifest.sii"), encoding: .utf8)
        } else {
            guard ["scs", "zip"].contains(url.pathExtension.lowercased()) else { return nil }
            mod.format = detectFormat(url)
            if mod.format == .zip {
                mod.entries = zipEntries(url)
                manifest = zipRead(url, entry: "manifest.sii")
            }
        }
        if let manifest {
            mod.compatibleVersions = parseCompatibleVersions(manifest)
            if let name = parseManifestField(manifest, field: "display_name") { mod.displayName = name }
        }
        let lowerName = (mod.displayName + " " + url.lastPathComponent).lowercased()
        mod.isGraphicsMod = graphicsKeywords.contains { lowerName.contains($0) }
            || mod.entries.contains { $0.hasPrefix("def/climate/") || $0.hasPrefix("effect/") || $0.hasPrefix("material/") }
        return mod
    }

    static func detectFormat(_ url: URL) -> ModArchiveFormat {
        guard let h = try? FileHandle(forReadingFrom: url) else { return .unknown }
        defer { try? h.close() }
        let magic = h.readData(ofLength: 4)
        if magic.starts(with: [0x50, 0x4B]) { return .zip }           // "PK"
        if magic == Data("SCS#".utf8) { return .hashFS }
        return .unknown
    }

    /// 使用 macOS 自带的 /usr/bin/zipinfo 列出文件。
    static func zipEntries(_ url: URL) -> [String] {
        guard let out = run("/usr/bin/zipinfo", ["-1", url.path]) else { return [] }
        return out.split(separator: "\n").map(String.init).filter { !$0.hasSuffix("/") }
    }

    static func zipRead(_ url: URL, entry: String) -> String? {
        run("/usr/bin/unzip", ["-p", url.path, entry])
    }

    static func run(_ exe: String, _ args: [String]) -> String? {
        guard FileManager.default.isExecutableFile(atPath: exe) else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// manifest.sii:  compatible_versions[]: "1.53.*"
    public static func parseCompatibleVersions(_ text: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"compatible_versions\s*\[\s*\d*\s*\]\s*:\s*"([^"]+)""#)
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    static func parseManifestField(_ text: String, field: String) -> String? {
        let re = try! NSRegularExpression(pattern: field + #"\s*:\s*"([^"]+)""#)
        guard let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    /// 版本通配匹配："1.53.*" 匹配 "1.53.3.14s"
    public static func versionMatches(pattern: String, version: String) -> Bool {
        let p = pattern.trimmingCharacters(in: .whitespaces)
        if p.hasSuffix("*") {
            let prefix = String(p.dropLast())
            return version.hasPrefix(prefix) || version + "." == prefix
        }
        return version == p || version.hasPrefix(p + ".")
    }

    static func analyze(_ mods: [ModInfo], gameInfo: GameInfo) -> [ModIssue] {
        var issues: [ModIssue] = []
        let version = gameInfo.logVersion ?? gameInfo.bundleVersion

        // 1. 版本兼容
        if let version {
            for m in mods where !m.compatibleVersions.isEmpty {
                if !m.compatibleVersions.contains(where: { versionMatches(pattern: $0, version: version) }) {
                    issues.append(ModIssue(severity: .warning, title: "版本可能不兼容：\(m.displayName)",
                                           detail: "模组声明支持 \(m.compatibleVersions.joined(separator: ", "))，当前游戏为 \(version)。过期模组是崩溃和卡顿的常见原因。"))
                }
            }
        }

        // 2. 文件覆盖冲突
        var owners: [String: [String]] = [:]
        for m in mods {
            for e in Set(m.entries) where !ignoredEntries.contains(e.lowercased()) && !e.hasSuffix(".jpg") && !e.hasSuffix(".png") {
                owners[e, default: []].append(m.displayName)
            }
        }
        var pairs: [String: [String]] = [:]
        for (file, names) in owners where names.count > 1 {
            pairs[names.sorted().joined(separator: " ⇄ "), default: []].append(file)
        }
        for (pair, files) in pairs.sorted(by: { $0.key < $1.key }) {
            let sample = files.sorted().prefix(5).joined(separator: "\n")
            issues.append(ModIssue(severity: .conflict, title: "文件覆盖冲突：\(pair)",
                                   detail: "共有 \(files.count) 个相同路径的文件，只有加载顺序靠前的模组生效：\n\(sample)\(files.count > 5 ? "\n…" : "")"))
        }

        // 3. 图形类模组
        let gfx = mods.filter(\.isGraphicsMod)
        if !gfx.isEmpty {
            issues.append(ModIssue(severity: .warning, title: "检测到 \(gfx.count) 个画质/天气类模组",
                                   detail: "这类模组会修改材质、天气或后处理，可能抵消本工具的性能优化，也可能在 Vulkan 下出现显示异常：\n" + gfx.map(\.displayName).joined(separator: "\n")))
        }

        // 4. 无法解析的 HashFS
        let opaque = mods.filter { $0.format == .hashFS }
        if !opaque.isEmpty {
            issues.append(ModIssue(severity: .info, title: "\(opaque.count) 个模组使用 HashFS 格式",
                                   detail: "该格式只存储路径哈希，无法列出文件，因此无法检测这些模组之间的覆盖冲突：\n" + opaque.map(\.displayName).joined(separator: "\n")))
        }
        return issues.sorted { $0.severity > $1.severity }
    }

    /// 尝试从未加密的 profile.sii 读取已启用模组（默认存档是加密的，读不到时返回 nil）。
    static func readActiveMods(paths: GamePaths) -> [String]? {
        var names: [String] = []
        var readable = false
        for folder in paths.profileFolders() {
            let url = folder.appendingPathComponent("profile.sii")
            guard let data = try? Data(contentsOf: url), data.starts(with: Data("SiiNunit".utf8)),
                  let text = String(data: data, encoding: .utf8) else { continue }
            readable = true
            let re = try! NSRegularExpression(pattern: #"active_mods\[\d+\]\s*:\s*"([^"]+)""#)
            for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                if let r = Range(m.range(at: 1), in: text) {
                    // 格式："mod_id|显示名"
                    let raw = String(text[r])
                    names.append(raw.split(separator: "|").last.map(String.init) ?? raw)
                }
            }
        }
        return readable ? Array(Set(names)).sorted() : nil
    }
}

/// 停用 / 恢复本地模组：把文件移出 mod/ 目录（游戏只加载 mod/ 中的模组）。
/// 创意工坊模组由 Steam 管理，只能在游戏的模组管理器中停用。
public struct ModToggler {
    public let modFolder: URL
    public let disabledFolder: URL
    private var fm: FileManager { .default }

    public init(paths: GamePaths) {
        modFolder = paths.localModFolder
        disabledFolder = paths.userData.appendingPathComponent("mod_disabled_by_optimizer", isDirectory: true)
    }

    /// 日志里点名的模组 → mod/ 下对应的文件
    public func localMatches(for names: [String]) -> [URL] {
        guard let items = try? fm.contentsOfDirectory(at: modFolder, includingPropertiesForKeys: nil) else { return [] }
        let wanted = Set(names.map { $0.lowercased() })
        return items.filter { wanted.contains($0.lastPathComponent.lowercased()) }
    }

    public func disable(_ files: [URL]) throws {
        try fm.createDirectory(at: disabledFolder, withIntermediateDirectories: true)
        for f in files {
            let dst = disabledFolder.appendingPathComponent(f.lastPathComponent)
            try? fm.removeItem(at: dst)
            try fm.moveItem(at: f, to: dst)
        }
    }

    public func disabled() -> [URL] {
        ((try? fm.contentsOfDirectory(at: disabledFolder, includingPropertiesForKeys: nil)) ?? [])
            .filter { !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    public func restoreAll() throws {
        for f in disabled() {
            let dst = modFolder.appendingPathComponent(f.lastPathComponent)
            if fm.fileExists(atPath: dst.path) { continue }
            try fm.moveItem(at: f, to: dst)
        }
        if disabled().isEmpty { try? fm.removeItem(at: disabledFolder) }
    }
}
