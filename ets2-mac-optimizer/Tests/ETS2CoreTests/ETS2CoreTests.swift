import XCTest
@testable import ETS2Core

final class ConfigFileTests: XCTestCase {
    let sample = """
    # prism3d variable config data

    uset g_traffic "3"
    uset r_scale_x "1.5"
    uset r_scale_y "1.5"
    uset r_vsync "0"
    uset g_online_loading_screens "-1"
    uset r_mode "2560x1600x32x60"

    """

    func testParseAndRoundTrip() {
        let cfg = ConfigFile(text: sample)
        XCTAssertEqual(cfg.value(for: "g_traffic"), "3")
        XCTAssertEqual(cfg.doubleValue(for: "r_scale_x"), 1.5)
        XCTAssertEqual(cfg.value(for: "r_mode"), "2560x1600x32x60")
        XCTAssertEqual(cfg.serialized(), sample)
    }

    func testSetPreservesOrderAndAppends() {
        var cfg = ConfigFile(text: sample)
        cfg.set("g_traffic", to: "1")
        cfg.set("r_device", to: "vk")
        let out = cfg.serialized()
        XCTAssertTrue(out.contains("uset g_traffic \"1\"\nuset r_scale_x"))
        XCTAssertTrue(out.hasSuffix("uset r_device \"vk\"\n"))
        cfg.remove("r_device")
        XCTAssertNil(cfg.value(for: "r_device"))
    }

    func testCRLF() {
        let cfg = ConfigFile(text: "uset a \"1\"\r\nuset b \"2\"\r\n")
        XCTAssertEqual(cfg.value(for: "b"), "2")
        XCTAssertEqual(cfg.serialized(), "uset a \"1\"\r\nuset b \"2\"\r\n")
    }

    func testOperations() {
        XCTAssertEqual(RuleOperation.atMost(1).target(current: "3"), "1")
        XCTAssertNil(RuleOperation.atMost(1).target(current: "0.5"))
        XCTAssertEqual(RuleOperation.atMost(0.85).target(current: "1.5"), "0.85")
        XCTAssertEqual(RuleOperation.atLeast(256).target(current: "128"), "256")
        XCTAssertNil(RuleOperation.set("vk").target(current: "vk"))
        XCTAssertEqual(RuleOperation.set("vk").target(current: "gl"), "vk")
        XCTAssertEqual(formatCfgNumber(2048), "2048")
        XCTAssertEqual(formatCfgNumber(0.700), "0.7")
    }
}

let sampleLocalConfig = """
    "UserLocalConfigStore"
    {
    \t"Software"
    \t{
    \t\t"Valve"
    \t\t{
    \t\t\t"Steam"
    \t\t\t{
    \t\t\t\t"Apps"
    \t\t\t\t{
    \t\t\t\t\t"227300"
    \t\t\t\t\t{
    \t\t\t\t\t\t"LastPlayed"\t\t"1700000000"
    \t\t\t\t\t\t"LaunchOptions"\t\t"-nointro -rdevice gl"
    \t\t\t\t\t}
    \t\t\t\t}
    \t\t\t}
    \t\t}
    \t}
    }

    """

final class VDFTests: XCTestCase {
    let localconfig = sampleLocalConfig

    func testRoundTrip() throws {
        let root = try VDF.parse(localconfig)
        XCTAssertEqual(SteamLaunchOptions.read(root), "-nointro -rdevice gl")
        XCTAssertEqual(VDF.serialize(root), localconfig)
    }

    func testForceVulkan() throws {
        var root = try VDF.parse(localconfig)
        let new = SteamLaunchOptions.forcingVulkan(SteamLaunchOptions.read(root))
        XCTAssertEqual(new, "-nointro -rdevice vk")
        SteamLaunchOptions.write(new, into: &root)
        let reparsed = try VDF.parse(VDF.serialize(root))
        XCTAssertEqual(SteamLaunchOptions.rdevice(in: SteamLaunchOptions.read(reparsed)), "vk")
        // 大小写不敏感：没有新建 "apps" 节点
        let steam = reparsed.value(at: ["UserLocalConfigStore", "Software", "Valve", "Steam"])?.objectValue
        XCTAssertEqual(steam?.entries.count, 1)
    }

