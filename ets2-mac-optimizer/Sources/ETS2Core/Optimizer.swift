import Foundation

/// 记录本工具对某个值所做修改之前的原值。
public struct OriginalValue: Codable, Equatable {
    public var value: String?
    public init(_ value: String?) { self.value = value }
}

/// 持久化状态：`~/Library/Application Support/ETS2MacOptimizer/state.json`
public struct OptimizerState: Codable, Equatable {
    public var appliedProfile: OptimizationProfile?
    public var framePolicy: FramePolicy?
    public var appliedAt: Date?
    public var lastBackupID: String?
    /// 每个 config.cfg 路径 → 变量名 → 本工具**第一次**修改前的值。
    /// 一键还原时只把这些变量改回去，不会覆盖用户之后在游戏里调整的其他设置。
    public var originalConfigValues: [String: [String: OriginalValue]] = [:]
    /// localconfig.vdf 路径 → 第一次修改前的 LaunchOptions。
    public var originalLaunchOptions: [String: OriginalValue] = [:]
    /// 无风扇降频保护：检测到过热后，在游戏退出时自动切换到散热方案。
    public var autoThermalProtection = false
    public var thermalEventsLastSession = 0

    public init() {}

    public var hasModifications: Bool { !originalConfigValues.isEmpty || !originalLaunchOptions.isEmpty }
}

public enum ChangeStatus: Equatable {
    case willChange
    case alreadyOptimal
    /// config.cfg 中没有该变量且规则不允许追加（当前游戏版本可能不支持）
    case notPresent
}

public struct PlannedChange: Identifiable, Equatable {
    public var id: String { rule.key }
    public let rule: TweakRule
    public let current: String?
    public let target: String?
    public let status: ChangeStatus
}

public struct LaunchOptionChange: Equatable {
    public let vdf: URL
    public let before: String?
    public let after: String
    public var willChange: Bool { (before ?? "") != after }
}

public struct OptimizationPlan: Equatable {
    public let profile: OptimizationProfile
    public let framePolicy: FramePolicy
    public let configURL: URL
    public let changes: [PlannedChange]
    public let launchOptions: [LaunchOptionChange]

    public var effectiveChanges: [PlannedChange] { changes.filter { $0.status == .willChange } }
    public var maxImpact: VisualImpact { effectiveChanges.map(\.rule.impact).max() ?? .unchanged }
}

public struct ApplyReport: Equatable {
    public var changedKeys: [String] = []
    public var launchOptionsWritten = 0
    public var warnings: [String] = []
    public var backupID: String?
}

public struct OptimizationStatus: Equatable {
    public var appliedProfile: OptimizationProfile?
    public var appliedAt: Date?
    /// 当前 config.cfg 中已符合方案的规则数 / 规则总数（排除不存在的变量）
    public var compliant = 0
    public var applicable = 0
    /// 被游戏或用户改回去的项（例如在游戏设置里重新调高了画质）
    public var drifted: [String] = []
    public var configRenderer: String?
    public var launchRDevice: String?
    public var lastRenderer: Renderer = .unknown

    public var vulkanForced: Bool { launchRDevice == "vk" }
}

/// 一键优化 / 还原的核心流程。
public final class Optimizer {
    public let paths: GamePaths
    public let backups: BackupManager
    public var stateURL: URL { paths.toolData.appendingPathComponent("state.json") }
    private let fm = FileManager.default

    public init(paths: GamePaths = GamePaths()) {
        self.paths = paths
        backups = BackupManager(toolData: paths.toolData)
    }

    // MARK: 状态

    public func loadState() -> OptimizerState {
        guard let data = try? Data(contentsOf: stateURL),
              let s = try? BackupManager.decoder.decode(OptimizerState.self, from: data) else { return OptimizerState() }
        return s
    }

    public func saveState(_ s: OptimizerState) throws {
        try fm.createDirectory(at: paths.toolData, withIntermediateDirectories: true)
        try BackupManager.encoder.encode(s).write(to: stateURL, options: .atomic)
    }

    public func loadConfig() throws -> ConfigFile {
        guard fm.fileExists(atPath: paths.globalConfig.path) else {
            throw OptimizerError.userDataNotFound(paths.globalConfig.path)
        }
        return try ConfigFile(contentsOf: paths.globalConfig)
    }

