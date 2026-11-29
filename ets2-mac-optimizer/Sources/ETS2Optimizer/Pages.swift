#if os(macOS)
import ETS2Core
import ImageIO
import SwiftUI

// MARK: - 兼容性检测

struct CompatibilityView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section("游戏") {
                row("游戏程序", model.appURL?.path ?? "未找到", ok: model.appURL != nil)
                row("游戏版本（日志）", model.gameInfo.logVersion ?? "未知（需运行一次游戏）", ok: model.gameInfo.logVersion != nil)
                row("游戏版本（Info.plist）", model.gameInfo.bundleVersion ?? "未知", ok: model.gameInfo.bundleVersion != nil)
                row("可执行文件架构", model.gameInfo.arch.description, ok: model.gameInfo.arch != .x86_64 && model.gameInfo.arch != .unknown)
                HStack {
                    Button("手动选择游戏位置…") { model.chooseGameLocation() }
                    Button("打开游戏文件夹") { model.openGameFolder() }
                    Button("打开用户数据文件夹") { model.openUserDataFolder() }
                }
            }
            Section("Vulkan") {
                row("Steam 启动选项", model.status.launchRDevice.map { "-rdevice \($0)" } ?? "未设置",
                    ok: model.status.vulkanForced)
                row("config.cfg r_device", model.status.configRenderer ?? "未设置", ok: model.status.configRenderer == "vk")
                row("上次实际渲染器（game.log.txt）", model.gameInfo.lastRenderer.rawValue, ok: model.gameInfo.lastRenderer == .vulkan)
                if let d = model.gameInfo.lastLogDate {
                    Text("日志时间：\(d.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                }
                row("游戏包内 MoltenVK", model.gameInfo.bundledMoltenVK?.lastPathComponent ?? "未找到", ok: model.gameInfo.bundledMoltenVK != nil)
                row("Steam Overlay", model.status.overlayDisabled ? "已关闭" : "开启", ok: model.status.overlayDisabled)
            }
            Section("MoltenVK 参数（launchd 会话）") {
                if model.status.expectedEnv.isEmpty {
                    Text("未注入。在“一键优化”页开启“MoltenVK 驱动参数调优”。").foregroundStyle(.secondary)
                }
                ForEach(model.status.expectedEnv.sorted(by: { $0.key < $1.key }), id: \.key) { pair in
                    row(pair.key, "\(model.status.sessionEnv[pair.key] ?? "未设置") / 期望 \(pair.value)", ok: model.status.sessionEnv[pair.key] == pair.value)
                }
            }
            Section("运行中验证（读取游戏进程的真实参数）") {
                if let live = model.live {
                    row("进程", "PID \(live.pid)", ok: true)
                    row("启动参数", live.argv.dropFirst().joined(separator: " "), ok: live.vulkanArgOK)
                    ForEach(live.envApplied.sorted(by: { $0.key < $1.key }), id: \.key) { pair in
                        row(pair.key, pair.value ? "已生效" : "未传入游戏", ok: pair.value)
                    }
                    row("Metal 性能 HUD", live.hudOn ? "开启" : "关闭", ok: true)
                } else {
                    Text("游戏未运行。启动游戏后这里会显示游戏实际收到的启动参数和 MoltenVK 环境变量。").foregroundStyle(.secondary)
                }
            }
            Section("底层运行环境") {
                row("运行架构", model.system.rosetta.title, ok: !model.system.rosetta.isProblem && model.system.rosetta != .intelOnly)
                if !model.system.rosetta.detail.isEmpty {
                    Text(model.system.rosetta.detail).font(.caption).foregroundStyle(.secondary)
                }
                row("Steam 客户端", model.steamArch.description, ok: model.steamArch != .x86_64 || !model.isAppleSilicon)
                if let arch = model.runningArch {
                    row("游戏当前以", arch == .arm64 ? "arm64（原生）运行" : "x86_64（Rosetta）运行", ok: arch == .arm64)
                }
                HStack {
                    Button("原生直启（arm64 + Vulkan + MoltenVK 参数）") { model.launchNativeDirect() }
                        .disabled(model.isGameRunning || model.appURL == nil)
                    if model.system.rosetta.isProblem {
                        Button("取消“使用 Rosetta 打开”…") { model.revealGameForRosetta() }
                    }
                }
                row("能耗模式", powerLabel, ok: model.system.power?.powerMode != 1)
                HStack {
                    if model.system.lowPowerMode {
                        Button("关闭低电量模式") { model.disableLowPowerMode() }
                    }
                    if model.system.power?.supportsHighPower == true {
                        if model.system.power?.powerMode == 2 {
                            Button("恢复自动能耗模式") { model.setHighPowerMode(false) }
                        } else {
                            Button("开启高性能模式") { model.setHighPowerMode(true) }
                        }
                    }
                }
                if let g = model.system.power?.gpuSwitch {
                    row("显卡切换（双显卡 Mac）", g == 1 ? "始终独立显卡" : g == 0 ? "始终集成显卡" : "自动切换", ok: g == 1)
                    Button(g == 1 ? "恢复自动切换" : "始终使用独立显卡") { model.setDiscreteGPU(g != 1) }
                }
                row("强制游戏模式工具", model.gameModeTool ?? "未安装 Xcode（全屏时仍会自动开启游戏模式）", ok: model.gameModeTool != nil)
                if model.gameModeForced { Text("游戏模式已强制开启，游戏退出后会恢复为自动。").font(.caption).foregroundStyle(.green) }
            }
            Section("系统") {
                row("低电量模式", model.system.lowPowerMode ? "开启（会大幅限制性能）" : "关闭", ok: !model.system.lowPowerMode)
                row("电源", model.system.onBattery ? "电池" : "电源适配器", ok: !model.system.onBattery)
                row("macOS 游戏模式", model.gameInfo.gameModeEligible ? "支持（全屏时自动开启）" : "游戏未声明游戏类别（\(model.gameInfo.appCategory ?? "无")）", ok: model.gameInfo.gameModeEligible)
            }
            Section("配置文件") {
                row("config.cfg", model.paths.globalConfig.path, ok: model.config != nil)
                row("变量数量", "\(model.config?.variableNames.count ?? 0)", ok: (model.config?.variableNames.count ?? 0) > 0)
                row("存档数量", "\(model.paths.profileFolders().count)", ok: true)
                row("Steam 账号配置", "\(model.paths.steamLocalConfigs().count) 个", ok: !model.paths.steamLocalConfigs().isEmpty)
            }
            Section("本机") {
                row("型号标识", model.modelIdentifier, ok: true)
                row("芯片", model.chipName, ok: true)
                Picker("是否为无风扇机型", selection: Binding(
                    get: { model.fanlessOverride.map { $0 ? 1 : 0 } ?? -1 },
                    set: { model.fanlessOverride = $0 < 0 ? nil : $0 == 1; model.rebuildSuggestions() })) {
                    Text("自动判断（\(MacModel.isFanless(modelIdentifier: model.modelIdentifier).map { $0 ? "是" : "否" } ?? "未知")）").tag(-1)
                    Text("是（MacBook Air）").tag(1)
                    Text("否（有风扇）").tag(0)
                }
            }
        }
        .formStyle(.grouped)
    }

    var powerLabel: String {
        switch model.system.power?.powerMode {
        case 0: return "自动"
        case 1: return "低能耗"
        case 2: return "高性能"
        default: return model.system.lowPowerMode ? "低电量模式" : "标准（此机型无高性能模式）"
        }
    }

    func row(_ title: String, _ value: String, ok: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? .green : .orange)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).textSelection(.enabled).multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - 模组冲突

