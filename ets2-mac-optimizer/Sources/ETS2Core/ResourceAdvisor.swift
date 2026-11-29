import Foundation

/// 一个用户进程的资源占用快照。
public struct ProcessSample: Identifiable, Equatable {
    public var id: Int32 { pid }
    public var pid: Int32
    public var name: String
    public var bundleID: String?
    /// 物理内存占用（phys_footprint，字节）
    public var memoryBytes: UInt64
    /// CPU 占用（100 = 一个核心满载）
    public var cpuPercent: Double

    public init(pid: Int32, name: String, bundleID: String?, memoryBytes: UInt64, cpuPercent: Double) {
        self.pid = pid
        self.name = name
        self.bundleID = bundleID
        self.memoryBytes = memoryBytes
        self.cpuPercent = cpuPercent
    }
}

public enum MemoryPressure: Int, Equatable {
    case normal = 1, warning = 2, critical = 4
    case unknown = 0

    public var label: String {
        switch self {
        case .normal: return "正常"
        case .warning: return "偏高（系统开始压缩/换页）"
        case .critical: return "严重（大量换页，游戏会卡顿）"
        case .unknown: return "未知"
        }
    }
}

public struct ResourceSnapshot: Equatable {
    public var totalMemory: UInt64
    public var pressure: MemoryPressure
    public var swapUsedBytes: UInt64
    public var processes: [ProcessSample]

    public init(totalMemory: UInt64, pressure: MemoryPressure, swapUsedBytes: UInt64, processes: [ProcessSample]) {
        self.totalMemory = totalMemory
        self.pressure = pressure
        self.swapUsedBytes = swapUsedBytes
        self.processes = processes
    }
}

/// 游戏前释放资源的建议：哪些应用值得退出。
public enum ResourceAdvisor {
    /// 永不建议退出的应用（系统、Steam、游戏本身、本工具）
    public static let protectedBundleIDs: Set<String> = [
        "com.apple.finder", "com.apple.dock", "com.apple.systemuiserver", "com.apple.WindowServer",
        "com.apple.controlcenter", "com.apple.notificationcenterui", "com.apple.loginwindow",
        "com.apple.Spotlight", "com.apple.systempreferences", "com.apple.ActivityMonitor",
        "com.valvesoftware.steam", "io.github.ets2macoptimizer",
    ]

    /// 内存超过该值或 CPU 超过该值的应用会被列为“建议退出”
    public static let memoryThreshold: UInt64 = 400 * 1024 * 1024
    public static let cpuThreshold: Double = 15

    public static func isProtected(_ p: ProcessSample) -> Bool {
        if let b = p.bundleID {
            if protectedBundleIDs.contains(b) { return true }
            if b.lowercased().contains("eurotruck") || b.lowercased().contains("scssoft") { return true }
        }
        return p.name.localizedCaseInsensitiveContains("Euro Truck") || p.name.localizedCaseInsensitiveContains("steam")
    }

    /// 建议退出的应用，按“可释放量”从大到小排序。
    public static func candidates(_ snap: ResourceSnapshot) -> [ProcessSample] {
        snap.processes
            .filter { !isProtected($0) && ($0.memoryBytes >= memoryThreshold || $0.cpuPercent >= cpuThreshold) }
            .sorted { score($0) > score($1) }
    }

    static func score(_ p: ProcessSample) -> Double {
        Double(p.memoryBytes) / 1_048_576 + p.cpuPercent * 20
    }

    /// 可释放内存合计
    public static func reclaimable(_ list: [ProcessSample]) -> UInt64 {
        list.reduce(0) { $0 + $1.memoryBytes }
    }

    /// 是否值得提醒：内存紧张、已经在换页，或者有明显占用 CPU 的后台应用。
    public static func shouldWarn(_ snap: ResourceSnapshot) -> Bool {
        let c = candidates(snap)
        if c.isEmpty { return false }
        if snap.pressure == .warning || snap.pressure == .critical { return true }
        if snap.swapUsedBytes > 1024 * 1024 * 1024 { return true }
        if c.contains(where: { $0.cpuPercent >= cpuThreshold * 2 }) { return true }
        // 8 GB 机型：其他应用合计超过 3 GB 就会与游戏争内存
        return snap.totalMemory <= 8 * 1024 * 1024 * 1024 && reclaimable(c) > 3 * 1024 * 1024 * 1024
    }

    public static func format(bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_073_741_824
        return gb >= 1 ? String(format: "%.1f GB", gb) : String(format: "%.0f MB", Double(bytes) / 1_048_576)
    }
}

/// r_mode 解析：`宽x高x色深x刷新率`
public struct DisplayMode: Equatable {
    public var width: Int
    public var height: Int
    public var rest: [String]

    public init?(_ s: String) {
        let parts = s.split(separator: "x").map(String.init)
        guard parts.count >= 2, let w = Int(parts[0]), let h = Int(parts[1]), w > 0, h > 0 else { return nil }
        width = w
        height = h
        rest = Array(parts.dropFirst(2))
    }

    public var string: String { ([String(width), String(height)] + rest).joined(separator: "x") }
}