    func testCommandSyntaxAndEscapes() throws {
        XCTAssertEqual(SteamLaunchOptions.forcingVulkan("FOO=1 %command% -x"), "FOO=1 %command% -rdevice vk -x")
        XCTAssertEqual(SteamLaunchOptions.forcingVulkan(nil), "-rdevice vk")
        XCTAssertEqual(SteamLaunchOptions.removingVulkan("-rdevice vk -nointro"), "-nointro")
        let root = try VDF.parse(#""a" { "b" "say \"hi\" \\ ok" // comment"# + "\n}")
        XCTAssertEqual(root.object("a")?.string("b"), #"say "hi" \ ok"#)
        XCTAssertEqual(try VDF.parse(VDF.serialize(root)), root)
    }

    func testLaunchURL() {
        XCTAssertEqual(SteamLaunchOptions.launchURL()?.absoluteString, "steam://run/227300//-rdevice%20vk/")
    }
}

final class InspectorTests: XCTestCase {
    func testLogParsing() {
        let log = """
        00:00:00.000 : Euro Truck Simulator 2 init ver.1.53.3.14s (rev. 5ffc1b4b2a4b)
        00:00:00.100 : [vk] Using MoltenVK 1.2.9
        """
        XCTAssertEqual(GameInspector.parseVersion(fromLog: log), "1.53.3.14s")
        XCTAssertEqual(GameInspector.parseRenderer(fromLog: log), .vulkan)
        XCTAssertEqual(GameInspector.parseRenderer(fromLog: "[ogl] Renderer: Apple M2"), .openGL)
        var info = GameInfo(); info.logVersion = "1.53.3.14s"
        XCTAssertEqual(info.majorMinor, "1.53")
    }

    func testMachO() {
        let thinARM = Data([0xCF, 0xFA, 0xED, 0xFE, 0x0C, 0x00, 0x00, 0x01])
        XCTAssertEqual(GameInspector.machOArch(data: thinARM), .arm64)
        let thinX86 = Data([0xCF, 0xFA, 0xED, 0xFE, 0x07, 0x00, 0x00, 0x01])
        XCTAssertEqual(GameInspector.machOArch(data: thinX86), .x86_64)
        var fat = Data([0xCA, 0xFE, 0xBA, 0xBE, 0, 0, 0, 2])
        fat += Data([0x01, 0, 0, 0x07]) + Data(count: 16)
        fat += Data([0x01, 0, 0, 0x0C]) + Data(count: 16)
        XCTAssertEqual(GameInspector.machOArch(data: fat), .universal)
    }

    func testProfileName() {
        XCTAssertEqual(GamePaths.decodeProfileName("537465766573"), "Steves")
    }
}

final class MoltenVKTests: XCTestCase {
    func testProcArgs() {
        var d = Data()
        var argc: Int32 = 3
        d.append(Data(bytes: &argc, count: 4))
        d.append(Data("/Applications/ETS2.app/Contents/MacOS/eurotrucks2\0\0\0\0".utf8))
        d.append(Data("eurotrucks2\0-rdevice\0vk\0".utf8))
        d.append(Data("HOME=/Users/a\0MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS=0\0MTL_HUD_ENABLED=1\0\0".utf8))
        let r = ProcArgs.parse(d)
        XCTAssertEqual(r?.argv, ["eurotrucks2", "-rdevice", "vk"])
        XCTAssertEqual(r?.env["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS"], "0")
        let v = LiveVerification(pid: 1, argv: r!.argv, env: r!.env,
                                 expected: ["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS": "0", "MVK_CONFIG_LOG_LEVEL": "1"])
        XCTAssertTrue(v.vulkanArgOK)
        XCTAssertTrue(v.hudOn)
        XCTAssertFalse(v.allEnvOK)
        XCTAssertEqual(v.envApplied["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS"], true)
    }

    func testLaunchAgentPlist() throws {
        let plist = EnvironmentInjector.launchAgentPlist(["MVK_CONFIG_LOG_LEVEL": "1", "BAD;rm": "x"])
        XCTAssertTrue(plist.contains("/bin/launchctl setenv MVK_CONFIG_LOG_LEVEL 1"))
        XCTAssertFalse(plist.contains("BAD"))
        let obj = try PropertyListSerialization.propertyList(from: Data(plist.utf8), format: nil) as? [String: Any]
        XCTAssertEqual(obj?["Label"] as? String, EnvironmentInjector.agentLabel)
    }

    func testOptionsEnvironment() {
        var o = OptimizationOptions()
        XCTAssertEqual(o.environment.count, MoltenVKTuning.standard.count)
        o.moltenVKExperimental = true
        XCTAssertEqual(o.environment.count, MoltenVKTuning.standard.count + MoltenVKTuning.experimental.count)
        o.moltenVK = false
        XCTAssertTrue(o.environment.isEmpty)
        XCTAssertEqual(SteamLaunchOptions.forcingVulkan("-nointro", extraArgs: ["-nointro"]), "-nointro -rdevice vk")
    }
}

final class ModTests: XCTestCase {
    func testManifest() {
        let m = """
        SiiNunit
        {
        mod_package : .package_name
        {
            package_version: "1.0"
            display_name: "Nice Weather"
            compatible_versions[]: "1.52.*"
            compatible_versions[]: "1.53.*"
        }
        }
        """
        XCTAssertEqual(ModScanner.parseCompatibleVersions(m), ["1.52.*", "1.53.*"])
        XCTAssertEqual(ModScanner.parseManifestField(m, field: "display_name"), "Nice Weather")
        XCTAssertTrue(ModScanner.versionMatches(pattern: "1.53.*", version: "1.53.3.14s"))
        XCTAssertFalse(ModScanner.versionMatches(pattern: "1.52.*", version: "1.53.3.14s"))
    }

    func testConflicts() {
        let a = ModInfo(url: URL(fileURLWithPath: "/a"), displayName: "A", source: "", format: .folder, entries: ["def/x.sii", "manifest.sii"])
        let b = ModInfo(url: URL(fileURLWithPath: "/b"), displayName: "B", source: "", format: .folder, entries: ["def/x.sii", "manifest.sii"])
        let issues = ModScanner.analyze([a, b], gameInfo: GameInfo())
        XCTAssertEqual(issues.filter { $0.severity == .conflict }.count, 1)
    }
}

/// 模拟 launchctl 的会话环境。
final class FakeLaunchd {
    var env: [String: String] = [:]
    func run(_ exe: String, _ args: [String]) -> (Int32, String) {
        guard exe == "/bin/launchctl", let cmd = args.first else { return (127, "") }
        switch cmd {
        case "getenv": return (0, env[args[1]].map { $0 + "\n" } ?? "")
        case "setenv": env[args[1]] = args[2]; return (0, "")
        case "unsetenv": env[args[1]] = nil; return (0, "")
        default: return (1, "")
        }
    }
}

/// 端到端：在临时“家目录”中模拟游戏与 Steam 文件，测试优化→状态→还原。
final class OptimizerEndToEndTests: XCTestCase {
    var home: URL!
    var launchd = FakeLaunchd()

    func makeOptimizer() -> Optimizer {
        let l = launchd
        let paths = GamePaths(home: home)
        return Optimizer(paths: paths, injector: EnvironmentInjector(home: home, run: { l.run($0, $1) }))
    }

    func opts(_ f: FramePolicy = .unlimited, skipIntro: Bool = true, overlay: Bool = true, mvk: Bool = true) -> OptimizationOptions {
        var o = OptimizationOptions()
        o.framePolicy = f; o.skipIntro = skipIntro; o.disableSteamOverlay = overlay; o.moltenVK = mvk
        return o
    }

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("ets2test-\(UUID().uuidString)")
        let paths = GamePaths(home: home)
        try FileManager.default.createDirectory(at: paths.userData, withIntermediateDirectories: true)
        try """
        # prism3d variable config data

        uset g_traffic "4"
        uset r_scale_x "2"
        uset r_scale_y "2"
        uset r_vsync "0"
        uset r_sun_shadow_texture_size "4096"
        uset r_mode "2560x1600x32x60"

        """.write(to: paths.globalConfig, atomically: true, encoding: .utf8)
        let vdfDir = paths.steamRoot.appendingPathComponent("userdata/12345/config")
        try FileManager.default.createDirectory(at: vdfDir, withIntermediateDirectories: true)
        try sampleLocalConfig.write(to: vdfDir.appendingPathComponent("localconfig.vdf"), atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: home) }

    func testApplyAndRestore() throws {
        let paths = GamePaths(home: home)
        let opt = makeOptimizer()
        let original = try String(contentsOf: paths.globalConfig, encoding: .utf8)

        // 画质等效：不应改动画质相关项
        let p1 = try opt.plan(profile: .equivalent, options: opts(.vsync))
        XCTAssertEqual(p1.maxImpact, .unchanged)
        _ = try opt.apply(p1, gameRunning: false, steamRunning: false)
        var cfg = try opt.loadConfig()
        XCTAssertEqual(cfg.value(for: "r_device"), "vk")
        XCTAssertEqual(cfg.value(for: "r_vsync"), "1")
        XCTAssertEqual(cfg.value(for: "g_traffic"), "4")
        XCTAssertEqual(cfg.value(for: "r_scale_x"), "2")
        let st1 = opt.status(gameInfo: GameInfo())
        XCTAssertTrue(st1.vulkanForced)
        XCTAssertTrue(st1.overlayDisabled)
        XCTAssertTrue(st1.envActive)
        XCTAssertEqual(launchd.env["MVK_CONFIG_SHOULD_MAXIMIZE_CONCURRENT_COMPILATION"], "1")
        // 异步队列提交默认不注入（已知会导致 ETS2 1.60 崩溃）
        XCTAssertNil(launchd.env["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: opt.injector.agentURL.path))
        var vdf1 = try VDF.parse(String(contentsOf: paths.steamLocalConfigs()[0], encoding: .utf8))
        XCTAssertEqual(SteamLaunchOptions.read(vdf1), "-nointro -rdevice vk")
        XCTAssertEqual(SteamLaunchOptions.readOverlay(vdf1), "0")

        // 切换到散热方案
        let p2 = try opt.plan(profile: .thermal, options: opts(.unlimited))
        _ = try opt.apply(p2, gameRunning: false, steamRunning: false)
        cfg = try opt.loadConfig()
        XCTAssertEqual(cfg.value(for: "g_traffic"), "0.7")
        XCTAssertEqual(cfg.value(for: "r_scale_x"), "0.85")
        XCTAssertEqual(cfg.value(for: "r_sun_shadow_texture_size"), "1024")
        XCTAssertEqual(cfg.value(for: "r_vsync"), "1") // 散热方案强制垂直同步

        // 关闭“跳过开场”与 Overlay 选项、关闭 MoltenVK：应回到原值
        _ = try opt.apply(try opt.plan(profile: .thermal, options: opts(skipIntro: false, overlay: false, mvk: false)), gameRunning: false, steamRunning: false)
        vdf1 = try VDF.parse(String(contentsOf: paths.steamLocalConfigs()[0], encoding: .utf8))
        XCTAssertEqual(SteamLaunchOptions.read(vdf1), "-nointro -rdevice vk") // 原本就有 -nointro，保留
        XCTAssertNil(SteamLaunchOptions.readOverlay(vdf1))
        XCTAssertTrue(launchd.env.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: opt.injector.agentURL.path))
        // 重新开启
        _ = try opt.apply(try opt.plan(profile: .thermal, options: opts()), gameRunning: false, steamRunning: false)

        // 再切回画质等效：之前降低的项应恢复原值
        _ = try opt.apply(try opt.plan(profile: .equivalent, options: opts(.vsync)), gameRunning: false, steamRunning: false)
        cfg = try opt.loadConfig()
        XCTAssertEqual(cfg.value(for: "r_scale_x"), "2")
        XCTAssertEqual(cfg.value(for: "g_traffic"), "4")

        // 用户在游戏里改了分辨率，一键还原不应覆盖它
        cfg.set("r_mode", to: "1920x1200x32x60")
        try cfg.write(to: paths.globalConfig)

        let st = opt.status(gameInfo: GameInfo())
        XCTAssertEqual(st.appliedProfile, .equivalent)
        XCTAssertEqual(st.compliant, st.applicable)

        XCTAssertThrowsError(try opt.restoreOriginal(gameRunning: true, steamRunning: false))
        XCTAssertThrowsError(try opt.restoreOriginal(gameRunning: false, steamRunning: true))
        _ = try opt.restoreOriginal(gameRunning: false, steamRunning: false)
        let restored = try String(contentsOf: paths.globalConfig, encoding: .utf8)
        XCTAssertEqual(restored, original.replacingOccurrences(of: "2560x1600", with: "1920x1200"))
        let vdf = try VDF.parse(String(contentsOf: paths.steamLocalConfigs()[0], encoding: .utf8))
        XCTAssertEqual(SteamLaunchOptions.read(vdf), "-nointro -rdevice gl")
        XCTAssertNil(SteamLaunchOptions.readOverlay(vdf))
        XCTAssertTrue(launchd.env.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: opt.injector.agentURL.path))

        // 完整文件备份也可用
        let backups = opt.backups.list()
        XCTAssertGreaterThanOrEqual(backups.count, 4)
        try opt.restoreBackup(opt.backups.original!, gameRunning: false, steamRunning: false)
        XCTAssertEqual(try String(contentsOf: paths.globalConfig, encoding: .utf8), original)
    }

    func testSteamRunningSkipsLaunchOptions() throws {
        let opt = makeOptimizer()
        let r = try opt.apply(try opt.plan(profile: .equivalent, options: opts()), gameRunning: false, steamRunning: true)
        XCTAssertEqual(r.launchOptionsWritten, 0)
        XCTAssertTrue(r.needsSteamRestart)
        XCTAssertFalse(r.warnings.isEmpty)
        XCTAssertFalse(opt.status(gameInfo: GameInfo()).vulkanForced)
        XCTAssertThrowsError(try opt.apply(try opt.plan(profile: .equivalent, options: opts()), gameRunning: true, steamRunning: false))
    }

    func testLegacyStateDecodes() throws {
        let opt = makeOptimizer()
        try FileManager.default.createDirectory(at: opt.paths.toolData, withIntermediateDirectories: true)
        try #"{"appliedProfile":"balanced","framePolicy":"vsync","originalConfigValues":{"/x/config.cfg":{"g_traffic":{"value":"4"}}},"originalLaunchOptions":{}}"#
            .write(to: opt.stateURL, atomically: true, encoding: .utf8)
        let s = opt.loadState()
        XCTAssertEqual(s.appliedProfile, .balanced)
        XCTAssertEqual(s.originalConfigValues["/x/config.cfg"]?["g_traffic"]?.value, "4")
        XCTAssertTrue(s.hasModifications)
    }
}

final class PhotoTests: XCTestCase {
    func testVerdicts() {
        XCTAssertEqual(PhotoScanner.verdict(nil), .unreadable)
        XCTAssertEqual(PhotoScanner.verdict(PhotoStats(width: 10, height: 10, maxRGB: 0, meanLuma: 0, hasAlpha: true, maxAlpha: 255)), .black)
        XCTAssertEqual(PhotoScanner.verdict(PhotoStats(width: 10, height: 10, maxRGB: 3, meanLuma: 0.5, hasAlpha: false, maxAlpha: 255)), .black)
        XCTAssertEqual(PhotoScanner.verdict(PhotoStats(width: 10, height: 10, maxRGB: 200, meanLuma: 90, hasAlpha: true, maxAlpha: 0)), .transparent)
        // 预乘格式 Alpha=0 时颜色也已清零，不能判为可修复
        XCTAssertEqual(PhotoScanner.verdict(PhotoStats(width: 10, height: 10, maxRGB: 200, meanLuma: 90, hasAlpha: true, maxAlpha: 0, premultiplied: true)), .ok)
        XCTAssertEqual(PhotoScanner.verdict(PhotoStats(width: 10, height: 10, maxRGB: 200, meanLuma: 90, hasAlpha: true, maxAlpha: 255)), .ok)
        XCTAssertTrue(PhotoVerdict.transparent.repairable)
    }

