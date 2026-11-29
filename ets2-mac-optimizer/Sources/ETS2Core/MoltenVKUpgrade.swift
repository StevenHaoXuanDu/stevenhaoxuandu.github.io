import Foundation

/// 读取 Mach-O 动态库的版本号（LC_ID_DYLIB 的 current_version），用于识别游戏自带的 MoltenVK 版本。
public enum MachO {
    static let LC_ID_DYLIB: UInt32 = 0xD

    public static func dylibVersion(at url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let head = h.readData(ofLength: 64 * 1024)
        guard head.count >= 8 else { return nil }
        let magicBE = head[0..<4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        if magicBE == 0xCAFE_BABE || magicBE == 0xCAFE_BABF {
            // fat：优先 arm64 切片，否则第一个
            let n = Int(be32(head, 4))
            let stride = magicBE == 0xCAFE_BABE ? 20 : 32
            var chosen: UInt64?
            for k in 0..<min(n, 8) {
                let off = 8 + k * stride
                guard off + stride <= head.count else { break }
                let cpu = be32(head, off)
                let sliceOffset: UInt64 = magicBE == 0xCAFE_BABE ? UInt64(be32(head, off + 8)) : be64(head, off + 8)
                if chosen == nil || cpu == 0x0100_000C { chosen = sliceOffset }
                if cpu == 0x0100_000C { break }
            }
            guard let o = chosen else { return nil }
            try? h.seek(toOffset: o)
            return dylibVersion(thin: h.readData(ofLength: 64 * 1024))
        }
        return dylibVersion(thin: head)
    }

    /// 解析单架构 Mach-O 头中的 LC_ID_DYLIB。
    public static func dylibVersion(thin d: Data) -> String? {
        guard d.count >= 32 else { return nil }
        let magic = le32(d, 0)
        let is64 = magic == 0xFEED_FACF
        guard is64 || magic == 0xFEED_FACE else { return nil }
        let ncmds = Int(le32(d, 16))
        var off = is64 ? 32 : 28
        for _ in 0..<min(ncmds, 512) {
            guard off + 8 <= d.count else { return nil }
            let cmd = le32(d, off), size = Int(le32(d, off + 4))
            if cmd == LC_ID_DYLIB, off + 20 <= d.count {
                // dylib_command: cmd, cmdsize, name.offset, timestamp, current_version, compatibility_version
                return formatVersion(le32(d, off + 16))
            }
            guard size > 0 else { return nil }
            off += size
        }
        return nil
    }

    /// 打包格式 xxxx.yy.zz
    public static func formatVersion(_ v: UInt32) -> String {
        "\(v >> 16).\((v >> 8) & 0xFF).\(v & 0xFF)"
    }

    /// 比较 "1.2.10" 与 "1.3.0"
    public static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p < q ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    static func be32(_ d: Data, _ o: Int) -> UInt32 { d[d.startIndex + o ..< d.startIndex + o + 4].reduce(0) { $0 << 8 | UInt32($1) } }
    static func be64(_ d: Data, _ o: Int) -> UInt64 { d[d.startIndex + o ..< d.startIndex + o + 8].reduce(0) { $0 << 8 | UInt64($1) } }
    static func le32(_ d: Data, _ o: Int) -> UInt32 { d[d.startIndex + o ..< d.startIndex + o + 4].reversed().reduce(0) { $0 << 8 | UInt32($1) } }
}

/// `codesign -dv` 与 `codesign -d --entitlements -` 的解析结果。
public struct CodeSignInfo: Equatable {
    /// 启用了强化运行时（Hardened Runtime）
    public var hardenedRuntime = false
    /// 有 com.apple.security.cs.disable-library-validation 授权（允许加载其他签名的库）
    public var libraryValidationDisabled = false
    public var teamID: String?

    public init(hardenedRuntime: Bool = false, libraryValidationDisabled: Bool = false, teamID: String? = nil) {
        self.hardenedRuntime = hardenedRuntime
        self.libraryValidationDisabled = libraryValidationDisabled
        self.teamID = teamID
    }

