import Foundation

public enum Renderer: String, Codable, Equatable {
    case vulkan = "Vulkan (MoltenVK)"
    case openGL = "OpenGL"
    case unknown = "未知"
}

public enum BinaryArch: Equatable {
    case universal      // arm64 + x86_64
    case arm64          // 仅 Apple Silicon
    case x86_64         // 仅 Intel（Apple Silicon 上经 Rosetta 2 运行）
    case unknown

    public var description: String {
        switch self {
        case .universal: return "通用二进制（Apple Silicon 原生）"
        case .arm64: return "Apple Silicon 原生"
        case .x86_64: return "仅 Intel —— 在 Apple Silicon 上经 Rosetta 2 转译运行"
        case .unknown: return "无法识别"
        }
    }
}

public struct GameInfo: Equatable {
    public var appURL: URL?
    public var bundleVersion: String?
    public var logVersion: String?
    public var arch: BinaryArch = .unknown
    /// 上次运行时日志里实际使用的渲染器。
    public var lastRenderer: Renderer = .unknown
    public var lastLogDate: Date?
    /// Info.plist 中的 LSApplicationCategoryType；含 "games" 时 macOS 14+ 全屏会自动开启游戏模式
    public var appCategory: String?
    /// 游戏包内自带的 MoltenVK 动态库（存在即说明此版本带 Vulkan 渲染器）
    public var bundledMoltenVK: URL?

    public init() {}

    public var gameModeEligible: Bool { appCategory?.lowercased().contains("games") == true }

    public var displayVersion: String { logVersion ?? bundleVersion ?? "未知" }
    /// 主次版本号，例如 "1.53"，用于与模组 manifest 比对。
    public var majorMinor: String? {
        let parts = displayVersion.split(separator: ".")
        guard parts.count >= 2, Int(parts[0]) != nil else { return nil }
        return "\(parts[0]).\(parts[1].prefix { $0.isNumber })"
    }
}

public enum GameInspector {
    public static func inspect(paths: GamePaths, appURL: URL?) -> GameInfo {
        var info = GameInfo()
        info.appURL = appURL
        if let appURL {
            let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
            if let data = try? Data(contentsOf: plistURL),
               let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                info.bundleVersion = (plist["CFBundleShortVersionString"] as? String) ?? (plist["CFBundleVersion"] as? String)
                info.appCategory = plist["LSApplicationCategoryType"] as? String
                if let exe = plist["CFBundleExecutable"] as? String {
                    info.arch = machOArch(at: appURL.appendingPathComponent("Contents/MacOS/\(exe)"))
                }
            }
        }
        if let appURL {
            info.bundledMoltenVK = findMoltenVK(in: appURL)
        }
        if let log = readLogHead(paths.gameLog) {
            info.logVersion = parseVersion(fromLog: log)
            info.lastRenderer = parseRenderer(fromLog: log)
            info.lastLogDate = (try? paths.gameLog.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        }
        return info
    }

    /// 在 .app 内查找 libMoltenVK.dylib / MoltenVK.framework。
    static func findMoltenVK(in app: URL) -> URL? {
        let fm = FileManager.default
        let contents = app.appendingPathComponent("Contents")
        guard let e = fm.enumerator(at: contents, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return nil }
        for case let u as URL in e {
            let name = u.lastPathComponent.lowercased()
            if name.contains("moltenvk") && (name.hasSuffix(".dylib") || name.hasSuffix(".framework")) { return u }
            if e.level > 4 { e.skipDescendants() }
        }
        return nil
    }

    /// 只读日志前 256 KB，足够包含初始化信息。
    static func readLogHead(_ url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let data = h.readData(ofLength: 256 * 1024)
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
    }

    /// 日志首行形如：`00:00:00.000 : Euro Truck Simulator 2 init ver.1.53.3.14s (rev. 1a2b3c)`
    public static func parseVersion(fromLog log: String) -> String? {
        let pattern = #"init ver\.?\s*([0-9]+\.[0-9]+(?:\.[0-9]+)*[a-z]?)"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: log, range: NSRange(log.startIndex..., in: log)),
              let r = Range(m.range(at: 1), in: log) else { return nil }
        return String(log[r])
    }

    /// 根据日志里的设备初始化信息判断渲染器。
    public static func parseRenderer(fromLog log: String) -> Renderer {
        let lower = log.lowercased()
        let vulkanMarkers = ["moltenvk", "[vk]", "vulkan device", "vulkan api", "rdevice vk", "[vulkan]", "vulkan instance"]
        let glMarkers = ["[ogl]", "opengl renderer", "gl_renderer", "rdevice gl", "opengl version", "[gl]"]
        let vk = vulkanMarkers.compactMap { lower.range(of: $0)?.lowerBound }.min()
        let gl = glMarkers.compactMap { lower.range(of: $0)?.lowerBound }.min()
        switch (vk, gl) {
        case (nil, nil): return lower.contains("vulkan") ? .vulkan : .unknown
        case (.some, nil): return .vulkan
        case (nil, .some): return .openGL
        case let (.some(a), .some(b)): return a < b ? .vulkan : .openGL
        }
    }

    /// 任意 .app 的可执行文件架构。
    public static func bundleArch(_ app: URL) -> BinaryArch {
        let plistURL = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let exe = plist["CFBundleExecutable"] as? String else { return .unknown }
        return machOArch(at: app.appendingPathComponent("Contents/MacOS/\(exe)"))
    }

    /// 读取 Mach-O 头判断 CPU 架构（无需调用 lipo）。
    public static func machOArch(at url: URL) -> BinaryArch {
        guard let h = try? FileHandle(forReadingFrom: url) else { return .unknown }
        defer { try? h.close() }
        let data = h.readData(ofLength: 4096)
        return machOArch(data: data)
    }

    public static func machOArch(data: Data) -> BinaryArch {
        guard data.count >= 8 else { return .unknown }
        func be32(_ o: Int) -> UInt32 { data[o..<o + 4].reduce(0) { $0 << 8 | UInt32($1) } }
        func le32(_ o: Int) -> UInt32 { data[o..<o + 4].reversed().reduce(0) { $0 << 8 | UInt32($1) } }
        let cpuX86_64: UInt32 = 0x0100_0007
        let cpuARM64: UInt32 = 0x0100_000C
        func classify(_ cpus: [UInt32]) -> BinaryArch {
            let arm = cpus.contains(cpuARM64), x86 = cpus.contains(cpuX86_64)
            if arm && x86 { return .universal }
            if arm { return .arm64 }
            if x86 { return .x86_64 }
            return .unknown
        }
        let magicBE = be32(0)
        if magicBE == 0xCAFE_BABE || magicBE == 0xCAFE_BABF { // fat / fat64
            let n = Int(be32(4))
            let stride = magicBE == 0xCAFE_BABE ? 20 : 32
            var cpus: [UInt32] = []
            for k in 0..<min(n, 16) {
                let off = 8 + k * stride
                guard off + 4 <= data.count else { break }
                cpus.append(be32(off))
            }
            return classify(cpus)
        }
        let magicLE = le32(0)
        if magicLE == 0xFEED_FACF || magicLE == 0xFEED_FACE { // thin, little-endian
            return classify([le32(4)])
        }
        return .unknown
    }
}
