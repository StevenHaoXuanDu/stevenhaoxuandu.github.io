import Foundation

/// 读写 Steam 中 ETS2 的“启动选项”，用 `-rdevice vk` 强制 Vulkan（MoltenVK）渲染。
///
/// Steam 把启动选项存在：
/// `userdata/<id>/config/localconfig.vdf` →
/// `UserLocalConfigStore/Software/Valve/Steam/apps/227300/LaunchOptions`
///
/// Steam 运行时会在退出时重写该文件，所以**必须先退出 Steam**再修改。
public enum SteamLaunchOptions {
    public static let keyPath = ["UserLocalConfigStore", "Software", "Valve", "Steam", "apps", GamePaths.steamAppID, "LaunchOptions"]
    public static let vulkanArgs = ["-rdevice", "vk"]

    public static func read(_ root: VDFObject) -> String? {
        root.value(at: keyPath)?.stringValue
    }

    public static func write(_ options: String?, into root: inout VDFObject) {
        if let options, !options.trimmingCharacters(in: .whitespaces).isEmpty {
            root.setValue(.string(options), at: keyPath)
        } else {
            // 清除：仅当 app 节点存在时删除 LaunchOptions 键
            let appPath = Array(keyPath.dropLast())
            if var app = root.value(at: appPath)?.objectValue {
                app["LaunchOptions"] = nil
                root.setValue(.object(app), at: appPath)
            }
        }
    }

    /// 简单的命令行分词（支持双引号）。
    static func tokenize(_ s: String) -> [String] {
        var tokens: [String] = []
        var cur = ""
        var inQuote = false
        var hasToken = false
        for ch in s {
            if ch == "\"" { inQuote.toggle(); cur.append(ch); hasToken = true; continue }
            if ch.isWhitespace && !inQuote {
                if hasToken { tokens.append(cur); cur = ""; hasToken = false }
                continue
            }
            cur.append(ch); hasToken = true
        }
        if hasToken { tokens.append(cur) }
        return tokens
    }

    /// 返回当前启动选项中指定的渲染设备（例如 "vk"、"gl"），没有则 nil。
    public static func rdevice(in options: String?) -> String? {
        guard let options else { return nil }
        let t = tokenize(options)
        guard let i = t.firstIndex(of: "-rdevice"), i + 1 < t.count else { return nil }
        return t[i + 1].lowercased()
    }

    /// 移除已有的 `-rdevice xxx` 并加入 `-rdevice vk`（以及 extraArgs 中尚未存在的参数）。
    /// 其余参数（包括 `%command%`）保持不变。
    public static func forcingVulkan(_ options: String?, extraArgs: [String] = []) -> String {
        var t = removingRDevice(tokenize(options ?? ""))
        let add = vulkanArgs + extraArgs.filter { !t.contains($0) }
        // 若使用 `%command%` 语法，参数必须放在 %command% 之后
        if let i = t.firstIndex(of: "%command%") {
            t.insert(contentsOf: add, at: i + 1)
        } else {
            t.append(contentsOf: add)
        }
        return t.joined(separator: " ")
    }

    // MARK: Steam 游戏内界面（Overlay）

    public static let overlayKeyPath = ["UserLocalConfigStore", "Software", "Valve", "Steam", "apps", GamePaths.steamAppID, "OverlayAppEnable"]

    public static func readOverlay(_ root: VDFObject) -> String? {
        root.value(at: overlayKeyPath)?.stringValue
    }

    public static func writeOverlay(_ value: String?, into root: inout VDFObject) {
        if let value {
            root.setValue(.string(value), at: overlayKeyPath)
        } else {
            let appPath = Array(overlayKeyPath.dropLast())
            if var app = root.value(at: appPath)?.objectValue {
                app["OverlayAppEnable"] = nil
                root.setValue(.object(app), at: appPath)
            }
        }
    }

    /// 移除 `-rdevice` 参数（用于还原）。
    public static func removingVulkan(_ options: String?) -> String {
        removingRDevice(tokenize(options ?? "")).joined(separator: " ")
    }

    static func removingRDevice(_ tokens: [String]) -> [String] {
        var out: [String] = []
        var skipNext = false
        for tok in tokens {
            if skipNext { skipNext = false; continue }
            if tok == "-rdevice" { skipNext = true; continue }
            out.append(tok)
        }
        return out
    }

    /// 通过 Steam URL 启动并附带参数：`steam://run/227300//-rdevice vk/`
    public static func launchURL(extraArgs: [String] = vulkanArgs) -> URL? {
        let args = extraArgs.joined(separator: " ")
        let encoded = args.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? args
        return URL(string: "steam://run/\(GamePaths.steamAppID)//\(encoded)/")
    }
}