    public static func parse(details: String, entitlements: String) -> CodeSignInfo {
        var i = CodeSignInfo()
        for line in details.split(separator: "\n") {
            if line.hasPrefix("CodeDirectory"), line.contains("(runtime)") || line.contains("runtime") {
                if let r = line.range(of: "flags=") {
                    let rest = line[r.upperBound...]
                    i.hardenedRuntime = rest.prefix(while: { $0 != " " }).contains("runtime")
                }
            }
            if line.hasPrefix("TeamIdentifier=") {
                let v = String(line.dropFirst("TeamIdentifier=".count))
                i.teamID = v == "not set" ? nil : v
            }
        }
        // XML 授权：<key>com.apple.security.cs.disable-library-validation</key><true/>
        if let r = entitlements.range(of: "com.apple.security.cs.disable-library-validation") {
            let after = entitlements[r.upperBound...].prefix(80)
            i.libraryValidationDisabled = after.contains("<true/>") || after.contains("[Bool] true")
        }
        return i
    }

    /// 能否安全替换包内的 dylib：未启用强化运行时，或启用但关闭了库验证。
    public var allowsReplacingLibraries: Bool { !hardenedRuntime || libraryValidationDisabled }
}

public enum MoltenVKUpgradeIssue: Equatable {
    case notMoltenVK
    case missingArchitecture(String)
    case notNewer(current: String, candidate: String)
    case libraryValidation
    case unknownVersion

    public var message: String {
        switch self {
        case .notMoltenVK: return "所选文件不是 MoltenVK 动态库（文件名应为 libMoltenVK.dylib）。"
        case let .missingArchitecture(a): return "所选 MoltenVK 缺少 \(a) 架构，与游戏不匹配，替换后游戏会无法启动。"
        case let .notNewer(c, n): return "所选版本 \(n) 不比游戏自带的 \(c) 新，替换没有意义。"
        case .libraryValidation:
            return "游戏启用了强化运行时且开启了库验证：只能加载开发商签名的库，替换后游戏会直接无法启动。为了安全，本工具不会替换。"
        case .unknownVersion: return "无法读取版本号，请确认文件完整。"
        }
    }

    /// 只有“不更新”是可以忽略的警告，其余都会阻止替换。
    public var blocking: Bool {
        if case .notNewer = self { return false }
        return true
    }
}

/// 校验用户提供的新版 MoltenVK 是否可以替换游戏自带的版本。
public enum MoltenVKUpgrade {
    public static func validate(candidate: URL, candidateArch: BinaryArch, candidateVersion: String?,
                                bundledVersion: String?, gameArch: BinaryArch, sign: CodeSignInfo) -> [MoltenVKUpgradeIssue] {
        var issues: [MoltenVKUpgradeIssue] = []
        if !candidate.lastPathComponent.lowercased().contains("moltenvk") { issues.append(.notMoltenVK) }
        if !sign.allowsReplacingLibraries { issues.append(.libraryValidation) }
        switch gameArch {
        case .universal:
            if candidateArch != .universal { issues.append(.missingArchitecture(candidateArch == .arm64 ? "x86_64" : "arm64")) }
        case .arm64:
            if candidateArch != .universal && candidateArch != .arm64 { issues.append(.missingArchitecture("arm64")) }
        case .x86_64:
            if candidateArch != .universal && candidateArch != .x86_64 { issues.append(.missingArchitecture("x86_64")) }
        case .unknown: break
        }
        guard let nv = candidateVersion else { issues.append(.unknownVersion); return issues }
        if let cv = bundledVersion, MachO.compare(nv, cv) != .orderedDescending {
            issues.append(.notNewer(current: cv, candidate: nv))
        }
        return issues
    }
}

/// game.log.txt 诊断：找出每帧刷屏的错误和对应模组。日志刷屏本身就会造成卡顿。
public struct LogDiagnosis: Equatable {
    public struct Entry: Equatable, Identifiable {
        public var id: String { message }
        public var message: String
        public var count: Int
    }
    public var totalLines = 0
    public var errors = 0
    public var warnings = 0
    public var sizeBytes: UInt64 = 0
    public var top: [Entry] = []
    /// 日志中被提到的模组文件名及次数
    public var mods: [Entry] = []

    public init() {}

