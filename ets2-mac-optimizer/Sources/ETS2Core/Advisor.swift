import Foundation

public struct Suggestion: Identifiable, Equatable {
    public enum Level: Int, Comparable {
        case ok, tip, important
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }
    public var id: String { title }
    public var level: Level
    public var title: String
    public var detail: String
}

/// 根据检测结果生成“优化前后对比建议”。
public enum Advisor {
    public static func suggestions(game: GameInfo, config: ConfigFile?, status: OptimizationStatus,
                                   mods: ModScanResult?, isFanless: Bool?) -> [Suggestion] {
        var s: [Suggestion] = []

        // 渲染器
        if status.vulkanForced {
            if game.lastRenderer == .openGL {
                s.append(.init(level: .important, title: "已设置 Vulkan，但上次运行仍是 OpenGL",
                               detail: "启动选项已写入，但日志显示上次仍使用 OpenGL。请通过 Steam 重新启动游戏；若仍无效，说明当前游戏版本不支持 Mac 版 Vulkan，可点“还原”恢复。"))
            } else {
                s.append(.init(level: .ok, title: "Vulkan（MoltenVK）已强制启用",
                               detail: "每次从 Steam 启动都会带上 -rdevice vk。"))
            }
        } else {
            s.append(.init(level: .important, title: "建议启用 Vulkan",
                           detail: game.lastRenderer == .openGL
                               ? "上次运行使用的是 OpenGL。macOS 上的 OpenGL 已停止更新（停留在 4.1），在 Apple Silicon 上经转换层运行，CPU 开销大；Vulkan 经 MoltenVK 直接映射到 Metal。"
                               : "当前未设置 -rdevice vk 启动参数。"))
        }

        // 架构
        if game.arch == .x86_64 {
            s.append(.init(level: .tip, title: "游戏通过 Rosetta 2 运行",
                           detail: "游戏可执行文件仅含 Intel 代码。Rosetta 会带来额外 CPU 开销，这是游戏本身的限制，无法通过补丁改变；降低交通密度与 LOD 距离可减轻 CPU 瓶颈。"))
        }

        if let cfg = config {
            if let sx = cfg.doubleValue(for: "r_scale_x"), sx > 1.0 {
                s.append(.init(level: .important, title: "渲染缩放为 \(Int(sx * 100))%",
                               detail: "超采样会让像素数增加到 \(String(format: "%.1f", sx * sx)) 倍。MacBook Air 建议 ≤ 100%（选择“均衡性能”会自动设置上限）。"))
            }
            if let t = cfg.doubleValue(for: "g_traffic"), t > 1.5 {
                s.append(.init(level: .tip, title: "交通密度被调高到 \(formatCfgNumber(t))",
                               detail: "交通 AI 是单线程 CPU 负载，城市中会明显掉帧。"))
            }
            if cfg.value(for: "r_vsync") == "0" && isFanless == true {
                s.append(.init(level: .tip, title: "无风扇机型未开启垂直同步",
                               detail: "不限帧会让 GPU 持续满载，几分钟后因降频反而更卡。建议选择“垂直同步”帧率策略。"))
            }
            if let shadow = cfg.doubleValue(for: "r_sun_shadow_texture_size"), shadow >= 4096 {
                s.append(.init(level: .tip, title: "阴影贴图 \(Int(shadow))",
                               detail: "4096 阴影贴图需约 64 MB 显存与大量带宽，统一内存的 Mac 上影响更明显。"))
            }
        }

        if !status.drifted.isEmpty {
            s.append(.init(level: .tip, title: "\(status.drifted.count) 项设置已被改回",
                           detail: "通常是在游戏设置中重新调整了画质。再次点击“一键优化”即可重新应用：\n" + status.drifted.joined(separator: ", ")))
        }

        if let mods {
            let conflicts = mods.issues.filter { $0.severity == .conflict }.count
            let warns = mods.issues.filter { $0.severity == .warning }.count
            if conflicts + warns > 0 {
                s.append(.init(level: .tip, title: "模组检查：\(conflicts) 个冲突，\(warns) 个警告",
                               detail: "详见“模组冲突”页。"))
            }
        }

        if isFanless == true {
            s.append(.init(level: .tip, title: "检测到无风扇 MacBook Air",
                           detail: "长时间游戏建议开启“散热保护”：过热时会在游戏退出后自动切换到散热方案。"))
        }
        return s.sorted { $0.level > $1.level }
    }
}

/// 无风扇 Mac 型号（hw.model）。
public enum MacModel {
    /// MacBook Air（Apple Silicon）全部为无风扇设计。
    static let fanlessIdentifiers: Set<String> = [
        "MacBookAir10,1",          // M1
        "Mac14,2", "Mac14,15",     // M2 13"/15"
        "Mac15,12", "Mac15,13",    // M3 13"/15"
        "Mac16,12", "Mac16,13",    // M4 13"/15"
    ]

    public static func isFanless(modelIdentifier: String) -> Bool? {
        if fanlessIdentifiers.contains(modelIdentifier) || modelIdentifier.hasPrefix("MacBookAir") { return true }
        if modelIdentifier.hasPrefix("MacBookPro") || modelIdentifier.hasPrefix("Macmini") || modelIdentifier.hasPrefix("iMac") { return false }
        return nil // 新型号无法从标识判断，由用户在界面中确认
    }
}