    // MARK: 计划（优化前后对比）

    public func plan(profile: OptimizationProfile, framePolicy: FramePolicy) throws -> OptimizationPlan {
        let cfg = try loadConfig()
        let changes = profile.rules(framePolicy: framePolicy).map { rule -> PlannedChange in
            let current = cfg.value(for: rule.key)
            if current == nil && !rule.addIfMissing {
                return PlannedChange(rule: rule, current: nil, target: nil, status: .notPresent)
            }
            if let target = rule.operation.target(current: current) {
                return PlannedChange(rule: rule, current: current, target: target, status: .willChange)
            }
            return PlannedChange(rule: rule, current: current, target: current, status: .alreadyOptimal)
        }
        var launch: [LaunchOptionChange] = []
        for vdf in paths.steamLocalConfigs() {
            guard let text = try? String(contentsOf: vdf, encoding: .utf8),
                  let root = try? VDF.parse(text) else { continue }
            let before = SteamLaunchOptions.read(root)
            launch.append(LaunchOptionChange(vdf: vdf, before: before, after: SteamLaunchOptions.forcingVulkan(before)))
        }
        return OptimizationPlan(profile: profile, framePolicy: framePolicy, configURL: paths.globalConfig,
                                changes: changes, launchOptions: launch)
    }

    // MARK: 应用

    /// 执行优化。调用前必须确认游戏未运行；Steam 运行时只修改 config.cfg 并给出警告。
    public func apply(_ plan: OptimizationPlan, gameRunning: Bool, steamRunning: Bool) throws -> ApplyReport {
        if gameRunning { throw OptimizerError.gameRunning }
        var report = ApplyReport()
        var state = loadState()

        let launchTargets = steamRunning ? [] : plan.launchOptions.filter(\.willChange)
        if steamRunning, plan.launchOptions.contains(where: \.willChange) {
            report.warnings.append("Steam 正在运行，未写入启动选项 -rdevice vk。请退出 Steam 后再点一次“一键优化”，或使用“以 Vulkan 启动游戏”按钮。")
        }
        if plan.launchOptions.isEmpty {
            report.warnings.append("未找到 Steam 用户配置，无法写入启动选项。已在 config.cfg 中设置 r_device。")
        }

        // 1. 备份
        let manifest = try backups.createBackup(
            files: [plan.configURL] + launchTargets.map(\.vdf),
            launchOptions: launchTargets.map { ($0.vdf, $0.before) },
            profile: plan.profile.rawValue,
            note: "应用「\(plan.profile.name)」前的自动备份")
        report.backupID = manifest.id

        // 2. config.cfg（以磁盘上的最新内容为准重新计算，避免计划过期）
        var cfg = try ConfigFile(contentsOf: plan.configURL)
        var originals = state.originalConfigValues[plan.configURL.path] ?? [:]
        for rule in plan.profile.rules(framePolicy: plan.framePolicy) {
            let current = cfg.value(for: rule.key)
            if current == nil && !rule.addIfMissing { continue }
            guard let target = rule.operation.target(current: current) else { continue }
            if originals[rule.key] == nil { originals[rule.key] = OriginalValue(current) }
            cfg.set(rule.key, to: target)
            report.changedKeys.append(rule.key)
        }
        // 如果此前用更激进的方案改过、而当前方案不再包含该项，则恢复原值
        let currentKeys = Set(plan.profile.rules(framePolicy: plan.framePolicy).map(\.key))
        for (key, orig) in originals where !currentKeys.contains(key) {
            if let v = orig.value { cfg.set(key, to: v) } else { cfg.remove(key) }
            originals[key] = nil
            report.changedKeys.append(key)
        }
        try cfg.write(to: plan.configURL)
        state.originalConfigValues[plan.configURL.path] = originals.isEmpty ? nil : originals

        // 3. Steam 启动选项
        for change in launchTargets {
            let text = try String(contentsOf: change.vdf, encoding: .utf8)
            var root = try VDF.parse(text)
            let before = SteamLaunchOptions.read(root)
            if state.originalLaunchOptions[change.vdf.path] == nil {
                state.originalLaunchOptions[change.vdf.path] = OriginalValue(before)
            }
            SteamLaunchOptions.write(SteamLaunchOptions.forcingVulkan(before), into: &root)
            try Data(VDF.serialize(root).utf8).write(to: change.vdf, options: .atomic)
            report.launchOptionsWritten += 1
        }

        state.appliedProfile = plan.profile
        state.framePolicy = plan.framePolicy
        state.appliedAt = Date()
        state.lastBackupID = manifest.id
        try saveState(state)
        return report
    }

