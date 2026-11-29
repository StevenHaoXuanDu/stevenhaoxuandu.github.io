import Foundation

/// MoltenVK（Vulkan → Metal 转换层）的运行时参数。
///
/// 这些参数只改变驱动层如何把 Vulkan 命令翻译、提交给 Metal，**不改变任何着色器计算结果或画面内容**。
/// 参数名与取值来自 MoltenVK 官方文档 `Docs/MoltenVK_Configuration_Parameters.md`。
/// 注意：如果游戏在创建 VkInstance 时通过 VK_EXT_layer_settings 自行设置了同名参数，以游戏的设置为准。
public struct EnvTweak: Identifiable, Equatable, Codable {
    public var id: String { key }
    public let key: String
    public let value: String
    public let title: String
    public let detail: String
    public let experimental: Bool
}

public enum MoltenVKTuning {
    /// 默认参数：只包含不改变提交/同步时序的安全项。
    ///
    /// 1.0 版曾默认开启异步队列提交（MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS=0），实测 ETS2 1.60 在
    /// MoltenVKQueue 派发线程的 presentCAMetalDrawable 中崩溃（帧呈现与交换链重建竞争），已移到实验项。
    public static let standard: [EnvTweak] = [
        EnvTweak(key: "MVK_CONFIG_SHOULD_MAXIMIZE_CONCURRENT_COMPILATION", value: "1",
                 title: "着色器并行编译",
                 detail: "最大化 Metal 着色器/管线并行编译数（需 macOS 13.3+），减少首次进入新区域、天气变化时的卡顿。",
                 experimental: false),
        EnvTweak(key: "MVK_CONFIG_LOG_LEVEL", value: "1",
                 title: "仅记录错误日志",
                 detail: "默认（3）会输出大量信息级日志；只保留错误可减少 CPU 开销。",
                 experimental: false),
        EnvTweak(key: "MVK_CONFIG_RESUME_LOST_DEVICE", value: "1",
                 title: "GPU 超时后继续运行",
                 detail: "发生不影响物理设备的 VK_ERROR_DEVICE_LOST 时不把设备标记为丢失，降低长时间游戏中偶发的崩溃。",
                 experimental: false),
    ]

    /// 实验参数：可能提升 CPU 瓶颈场景帧数，但改变了提交时序或资源绑定方式，有崩溃风险。
    public static let experimental: [EnvTweak] = [
        EnvTweak(key: "MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS", value: "0",
                 title: "异步队列提交（有崩溃风险）",
                 detail: "把 vkQueueSubmit/vkQueuePresent 交给后台队列，渲染线程不用等待。已确认会让 ETS2 1.60 在启动或切换全屏时于 presentCAMetalDrawable 崩溃，只建议在新版 MoltenVK 上尝试。",
                 experimental: true),
        EnvTweak(key: "MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS", value: "1",
                 title: "Metal 参数缓冲区",
                 detail: "用参数缓冲区绑定描述符，通常降低 CPU 开销。新版 MoltenVK 默认开启；对游戏自带的旧版强制开启可能出现贴图错误或崩溃。",
                 experimental: true),
        EnvTweak(key: "MVK_CONFIG_USE_MTLHEAP", value: "1",
                 title: "MTLHeap 内存分配",
                 detail: "在安全的情况下使用 MTLHeap 放置资源，减少分配开销与内存碎片（新版默认值）。",
                 experimental: true),
    ]

    /// 曾经默认注入、现在认定有风险的变量；检测到残留时自动清除。
    public static let retiredDefaults: [String: String] = [
        "MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS": "0",
        "MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS": "1",
    ]

    /// Metal 性能 HUD：在画面右上角显示帧率、帧时间、GPU 时间，用于对比优化前后的帧数。
    public static let hud = EnvTweak(key: "MTL_HUD_ENABLED", value: "1",
                                     title: "Metal 性能 HUD",
                                     detail: "显示实时帧率与 GPU 时间。",
                                     experimental: false)

    public static func tweaks(includeExperimental: Bool) -> [EnvTweak] {
        standard + (includeExperimental ? experimental : [])
    }

    public static var allKeys: [String] { (standard + experimental + [hud]).map(\.key) }
}

/// 通过 launchd 用户会话环境注入环境变量。
///
/// Steam 的 Mac 客户端不保证支持 Linux 那样的 `VAR=1 %command%` 启动选项语法，
/// 所以采用更可靠的方式：`launchctl setenv` 设置用户 GUI 会话环境 → 之后启动的 Steam 继承 → 游戏作为 Steam 的子进程继承。
/// 同时在 ~/Library/LaunchAgents 放一个登录项，开机后自动重新设置。
public struct EnvironmentInjector {
    public static let agentLabel = "io.github.ets2macoptimizer.env"

    public let launchAgentsDir: URL
    /// 执行命令（可在测试中替换）。返回 (退出码, 标准输出)。
    public var run: (String, [String]) -> (Int32, String)

    public init(home: URL, run: @escaping (String, [String]) -> (Int32, String) = EnvironmentInjector.defaultRun) {
        launchAgentsDir = home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        self.run = run
    }

