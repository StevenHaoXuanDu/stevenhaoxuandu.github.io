import Foundation

/// 画质影响等级。
public enum VisualImpact: Int, Codable, Comparable, CaseIterable {
    case improved = -1       // 画质提升（低成本）
    case unchanged = 0       // 画面与原版完全一致
    case minor = 1      // 仅在高于默认值时降低，或差异很难察觉
    case noticeable = 2 // 能看出差别

    public static func < (a: VisualImpact, b: VisualImpact) -> Bool { a.rawValue < b.rawValue }

    public var label: String {
        switch self {
        case .improved: return "画质提升"
        case .unchanged: return "无影响"
        case .minor: return "轻微"
        case .noticeable: return "明显"
        }
    }
}

public enum RuleOperation: Equatable {
    /// 直接设为某值
    case set(String)
    /// 上限：当前值高于该值时才降低（“密度上限”“距离上限”）
    case atMost(Double)
    /// 下限：当前值低于该值时才提高
    case atLeast(Double)
    /// 适配屏幕：r_mode 超过屏幕物理像素时改为原生分辨率；刷新率低于屏幕最高刷新率时提高到最高刷新率
    case fitDisplay(width: Int?, height: Int?, refresh: Int?)

    public var summary: String {
        switch self {
        case let .set(v): return "= \(v)"
        case let .atMost(v): return "≤ \(formatCfgNumber(v))"
        case let .atLeast(v): return "≥ \(formatCfgNumber(v))"
        case let .fitDisplay(w, h, r):
            return [w.flatMap { w in h.map { "≤ \(w)×\($0)" } }, r.map { "\($0) Hz" }].compactMap { $0 }.joined(separator: " · ")
        }
    }

    /// 根据当前值计算目标值；返回 nil 表示无需修改。
    public func target(current: String?) -> String? {
        switch self {
        case let .set(v):
            return current == v ? nil : v
        case let .atMost(limit):
            guard let c = current.flatMap({ Double($0) }) else { return current == nil ? formatCfgNumber(limit) : nil }
            return c > limit ? formatCfgNumber(limit) : nil
        case let .atLeast(limit):
            guard let c = current.flatMap({ Double($0) }) else { return current == nil ? formatCfgNumber(limit) : nil }
            return c < limit ? formatCfgNumber(limit) : nil
        case let .fitDisplay(w, h, refresh):
            guard let cur = current, var mode = DisplayMode(cur) else { return nil }
            var changed = false
            if let w, let h, mode.width > w || mode.height > h {
                mode.width = w
                mode.height = h
                changed = true
            }
            // 格式：宽x高x色深x刷新率
            if let refresh, mode.rest.count >= 2, let cr = Int(mode.rest[1]), cr < refresh {
                mode.rest[1] = String(refresh)
                changed = true
            }
            return changed ? mode.string : nil
        }
    }
}

public enum TweakCategory: String, CaseIterable, Codable {
    case renderer = "渲染器"
    case frameRate = "帧率"
    case shadows = "阴影"
    case vegetation = "植被"
    case traffic = "交通"
    case mirrors = "后视镜"
    case reflections = "反射"
    case postFX = "后处理"
    case resolution = "渲染分辨率"
    case memory = "内存与加载"
}

public struct TweakRule: Identifiable, Equatable {
    public var id: String { key }
    public let key: String
    public let operation: RuleOperation
    public let category: TweakCategory
    public let title: String
    public let detail: String
    public let impact: VisualImpact
    /// config.cfg 中不存在该变量时是否追加。
    /// 对官方未明确文档化或不同版本可能改名的变量设为 false，避免写入无效项。
    public let addIfMissing: Bool
    public let experimental: Bool

    public init(_ key: String, _ operation: RuleOperation, _ category: TweakCategory,
                title: String, detail: String, impact: VisualImpact,
                addIfMissing: Bool = false, experimental: Bool = false) {
        self.key = key
        self.operation = operation
        self.category = category
        self.title = title
        self.detail = detail
        self.impact = impact
        self.addIfMissing = addIfMissing
        self.experimental = experimental
    }
}

