import Foundation

/// Photo Mode / 截图“黑图”检测。
///
/// Vulkan 渲染器下，游戏内拍照偶尔得到全黑图片，而系统截图工具拍到的画面正常，
/// 说明画面本身渲染正确，问题出在游戏自己的回读/保存环节。常见两种情况：
/// 1. **Alpha 通道为 0**：像素颜色其实完整保存了，只是透明度全为 0，看图软件显示为黑色或透明。可以无损修复。
/// 2. **颜色数据本身全为 0**：回读到的是空缓冲区，文件里没有画面，无法从文件恢复，只能用系统截图（Vulkan 抓拍）代替。
public struct PhotoStats: Equatable {
    public var width: Int
    public var height: Int
    /// 采样像素中 R/G/B 的最大值（0–255）
    public var maxRGB: Int
    /// 平均亮度（0–255）
    public var meanLuma: Double
    /// 图片是否带有真正的 Alpha 通道（不是 skip/none）
    public var hasAlpha: Bool
    /// 采样像素中 Alpha 的最大值（0–255）
    public var maxAlpha: Int
    /// Alpha 是否为预乘格式（预乘时 Alpha=0 意味着颜色也被清零）
    public var premultiplied: Bool

    public init(width: Int, height: Int, maxRGB: Int, meanLuma: Double, hasAlpha: Bool, maxAlpha: Int, premultiplied: Bool = false) {
        self.width = width
        self.height = height
        self.maxRGB = maxRGB
        self.meanLuma = meanLuma
        self.hasAlpha = hasAlpha
        self.maxAlpha = maxAlpha
        self.premultiplied = premultiplied
    }
}

public enum PhotoVerdict: String, Equatable {
    case ok = "正常"
    case transparent = "Alpha 为 0（可修复）"
    case black = "全黑（无画面数据）"
    case unreadable = "无法读取"

    public var repairable: Bool { self == .transparent }
}

public struct PhotoRecord: Identifiable, Equatable {
    public var id: String { url.path }
    public var url: URL
    public var modified: Date
    public var stats: PhotoStats?
    public var verdict: PhotoVerdict
    public var repaired = false

    public init(url: URL, modified: Date, stats: PhotoStats?) {
        self.url = url
        self.modified = modified
        self.stats = stats
        verdict = PhotoScanner.verdict(stats)
    }
}

public enum PhotoScanner {
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "tga", "bmp", "tif", "tiff"]
    /// 扫描时跳过的子目录（模组、缓存等不会放照片）
    public static let skippedDirs: Set<String> = ["mod", "cache", "shader", "shaders", "steam_shader_cache"]

    /// 颜色最大值不超过该阈值视为“黑”（允许 JPEG 压缩噪声）
    public static let blackThreshold = 4

    public static func verdict(_ s: PhotoStats?) -> PhotoVerdict {
        guard let s, s.width > 0, s.height > 0 else { return .unreadable }
        if s.maxRGB <= blackThreshold { return .black }
        if s.hasAlpha && !s.premultiplied && s.maxAlpha == 0 { return .transparent }
        return .ok
    }

    /// 在游戏用户目录下查找图片（截图、照片相册等），按修改时间从新到旧排列。
    /// 游戏版本不同时照片的保存位置可能不同，所以按扩展名递归查找，而不是写死路径。
    public static func imageFiles(under root: URL, since: Date? = nil, maxDepth: Int = 4, limit: Int = 300) -> [(URL, Date)] {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                                    options: [.skipsHiddenFiles]) else { return [] }
        var found: [(URL, Date)] = []
        for case let url as URL in e {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            if values?.isDirectory == true {
                if skippedDirs.contains(url.lastPathComponent.lowercased()) || e.level >= maxDepth { e.skipDescendants() }
                continue
            }
            guard imageExtensions.contains(url.pathExtension.lowercased()) else { continue }
            let date = values?.contentModificationDate ?? .distantPast
            if let since, date <= since { continue }
            found.append((url, date))
        }
        found.sort { $0.1 > $1.1 }
        return Array(found.prefix(limit))
    }

    /// Vulkan 抓拍文件名：ets2_vk_20261129_101530.png
    public static func captureFileName(date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd_HHmmss"
        return "ets2_vk_\(f.string(from: date)).png"
    }
}
