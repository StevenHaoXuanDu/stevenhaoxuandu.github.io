import Foundation

/// 运行时 CPU 架构（NSRunningApplication.executableArchitecture）
public enum RuntimeArch: Equatable {
    case arm64
    case x86_64
    case unknown

    public init(cpuType: Int) {
        switch cpuType {
        case 0x0100_000C: self = .arm64
        case 0x0100_0007: self = .x86_64
        default: self = .unknown
        }
    }
}

/// Rosetta 诊断：游戏是否在 Apple Silicon 上以 Intel 代码转译运行。
public enum RosettaDiagnosis: Equatable {
    /// 原生 arm64 运行
    case native
    /// 游戏只有 Intel 代码，只能用 Rosetta（游戏本身的限制）
    case intelOnly
    /// 游戏含 arm64，却以 x86_64 运行。可能是勾选了“使用 Rosetta 打开”，或者被 Intel 版 Steam 拉起
    case translatedButNativeAvailable
    /// Steam 客户端本身是 Intel 版（会让 Steam 启动的通用版游戏也走 Rosetta）
    case steamIntelOnly
    case unknown

    public static func diagnose(gameBinary: BinaryArch, running: RuntimeArch?, steamBinary: BinaryArch, isAppleSilicon: Bool) -> RosettaDiagnosis {
        guard isAppleSilicon else { return .native }
        if gameBinary == .x86_64 { return .intelOnly }
        if let running {
            if running == .arm64 { return .native }
            if running == .x86_64 && (gameBinary == .universal || gameBinary == .arm64) { return .translatedButNativeAvailable }
        }
        if steamBinary == .x86_64 && gameBinary == .universal { return .steamIntelOnly }
        if gameBinary == .universal || gameBinary == .arm64 { return running == nil ? .unknown : .native }
        return .unknown
    }

    public var title: String {
        switch self {
        case .native: return "原生 Apple Silicon 运行"
        case .intelOnly: return "游戏仅有 Intel 版本，经 Rosetta 2 运行"
        case .translatedButNativeAvailable: return "游戏含原生代码，却在经 Rosetta 转译运行"
        case .steamIntelOnly: return "Steam 客户端是 Intel 版"
        case .unknown: return "启动游戏后可检测"
        }
    }

    public var detail: String {
        switch self {
        case .native: return "CPU 代码直接运行，没有转译开销。"
        case .intelOnly: return "这是游戏本身的限制，外部工具改不了。降低交通密度和 LOD 距离可以减轻 CPU 压力。"
        case .translatedButNativeAvailable:
            return "这是最大的一块可回收性能：Rosetta 转译会让 CPU 密集的场景明显变慢。请在 Finder 里对游戏 .app 选“显示简介”，取消勾选“使用 Rosetta 打开”；或者使用“原生直启”。"
        case .steamIntelOnly:
            return "Intel 版 Steam 拉起的通用版游戏可能也以 Intel 代码运行。请把 Steam 更新到 Apple Silicon 原生版（Valve 从 2025 年起提供），或使用“原生直启”。"
        case .unknown: return ""
        }
    }

    public var isProblem: Bool { self == .translatedButNativeAvailable || self == .steamIntelOnly }
}

/// `pmset -g` 输出解析。
public struct PowerSettings: Equatable {
    /// 低电量模式（lowpowermode 1）
    public var lowPowerMode: Bool?
    /// 能耗模式：0 自动、1 低能耗、2 高性能（仅部分机型有 powermode 项）
    public var powerMode: Int?
    /// 双显卡 Intel Mac：0 集显、1 独显、2 自动切换（仅双显卡机型有 gpuswitch 项）
    public var gpuSwitch: Int?

    public init(lowPowerMode: Bool? = nil, powerMode: Int? = nil) {
        self.lowPowerMode = lowPowerMode
        self.powerMode = powerMode
    }

    public var supportsHighPower: Bool { powerMode != nil }

    public static func parse(_ output: String) -> PowerSettings {
        var s = PowerSettings()
        for line in output.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 2, let v = Int(parts[1]) else { continue }
            switch parts[0] {
            case "lowpowermode": s.lowPowerMode = v == 1
            case "powermode": s.powerMode = v
            case "gpuswitch": s.gpuSwitch = v
            default: break
            }
        }
        return s
    }
}

/// Xcode 自带的 gamepolicyctl，可在非全屏或启动器拉起的场景下强制开启游戏模式。
public enum GameModeTool {
    /// 可能的位置：当前 Developer 目录、/Applications 中的 Xcode。
    public static func candidatePaths(developerDir: String?) -> [String] {
        var c: [String] = []
        if let d = developerDir?.trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty {
            c.append(d + "/usr/bin/gamepolicyctl")
        }
        c += ["/Applications/Xcode.app/Contents/Developer/usr/bin/gamepolicyctl",
              "/Applications/Xcode-beta.app/Contents/Developer/usr/bin/gamepolicyctl",
              "/usr/bin/gamepolicyctl"]
        return c
    }

    public static func find(developerDir: String?) -> String? {
        candidatePaths(developerDir: developerDir).first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

extension MoltenVKTuning {
    /// 调试用环境变量，残留在会话中会显著拖慢 Metal / MoltenVK。一键优化时清除（还原时恢复）。
    public static let debugKeys: [String] = [
        "MTL_DEBUG_LAYER", "MTL_SHADER_VALIDATION", "METAL_DEVICE_WRAPPER_TYPE", "MTL_CAPTURE_ENABLED",
        "MVK_CONFIG_DEBUG", "MVK_CONFIG_TRACE_VULKAN_CALLS", "MVK_CONFIG_PERFORMANCE_TRACKING",
        "MVK_CONFIG_PERFORMANCE_LOGGING_FRAME_COUNT", "MVK_CONFIG_SHADER_DUMP_DIR", "MVK_CONFIG_SHADER_LOG_ESTIMATED_GLSL",
        "MVK_CONFIG_FORCE_LOW_POWER_GPU", "MVK_CONFIG_AUTO_GPU_CAPTURE_SCOPE",
        "VK_INSTANCE_LAYERS", "VK_LOADER_DEBUG",
    ]
}