public enum FramePolicy: String, CaseIterable, Codable, Identifiable {
    case unlimited  // 解除帧率限制
    case vsync      // 垂直同步：帧率锁定屏幕刷新率，省电、降温

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .unlimited: return "不限帧（追求最高帧数，推荐）"
        case .vsync: return "垂直同步（更省电更凉，可能被锁 30 帧）"
        }
    }

    public var explanation: String {
        switch self {
        case .unlimited:
            return "60Hz 屏幕上，如果显卡只能跑到 45 帧，开着垂直同步时每帧都要等下一次刷新，实际只有 30 帧。关掉垂直同步，同样的画质就能显示 45 帧，接近 1.5 倍。窗口模式下由系统合成器呈现，一般不会撕裂。"
        case .vsync:
            return "帧率被锁在屏幕刷新率，GPU 不空转，发热和耗电最低。跑不满 60 帧时会掉到 30 帧。"
        }
    }
}

/// 除方案外的附加选项（全部不影响画质）。
public struct OptimizationOptions: Codable, Equatable {
    public var framePolicy: FramePolicy = .unlimited
    /// 注入 MoltenVK 性能参数
    public var moltenVK = true
    /// 同时启用实验性 MoltenVK 参数
    public var moltenVKExperimental = false
    /// 关闭 Steam 游戏内界面（Overlay），减少注入开销与卡顿
    public var disableSteamOverlay = true
    /// 跳过开场动画（加快启动）
    public var skipIntro = true
    /// 低成本画质增强：在 Apple GPU 上几乎不耗帧数的画质项拉到最高
    public var qualityBoost = true
    /// 一键优化后自动重启 Steam 并以 Vulkan 启动游戏
    public var autoLaunch = true
    /// 全屏运行：macOS 只在全屏时开启游戏模式，全屏还可直接输出到屏幕、跳过窗口合成
    public var fullscreen = true
    /// 若装有 Xcode，游戏期间用 gamepolicyctl 强制开启游戏模式（游戏退出后恢复自动）
    public var forceGameMode = true
    /// 清除会话中残留的 Metal / MoltenVK 调试环境变量
    public var cleanDebugEnv = true
    /// 启动游戏前自动退出占用大量内存/CPU 的后台应用（默认关闭）
    public var autoQuitHeavyApps = false
    /// 游戏所在屏幕的物理像素（由界面检测后填入，不持久化）
    public var displayPixels: [Int]?
    /// 屏幕最高刷新率（ProMotion 为 120，由界面检测后填入，不持久化）
    public var displayMaxRefresh: Int?

    public init() {}

    enum CodingKeys: String, CodingKey {
        case framePolicy, moltenVK, moltenVKExperimental, disableSteamOverlay, skipIntro, qualityBoost, autoLaunch
        case fullscreen, forceGameMode, cleanDebugEnv, autoQuitHeavyApps
    }

    /// 宽松解码：新增字段缺失时使用默认值。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = OptimizationOptions()
        framePolicy = (try? c.decodeIfPresent(FramePolicy.self, forKey: .framePolicy)) ?? d.framePolicy
        moltenVK = (try? c.decodeIfPresent(Bool.self, forKey: .moltenVK)) ?? d.moltenVK
        moltenVKExperimental = (try? c.decodeIfPresent(Bool.self, forKey: .moltenVKExperimental)) ?? d.moltenVKExperimental
        disableSteamOverlay = (try? c.decodeIfPresent(Bool.self, forKey: .disableSteamOverlay)) ?? d.disableSteamOverlay
        skipIntro = (try? c.decodeIfPresent(Bool.self, forKey: .skipIntro)) ?? d.skipIntro
        qualityBoost = (try? c.decodeIfPresent(Bool.self, forKey: .qualityBoost)) ?? d.qualityBoost
        autoLaunch = (try? c.decodeIfPresent(Bool.self, forKey: .autoLaunch)) ?? d.autoLaunch
        fullscreen = (try? c.decodeIfPresent(Bool.self, forKey: .fullscreen)) ?? d.fullscreen
        forceGameMode = (try? c.decodeIfPresent(Bool.self, forKey: .forceGameMode)) ?? d.forceGameMode
        cleanDebugEnv = (try? c.decodeIfPresent(Bool.self, forKey: .cleanDebugEnv)) ?? d.cleanDebugEnv
        autoQuitHeavyApps = (try? c.decodeIfPresent(Bool.self, forKey: .autoQuitHeavyApps)) ?? d.autoQuitHeavyApps
    }

    public var environment: [String: String] {
        guard moltenVK else { return [:] }
        return Dictionary(uniqueKeysWithValues: MoltenVKTuning.tweaks(includeExperimental: moltenVKExperimental).map { ($0.key, $0.value) })
    }

    public var extraLaunchArgs: [String] { skipIntro ? ["-nointro"] : [] }
}