    /// 错误/警告过多说明有模组在不断报错
    public var noisy: Bool { errors + warnings > 2000 || sizeBytes > 20 * 1024 * 1024 }
}

public enum LogAnalyzer {
    public static func analyze(_ text: String, sizeBytes: UInt64 = 0) -> LogDiagnosis {
        var d = LogDiagnosis()
        d.sizeBytes = sizeBytes
        var counts: [String: Int] = [:]
        var modCounts: [String: Int] = [:]
        let modRe = try! NSRegularExpression(pattern: #"mod/([^/\s"']+\.(?:scs|zip))|workshop/content/227300/(\d+)"#, options: [.caseInsensitive])
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            d.totalLines += 1
            let line = String(raw)
            let isErr = line.contains("<ERROR>") || line.contains("[ERROR]")
            let isWarn = line.contains("<WARNING>") || line.contains("[WARNING]")
            guard isErr || isWarn else { continue }
            if isErr { d.errors += 1 } else { d.warnings += 1 }
            counts[normalize(line), default: 0] += 1
            let ns = line as NSString
            for m in modRe.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                let r = m.range(at: 1).location != NSNotFound ? m.range(at: 1) : m.range(at: 2)
                if r.location != NSNotFound {
                    let name = ns.substring(with: r)
                    modCounts[m.range(at: 2).location != NSNotFound && m.range(at: 1).location == NSNotFound ? "创意工坊 #\(name)" : name, default: 0] += 1
                }
            }
        }
        d.top = counts.sorted { $0.value > $1.value }.prefix(8).map { LogDiagnosis.Entry(message: $0.key, count: $0.value) }
        d.mods = modCounts.sorted { $0.value > $1.value }.prefix(8).map { LogDiagnosis.Entry(message: $0.key, count: $0.value) }
        return d
    }

    /// 去掉时间戳和数字，让同一类消息合并计数。
    static func normalize(_ line: String) -> String {
        var s = line
        if let r = s.range(of: " : ") { s = String(s[r.upperBound...]) }
        s = s.replacingOccurrences(of: #"\d+(\.\d+)?"#, with: "#", options: .regularExpression)
        return String(s.trimmingCharacters(in: .whitespaces).prefix(160))
    }
}

/// 替换游戏包内 libMoltenVK.dylib 的记录。
public struct MoltenVKSwapRecord: Codable, Equatable {
    public var targetPath: String
    public var backupPath: String
    public var originalVersion: String?
    public var installedVersion: String?
    public var installedSize: UInt64
    public var installedAt: Date
}

/// 备份 → 替换 → 签名 → 还原。游戏更新会覆盖替换后的文件，本工具会检测到并自动作废记录。
public struct MoltenVKSwapper {
    public let root: URL
    public var run: (String, [String]) -> (Int32, String)
    private var fm: FileManager { .default }

    public init(toolData: URL, run: @escaping (String, [String]) -> (Int32, String) = EnvironmentInjector.defaultRun) {
        root = toolData.appendingPathComponent("moltenvk", isDirectory: true)
        self.run = run
    }

    var recordURL: URL { root.appendingPathComponent("swap.json") }

    public func record() -> MoltenVKSwapRecord? {
        guard let d = try? Data(contentsOf: recordURL) else { return nil }
        return try? BackupManager.decoder.decode(MoltenVKSwapRecord.self, from: d)
    }

    static func size(_ url: URL) -> UInt64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.uint64Value ?? 0
    }

    /// 当前是否处于“已替换”状态（文件仍是本工具装进去的那个）。
    public func isSwapped() -> Bool {
        guard let r = record() else { return false }
        return Self.size(URL(fileURLWithPath: r.targetPath)) == r.installedSize
    }

    /// 游戏更新覆盖了替换的文件：作废记录（备份也已过时）。
    @discardableResult
    public func reconcile() -> Bool {
        guard let r = record(), !isSwapped() else { return false }
        _ = r
        try? fm.removeItem(at: root)
        return true
    }

