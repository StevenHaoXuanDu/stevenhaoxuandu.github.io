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

/// 端到端：在临时“家目录”中模拟游戏与 Steam 文件，测试优化→状态→还原。
final class OptimizerEndToEndTests: XCTestCase {
    var home: URL!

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
        let opt = Optimizer(paths: paths)
        let original = try String(contentsOf: paths.globalConfig, encoding: .utf8)

        // 画质等效：不应改动画质相关项
        let p1 = try opt.plan(profile: .equivalent, framePolicy: .vsync)
        XCTAssertEqual(p1.maxImpact, .unchanged)
        _ = try opt.apply(p1, gameRunning: false, steamRunning: false)
        var cfg = try opt.loadConfig()
        XCTAssertEqual(cfg.value(for: "r_device"), "vk")
        XCTAssertEqual(cfg.value(for: "r_vsync"), "1")
        XCTAssertEqual(cfg.value(for: "g_traffic"), "4")
        XCTAssertEqual(cfg.value(for: "r_scale_x"), "2")
        XCTAssertTrue(opt.status(gameInfo: GameInfo()).vulkanForced)

        // 切换到散热方案
        let p2 = try opt.plan(profile: .thermal, framePolicy: .unlimited)
        _ = try opt.apply(p2, gameRunning: false, steamRunning: false)
        cfg = try opt.loadConfig()
        XCTAssertEqual(cfg.value(for: "g_traffic"), "0.7")
        XCTAssertEqual(cfg.value(for: "r_scale_x"), "0.85")
        XCTAssertEqual(cfg.value(for: "r_sun_shadow_texture_size"), "1024")
        XCTAssertEqual(cfg.value(for: "r_vsync"), "1") // 散热方案强制垂直同步

        // 再切回画质等效：之前降低的项应恢复原值
        _ = try opt.apply(try opt.plan(profile: .equivalent, framePolicy: .vsync), gameRunning: false, steamRunning: false)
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

        // 完整文件备份也可用
        let backups = opt.backups.list()
        XCTAssertGreaterThanOrEqual(backups.count, 4)
        try opt.restoreBackup(opt.backups.original!, gameRunning: false, steamRunning: false)
        XCTAssertEqual(try String(contentsOf: paths.globalConfig, encoding: .utf8), original)
    }

    func testSteamRunningSkipsLaunchOptions() throws {
        let opt = Optimizer(paths: GamePaths(home: home))
        let r = try opt.apply(try opt.plan(profile: .equivalent, framePolicy: .vsync), gameRunning: false, steamRunning: true)
        XCTAssertEqual(r.launchOptionsWritten, 0)
        XCTAssertFalse(r.warnings.isEmpty)
        XCTAssertFalse(opt.status(gameInfo: GameInfo()).vulkanForced)
        XCTAssertThrowsError(try opt.apply(try opt.plan(profile: .equivalent, framePolicy: .vsync), gameRunning: true, steamRunning: false))
    }
}