    func testImageScan() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("photos-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        try fm.createDirectory(at: root.appendingPathComponent("screenshot"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("mod/x"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("profiles/abc/album"), withIntermediateDirectories: true)
        try Data([1]).write(to: root.appendingPathComponent("screenshot/ets2_1.png"))
        try Data([1]).write(to: root.appendingPathComponent("profiles/abc/album/p1.jpg"))
        try Data([1]).write(to: root.appendingPathComponent("mod/x/texture.png"))
        try Data([1]).write(to: root.appendingPathComponent("config.cfg"))
        let names = Set(PhotoScanner.imageFiles(under: root).map { $0.0.lastPathComponent })
        XCTAssertEqual(names, ["ets2_1.png", "p1.jpg"])
        XCTAssertTrue(PhotoScanner.captureFileName().hasPrefix("ets2_vk_"))
    }

    func testQualityBoostRules() {
        var o = OptimizationOptions()
        let keys = Set(OptimizationProfile.equivalent.rules(options: o).map(\.key))
        XCTAssertTrue(keys.contains("r_anisotropy_factor"))
        XCTAssertEqual(OptimizationProfile.equivalent.rules(options: o).map(\.impact).max(), .unchanged)
        XCTAssertFalse(OptimizationProfile.thermal.rules(options: o).contains { $0.impact == .improved })
        o.qualityBoost = false
        XCTAssertFalse(OptimizationProfile.equivalent.rules(options: o).contains { $0.key == "r_anisotropy_factor" })
    }
}

final class SystemTuningTests: XCTestCase {
    func testPmset() {
        let out = """
        System-wide power settings:
        Currently in use:
         standby              1
         lowpowermode         1
         powermode            0
         sleep                1
        """
        let p = PowerSettings.parse(out)
        XCTAssertEqual(p.lowPowerMode, true)
        XCTAssertEqual(p.powerMode, 0)
        XCTAssertTrue(p.supportsHighPower)
        XCTAssertFalse(PowerSettings.parse(" lowpowermode 0\n").supportsHighPower)
    }

