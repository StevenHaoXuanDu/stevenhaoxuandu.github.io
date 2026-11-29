#if os(macOS)
import ETS2Core
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case optimize, compatibility, mods, thermal, backups, guide
    var id: String { rawValue }
    var title: String {
        switch self {
        case .optimize: return "一键优化"
        case .compatibility: return "兼容性检测"
        case .mods: return "模组冲突"
        case .thermal: return "散热保护"
        case .backups: return "备份与还原"
        case .guide: return "说明与风险"
        }
    }
    var icon: String {
        switch self {
        case .optimize: return "bolt.car"
        case .compatibility: return "checkmark.seal"
        case .mods: return "puzzlepiece.extension"
        case .thermal: return "thermometer.medium"
        case .backups: return "clock.arrow.circlepath"
        case .guide: return "exclamationmark.shield"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var page: Page? = .optimize

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { p in
                Label(p.title, systemImage: p.icon).tag(p)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                RunningBanner()
                switch page ?? .optimize {
                case .optimize: OptimizeView()
                case .compatibility: CompatibilityView()
                case .mods: ModsView()
                case .thermal: ThermalView()
                case .backups: BackupsView()
                case .guide: GuideView()
                }
            }
            .navigationTitle(page?.title ?? "")
            .toolbar {
                ToolbarItem {
                    Button { model.refresh() } label: { Label("重新检测", systemImage: "arrow.clockwise") }
                }
            }
        }
        .alert(item: $model.alert) { info in
            if info.offerQuitSteam {
                return Alert(title: Text(info.title), message: Text(info.message),
                             primaryButton: .default(Text("退出 Steam")) { model.quitSteam() },
                             secondaryButton: .cancel(Text("稍后")))
            }
            return Alert(title: Text(info.title), message: Text(info.message), dismissButton: .default(Text("好")))
        }
    }
}

/// 游戏 / Steam 运行中的提示条。
struct RunningBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if model.isGameRunning {
                banner("游戏正在运行：游戏退出时会重写 config.cfg，请退出游戏后再优化或还原。", color: .red, action: nil)
            } else if model.isSteamRunning {
                banner("Steam 正在运行：可以修改 config.cfg，但写入 Vulkan 启动选项需要先退出 Steam。", color: .orange,
                       action: ("退出 Steam", { model.quitSteam() }))
            }
        }
    }

    func banner(_ text: String, color: Color, action: (String, () -> Void)?) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(color)
            Text(text).font(.callout)
            Spacer()
            if let action { Button(action.0, action: action.1) }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(color.opacity(0.12))
    }
}

// MARK: - 一键优化

