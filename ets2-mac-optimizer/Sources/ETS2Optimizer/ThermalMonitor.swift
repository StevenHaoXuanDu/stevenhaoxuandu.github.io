#if os(macOS)
import AppKit
import Foundation

/// 监控系统热压力与游戏/Steam 运行状态。
///
/// macOS 不向普通应用开放 CPU/GPU 温度或频率的公开 API，
/// 但 `ProcessInfo.thermalState` 反映了系统是否因过热开始限制性能（降频）：
/// nominal（正常） → fair（轻微） → serious（明显降频） → critical（严重降频）。
@MainActor
final class ThermalMonitor: ObservableObject {
    static let steamBundleID = "com.valvesoftware.steam"

    struct Sample: Identifiable {
        let id = UUID()
        let date: Date
        let state: ProcessInfo.ThermalState
        let gameRunning: Bool
    }

    @Published private(set) var state: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    @Published private(set) var samples: [Sample] = []
    @Published private(set) var sessionPeak: ProcessInfo.ThermalState = .nominal
    @Published private(set) var gameRunning = false
    @Published private(set) var steamRunning = false
    /// 正在运行的游戏进程 ID
    private(set) var gamePID: pid_t?

    var gameAppURL: URL?
    var autoProtect = false
    var onGameSessionEnded: (@MainActor (Bool) -> Void)?
    var onRunningStateChanged: (@MainActor (Bool, Bool) -> Void)?

    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?

    init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.sample() }
        })
        let wnc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in self.refreshRunningState() }
            })
        }
        // 每 30 秒采样一次，生成热状态时间线
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.sample() }
        }
        sample()
    }

    func isGame(_ app: NSRunningApplication) -> Bool {
        if let gameAppURL, let b = app.bundleURL, b.standardizedFileURL == gameAppURL.standardizedFileURL { return true }
        if let name = app.localizedName, name.localizedCaseInsensitiveContains("Euro Truck Simulator") { return true }
        if let exe = app.executableURL?.lastPathComponent.lowercased(), exe.hasPrefix("eurotrucks2") { return true }
        return false
    }

    func refreshRunningState() {
        let apps = NSWorkspace.shared.runningApplications
        let gameApp = apps.first(where: isGame)
        let game = gameApp != nil
        gamePID = gameApp?.processIdentifier
        let steam = apps.contains { $0.bundleIdentifier == Self.steamBundleID }
        let wasRunning = gameRunning
        gameRunning = game
        steamRunning = steam
        onRunningStateChanged?(game, steam)

        if game && !wasRunning {
            sessionPeak = ProcessInfo.processInfo.thermalState
        } else if !game && wasRunning {
            let pressure = sessionPeak.rawValue >= ProcessInfo.ThermalState.serious.rawValue
            onGameSessionEnded?(pressure)
        }
    }

    private func sample() {
        let s = ProcessInfo.processInfo.thermalState
        state = s
        if gameRunning, s.rawValue > sessionPeak.rawValue { sessionPeak = s }
        samples.append(Sample(date: Date(), state: s, gameRunning: gameRunning))
        if samples.count > 240 { samples.removeFirst(samples.count - 240) } // 约 2 小时
    }
}

extension ProcessInfo.ThermalState {
    var label: String {
        switch self {
        case .nominal: return "正常"
        case .fair: return "轻微升温"
        case .serious: return "过热 · 已降频"
        case .critical: return "严重过热 · 大幅降频"
        @unknown default: return "未知"
        }
    }

    var level: Int { rawValue }
}
#endif