    // MARK: 还原

    /// 一键还原：把本工具改过的每个变量/启动选项恢复为第一次修改前的值。
    /// 其余设置（例如你之后在游戏里改的分辨率）保持不变。
    public func restoreOriginal(gameRunning: Bool, steamRunning: Bool) throws -> [String] {
        if gameRunning { throw OptimizerError.gameRunning }
        var state = loadState()
        guard state.hasModifications else { throw OptimizerError.noBackup }
        if steamRunning && !state.originalLaunchOptions.isEmpty { throw OptimizerError.steamRunning }

        // 还原前再备份一次当前状态，防止误操作
        let cfgPaths = state.originalConfigValues.keys.map { URL(fileURLWithPath: $0) }
        let vdfPaths = state.originalLaunchOptions.keys.map { URL(fileURLWithPath: $0) }
        try backups.createBackup(files: cfgPaths + vdfPaths, launchOptions: [], profile: "restore",
                                 note: "一键还原前的自动备份")

        var restored: [String] = []
        for (path, values) in state.originalConfigValues {
            let url = URL(fileURLWithPath: path)
            guard fm.fileExists(atPath: path) else { continue }
            var cfg = try ConfigFile(contentsOf: url)
            for (key, orig) in values {
                if let v = orig.value { cfg.set(key, to: v) } else { cfg.remove(key) }
                restored.append(key)
            }
            try cfg.write(to: url)
        }
        for (path, orig) in state.originalLaunchOptions {
            let url = URL(fileURLWithPath: path)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            var root = try VDF.parse(text)
            SteamLaunchOptions.write(orig.value, into: &root)
            try Data(VDF.serialize(root).utf8).write(to: url, options: .atomic)
            restored.append("Steam 启动选项")
        }
        state.originalConfigValues = [:]
        state.originalLaunchOptions = [:]
        state.appliedProfile = nil
        state.appliedAt = nil
        try saveState(state)
        return restored.sorted()
    }

    /// 从某个完整文件备份恢复（高级）。会整体覆盖 config.cfg。
    public func restoreBackup(_ manifest: BackupManifest, gameRunning: Bool, steamRunning: Bool) throws {
        if gameRunning { throw OptimizerError.gameRunning }
        let touchesSteam = manifest.files.contains { $0.originalPath.hasSuffix("localconfig.vdf") }
        if steamRunning && touchesSteam { throw OptimizerError.steamRunning }
        try backups.restoreFiles(manifest)
        var state = loadState()
        // 整体恢复后，之前记录的原值已失效
        state.originalConfigValues = [:]
        state.originalLaunchOptions = [:]
        state.appliedProfile = nil
        state.appliedAt = nil
        try saveState(state)
    }

    // MARK: 状态检测

    public func status(gameInfo: GameInfo) -> OptimizationStatus {
        let state = loadState()
        var st = OptimizationStatus()
        st.appliedProfile = state.appliedProfile
        st.appliedAt = state.appliedAt
        st.lastRenderer = gameInfo.lastRenderer
        if let cfg = try? loadConfig() {
            st.configRenderer = cfg.value(for: "r_device")
            if let profile = state.appliedProfile {
                for rule in profile.rules(framePolicy: state.framePolicy ?? .vsync) {
                    let cur = cfg.value(for: rule.key)
                    if cur == nil && !rule.addIfMissing { continue }
                    st.applicable += 1
                    if rule.operation.target(current: cur) == nil { st.compliant += 1 } else { st.drifted.append(rule.key) }
                }
            }
        }
        for vdf in paths.steamLocalConfigs() {
            if let text = try? String(contentsOf: vdf, encoding: .utf8), let root = try? VDF.parse(text),
               let d = SteamLaunchOptions.rdevice(in: SteamLaunchOptions.read(root)) {
                st.launchRDevice = d
                if d == "vk" { break }
            }
        }
        return st
    }
}