struct OptimizeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var thermal: ThermalMonitor
    @State private var confirmImpact = false
    @State private var confirmRestore = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    statusCards
                    if let err = model.loadError {
                        Label(err, systemImage: "xmark.octagon").foregroundStyle(.red)
                    }
                    profileSection
                    comparisonSection
                    suggestionSection
                }
                .padding(20)
            }
            Divider()
            actionBar
        }
        .confirmationDialog("此方案会改变画面", isPresented: $confirmImpact, titleVisibility: .visible) {
            Button("仍然应用") { model.applyOptimization() }
            Button("改用「画质等效」") { model.profile = .equivalent; model.applyOptimization() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("「\(model.profile.name)」包含\(model.plan?.maxImpact.label ?? "")画质影响的修改。若你希望与原版画质完全一致，请选择「画质等效」。")
        }
        .confirmationDialog("还原所有优化？", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("还原", role: .destructive) { model.restoreOriginal() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("本工具修改过的每一项（包括 Steam 启动选项）都会恢复为第一次优化前的值。你在游戏中做的其他设置不受影响。")
        }
    }

    // 状态卡片
    var statusCards: some View {
        HStack(spacing: 12) {
            StatusCard(title: "游戏版本", value: model.gameInfo.displayVersion,
                       detail: model.appURL == nil ? "未找到游戏" : model.gameInfo.arch.description,
                       color: model.appURL == nil ? .red : .secondary)
            StatusCard(title: "渲染器",
                       value: model.status.vulkanForced ? "Vulkan 已强制" : "未强制 Vulkan",
                       detail: "上次运行：\(model.gameInfo.lastRenderer.rawValue)",
                       color: model.status.vulkanForced ? .green : .orange)
            StatusCard(title: "当前优化状态",
                       value: model.status.appliedProfile?.name ?? "未优化",
                       detail: model.status.appliedProfile == nil ? "原版配置"
                           : "生效 \(model.status.compliant)/\(model.status.applicable) 项",
                       color: model.status.appliedProfile == nil ? .secondary
                           : (model.status.drifted.isEmpty ? .green : .orange))
            StatusCard(title: "热状态", value: thermal.state.label,
                       detail: model.isFanless == true ? "无风扇机型" : model.modelIdentifier,
                       color: thermal.state.level >= 2 ? .red : (thermal.state.level == 1 ? .orange : .green))
        }
    }

    var profileSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Picker("优化方案", selection: $model.profile) {
                    ForEach(OptimizationProfile.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(model.profile.summary).font(.callout).foregroundStyle(.secondary)
                Picker("帧率策略", selection: $model.framePolicy) {
                    ForEach(FramePolicy.allCases) { Text($0.label).tag($0) }
                }
                .disabled(model.profile == .thermal)
                if model.profile == .thermal {
                    Text("散热方案固定使用垂直同步。").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(6)
        } label: { Text("选择方案").font(.headline) }
    }

    var comparisonSection: some View {
        GroupBox {
            if let plan = model.plan {
                VStack(alignment: .leading, spacing: 8) {
                    Table(plan.changes) {
                        TableColumn("项目") { c in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(c.rule.title)
                                    if c.rule.experimental { Text("实验").font(.caption2).padding(.horizontal, 4).background(Color.yellow.opacity(0.3), in: Capsule()) }
                                }
                                Text(c.rule.key).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            .help(c.rule.detail)
                        }
                        .width(min: 220, ideal: 280)
                        TableColumn("优化前") { c in Text(c.current ?? "（无）").monospaced() }
                            .width(min: 70, ideal: 90)
                        TableColumn("优化后") { c in
                            switch c.status {
                            case .willChange: Text(c.target ?? "").monospaced().foregroundStyle(.blue).bold()
                            case .alreadyOptimal: Text("已是最佳").foregroundStyle(.green)
                            case .notPresent: Text("此版本无该项").foregroundStyle(.secondary)
                            }
                        }
                        .width(min: 90, ideal: 110)
                        TableColumn("画质影响") { c in ImpactBadge(impact: c.status == .willChange ? c.rule.impact : .unchanged) }
                            .width(min: 70, ideal: 80)
                        TableColumn("说明") { c in Text(c.rule.detail).font(.caption).lineLimit(2) }
                    }
                    .frame(minHeight: 260, idealHeight: 340)

                    ForEach(plan.launchOptions, id: \.vdf) { lo in
                        HStack(alignment: .top) {
                            Image(systemName: lo.willChange ? "arrow.right.circle" : "checkmark.circle").foregroundStyle(lo.willChange ? .blue : .green)
                            VStack(alignment: .leading) {
                                Text("Steam 启动选项（账号 \(lo.vdf.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent)）")
                                Text("\(lo.before?.isEmpty == false ? lo.before! : "（空）")  →  \(lo.after)")
                                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if plan.launchOptions.isEmpty {
                        Label("未找到 Steam 账号配置，无法写入启动选项。可使用“以 Vulkan 启动”按钮。", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("将修改 \(plan.effectiveChanges.count) 项 · 最大画质影响：\(plan.maxImpact.label)")
                        .font(.callout).bold()
                }
                .padding(6)
            } else {
                Text("尚未读取到 config.cfg。请先启动一次游戏并正常退出。").foregroundStyle(.secondary).padding()
            }
        } label: { Text("优化前后对比").font(.headline) }
    }

    var suggestionSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(model.suggestions) { s in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: s.level == .ok ? "checkmark.circle.fill" : (s.level == .important ? "exclamationmark.circle.fill" : "lightbulb.fill"))
                            .foregroundStyle(s.level == .ok ? .green : (s.level == .important ? .orange : .yellow))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title).bold()
                            Text(s.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if model.suggestions.isEmpty { Text("暂无建议。").foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        } label: { Text("优化建议").font(.headline) }
    }

    var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                if (model.plan?.maxImpact ?? VisualImpact.unchanged) > VisualImpact.unchanged { confirmImpact = true } else { model.applyOptimization() }
            } label: {
                Label("一键优化游戏本体", systemImage: "bolt.fill").frame(minWidth: 180)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.plan == nil || model.isGameRunning || model.busy)

            Button { confirmRestore = true } label: { Label("还原", systemImage: "arrow.uturn.backward") }
                .controlSize(.large)
                .disabled(model.status.appliedProfile == nil && !model.optimizer.loadState().hasModifications)

            Button { model.openGameFolder() } label: { Label("打开游戏文件夹", systemImage: "folder") }
                .controlSize(.large)

            Spacer()

            Button { model.launchWithVulkan() } label: { Label("以 Vulkan 启动游戏", systemImage: "play.fill") }
                .controlSize(.large)
                .help("通过 steam://run/227300//-rdevice vk/ 启动，即使启动选项未写入也能使用 Vulkan")
        }
        .padding(14)
    }
}

struct StatusCard: View {
    let title: String
    let value: String
    let detail: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3).bold().lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.caption).foregroundStyle(color).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ImpactBadge: View {
    let impact: VisualImpact
    var body: some View {
        let color: Color = impact == .unchanged ? .green : (impact == .minor ? .orange : .red)
        Text(impact.label)
            .font(.caption)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }
}
#endif
