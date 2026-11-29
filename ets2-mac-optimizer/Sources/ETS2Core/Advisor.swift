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

/// 影响帧数但与画质无关的系统状态。
public struct SystemConditions: Equatable {
    public var lowPowerMode = false
    public var onBattery = false
    public var rosetta: RosettaDiagnosis = .unknown
    public var power: PowerSettings?
    public var gameModeToolAvailable = false
    public var resources: ResourceSnapshot?
    /// 屏幕物理像素与当前 r_mode
    public var displayPixels: [Int]?
    /// 游戏装在外置 / 网络磁盘上
    public var installOnExternal = false
    /// 系统盘可用空间
    public var freeDiskBytes: Int64?
    public var log: LogDiagnosis?
    /// 游戏自带 MoltenVK 版本与是否已替换
    public var bundledMoltenVKVersion: String?
    public var moltenVKSwapped = false
    public init(lowPowerMode: Bool = false, onBattery: Bool = false) {
        self.lowPowerMode = lowPowerMode
        self.onBattery = onBattery
    }
}

/// 根据检测结果生成“优化前后对比建议”。
public enum Advisor {
    public static func suggestions(game: GameInfo, config: ConfigFile?, status: OptimizationStatus,
                                   mods: ModScanResult?, isFanless: Bool?,
                                   system: SystemConditions = SystemConditions(),
                                   live: LiveVerification? = nil) -> [Suggestion] {
        var s: [Suggestion] = []

        // 运行中实时验证
        if let live {
            if live.vulkanArgOK {
                s.append(.init(level: .ok, title: "运行中验证：游戏已收到 -rdevice vk", detail: "进程 \(live.pid) 的启动参数：\(live.argv.dropFirst().joined(separator: " "))"))
            } else {
                s.append(.init(level: .important, title: "运行中验证：游戏没有收到 -rdevice vk",
                               detail: "当前进程参数：\(live.argv.dropFirst().joined(separator: " "))。请退出 Steam 后重新一键优化，或使用“重启 Steam 并以 Vulkan 启动”。"))
            }
            if !live.envApplied.isEmpty {
                let missing = live.envApplied.filter { !$0.value }.map(\.key).sorted()
                if missing.isEmpty {
                    s.append(.init(level: .ok, title: "运行中验证：MoltenVK 参数已全部生效", detail: "\(live.envApplied.count) 项。"))
                } else {
                    s.append(.init(level: .important, title: "运行中验证：\(missing.count) 项 MoltenVK 参数未传到游戏",
                                   detail: "Steam 是在设置环境变量之前启动的。点击“重启 Steam 并以 Vulkan 启动”即可。\n" + missing.joined(separator: "\n")))
                }
            }
        }

        // 系统状态
        if system.lowPowerMode {
            s.append(.init(level: .important, title: "低电量模式已开启",
                           detail: "低电量模式会限制 CPU/GPU 频率，帧数可能直接减半。系统设置 → 电池 → 低电量模式 → 永不。"))
        }
        if system.rosetta.isProblem {
            s.append(.init(level: .important, title: system.rosetta.title, detail: system.rosetta.detail))
        }
        if system.power?.powerMode == 1 {
            s.append(.init(level: .important, title: "能耗模式为“低能耗”",
                           detail: "会限制 CPU/GPU 频率。可在“兼容性检测”页一键改为“高性能”或“自动”。"))
        } else if system.power?.powerMode == 0 && !system.onBattery {
            s.append(.init(level: .tip, title: "这台 Mac 支持“高性能”能耗模式",
                           detail: "接通电源时开启高性能模式，可以让 CPU/GPU 长时间保持更高频率，风扇会更积极。可在“兼容性检测”页一键开启。"))
        }
        if let snap = system.resources, ResourceAdvisor.shouldWarn(snap) {
            let c = ResourceAdvisor.candidates(snap)
            s.append(.init(level: .important, title: "后台应用占用 \(ResourceAdvisor.format(bytes: ResourceAdvisor.reclaimable(c)))",
                           detail: "内存压力：\(snap.pressure.label)，交换区已用 \(ResourceAdvisor.format(bytes: snap.swapUsedBytes))。游戏前退出这些应用可以减少贴图加载卡顿：\(c.prefix(5).map(\.name).joined(separator: "、"))。在“释放资源”页可一键退出。"))
        }
        if let px = system.displayPixels, let mode = config?.value(for: "r_mode").flatMap(DisplayMode.init),
           mode.width > px[0] || mode.height > px[1] {
            let waste = 1 - Double(px[0] * px[1]) / Double(mode.width * mode.height)
            s.append(.init(level: .important, title: "渲染分辨率 \(mode.width)×\(mode.height) 超过屏幕物理像素 \(px[0])×\(px[1])",
                           detail: "约 \(Int(waste * 100))% 的像素渲染后又被缩小丢掉，屏幕上看不到区别。一键优化会降到屏幕原生分辨率。"))
        }
        if system.power?.gpuSwitch == 0 || system.power?.gpuSwitch == 2 {
            s.append(.init(level: .tip, title: "双显卡 Mac 未固定使用独立显卡",
                           detail: "可在“兼容性检测”页改为始终使用独立显卡（gpuswitch 1）。"))
        }
        if let log = system.log, log.noisy {
            let culprit = log.mods.first.map { "，报错最多的模组是「\($0.message)」（\($0.count) 次）" } ?? ""
            s.append(.init(level: .important, title: "游戏日志有 \(log.errors) 个错误、\(log.warnings) 个警告",
                           detail: "不断报错的模组会在游戏中持续写日志、反复加载失败的资源，造成卡顿\(culprit)。详情见“引擎底层”页。"))
        }
        if system.installOnExternal {
            s.append(.init(level: .important, title: "游戏装在外置或网络磁盘上",
                           detail: "ETS2 开车时会不断从 .scs 资源包读取地图和模型。外置硬盘、U 盘或网络磁盘会造成加载卡顿。建议在 Steam 中把游戏移到内置 SSD（游戏属性 → 已安装文件 → 移动安装文件夹）。"))
        }
        if let free = system.freeDiskBytes, free < 15 * 1_073_741_824 {
            s.append(.init(level: .important, title: "系统盘可用空间只剩 \(ResourceAdvisor.format(bytes: UInt64(max(0, free))))",
                           detail: "macOS 的内存交换和着色器缓存都写在系统盘上。空间不足时换页会变慢，甚至导致卡死。建议至少保留 20 GB。"))
        }
        if let v = system.bundledMoltenVKVersion, !system.moltenVKSwapped, MachO.compare(v, "1.3.0") == .orderedAscending {
            s.append(.init(level: .tip, title: "游戏自带的 MoltenVK 较旧（\(v)）",
                           detail: "新版 MoltenVK 在 CPU 开销和兼容性上有改进。可在“引擎底层”页换成官方新版，随时可以还原。"))
        }
        if system.onBattery {
            s.append(.init(level: .tip, title: "正在使用电池供电",
                           detail: "插电后 macOS 允许更高的持续功耗；部分机型使用电池时会更早降频。"))
        }
        if game.gameModeEligible {
            s.append(.init(level: .ok, title: "支持 macOS 游戏模式",
                           detail: "游戏声明了游戏类别（\(game.appCategory ?? "")）。在 macOS 14 及以上全屏运行时，系统会自动开启游戏模式，为游戏优先分配 CPU/GPU，并降低蓝牙手柄延迟。建议使用全屏。"))
        }
        if status.configVsync == "1" {
            s.append(.init(level: .tip, title: "垂直同步开启：跑不满 60 帧时会锁在 30 帧",
                           detail: "如果游戏里帧数总是 30 左右，多半是这个原因。选择“不限帧”，同样的画质下就能显示显卡实际跑出的帧数（例如 45 帧），而不是被锁的 30 帧。"))
        }
        if game.appURL != nil && game.bundledMoltenVK == nil {
            s.append(.init(level: .tip, title: "游戏包内未找到 MoltenVK",
                           detail: "未在 .app 中发现 libMoltenVK。如果这个版本没有 Vulkan 渲染器，-rdevice vk 会被忽略，游戏继续使用 OpenGL。"))
        }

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