    func testRosetta() {
        XCTAssertEqual(RosettaDiagnosis.diagnose(gameBinary: .universal, running: .x86_64, steamBinary: .universal, isAppleSilicon: true), .translatedButNativeAvailable)
        XCTAssertEqual(RosettaDiagnosis.diagnose(gameBinary: .universal, running: .arm64, steamBinary: .x86_64, isAppleSilicon: true), .native)
        XCTAssertEqual(RosettaDiagnosis.diagnose(gameBinary: .universal, running: nil, steamBinary: .x86_64, isAppleSilicon: true), .steamIntelOnly)
        XCTAssertEqual(RosettaDiagnosis.diagnose(gameBinary: .x86_64, running: .x86_64, steamBinary: .universal, isAppleSilicon: true), .intelOnly)
        XCTAssertEqual(RosettaDiagnosis.diagnose(gameBinary: .x86_64, running: nil, steamBinary: .x86_64, isAppleSilicon: false), .native)
        XCTAssertEqual(RuntimeArch(cpuType: 0x0100_000C), .arm64)
    }

    func testGameModeCandidates() {
        XCTAssertEqual(GameModeTool.candidatePaths(developerDir: "/Applications/Xcode.app/Contents/Developer\n").first,
                       "/Applications/Xcode.app/Contents/Developer/usr/bin/gamepolicyctl")
    }
}

final class DebugEnvTests: XCTestCase {
    func testDebugEnvCleanedAndRestored() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("dbg-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let paths = GamePaths(home: home)
        try FileManager.default.createDirectory(at: paths.userData, withIntermediateDirectories: true)
        try "uset r_vsync \"1\"\nuset r_fullscreen \"0\"\n".write(to: paths.globalConfig, atomically: true, encoding: .utf8)
        let l = FakeLaunchd()
        l.env["MTL_DEBUG_LAYER"] = "1"
        let opt = Optimizer(paths: paths, injector: EnvironmentInjector(home: home, run: { l.run($0, $1) }))
        let plan = try opt.plan(profile: .equivalent, options: OptimizationOptions())
        XCTAssertEqual(plan.debugEnv, ["MTL_DEBUG_LAYER": "1"])
        _ = try opt.apply(plan, gameRunning: false, steamRunning: false)
        XCTAssertNil(l.env["MTL_DEBUG_LAYER"])
        XCTAssertEqual(try opt.loadConfig().value(for: "r_fullscreen"), "1")
        _ = try opt.restoreOriginal(gameRunning: false, steamRunning: false)
        XCTAssertEqual(l.env["MTL_DEBUG_LAYER"], "1")
        XCTAssertTrue(l.env.keys.allSatisfy { $0 == "MTL_DEBUG_LAYER" })
        XCTAssertEqual(try opt.loadConfig().value(for: "r_fullscreen"), "0")
    }
}

final class ResourceTests: XCTestCase {
    func testResolutionCap() {
        let op = RuleOperation.fitDisplay(width: 2560, height: 1664, refresh: nil)
        XCTAssertEqual(op.target(current: "3840x2160x32x60"), "2560x1664x32x60")
        XCTAssertNil(op.target(current: "1920x1200x32x60"))
        XCTAssertNil(op.target(current: "garbage"))
        let pro = RuleOperation.fitDisplay(width: 3024, height: 1964, refresh: 120)
        XCTAssertEqual(pro.target(current: "3024x1964x32x60"), "3024x1964x32x120")
        XCTAssertEqual(pro.target(current: "3456x2234x32x60"), "3024x1964x32x120")
        XCTAssertNil(pro.target(current: "3024x1964x32x120"))
        XCTAssertNil(RuleOperation.fitDisplay(width: nil, height: nil, refresh: 120).target(current: "1920x1080"))
        XCTAssertEqual(DisplayMode("2560x1600")?.string, "2560x1600")
        var o = OptimizationOptions()
        XCTAssertFalse(OptimizationProfile.equivalent.rules(options: o).contains { $0.key == "r_mode" })
        o.displayPixels = [2560, 1664]
        XCTAssertTrue(OptimizationProfile.equivalent.rules(options: o).contains { $0.key == "r_mode" })
        var o2 = OptimizationOptions()
        o2.displayMaxRefresh = 60
        XCTAssertFalse(OptimizationProfile.equivalent.rules(options: o2).contains { $0.key == "r_mode" })
        o2.displayMaxRefresh = 120
        XCTAssertEqual(OptimizationProfile.equivalent.rules(options: o2).filter { $0.key == "r_mode" }.count, 1)
    }