    public func install(candidate: URL, over target: URL, originalVersion: String?, newVersion: String?) throws {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let backup = root.appendingPathComponent("original-\(target.lastPathComponent)")
        // 已有备份说明之前替换过：保留最初的原版备份
        if record() == nil || !fm.fileExists(atPath: backup.path) {
            try? fm.removeItem(at: backup)
            try fm.copyItem(at: target, to: backup)
        }
        let tmp = target.deletingLastPathComponent().appendingPathComponent(".\(target.lastPathComponent).new")
        try? fm.removeItem(at: tmp)
        try fm.copyItem(at: candidate, to: tmp)
        // 移除下载隔离属性并 ad-hoc 签名（Apple Silicon 要求每个 Mach-O 都有有效签名）
        _ = run("/usr/bin/xattr", ["-d", "com.apple.quarantine", tmp.path])
        _ = run("/usr/bin/codesign", ["--force", "--sign", "-", tmp.path])
        if rename(tmp.path, target.path) != 0 {
            try? fm.removeItem(at: tmp)
            throw OptimizerError.backupCorrupted("无法写入 \(target.path)（errno \(errno)）。若提示权限不足，请在“系统设置 → 隐私与安全性 → App 管理”中允许本工具。")
        }
        let rec = MoltenVKSwapRecord(targetPath: target.path, backupPath: backup.path,
                                     originalVersion: record()?.originalVersion ?? originalVersion,
                                     installedVersion: newVersion, installedSize: Self.size(target), installedAt: Date())
        try BackupManager.encoder.encode(rec).write(to: recordURL, options: .atomic)
    }

    public func restore() throws {
        guard let r = record() else { throw OptimizerError.noBackup }
        let target = URL(fileURLWithPath: r.targetPath), backup = URL(fileURLWithPath: r.backupPath)
        guard fm.fileExists(atPath: backup.path) else { throw OptimizerError.backupCorrupted("缺少原版 MoltenVK 备份") }
        if isSwapped() {
            let tmp = target.deletingLastPathComponent().appendingPathComponent(".\(target.lastPathComponent).restore")
            try? fm.removeItem(at: tmp)
            try fm.copyItem(at: backup, to: tmp)
            if rename(tmp.path, target.path) != 0 {
                try? fm.removeItem(at: tmp)
                throw OptimizerError.backupCorrupted("无法写回原版 MoltenVK（errno \(errno)）")
            }
        }
        try fm.removeItem(at: root)
    }
}

/// 官方发布（github.com/KhronosGroup/MoltenVK/releases）中挑选 macOS 资源包并定位 dylib。
public enum MoltenVKRelease {
    public static let latestAPI = URL(string: "https://api.github.com/repos/KhronosGroup/MoltenVK/releases/latest")!

    public struct Asset: Equatable {
        public var name: String
        public var url: URL
        public var size: Int
        public init(name: String, url: URL, size: Int) { self.name = name; self.url = url; self.size = size }
    }

    public struct Info: Equatable {
        public var tag: String
        public var assets: [Asset]
    }

    /// 解析 GitHub releases/latest 的 JSON。
    public static func parse(_ data: Data) -> Info? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String else { return nil }
        let assets = (obj["assets"] as? [[String: Any]] ?? []).compactMap { a -> Asset? in
            guard let n = a["name"] as? String, let u = (a["browser_download_url"] as? String).flatMap(URL.init(string:)) else { return nil }
            return Asset(name: n, url: u, size: a["size"] as? Int ?? 0)
        }
        return Info(tag: tag, assets: assets)
    }

    static let archiveExts = [".tar", ".tar.gz", ".tgz", ".tar.xz", ".zip"]

    /// 优先 macOS 专用包，其次全平台包。
    public static func pickAsset(_ assets: [Asset]) -> Asset? {
        let archives = assets.filter { a in archiveExts.contains { a.name.lowercased().hasSuffix($0) } }
        return archives.first { $0.name.lowercased().contains("macos") }
            ?? archives.first { $0.name.lowercased().contains("all") }
            ?? archives.first { !$0.name.lowercased().contains("ios") && !$0.name.lowercased().contains("tvos") && !$0.name.lowercased().contains("visionos") }
    }

    /// 在解压目录中找 macOS 版 libMoltenVK.dylib（优先 dynamic/dylib/macOS/）。
    public static func findMacDylib(in dir: URL) -> URL? {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else { return nil }
        var fallback: URL?
        for case let u as URL in e where u.lastPathComponent == "libMoltenVK.dylib" {
            let p = u.path
            if p.contains("/dynamic/dylib/macOS/") { return u }
            if p.lowercased().contains("macos") && fallback == nil { fallback = u }
        }
        return fallback
    }

    /// "v1.4.2" → "1.4.2"
    public static func version(fromTag tag: String) -> String {
        tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    }
}