public enum OptimizationProfile: String, CaseIterable, Codable, Identifiable {
    /// 画质等效：只做不改变画面的优化（Vulkan、帧率策略、加载）
    case equivalent
    /// 均衡：在画质等效基础上，对超过默认值的高负载参数设置上限
    case balanced
    /// 无风扇散热保护：针对 MacBook Air 长时间游戏时的降频
    case thermal

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .equivalent: return "画质等效（推荐）"
        case .balanced: return "均衡性能"
        case .thermal: return "无风扇散热保护"
        }
    }

    public var summary: String {
        switch self {
        case .equivalent:
            return "画面与原版完全一致。强制 Vulkan（MoltenVK）渲染替代过时的 OpenGL，并调优 MoltenVK 驱动参数、帧率策略和 Steam 开销。这是 Apple Silicon 上性能提升的主要来源。"
        case .balanced:
            return "在“画质等效”基础上，为阴影贴图、渲染缩放、交通/植被密度、后视镜分辨率等设置上限。只有高于上限的值会被降低。"
        case .thermal:
            return "为无风扇 MacBook Air 设计：强制垂直同步并降低最耗 GPU 的效果，减少长时间游戏后的降频卡顿。画面会有可见变化。"
        }
    }

    /// 该方案包含的全部规则。
    public func rules(options: OptimizationOptions) -> [TweakRule] {
        let framePolicy = options.framePolicy
        var r: [TweakRule] = []

        // —— 画质等效：所有方案都包含 ——
        r.append(TweakRule("r_device", .set("vk"), .renderer,
                           title: "渲染设备 → Vulkan",
                           detail: "配合 Steam 启动参数 -rdevice vk，让游戏通过 MoltenVK 走 Metal，而不是 macOS 已弃用的 OpenGL。",
                           impact: .unchanged, addIfMissing: true))
        let vsync = (self == .thermal) ? "1" : (framePolicy == .vsync ? "1" : "0")
        r.append(TweakRule("r_vsync", .set(vsync), .frameRate,
                           title: vsync == "1" ? "垂直同步：开" : "垂直同步：关（解除帧率限制）",
                           detail: vsync == "1"
                               ? "帧率锁定到屏幕刷新率，避免 GPU 空转发热，帧时间更平稳。"
                               : "不限制帧率，平均帧率更高，但功耗与发热也更高。",
                           impact: .unchanged, addIfMissing: true))
        r.append(TweakRule("g_online_loading_screens", .set("0"), .memory,
                           title: "关闭在线加载画面",
                           detail: "加载时不再联网下载加载画面图片，缩短启动时间。不影响游戏内画面。",
                           impact: .unchanged))
        r.append(TweakRule("r_segment_buffer_size", .atLeast(256), .memory,
                           title: "道路分段缓冲区 ≥ 256 MB",
                           detail: "增大道路几何缓冲区，减少大城市/复杂路口处的缓冲区重建。仅当 config.cfg 中存在该项时修改。",
                           impact: .unchanged, experimental: true))

        r.append(TweakRule("r_use_depth_bounds", .set("1"), .postFX,
                           title: "深度边界测试加速光照",
                           detail: "引擎自带的光照计算加速，只在硬件支持时生效，不影响画面。仅当 config.cfg 中存在该项时修改。",
                           impact: .unchanged))

        // —— 调试开销清理 ——
        r.append(TweakRule("g_texture_usage_stats", .set("0"), .memory,
                           title: "关闭纹理使用统计",
                           detail: "调试功能，开启时会持续统计并输出纹理使用情况。",
                           impact: .unchanged))
        r.append(TweakRule("r_wireframe", .set("0"), .renderer,
                           title: "关闭线框调试渲染",
                           detail: "调试用的线框模式。",
                           impact: .unchanged))
        let px = options.displayPixels.flatMap { $0.count == 2 && $0[0] > 0 && $0[1] > 0 ? $0 : nil }
        let hz = options.displayMaxRefresh.flatMap { $0 > 60 ? $0 : nil }
        if px != nil || hz != nil {
            var title: [String] = []
            if let px { title.append("分辨率 ≤ 屏幕原生 \(px[0])×\(px[1])") }
            if let hz { title.append("刷新率 \(hz) Hz") }
            r.append(TweakRule("r_mode", .fitDisplay(width: px?[0], height: px?[1], refresh: hz), .resolution,
                               title: "显示模式适配屏幕：" + title.joined(separator: "，"),
                               detail: "r_mode 超过屏幕物理像素时（例如 MacBook Air 默认缩放模式的 2940×1912，或拔掉外接 4K 显示器后遗留的设置），多渲染的像素屏幕显示不出来，降到原生分辨率画面完全一样。高刷新率屏幕（ProMotion 120Hz、外接 144Hz）若 r_mode 记录的是 60Hz，全屏时屏幕会被锁在 60Hz，开着垂直同步就超不过 60 帧，这里改为屏幕最高刷新率。",
                               impact: .unchanged))
        }
        if options.fullscreen {
            r.append(TweakRule("r_fullscreen", .set("1"), .renderer,
                               title: "全屏运行",
                               detail: "macOS 只在全屏时开启游戏模式（CPU/GPU 优先给游戏、后台任务限到能效核）；全屏还能直接输出到屏幕，跳过窗口合成。",
                               impact: .unchanged))
        }

        // —— 低成本画质增强（散热方案除外）——
        if options.qualityBoost && self != .thermal {
            r.append(TweakRule("r_anisotropy_factor", .atLeast(1.0), .postFX,
                               title: "各向异性过滤拉满",
                               detail: "远处路面和地面纹理更清晰。Apple GPU 的纹理采样开销很低，几乎不影响帧数。只会调高，不会调低。",
                               impact: .improved))
            r.append(TweakRule("r_normal_maps", .set("1"), .postFX,
                               title: "法线贴图：开",
                               detail: "保证车辆和建筑表面细节开启。",
                               impact: .improved))
            r.append(TweakRule("r_mlaa", .set("1"), .postFX,
                               title: "MLAA 抗锯齿：开",
                               detail: "后处理抗锯齿，开销远低于超采样。",
                               impact: .improved))
        }

        guard self != .equivalent else { return r }

        // —— 均衡 / 散热保护 ——
        let t = self == .thermal
        r.append(TweakRule("g_gfx_quality", .set("-1"), .renderer,
                           title: "画质预设 → 自定义",
                           detail: "防止游戏按预设覆盖下面的单项设置。",
                           impact: .unchanged))
        for axis in ["x", "y"] {
            r.append(TweakRule("r_scale_\(axis)", .atMost(t ? 0.85 : 1.0), .resolution,
                               title: "渲染缩放（\(axis.uppercased())）≤ \(t ? "85%" : "100%")",
                               detail: t ? "降低内部渲染分辨率，GPU 负载随像素数近似线性下降。"
                                         : "超过 100% 的超采样在 MacBook Air 上代价极高，限制为 100%。",
                               impact: t ? .noticeable : .minor, addIfMissing: false))
        }
        r.append(TweakRule("r_sun_shadow_texture_size", .atMost(t ? 1024 : 2048), .shadows,
                           title: "阴影贴图尺寸 ≤ \(t ? 1024 : 2048)",
                           detail: "阴影贴图是显存与带宽的大户。",
                           impact: t ? .noticeable : .minor))
        r.append(TweakRule("r_sun_shadow_quality", .atMost(t ? 2 : 3), .shadows,
                           title: "阴影质量/距离 ≤ \(t ? 2 : 3)",
                           detail: "降低阴影级联数量与覆盖距离（阴影距离上限）。",
                           impact: t ? .noticeable : .minor))
        r.append(TweakRule("g_grass_density", .atMost(t ? 0 : 1), .vegetation,
                           title: "草地密度上限 ≤ \(t ? 0 : 1)",
                           detail: "草地实例数量对 CPU 绘制调用影响很大。",
                           impact: t ? .noticeable : .minor))
        r.append(TweakRule("g_veg_detail", .atMost(t ? 0 : 1), .vegetation,
                           title: "植被细节上限 ≤ \(t ? "低" : "中")",
                           detail: "树木/植被的细节与远处渲染距离。",
                           impact: t ? .noticeable : .minor))
        r.append(TweakRule("g_traffic", .atMost(t ? 0.7 : 1.0), .traffic,
                           title: "交通密度上限 ≤ \(t ? "0.7" : "1.0")",
                           detail: "通过控制台调高的交通密度会显著增加 CPU 负载；1.0 为游戏默认值。",
                           impact: t ? .minor : .unchanged))
        for kind in ["traffic", "parked", "pedestrian"] {
            r.append(TweakRule("g_lod_factor_\(kind)", .atMost(t ? 0.8 : 1.0), .traffic,
                               title: "\(["traffic": "交通车辆", "parked": "停放车辆", "pedestrian": "行人"][kind]!) LOD 距离 ≤ \(t ? "0.8" : "1.0")",
                               detail: "远处模型更早切换为低模。1.0 为默认值。",
                               impact: t ? .minor : .unchanged))
        }
        r.append(TweakRule("r_mirror_view_distance", .atMost(t ? 60 : 80), .mirrors,
                           title: "后视镜可视距离 ≤ \(t ? 60 : 80) m",
                           detail: "后视镜相当于额外渲染多个视角；80 为默认值。",
                           impact: t ? .minor : .unchanged))
        for axis in ["x", "y"] {
            r.append(TweakRule("r_mirror_scale_\(axis)", .atMost(t ? 0.5 : 0.75), .mirrors,
                               title: "后视镜分辨率（\(axis.uppercased())）≤ \(t ? "50%" : "75%")",
                               detail: "后视镜画面较小，降低分辨率很难察觉。",
                               impact: t ? .noticeable : .minor))
        }
        r.append(TweakRule("g_reflection", .atMost(t ? 1 : 2), .reflections,
                           title: "环境反射质量 ≤ \(t ? 1 : 2)",
                           detail: "车漆/玻璃的实时反射。",
                           impact: .minor))
        r.append(TweakRule("g_rain_reflection", .atMost(t ? 1 : 2), .reflections,
                           title: "雨天路面反射 ≤ \(t ? 1 : 2)",
                           detail: "雨天时额外的反射渲染，是雨天掉帧的主要原因。",
                           impact: .minor))
        if t {
            r.append(TweakRule("g_rain_reflect_traffic", .set("0"), .reflections,
                               title: "雨天路面不反射交通车辆",
                               detail: "减少雨天反射通道中的模型数量。",
                               impact: .minor))
            r.append(TweakRule("r_sunshafts", .set("0"), .postFX,
                               title: "关闭体积光（Sunshafts）",
                               detail: "全屏后处理效果。",
                               impact: .minor))
            r.append(TweakRule("g_light_distance_factor", .atMost(0.8), .postFX,
                               title: "灯光可见距离 ≤ 0.8",
                               detail: "夜间远处光源更早淡出，减少延迟光照计算。",
                               impact: .minor))
        }
        return r
    }
}