    func testCandidates() {
        let gb: UInt64 = 1_073_741_824
        let procs = [
            ProcessSample(pid: 1, name: "Google Chrome", bundleID: "com.google.Chrome", memoryBytes: 3 * gb, cpuPercent: 5),
            ProcessSample(pid: 2, name: "Steam", bundleID: "com.valvesoftware.steam", memoryBytes: 2 * gb, cpuPercent: 3),
            ProcessSample(pid: 3, name: "Euro Truck Simulator 2", bundleID: "com.scssoft.eurotrucks2", memoryBytes: 4 * gb, cpuPercent: 300),
            ProcessSample(pid: 4, name: "Notes", bundleID: "com.apple.Notes", memoryBytes: 100 * 1_048_576, cpuPercent: 0),
            ProcessSample(pid: 5, name: "Xcode", bundleID: "com.apple.dt.Xcode", memoryBytes: 1 * gb, cpuPercent: 40),
        ]
        let snap = ResourceSnapshot(totalMemory: 8 * gb, pressure: .normal, swapUsedBytes: 0, processes: procs)
        let c = ResourceAdvisor.candidates(snap)
        XCTAssertEqual(c.map(\.name), ["Google Chrome", "Xcode"])
        XCTAssertTrue(ResourceAdvisor.shouldWarn(snap))
        XCTAssertEqual(ResourceAdvisor.format(bytes: 3 * gb), "3.0 GB")
        let calm = ResourceSnapshot(totalMemory: 16 * gb, pressure: .normal, swapUsedBytes: 0, processes: [procs[3]])
        XCTAssertFalse(ResourceAdvisor.shouldWarn(calm))
    }
}

final class MoltenVKUpgradeTests: XCTestCase {
    /// 构造一个最小的 64 位 Mach-O dylib 头，带 LC_ID_DYLIB
    func fakeDylib(version: UInt32, cpu: UInt32 = 0x0100_000C) -> Data {
        var d = Data()
        func put(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        put(0xFEED_FACF); put(cpu); put(0); put(6) // magic, cpu, subtype, MH_DYLIB
        put(1); put(24 + 8); put(0); put(0)       // ncmds, sizeofcmds, flags, reserved
        put(0xD); put(32); put(24); put(0); put(version); put(0x10000) // dylib_command
        d.append(Data("libMoltenVK\0\0\0\0\0".utf8)[0..<8])
        return d
    }

    func testDylibVersion() throws {
        let v = MachO.dylibVersion(thin: fakeDylib(version: (1 << 16) | (2 << 8) | 10))
        XCTAssertEqual(v, "1.2.10")
        XCTAssertEqual(MachO.compare("1.2.10", "1.3.0"), .orderedAscending)
        XCTAssertEqual(MachO.compare("1.4", "1.4.0"), .orderedSame)
        // fat 包裹
        let thin = fakeDylib(version: (1 << 16) | (4 << 8) | 1)
        var fat = Data([0xCA, 0xFE, 0xBA, 0xBE, 0, 0, 0, 1])
        fat += Data([0x01, 0, 0, 0x0C, 0, 0, 0, 0]) + Data([0, 0, 0x10, 0]) + Data([0, 0, 0, UInt8(thin.count)]) + Data([0, 0, 0, 14])
        fat += Data(count: 0x1000 - fat.count) + thin
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fat-\(UUID().uuidString).dylib")
        try fat.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(MachO.dylibVersion(at: url), "1.4.1")
    }

    func testCodeSignParse() {
        let details = """
        Executable=/x/eurotrucks2
        CodeDirectory v=20500 size=1 flags=0x10000(runtime) hashes=1+7 location=embedded
        TeamIdentifier=ABCDE12345
        """
        let ent = "<plist><dict><key>com.apple.security.cs.disable-library-validation</key><true/></dict></plist>"
        let a = CodeSignInfo.parse(details: details, entitlements: ent)
        XCTAssertTrue(a.hardenedRuntime)
        XCTAssertTrue(a.libraryValidationDisabled)
        XCTAssertTrue(a.allowsReplacingLibraries)
        let b = CodeSignInfo.parse(details: details, entitlements: "")
        XCTAssertFalse(b.allowsReplacingLibraries)
        let c = CodeSignInfo.parse(details: "CodeDirectory v=20400 size=1 flags=0x0(none) hashes=1\nTeamIdentifier=not set", entitlements: "")
        XCTAssertFalse(c.hardenedRuntime)
        XCTAssertNil(c.teamID)
    }

    func testValidate() {
        let ok = CodeSignInfo()
        let u = URL(fileURLWithPath: "/tmp/libMoltenVK.dylib")
        XCTAssertTrue(MoltenVKUpgrade.validate(candidate: u, candidateArch: .universal, candidateVersion: "1.4.0",
                                               bundledVersion: "1.2.5", gameArch: .universal, sign: ok).isEmpty)
        let issues = MoltenVKUpgrade.validate(candidate: u, candidateArch: .arm64, candidateVersion: "1.2.0",
                                              bundledVersion: "1.2.5", gameArch: .universal,
                                              sign: CodeSignInfo(hardenedRuntime: true))
        XCTAssertTrue(issues.contains(.libraryValidation))
        XCTAssertTrue(issues.contains(.missingArchitecture("x86_64")))
        XCTAssertTrue(issues.contains(.notNewer(current: "1.2.5", candidate: "1.2.0")))
    }

    func testSwapAndRestore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("swap-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let fm = FileManager.default
        try fm.createDirectory(at: dir.appendingPathComponent("Game.app/Contents/Frameworks"), withIntermediateDirectories: true)
        let target = dir.appendingPathComponent("Game.app/Contents/Frameworks/libMoltenVK.dylib")
        try Data("old".utf8).write(to: target)
        let cand = dir.appendingPathComponent("libMoltenVK.dylib")
        try Data("newer-build".utf8).write(to: cand)
        let s = MoltenVKSwapper(toolData: dir.appendingPathComponent("tool"), run: { _, _ in (0, "") })
        try s.install(candidate: cand, over: target, originalVersion: "1.2.0", newVersion: "1.4.0")
        XCTAssertTrue(s.isSwapped())
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "newer-build")
        try s.restore()
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "old")
        XCTAssertNil(s.record())
        // 游戏更新覆盖后自动作废
        try s.install(candidate: cand, over: target, originalVersion: "1.2.0", newVersion: "1.4.0")
        try Data("game-updated-lib".utf8).write(to: target)
        XCTAssertTrue(s.reconcile())
        XCTAssertNil(s.record())
    }

