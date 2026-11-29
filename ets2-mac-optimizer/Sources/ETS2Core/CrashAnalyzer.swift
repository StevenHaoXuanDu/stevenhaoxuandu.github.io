import Foundation

/// 解析 macOS 崩溃报告（~/Library/Logs/DiagnosticReports/eurotrucks2-*.ips）并给出原因与修复动作。
///
/// .ips 格式：第一行是 JSON 头（app_name、app_version…），其余部分是完整的 JSON 报告。
public struct CrashReport: Equatable {
    public var file: URL?
    public var date: Date?
    public var appVersion: String?
    public var translated = false
    public var cpuType: String?
    public var exceptionType: String?
    public var crashedQueue: String?
    /// 崩溃线程的调用栈：(镜像名, 符号)
    public var crashedFrames: [(image: String, symbol: String?)] = []
    public var loadedImages: [String] = []

    public static func == (a: CrashReport, b: CrashReport) -> Bool {
        a.file == b.file && a.appVersion == b.appVersion && a.crashedQueue == b.crashedQueue && a.loadedImages == b.loadedImages
            && a.crashedFrames.map { "\($0.image)|\($0.symbol ?? "")" } == b.crashedFrames.map { "\($0.image)|\($0.symbol ?? "")" }
    }

    public var inMoltenVK: Bool {
        crashedFrames.contains { $0.image.lowercased().contains("moltenvk") } || (crashedQueue?.hasPrefix("MoltenVKQueue") ?? false)
    }
}

public enum CrashCause: String, Equatable, CaseIterable {
    /// MoltenVK 异步队列提交线程中崩溃（只有 MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS=0 时才存在该线程）
    case moltenVKAsyncSubmit
    /// MoltenVK 其他位置崩溃
    case moltenVK
    /// Metal 性能 HUD 注入（libMetalMetricsInterpose）
    case metalHUD
    /// 以 Rosetta 转译运行
    case rosetta
    /// 替换过的 MoltenVK
    case replacedMoltenVK
}

public enum CrashAction: String, Equatable, CaseIterable, Identifiable {
    case disableAsyncSubmit
    case disableExperimentalMVK
    case disableHUD
    case restoreMoltenVK
    case launchNative
    case restartSteam

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .disableAsyncSubmit: return "关闭异步队列提交"
        case .disableExperimentalMVK: return "关闭所有实验性 MoltenVK 参数"
        case .disableHUD: return "关闭 Metal 性能 HUD"
        case .restoreMoltenVK: return "换回游戏自带的 MoltenVK"
        case .launchNative: return "改用原生 arm64 启动"
        case .restartSteam: return "重启 Steam 让设置生效"
        }
    }
}

public struct CrashDiagnosis: Equatable {
    public var report: CrashReport
    public var causes: [CrashCause]
    public var actions: [CrashAction]
    public var title: String
    public var detail: String
}