struct ModsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let r = model.mods {
            List {
                Section("检测结果") {
                    ForEach(r.issues) { issue in
                        HStack(alignment: .top) {
                            Image(systemName: issue.severity == .conflict ? "xmark.octagon.fill"
                                  : issue.severity == .warning ? "exclamationmark.triangle.fill" : "info.circle.fill")
                                .foregroundStyle(issue.severity == .conflict ? .red : issue.severity == .warning ? .orange : .blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(issue.title).bold()
                                Text(issue.detail).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                if let active = r.activeModNames {
                    Section("存档中已启用的模组（\(active.count)）") {
                        ForEach(active, id: \.self) { Text($0) }
                    }
                } else {
                    Section {
                        Text("存档 profile.sii 已加密，无法读取已启用的模组列表；下表列出所有已安装的模组。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("已安装的模组（\(r.mods.count)）") {
                    ForEach(r.mods) { m in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(m.displayName).bold()
                                if m.isGraphicsMod { Text("画质类").font(.caption2).foregroundStyle(.orange) }
                            }
                            Text("\(m.source) · \(m.format.rawValue)\(m.compatibleVersions.isEmpty ? "" : " · 支持 " + m.compatibleVersions.joined(separator: ", "))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } else {
            ProgressView("正在扫描模组…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - 散热保护

struct ThermalView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var thermal: ThermalMonitor
    @State private var autoProtect = false

    var body: some View {
        Form {
            Section("实时状态") {
                LabeledContent("系统热状态", value: thermal.state.label)
                LabeledContent("游戏运行中", value: thermal.gameRunning ? "是" : "否")
                LabeledContent("本次游戏峰值", value: thermal.gameRunning ? thermal.sessionPeak.label : "—")
                ThermalTimeline(samples: thermal.samples).frame(height: 70)
                Text("macOS 不对普通应用开放温度/频率读数，这里使用系统的热压力等级（ProcessInfo.thermalState）。“过热 · 已降频”表示系统已经开始限制 CPU/GPU 性能。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("自动降频保护") {
                Toggle("游戏中检测到过热时，退出游戏后自动切换到「无风扇散热保护」方案", isOn: $autoProtect)
                    .onChange(of: autoProtect) { model.setAutoThermal($0) }
                Text("""
                为什么不在游戏运行时实时修改？ETS2 只在启动时读取 config.cfg，并在退出时把内存中的设置写回，运行中修改文件会被覆盖且不生效。因此本功能在游戏退出、配置写盘完成后再切换方案，下次启动生效。
                """).font(.caption).foregroundStyle(.secondary)
                Button("立即切换到散热方案") {
                    model.profile = .thermal
                    model.applyOptimization()
                }
                .disabled(model.isGameRunning)
            }
            Section("无风扇 MacBook Air 的建议") {
                Text("""
                • 使用垂直同步或 30/40 FPS 稳定帧率，比 60 FPS 后再被降频到 25 FPS 更流畅
                • 插电游戏；低电量模式会限制 GPU
                • 不要放在软垫/被子上；硬质表面或带散热孔的支架可明显延缓降频
                • 外接显示器时，内部渲染分辨率随显示器提高，更容易过热
                """).font(.callout)
            }
        }
        .formStyle(.grouped)
        .onAppear { autoProtect = model.optimizer.loadState().autoThermalProtection }
    }
}

struct ThermalTimeline: View {
    let samples: [ThermalMonitor.Sample]

    var body: some View {
        GeometryReader { geo in
            let n = max(samples.count, 1)
            let w = geo.size.width / CGFloat(max(n, 60))
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(samples) { s in
                    Rectangle()
                        .fill(color(s.state).opacity(s.gameRunning ? 1 : 0.45))
                        .frame(width: w, height: geo.size.height * CGFloat(s.state.level + 1) / 4)
                }
                Spacer(minLength: 0)
            }
        }
        .overlay(alignment: .topLeading) {
            if samples.isEmpty { Text("暂无数据").font(.caption).foregroundStyle(.secondary) }
        }
    }

    func color(_ s: ProcessInfo.ThermalState) -> Color {
        switch s {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        default: return .red
        }
    }
}

// MARK: - 备份与还原

struct BackupsView: View {
    @EnvironmentObject var model: AppModel
    @State private var pending: BackupManifest?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("每次优化与还原前都会自动备份完整文件。「一键还原」只恢复本工具改过的项；这里的「恢复此备份」会整体覆盖文件。")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("打开备份文件夹") { model.openBackupFolder() }
            }
            .padding()
            List(model.backupList) { b in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(b.created.formatted(date: .abbreviated, time: .standard)).bold()
                            if b.id == model.backupList.last?.id {
                                Text("原始").font(.caption2).padding(.horizontal, 5).background(Color.green.opacity(0.2), in: Capsule())
                            }
                        }
                        Text(b.note).font(.caption)
                        Text(b.files.map { URL(fileURLWithPath: $0.originalPath).lastPathComponent }.joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("恢复此备份") { pending = b }
                }
                .padding(.vertical, 3)
            }
        }
        .confirmationDialog("整体恢复此备份？", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { b in
            Button("恢复", role: .destructive) { model.restoreBackup(b) }
            Button("取消", role: .cancel) {}
        } message: { _ in
            Text("备份之后你在游戏里修改的设置（分辨率、按键等）也会被覆盖。")
        }
    }
}

// MARK: - 说明与风险

struct GuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Group {
                    Text("本工具修改了什么").font(.title3).bold()
                    Text("""
                    1. ~/Library/Application Support/Euro Truck Simulator 2/config.cfg —— 游戏的全局图形与性能变量。
                    2. ~/Library/Application Support/Steam/userdata/<账号>/config/localconfig.vdf —— Steam 中 ETS2 的启动选项（-rdevice vk、-nointro）和游戏内界面（Overlay）开关。
                    3. launchd 用户会话环境变量 + ~/Library/LaunchAgents/io.github.ets2macoptimizer.env.plist —— MoltenVK 驱动参数。这些变量对之后启动的其他 MoltenVK 程序同样生效，而且都不改变画面；还原时会全部移除。
                    本工具不修改游戏 .app 内的任何文件，也不修改 base.scs 等游戏资源，因此 Steam 的“验证游戏文件完整性”不会报错，游戏更新也不会冲掉或被本工具破坏。
                    """)
                    Text("关于“同等画质帧数翻倍”").font(.title3).bold()
                    Text("""
                    同等画质下的提升来自四个地方，叠加后的效果取决于你的机器和场景：
                    1. OpenGL → Vulkan（MoltenVK → Metal）：macOS 的 OpenGL 停在 4.1，在 Apple Silicon 上还要经过一层转换，CPU 开销很大。这是最大的一块，CPU 瓶颈场景（城市、路口、车多）收益最明显。
                    2. 解除垂直同步的 30 帧锁：60Hz 屏幕上，显卡如果只能跑 45 帧，开着垂直同步实际只显示 30 帧。关掉后画面不变，就能显示 45 帧。
                    3. MoltenVK 驱动参数：异步提交让渲染线程不用等 Metal；并行编译着色器减少卡顿。
                    4. 系统层面：关闭 Steam Overlay；避免低电量模式和电池供电；全屏触发 macOS 游戏模式。
                    如果上次运行已经是 Vulkan、而且已经不限帧，剩下的空间就主要靠第 3、4 项，翻倍通常达不到。GPU 已经满载时（高分辨率、4K 外接显示器），只有降低分辨率或效果才能继续提帧，这就不是同等画质了。
                    请用“性能测试”按钮打开 Metal HUD，在同一地点、同一天气、同一时间，分别记录优化前后的帧数。
                    """)
                    Text("为什么不做二进制补丁").font(.title3).bold()
                    Text("""
                    • 游戏可执行文件带有开发商签名，任何字节改动都会使签名失效，macOS 会拒绝启动，必须重新自签名并移除隔离属性；
                    • 每次游戏更新（约每月一次）都会覆盖可执行文件，偏移量随之变化，补丁必然失效甚至导致崩溃；
                    • 引擎中影响性能的逻辑（阴影、植被、交通、LOD）本就由上述配置变量控制，二进制补丁无法在同等画质下“凭空”提速；
                    • 修改 base.scs 等官方资源包会在更新/校验时被还原，并破坏 Steam 成就与创意工坊兼容性。
                    想替换贴图/模型，请使用游戏原生的 mod 机制（放入 mod 文件夹），这是官方支持、可随时停用的方式。
                    """)
                }
                Group {
                    Text("风险提示").font(.title3).bold()
                    Text("""
                    • Vulkan 在 Mac 版 ETS2 上属于社区发现的启动参数，官方未正式文档化。少数版本或机型可能出现黑屏、闪退或画面错误——遇到时点击“还原”即可回到 OpenGL。
                    • 联机（Convoy 护航模式）：只修改本地画质与渲染设置，不影响存档和联机资格；但所有玩家须使用相同游戏版本与模组。
                    • 游戏更新后，SCS 偶尔会重置或改名配置变量：本工具对不存在的变量不会追加（显示“此版本无该项”），重新检测后再次一键优化即可。
                    • 在游戏的“设置”中调整画质会覆盖本工具设置的值，状态页会提示“已被改回”。
                    • 优化与还原时请先退出游戏；写入启动选项时请先退出 Steam，否则会被它们在退出时覆盖。
                    • 所有修改前都有备份，位于 ~/Library/Application Support/ETS2MacOptimizer/backups。
                    """)
                    Text("使用步骤").font(.title3).bold()
                    Text("""
                    1. 至少运行一次游戏并正常退出（生成 config.cfg 与 game.log.txt）。
                    2. 完全退出游戏与 Steam（菜单栏 Steam → 退出 Steam）。
                    3. 在“一键优化”页选择方案（想要原版画质请选「画质等效」），查看对比表后点击「一键优化游戏本体」。
                    4. 打开 Steam 启动游戏，返回本工具点击“重新检测”，确认“上次运行：Vulkan (MoltenVK)”。
                    5. 不满意随时点击「还原」。
                    """)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 760, alignment: .leading)
            .padding(24)
        }
    }
}
#endif

#if os(macOS)
// MARK: - 照片修复

struct PhotosView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section("Vulkan 下 Photo Mode 拍出黑色照片") {
                    Text("""
                    Vulkan 渲染器下，游戏内拍照得到黑图，而系统截图拍到的画面正常，说明画面本身渲染没问题，问题出在游戏自己回读、保存照片的环节。本工具分两种情况处理：
                    • Alpha 为 0：颜色数据其实都在，只是透明度为 0，所以显示成黑色。本工具会自动无损修复，原图先备份。
                    • 全黑：照片里本来就没有画面数据，无法从文件恢复。请改用 Vulkan 抓拍：在 Photo Mode 里构好图、隐藏界面后按 ⌃⌥P，本工具会用系统截图按窗口原生分辨率保存画面，不经过游戏的 Vulkan 回读。
                    """)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Toggle("游戏运行时自动检测新照片，并自动修复 Alpha 为 0 的照片", isOn: $model.photoAutoRepair)
                    Toggle("启用 Vulkan 抓拍快捷键 ⌃⌥P（Control + Option + P）", isOn: $model.hotKeyEnabled)
                    HStack {
                        Image(systemName: model.hotKeyActive ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(model.hotKeyActive ? .green : .red)
                        Text(model.hotKeyActive ? "快捷键已注册" : "快捷键未注册（可能被其他应用占用）")
                        Spacer()
                        Image(systemName: PhotoFixer.hasCapturePermission ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(PhotoFixer.hasCapturePermission ? .green : .orange)
                        Text(PhotoFixer.hasCapturePermission ? "已有屏幕录制权限" : "需要屏幕录制权限")
                        if !PhotoFixer.hasCapturePermission {
                            Button("授权") { PhotoFixer.requestCapturePermission() }
                        }
                    }
                    HStack {
                        Button("立即抓拍游戏画面") { model.captureGameWindow() }.disabled(!model.isGameRunning)
                        Button("打开截图文件夹") { model.openScreenshotFolder() }
                        Button("重新扫描照片") { model.loadPhotos() }
                        Spacer()
                        let n = model.photos.filter { $0.verdict == .transparent }.count
                        Button("一键修复 \(n) 张") { model.repairAll() }.disabled(n == 0)
                            .buttonStyle(.borderedProminent)
                    }
                    if let last = model.lastCapture {
                        Text("最近抓拍：\(last.lastPathComponent)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .frame(maxHeight: 360)

            List(model.photos) { r in
                HStack(spacing: 12) {
                    PhotoThumb(url: r.url).frame(width: 96, height: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.url.lastPathComponent).lineLimit(1)
                        Text("\(r.modified.formatted(date: .abbreviated, time: .shortened)) · \(r.stats.map { "\($0.width)×\($0.height)" } ?? "")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(r.repaired ? "已修复" : r.verdict.rawValue)
                        .font(.caption)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(color(r).opacity(0.18), in: Capsule())
                        .foregroundStyle(color(r))
                    if r.verdict == .transparent && !r.repaired {
                        Button("修复") { model.repair(r) }
                    }
                    Button { NSWorkspace.shared.activateFileViewerSelecting([r.url]) } label: { Image(systemName: "folder") }
                        .buttonStyle(.borderless)
                }
            }
        }
    }

    func color(_ r: PhotoRecord) -> Color {
        if r.repaired { return .blue }
        switch r.verdict {
        case .ok: return .green
        case .transparent: return .orange
        case .black: return .red
        case .unreadable: return .secondary
        }
    }
}

/// 缩略图：忽略 Alpha 显示，Alpha 为 0 的照片也能看到实际内容。
struct PhotoThumb: View {
    let url: URL
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            Color.black
            if let image { Image(nsImage: image).resizable().scaledToFill() }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .task(id: url) {
            let u = url
            let cg = await Task.detached(priority: .utility) { PhotoFixer.opaqueThumbnail(u) }.value
            image = cg.map { NSImage(cgImage: $0, size: .zero) }
        }
    }
}
#endif

#if os(macOS)
// MARK: - 释放资源

struct ResourcesView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected: Set<Int32> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let snap = model.resources {
                let candidates = ResourceAdvisor.candidates(snap)
                Form {
                    Section("系统资源") {
                        LabeledContent("物理内存", value: ResourceAdvisor.format(bytes: snap.totalMemory))
                        LabeledContent("内存压力", value: snap.pressure.label)
                        LabeledContent("交换区已用", value: ResourceAdvisor.format(bytes: snap.swapUsedBytes))
                        if let px = model.displayPixels {
                            LabeledContent("屏幕物理像素", value: "\(px[0])×\(px[1])")
                        }
                        if let hz = model.displayMaxRefresh {
                            LabeledContent("屏幕最高刷新率", value: "\(hz) Hz")
                        }
                        Text("ETS2 在城市和高速路口会持续加载贴图与模型。内存不够时，系统会压缩内存或换页到 SSD，表现为周期性卡顿。游戏前退出占用大的应用，是不改画质就能见效的办法。")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Section("建议退出（\(candidates.count) 个，可释放约 \(ResourceAdvisor.format(bytes: ResourceAdvisor.reclaimable(candidates)))）") {
                        if candidates.isEmpty {
                            Text("没有明显占用资源的后台应用。").foregroundStyle(.secondary)
                        }
                        ForEach(candidates) { p in
                            Toggle(isOn: Binding(get: { selected.contains(p.pid) },
                                                 set: { if $0 { selected.insert(p.pid) } else { selected.remove(p.pid) } })) {
                                HStack {
                                    Text(p.name)
                                    Spacer()
                                    Text("\(ResourceAdvisor.format(bytes: p.memoryBytes)) · CPU \(Int(p.cpuPercent))%")
                                        .monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                        }
                        HStack {
                            Button("全选") { selected = Set(candidates.map(\.pid)) }.disabled(candidates.isEmpty)
                            Button("重新检测") { model.refreshResources() }
                            Spacer()
                            Button("退出所选 \(selected.count) 个应用") {
                                model.quitApps(selected)
                                selected = []
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(selected.isEmpty)
                        }
                        Text("会正常请求应用退出，有未保存的文档时应用会先询问你。Steam、游戏本身和系统组件不在列表中。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Section("全部前台应用") {
                        ForEach(snap.processes.prefix(25)) { p in
                            HStack {
                                Text(p.name)
                                Spacer()
                                Text("\(ResourceAdvisor.format(bytes: p.memoryBytes)) · CPU \(Int(p.cpuPercent))%")
                                    .monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .formStyle(.grouped)
                .onAppear { selected = Set(candidates.map(\.pid)) }
            } else {
                ProgressView("正在统计应用资源占用…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { if model.resources == nil && !model.resourcesLoading { model.refreshResources() } }
    }
}
#endif

#if os(macOS)
// MARK: - 引擎底层

struct EngineView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section("MoltenVK（Vulkan → Metal 转换层）") {
                LabeledContent("游戏包内位置", value: model.moltenVKBinary?.path ?? "未找到（此版本可能没有 Vulkan 渲染器）")
                LabeledContent("游戏自带版本", value: model.mvkSwap?.originalVersion ?? model.bundledMVKVersion ?? "未知")
                if let rec = model.mvkSwap {
                    LabeledContent("当前已替换为", value: "\(rec.installedVersion ?? "未知")（\(rec.installedAt.formatted(date: .abbreviated, time: .shortened))）")
                }
                if let sign = model.codeSign {
                    LabeledContent("强化运行时", value: sign.hardenedRuntime ? "开启" : "关闭")
                    LabeledContent("库验证", value: sign.hardenedRuntime ? (sign.libraryValidationDisabled ? "已关闭（可以替换）" : "开启（不能替换）") : "不适用（可以替换）")
                }
                Text("""
                游戏通过自带的 MoltenVK 把 Vulkan 调用翻译成 Metal。MoltenVK 每个版本都在降低 CPU 开销、修复渲染问题，游戏自带的往往不是最新版。这里可以换成 Khronos 官方发布的新版：
                1. 打开官方发布页，下载最新的 MoltenVK-macos.tar 并解压；
                2. 点“选择新版并替换”，选中解压出的 MoltenVK/dynamic/dylib/macOS/libMoltenVK.dylib；
                3. 本工具会检查架构、版本和代码签名限制，原版先备份，然后替换并做 ad-hoc 签名。
                """)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("一键升级到官方最新版") { model.autoUpgradeMoltenVK() }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.moltenVKBinary == nil || model.isGameRunning || model.busy || model.codeSign?.allowsReplacingLibraries == false)
                    Button("打开官方发布页") { model.openMoltenVKReleases() }
                    Button("手动选择…") { model.chooseMoltenVKUpgrade() }
                        .disabled(model.moltenVKBinary == nil || model.isGameRunning || model.codeSign?.allowsReplacingLibraries == false)
                    if model.mvkSwap != nil {
                        Button("换回原版") { model.restoreMoltenVK() }.disabled(model.isGameRunning)
                    }
                }
                Text("风险：这是修改游戏本体文件。游戏更新或 Steam“验证文件完整性”会换回原版，本工具会自动识别。若出现黑屏、闪退或画面错误，请立即换回。若提示没有权限，请在“系统设置 → 隐私与安全性 → App 管理”中允许本工具。")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }

            Section("崩溃分析（~/Library/Logs/DiagnosticReports）") {
                if let c = model.lastCrash {
                    Text(c.title).bold()
                    LabeledContent("崩溃报告", value: c.report.file?.lastPathComponent ?? "")
                    LabeledContent("游戏版本", value: c.report.appVersion ?? "未知")
                    LabeledContent("崩溃线程", value: c.report.crashedQueue ?? "未知")
                    LabeledContent("运行方式", value: c.report.translated ? "Rosetta 转译（Intel 代码）" : "原生")
                    Text(c.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        if !c.actions.isEmpty {
                            Button("一键修复（\(c.actions.map(\.label).joined(separator: "、"))）") { model.applyCrashFix(c) }
                                .buttonStyle(.borderedProminent)
                        }
                        Button("打开崩溃报告文件夹") { model.openCrashReportsFolder() }
                    }
                } else {
                    Text("没有发现游戏崩溃报告。").foregroundStyle(.secondary)
                }
                Button("重新检查") { model.checkCrashes(announce: false) }
            }

            Section("游戏日志诊断（game.log.txt）") {
                if let d = model.logDiagnosis {
                    LabeledContent("日志大小", value: ResourceAdvisor.format(bytes: d.sizeBytes))
                    LabeledContent("错误 / 警告", value: "\(d.errors) / \(d.warnings)")
                    if !d.mods.isEmpty {
                        Text("报错最多的模组").font(.subheadline).bold()
                        ForEach(d.mods) { e in
                            LabeledContent(e.message, value: "\(e.count) 次")
                        }
                    }
                    if !d.top.isEmpty {
                        Text("出现最多的错误").font(.subheadline).bold()
                        ForEach(d.top) { e in
                            HStack(alignment: .top) {
                                Text("\(e.count)×").monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                                Text(e.message).font(.caption.monospaced()).textSelection(.enabled)
                            }
                        }
                    }
                    Text(d.noisy ? "日志刷屏严重：请停用上面列出的模组，或更新到兼容当前游戏版本的版本。" : "日志正常，没有明显刷屏。")
                        .font(.caption).foregroundStyle(d.noisy ? .orange : .green)
                    HStack {
                        Button("停用报错的本地模组") { model.disableNoisyMods() }
                            .disabled(d.mods.isEmpty || model.isGameRunning)
                        if !model.modToggler.disabled().isEmpty {
                            Button("恢复已停用的 \(model.modToggler.disabled().count) 个模组") { model.restoreDisabledMods() }
                        }
                    }
                } else {
                    Text("没有找到日志，请先运行一次游戏。").foregroundStyle(.secondary)
                }
                Button("打开用户数据文件夹") { model.openUserDataFolder() }
            }

            Section("安装位置与磁盘") {
                LabeledContent("游戏所在磁盘", value: model.installOnExternal ? "外置 / 网络磁盘（建议移到内置 SSD）" : "内置磁盘")
                if let free = model.freeDiskBytes {
                    LabeledContent("系统盘可用空间", value: ResourceAdvisor.format(bytes: UInt64(max(0, free))))
                }
            }
        }
        .formStyle(.grouped)
    }
}
#endif