    func testLogAnalyzer() {
        var log = "00:00:00.000 : Euro Truck Simulator 2 init ver.1.53.3.14s\n"
        for i in 0..<30 { log += "00:00:\(i).000 : <ERROR> [sii] Unknown unit 'truck.x\(i)' in /mod/bad_truck.scs\n" }
        log += "00:01:00.000 : <WARNING> Missing texture /material/a.tobj\n"
        let d = LogAnalyzer.analyze(log)
        XCTAssertEqual(d.errors, 30)
        XCTAssertEqual(d.warnings, 1)
        XCTAssertEqual(d.top.first?.count, 30)
        XCTAssertEqual(d.mods.first?.message, "bad_truck.scs")
        XCTAssertEqual(d.mods.first?.count, 30)
        XCTAssertFalse(d.noisy)
    }
}

final class ReleaseAndModToggleTests: XCTestCase {
    func testReleaseParsing() throws {
        let json = """
        {"tag_name":"v1.4.2","assets":[
          {"name":"MoltenVK-ios.tar","browser_download_url":"https://x/ios.tar","size":1},
          {"name":"MoltenVK-macos.tar","browser_download_url":"https://x/macos.tar","size":2},
          {"name":"MoltenVK-all.tar","browser_download_url":"https://x/all.tar","size":3}]}
        """
        let info = try XCTUnwrap(MoltenVKRelease.parse(Data(json.utf8)))
        XCTAssertEqual(MoltenVKRelease.version(fromTag: info.tag), "1.4.2")
        XCTAssertEqual(MoltenVKRelease.pickAsset(info.assets)?.name, "MoltenVK-macos.tar")
        XCTAssertEqual(MoltenVKRelease.pickAsset(Array(info.assets.suffix(1)))?.name, "MoltenVK-all.tar")
        XCTAssertNil(MoltenVKRelease.pickAsset(Array(info.assets.prefix(1))))

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mvk-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let ios = dir.appendingPathComponent("MoltenVK/dynamic/dylib/iOS")
        let mac = dir.appendingPathComponent("MoltenVK/dynamic/dylib/macOS")
        try FileManager.default.createDirectory(at: ios, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
        try Data([1]).write(to: ios.appendingPathComponent("libMoltenVK.dylib"))
        try Data([1]).write(to: mac.appendingPathComponent("libMoltenVK.dylib"))
        XCTAssertEqual(MoltenVKRelease.findMacDylib(in: dir)?.deletingLastPathComponent().lastPathComponent, "macOS")
    }

    func testModToggle() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("modt-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let paths = GamePaths(home: home)
        try FileManager.default.createDirectory(at: paths.localModFolder, withIntermediateDirectories: true)
        try Data([1]).write(to: paths.localModFolder.appendingPathComponent("bad_truck.scs"))
        try Data([1]).write(to: paths.localModFolder.appendingPathComponent("good.scs"))
        let t = ModToggler(paths: paths)
        let m = t.localMatches(for: ["Bad_Truck.scs", "创意工坊 #123"])
        XCTAssertEqual(m.map(\.lastPathComponent), ["bad_truck.scs"])
        try t.disable(m)
        XCTAssertEqual(t.disabled().map(\.lastPathComponent), ["bad_truck.scs"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.localModFolder.appendingPathComponent("bad_truck.scs").path))
        try t.restoreAll()
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.localModFolder.appendingPathComponent("bad_truck.scs").path))
        XCTAssertTrue(t.disabled().isEmpty)
    }
}

