import Foundation

/// ETS2 在 macOS 上的关键路径。
///
/// - 游戏本体（只读，Steam 管理，更新/校验时会被覆盖）：
///   `~/Library/Application Support/Steam/steamapps/common/Euro Truck Simulator 2/Euro Truck Simulator 2.app`
///   如果游戏装在其他 Steam 库，路径记录在 `steamapps/libraryfolders.vdf` 中。
/// - 用户数据（本工具修改的位置）：
///   `~/Library/Application Support/Euro Truck Simulator 2/`
///   ├── config.cfg            全局图形/性能配置
///   ├── game.log.txt          上次运行日志（用于检测版本与渲染器）
///   ├── mod/                  本地模组
///   ├── profiles/<hex>/       本地存档（含 config.cfg、profile.sii）
///   └── steam_profiles/<hex>/ Steam 云存档
/// - Steam 启动选项：
///   `~/Library/Application Support/Steam/userdata/<id>/config/localconfig.vdf`
public struct GamePaths {
    public static let steamAppID = "227300"
    public static let gameFolderName = "Euro Truck Simulator 2"

    public let home: URL
    public var fileManager: FileManager { .default }

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    public var appSupport: URL { home.appendingPathComponent("Library/Application Support", isDirectory: true) }
    public var steamRoot: URL { appSupport.appendingPathComponent("Steam", isDirectory: true) }
    public var userData: URL { appSupport.appendingPathComponent(GamePaths.gameFolderName, isDirectory: true) }
    public var globalConfig: URL { userData.appendingPathComponent("config.cfg") }
    public var gameLog: URL { userData.appendingPathComponent("game.log.txt") }
    public var localModFolder: URL { userData.appendingPathComponent("mod", isDirectory: true) }
    /// 游戏截图目录；Vulkan 抓拍也保存在这里
    public var screenshotFolder: URL { userData.appendingPathComponent("screenshot", isDirectory: true) }
    public var workshopFolder: URL {
        steamRoot.appendingPathComponent("steamapps/workshop/content/\(GamePaths.steamAppID)", isDirectory: true)
    }
    /// 修复照片前的原图备份
    public var photoBackupFolder: URL { toolData.appendingPathComponent("photo_backups", isDirectory: true) }
    /// 本工具自己的数据目录（备份、状态）。
    public var toolData: URL { appSupport.appendingPathComponent("ETS2MacOptimizer", isDirectory: true) }

    // MARK: Steam 库

    /// 所有 Steam 库根目录（默认库 + libraryfolders.vdf 中登记的库）。
    public func steamLibraries() -> [URL] {
        var result: [URL] = [steamRoot]
        let vdfURL = steamRoot.appendingPathComponent("steamapps/libraryfolders.vdf")
        if let text = try? String(contentsOf: vdfURL, encoding: .utf8),
           let root = try? VDF.parse(text),
           let folders = root.object("libraryfolders") {
            for e in folders.entries {
                // 新格式：  "0" { "path" "/Volumes/..." ... }   旧格式："1" "/Volumes/..."
                let path = e.value.objectValue?.string("path") ?? e.value.stringValue
                if let path, path.hasPrefix("/") {
                    let u = URL(fileURLWithPath: path, isDirectory: true)
                    if !result.contains(where: { $0.standardizedFileURL == u.standardizedFileURL }) {
                        result.append(u)
                    }
                }
            }
        }
        return result
    }

    /// 查找游戏 .app。
    public func locateGameApp() -> URL? {
        for lib in steamLibraries() {
            let folder = lib.appendingPathComponent("steamapps/common/\(GamePaths.gameFolderName)", isDirectory: true)
            if let app = findApp(in: folder) { return app }
        }
        let candidates = [
            URL(fileURLWithPath: "/Applications/Euro Truck Simulator 2.app"),
            home.appendingPathComponent("Applications/Euro Truck Simulator 2.app"),
        ]
        return candidates.first { fileManager.fileExists(atPath: $0.path) }
    }

    /// 在目录里找 .app；也接受直接传入 .app 本身。
    public func findApp(in folder: URL) -> URL? {
        if folder.pathExtension == "app", fileManager.fileExists(atPath: folder.path) { return folder }
        guard let items = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return nil }
        let apps = items.filter { $0.pathExtension == "app" }
        return apps.first { $0.lastPathComponent.lowercased().contains("euro truck") } ?? apps.first
    }

    /// 游戏安装目录（.app 所在目录），“打开游戏文件夹”使用。
    public func installFolder(for app: URL) -> URL { app.deletingLastPathComponent() }

    // MARK: 存档

    /// 所有存档目录（本地 + Steam 云）。
    public func profileFolders() -> [URL] {
        var result: [URL] = []
        for sub in ["profiles", "steam_profiles"] {
            let dir = userData.appendingPathComponent(sub, isDirectory: true)
            if let items = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey]) {
                result += items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            }
        }
        return result.sorted { $0.path < $1.path }
    }

    /// 存档名在目录名里以十六进制编码（UTF-8）。
    public static func decodeProfileName(_ folderName: String) -> String {
        guard folderName.count % 2 == 0, folderName.allSatisfy(\.isHexDigit) else { return folderName }
        var bytes: [UInt8] = []
        var idx = folderName.startIndex
        while idx < folderName.endIndex {
            let next = folderName.index(idx, offsetBy: 2)
            guard let b = UInt8(folderName[idx..<next], radix: 16) else { return folderName }
            bytes.append(b)
            idx = next
        }
        return String(bytes: bytes, encoding: .utf8) ?? folderName
    }

    // MARK: Steam 用户

    /// 所有 localconfig.vdf（每个登录过的 Steam 账号一个）。
    public func steamLocalConfigs() -> [URL] {
        let userdata = steamRoot.appendingPathComponent("userdata", isDirectory: true)
        guard let users = try? fileManager.contentsOfDirectory(at: userdata, includingPropertiesForKeys: nil) else { return [] }
        return users
            .filter { $0.lastPathComponent.allSatisfy(\.isNumber) && $0.lastPathComponent != "0" }
            .map { $0.appendingPathComponent("config/localconfig.vdf") }
            .filter { fileManager.fileExists(atPath: $0.path) }
            .sorted { $0.path < $1.path }
    }
}
