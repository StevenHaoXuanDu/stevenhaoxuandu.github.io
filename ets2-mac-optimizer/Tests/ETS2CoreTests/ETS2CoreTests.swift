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
        XCTAssertEqual(launchd.env["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS"], "0")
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
        let op = RuleOperation.capResolution(width: 2560, height: 1664)
        XCTAssertEqual(op.target(current: "3840x2160x32x60"), "2560x1664x32x60")
        XCTAssertNil(op.target(current: "1920x1200x32x60"))
        XCTAssertNil(op.target(current: "garbage"))
        XCTAssertEqual(DisplayMode("2560x1600")?.string, "2560x1600")
        var o = OptimizationOptions()
        XCTAssertFalse(OptimizationProfile.equivalent.rules(options: o).contains { $0.key == "r_mode" })
        o.displayPixels = [2560, 1664]
        XCTAssertTrue(OptimizationProfile.equivalent.rules(options: o).contains { $0.key == "r_mode" })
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