final class CrashAnalyzerTests: XCTestCase {
    /// 按用户提供的 ETS2 1.60 崩溃报告（MoltenVKQueue 线程、Rosetta、Metal HUD）精简构造
    let ips = """
    {"app_name":"eurotrucks2","timestamp":"2026-11-28 23:27:25.00 -0700","app_version":"1.60.0","bundleID":"com.scssoft.ets2","bug_type":"309"}
    {
      "translated" : true,
      "cpuType" : "X86-64",
      "exception" : {"type":"EXC_BAD_ACCESS","signal":"SIGSEGV"},
      "faultingThread" : 1,
      "threads" : [
        {"queue":"com.apple.main-thread","frames":[{"imageOffset":1,"imageIndex":0}]},
        {"triggered":true,"queue":"MoltenVKQueue-0-0-1.0-Dispatch","frames":[
          {"imageOffset":3721,"symbol":"_Block_object_assign","imageIndex":3},
          {"imageOffset":136088,"symbol":"MTLDispatchListAppendBlock","imageIndex":4},
          {"imageOffset":275311,"symbol":"MVKPresentableSwapchainImage::presentCAMetalDrawable(id<MTLCommandBuffer>, MVKImagePresentInfo)","imageIndex":1}
        ]}
      ],
      "usedImages" : [
        {"name":"eurotrucks2"},
        {"name":"libMoltenVK.dylib"},
        {"name":"libMetalMetricsInterpose.dylib"},
        {"name":"libsystem_blocks.dylib"},
        {"name":"Metal"},
        {"size":0,"source":"A","base":0}
      ]
    }
    """