    public var agentURL: URL { launchAgentsDir.appendingPathComponent("\(Self.agentLabel).plist") }

    public static func defaultRun(_ exe: String, _ args: [String]) -> (Int32, String) {
        guard FileManager.default.isExecutableFile(atPath: exe) else { return (127, "") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return (126, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    /// 当前会话中的值（launchctl getenv）。
    public func current(_ key: String) -> String? {
        let (code, out) = run("/bin/launchctl", ["getenv", key])
        let v = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return code == 0 && !v.isEmpty ? v : nil
    }

    @discardableResult
    public func set(_ key: String, _ value: String) -> Bool {
        run("/bin/launchctl", ["setenv", key, value]).0 == 0
    }

    @discardableResult
    public func unset(_ key: String) -> Bool {
        run("/bin/launchctl", ["unsetenv", key]).0 == 0
    }

    /// 应用一组变量：设置新的、移除不再需要的，并更新登录项。
    public func apply(_ env: [String: String], previouslyInstalled: [String: String]) throws {
        for key in previouslyInstalled.keys where env[key] == nil { unset(key) }
        for (k, v) in env.sorted(by: { $0.key < $1.key }) { set(k, v) }
        if env.isEmpty {
            try? FileManager.default.removeItem(at: agentURL)
        } else {
            try FileManager.default.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)
            try Data(Self.launchAgentPlist(env).utf8).write(to: agentURL, options: .atomic)
        }
    }

    public func removeAll(_ installed: [String: String]) {
        for key in installed.keys { unset(key) }
        try? FileManager.default.removeItem(at: agentURL)
    }

    static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    /// 登录时运行的 LaunchAgent：逐个执行 launchctl setenv。
    public static func launchAgentPlist(_ env: [String: String]) -> String {
        // 键和值都来自本工具内置的白名单（字母、数字、下划线），这里仍做校验防止注入
        let safe = env.filter { k, v in
            k.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } && v.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." }
        }
        let script = safe.sorted { $0.key < $1.key }.map { "/bin/launchctl setenv \($0.key) \($0.value)" }.joined(separator: "; ")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
        \t<key>Label</key>
        \t<string>\(agentLabel)</string>
        \t<key>ProgramArguments</key>
        \t<array>
        \t\t<string>/bin/sh</string>
        \t\t<string>-c</string>
        \t\t<string>\(xmlEscape(script))</string>
        \t</array>
        \t<key>RunAtLoad</key>
        \t<true/>
        </dict>
        </plist>

        """
    }
}

/// 解析 sysctl(KERN_PROCARGS2) 返回的进程参数块，用于验证游戏实际收到的启动参数和环境变量。
///
/// 布局：int32 argc | 可执行文件路径 \0 | 若干 \0 填充 | argv[0..argc) 各以 \0 结尾 | 环境变量 KEY=VALUE 各以 \0 结尾
public enum ProcArgs {
    public static func parse(_ data: Data) -> (argv: [String], env: [String: String])? {
        guard data.count >= 4 else { return nil }
        let argc = Int(data[0..<4].withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        guard argc >= 0, argc < 10_000 else { return nil }
        var i = 4
        let bytes = [UInt8](data)
        // 跳过可执行文件路径
        while i < bytes.count, bytes[i] != 0 { i += 1 }
        // 跳过填充的 \0
        while i < bytes.count, bytes[i] == 0 { i += 1 }

        func nextString() -> String? {
            guard i < bytes.count else { return nil }
            let start = i
            while i < bytes.count, bytes[i] != 0 { i += 1 }
            let s = String(decoding: bytes[start..<i], as: UTF8.self)
            i += 1
            return s
        }
        var argv: [String] = []
        for _ in 0..<argc { guard let s = nextString() else { break }; argv.append(s) }
        var env: [String: String] = [:]
        while let s = nextString(), !s.isEmpty {
            if let eq = s.firstIndex(of: "=") {
                env[String(s[..<eq])] = String(s[s.index(after: eq)...])
            }
        }
        return (argv, env)
    }
}

/// 游戏运行中时的实时验证结果。
public struct LiveVerification: Equatable {
    public var pid: Int32
    public var argv: [String]
    public var rdevice: String?
    /// 期望的 MoltenVK 变量 → 是否在游戏进程中实际生效
    public var envApplied: [String: Bool]
    public var hudOn: Bool

    public init(pid: Int32, argv: [String], env: [String: String], expected: [String: String]) {
        self.pid = pid
        self.argv = argv
        if let i = argv.firstIndex(of: "-rdevice"), i + 1 < argv.count { rdevice = argv[i + 1].lowercased() } else { rdevice = nil }
        envApplied = Dictionary(uniqueKeysWithValues: expected.map { ($0.key, env[$0.key] == $0.value) })
        hudOn = env[MoltenVKTuning.hud.key] == "1"
    }

    public var vulkanArgOK: Bool { rdevice == "vk" }
    public var allEnvOK: Bool { envApplied.values.allSatisfy { $0 } }
}
