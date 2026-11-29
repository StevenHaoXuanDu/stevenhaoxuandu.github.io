#if os(macOS)
import AppKit
import CoreGraphics
import Darwin
import ETS2Core

/// 采集用户应用的内存 / CPU 占用（应用及其包内的所有辅助进程合计，例如浏览器的渲染进程）。
enum ResourceMonitor {
    struct RawUsage {
        var footprint: UInt64
        var cpuTime: UInt64 // mach 绝对时间单位
    }

    static func usage(pid: pid_t) -> RawUsage? {
        var info = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, Int32(RUSAGE_INFO_V4), $0)
            }
        }
        guard ok == 0 else { return nil }
        return RawUsage(footprint: info.ri_phys_footprint, cpuTime: info.ri_user_time + info.ri_system_time)
    }

    static func path(pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        return n > 0 ? String(cString: buf) : nil
    }

    static func allPIDs() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(0, n))))
    }

    /// 每个前台应用（Dock 中可见的）→ 其包内全部进程的 pid
    static func appProcessGroups() -> [(NSRunningApplication, [pid_t])] {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
        let bundles = apps.compactMap { app -> (NSRunningApplication, String)? in
            guard let p = app.bundleURL?.path else { return nil }
            return (app, p.hasSuffix("/") ? p : p + "/")
        }
        var groups: [pid_t: [pid_t]] = [:]
        for pid in allPIDs() where pid > 0 {
            guard let path = path(pid: pid) else { continue }
            if let owner = bundles.first(where: { path.hasPrefix($0.1) }) {
                groups[owner.0.processIdentifier, default: []].append(pid)
            }
        }
        return apps.map { ($0, groups[$0.processIdentifier] ?? [$0.processIdentifier]) }
    }

    static func timebase() -> Double {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom)
    }

    /// 采样两次（间隔 interval 秒）计算 CPU 占用。
    static func snapshot(interval: TimeInterval = 1.0) async -> ResourceSnapshot {
        let groups = appProcessGroups()
        func total(_ pids: [pid_t]) -> RawUsage {
            pids.compactMap(usage).reduce(RawUsage(footprint: 0, cpuTime: 0)) {
                RawUsage(footprint: $0.footprint + $1.footprint, cpuTime: $0.cpuTime + $1.cpuTime)
            }
        }
        let first = groups.map { total($0.1) }
        try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        let tb = timebase()
        var samples: [ProcessSample] = []
        for (i, g) in groups.enumerated() {
            let second = total(g.1)
            let deltaNs = Double(second.cpuTime &- first[i].cpuTime) * tb
            let cpu = max(0, deltaNs / (interval * 1_000_000_000) * 100)
            samples.append(ProcessSample(pid: g.0.processIdentifier, name: g.0.localizedName ?? "?",
                                         bundleID: g.0.bundleIdentifier, memoryBytes: second.footprint, cpuPercent: cpu))
        }
        return ResourceSnapshot(totalMemory: ProcessInfo.processInfo.physicalMemory,
                                pressure: MemoryPressure(rawValue: Int(sysctlInt("kern.memorystatus_vm_pressure_level") ?? 0)) ?? .unknown,
                                swapUsedBytes: swapUsed(),
                                processes: samples.sorted { $0.memoryBytes > $1.memoryBytes })
    }

    static func swapUsed() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        return sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 ? usage.xsu_used : 0
    }

    // MARK: 屏幕物理分辨率

    /// 主屏幕面板的物理像素（原生分辨率），而不是“缩放后”的后备缓冲尺寸。
    /// 例如 13 英寸 MacBook Air 默认缩放模式的后备缓冲是 2940×1912，但面板只有 2560×1664 个物理像素。
    static func nativePanelPixels(for screen: NSScreen? = NSScreen.main) -> [Int]? {
        guard let screen,
              let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        let display = CGDirectDisplayID(num.uint32Value)
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(display, opts) as? [CGDisplayMode], !modes.isEmpty else { return nil }
        let nativeFlag: UInt32 = 0x0200_0000 // kDisplayModeNativeFlag
        if let native = modes.first(where: { $0.ioFlags & nativeFlag != 0 }) {
            return [native.pixelWidth, native.pixelHeight]
        }
        // 没有原生标记（部分外接显示器）时无法可靠判断面板像素，不做限制，避免误降分辨率
        return nil
    }
}
#endif