    func testParseAndDiagnose() throws {
        let r = try XCTUnwrap(CrashAnalyzer.parse(ips))
        XCTAssertEqual(r.appVersion, "1.60.0")
        XCTAssertTrue(r.translated)
        XCTAssertEqual(r.crashedQueue, "MoltenVKQueue-0-0-1.0-Dispatch")
        XCTAssertTrue(r.inMoltenVK)
        XCTAssertEqual(r.crashedFrames.last?.image, "libMoltenVK.dylib")
        XCTAssertNotNil(r.date)

        let d = CrashAnalyzer.diagnose(r, moltenVKReplaced: false, asyncSubmitInjected: true, experimentalOn: false)
        XCTAssertEqual(d.causes, [.moltenVKAsyncSubmit, .metalHUD, .rosetta])
        XCTAssertEqual(d.actions, [.disableAsyncSubmit, .disableHUD, .restartSteam])
        XCTAssertTrue(d.title.contains("异步"))

        let d2 = CrashAnalyzer.diagnose(r, moltenVKReplaced: true, asyncSubmitInjected: false, experimentalOn: true)
        XCTAssertTrue(d2.actions.contains(.restoreMoltenVK))
    }

    func testUnrelatedCrash() throws {
        let other = """
        {"app_name":"eurotrucks2","app_version":"1.60.0"}
        {"translated":false,"faultingThread":0,"threads":[{"triggered":true,"frames":[{"imageIndex":0,"symbol":"x"}]}],"usedImages":[{"name":"eurotrucks2"}]}
        """
        let r = try XCTUnwrap(CrashAnalyzer.parse(other))
        let d = CrashAnalyzer.diagnose(r, moltenVKReplaced: false, asyncSubmitInjected: false, experimentalOn: false)
        XCTAssertTrue(d.causes.isEmpty)
        XCTAssertTrue(d.actions.isEmpty)
        XCTAssertNil(CrashAnalyzer.parse("not json"))
    }

    func testReportFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ips-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data().write(to: dir.appendingPathComponent("eurotrucks2-2026-11-28-232725.ips"))
        try Data().write(to: dir.appendingPathComponent("Safari-2026-11-28.ips"))
        XCTAssertEqual(CrashAnalyzer.reportFiles(in: dir).map(\.lastPathComponent), ["eurotrucks2-2026-11-28-232725.ips"])
    }

    /// 旧版本默认注入的异步提交，在新版本打开时自动清除
    func testReconcileRemovesRetiredDefaults() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("rec-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let l = FakeLaunchd()
        let opt = Optimizer(paths: GamePaths(home: home), injector: EnvironmentInjector(home: home, run: { l.run($0, $1) }))
        var st = OptimizerState()
        st.installedEnv = ["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS": "0", "MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS": "1", "MVK_CONFIG_LOG_LEVEL": "1"]
        try opt.saveState(st)
        for (k, v) in st.installedEnv { l.env[k] = v }

        let removed = try opt.reconcileEnvironment(options: OptimizationOptions())
        XCTAssertEqual(removed, ["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS", "MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS"])
        XCTAssertNil(l.env["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS"])
        XCTAssertEqual(l.env["MVK_CONFIG_LOG_LEVEL"], "1")
        XCTAssertEqual(l.env["MVK_CONFIG_SHOULD_MAXIMIZE_CONCURRENT_COMPILATION"], "1")
        XCTAssertTrue(try opt.reconcileEnvironment(options: OptimizationOptions()).isEmpty)
    }
}