public enum CrashAnalyzer {
    public static func parse(_ text: String, file: URL? = nil) -> CrashReport? {
        // 第一行是头，之后是正文 JSON
        guard let nl = text.firstIndex(of: "\n") else { return nil }
        let headerText = String(text[..<nl])
        let bodyText = String(text[text.index(after: nl)...])
        let header = (try? JSONSerialization.jsonObject(with: Data(headerText.utf8))) as? [String: Any] ?? [:]
        guard let body = (try? JSONSerialization.jsonObject(with: Data(bodyText.utf8))) as? [String: Any] else { return nil }

        var r = CrashReport()
        r.file = file
        r.appVersion = header["app_version"] as? String
            ?? (body["bundleInfo"] as? [String: Any])?["CFBundleShortVersionString"] as? String
        r.translated = body["translated"] as? Bool ?? false
        r.cpuType = body["cpuType"] as? String
        r.exceptionType = (body["exception"] as? [String: Any])?["type"] as? String
        if let ts = header["timestamp"] as? String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss.SS Z"
            r.date = f.date(from: ts)
        }
        let images = (body["usedImages"] as? [[String: Any]] ?? []).map { ($0["name"] as? String) ?? "???" }
        r.loadedImages = images.filter { $0 != "???" }
        let threads = body["threads"] as? [[String: Any]] ?? []
        let faulting = body["faultingThread"] as? Int ?? threads.firstIndex { ($0["triggered"] as? Bool) == true } ?? -1
        if faulting >= 0, faulting < threads.count {
            let t = threads[faulting]
            r.crashedQueue = t["queue"] as? String
            for f in t["frames"] as? [[String: Any]] ?? [] {
                let idx = f["imageIndex"] as? Int ?? -1
                let name = idx >= 0 && idx < images.count ? images[idx] : "???"
                r.crashedFrames.append((name, f["symbol"] as? String))
            }
        }
        return r
    }

    public static func diagnose(_ r: CrashReport, moltenVKReplaced: Bool, asyncSubmitInjected: Bool, experimentalOn: Bool,
                                gameHasARM64: Bool = false) -> CrashDiagnosis {
        var causes: [CrashCause] = []
        var actions: [CrashAction] = []
        var lines: [String] = []

        if r.crashedQueue?.hasPrefix("MoltenVKQueue") == true {
            causes.append(.moltenVKAsyncSubmit)
            lines.append("崩溃发生在 MoltenVK 的异步提交线程（\(r.crashedQueue ?? "")）。只有开启异步队列提交（MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS=0）时才会有这个线程：画面呈现与交换链重建（启动、切换全屏或改分辨率时）发生竞争，访问了已释放的内存。")
            actions.append(.disableAsyncSubmit)
        } else if r.inMoltenVK {
            causes.append(.moltenVK)
            lines.append("崩溃发生在 MoltenVK（Vulkan → Metal 转换层）内部。")
            if experimentalOn { actions.append(.disableExperimentalMVK) }
        }
        if r.loadedImages.contains(where: { $0.contains("MetalMetricsInterpose") }) {
            causes.append(.metalHUD)
            lines.append("游戏加载了 Metal 性能 HUD（libMetalMetricsInterpose），它会拦截所有 Metal 调用，增加不稳定因素。注意：已经在运行的 Steam 会一直把 HUD 传给游戏，直到 Steam 重启。")
            actions.append(.disableHUD)
        }
        if moltenVKReplaced && (r.inMoltenVK || causes.isEmpty) {
            causes.append(.replacedMoltenVK)
            lines.append("游戏正在使用本工具替换的 MoltenVK。新版与游戏不兼容时也会崩溃，可以先换回原版排查。")
            actions.append(.restoreMoltenVK)
        }
        if r.translated {
            causes.append(.rosetta)
            lines.append("游戏以 Intel 代码经 Rosetta 转译运行（Code Type: \(r.cpuType ?? "X86-64") Translated），多线程竞争类问题在转译下更容易出现，性能也更低。"
                + (gameHasARM64 ? "游戏本体含 Apple Silicon 原生代码，可以改用原生启动。" : "这个版本的游戏只有 Intel 代码，只能经 Rosetta 运行。"))
            if gameHasARM64 { actions.append(.launchNative) }
        }
        if asyncSubmitInjected && !actions.contains(.disableAsyncSubmit) && r.inMoltenVK {
            actions.append(.disableAsyncSubmit)
        }
        if !actions.isEmpty {
            if let i = actions.firstIndex(of: .launchNative) {
                actions.remove(at: i)
                actions.append(.restartSteam)
                actions.append(.launchNative)
            } else {
                actions.append(.restartSteam)
            }
        }

        let title: String
        if causes.contains(.moltenVKAsyncSubmit) {
            title = "游戏崩溃：MoltenVK 异步队列提交导致（已定位）"
        } else if causes.contains(.moltenVK) {
            title = "游戏崩溃：MoltenVK 内部错误"
        } else if causes.isEmpty {
            title = "游戏崩溃（未定位到与本工具设置相关的原因）"
            lines.append("崩溃不在 MoltenVK 中。常见原因是过期模组，请看“引擎底层”页的日志诊断。")
        } else {
            title = "游戏崩溃"
        }
        return CrashDiagnosis(report: r, causes: causes, actions: actions, title: title, detail: lines.joined(separator: "\n\n"))
    }

    /// 列出游戏的崩溃报告，按时间从新到旧。
    public static func reportFiles(in dir: URL, since: Date? = nil) -> [URL] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return [] }
        return items
            .filter { $0.lastPathComponent.lowercased().hasPrefix("eurotrucks2") && ["ips", "crash"].contains($0.pathExtension.lowercased()) }
            .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            .filter { since == nil || $0.1 > since! }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }
}
