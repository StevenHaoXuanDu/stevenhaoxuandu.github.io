#if os(macOS)
import AppKit
import Carbon.HIToolbox
import CoreGraphics
import ETS2Core
import ImageIO
import UniformTypeIdentifiers

/// Photo Mode 黑图修复：分析 / 无损修复 / Vulkan 抓拍。
enum PhotoFixer {
    // MARK: 分析

    /// 读取原始像素字节分析图片（不经过预乘绘制，避免 Alpha=0 时颜色被清零而误判）。
    static func analyze(_ url: URL) -> PhotoStats? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = img.width, h = img.height
        guard w > 0, h > 0 else { return nil }

        let ai = img.alphaInfo
        let hasAlpha = [.first, .last, .premultipliedFirst, .premultipliedLast].contains(ai)
        let premultiplied = ai == .premultipliedFirst || ai == .premultipliedLast

        if img.bitsPerComponent == 8, img.bitsPerPixel == 32 || img.bitsPerPixel == 24,
           let data = img.dataProvider?.data, let ptr = CFDataGetBytePtr(data) {
            let bpp = img.bitsPerPixel / 8
            let rowBytes = img.bytesPerRow
            let little = img.bitmapInfo.intersection(.byteOrderMask) == .byteOrder32Little
            // 逻辑通道顺序
            let alphaFirst = [.first, .premultipliedFirst, .noneSkipFirst].contains(ai)
            var alphaIndex: Int? = nil
            var colorIdx: [Int]
            if bpp == 4 {
                if alphaFirst { alphaIndex = 0; colorIdx = [1, 2, 3] } else { alphaIndex = 3; colorIdx = [0, 1, 2] }
                if little { alphaIndex = 3 - alphaIndex!; colorIdx = colorIdx.map { 3 - $0 } }
                if !hasAlpha { alphaIndex = nil }
            } else {
                colorIdx = [0, 1, 2]
            }
            var maxRGB = 0, maxA = 0
            var lumaSum = 0.0, n = 0
            // 最多采样约 40 万个像素
            let step = max(1, Int((Double(w * h) / 400_000).squareRoot()))
            var y = 0
            while y < h {
                let row = ptr + y * rowBytes
                var x = 0
                while x < w {
                    let p = row + x * bpp
                    let c0 = Int(p[colorIdx[0]]), c1 = Int(p[colorIdx[1]]), c2 = Int(p[colorIdx[2]])
                    maxRGB = max(maxRGB, c0, c1, c2)
                    lumaSum += 0.299 * Double(c0) + 0.587 * Double(c1) + 0.114 * Double(c2)
                    if let a = alphaIndex { maxA = max(maxA, Int(p[a])) }
                    n += 1
                    x += step
                }
                y += step
            }
            return PhotoStats(width: w, height: h, maxRGB: maxRGB, meanLuma: n > 0 ? lumaSum / Double(n) : 0,
                              hasAlpha: hasAlpha, maxAlpha: hasAlpha ? maxA : 255, premultiplied: premultiplied)
        }

        // 其他像素格式（16 位、灰度等）：忽略 Alpha 绘制到 RGBX 缓冲区再分析
        let tw = min(w, 512), th = max(1, h * tw / w)
        var buf = [UInt8](repeating: 0, count: tw * th * 4)
        guard let ctx = CGContext(data: &buf, width: tw, height: th, bitsPerComponent: 8, bytesPerRow: tw * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: tw, height: th))
        var maxRGB = 0, lumaSum = 0.0
        for i in stride(from: 0, to: buf.count, by: 4) {
            maxRGB = max(maxRGB, Int(buf[i]), Int(buf[i + 1]), Int(buf[i + 2]))
            lumaSum += 0.299 * Double(buf[i]) + 0.587 * Double(buf[i + 1]) + 0.114 * Double(buf[i + 2])
        }
        return PhotoStats(width: w, height: h, maxRGB: maxRGB, meanLuma: lumaSum / Double(tw * th),
                          hasAlpha: hasAlpha, maxAlpha: 255, premultiplied: premultiplied) // 此路径无法测量 Alpha，按不透明处理
    }

    // MARK: 修复

    /// 用同一份像素数据重新解释为“忽略 Alpha”的不透明图像（不复制、不改动颜色）。
    static func opaqueImage(_ img: CGImage) -> CGImage? {
        guard img.bitsPerComponent == 8, img.bitsPerPixel == 32, let provider = img.dataProvider else { return nil }
        let ai = img.alphaInfo
        if ai == .noneSkipFirst || ai == .noneSkipLast || ai == .none { return img }
        let skip: CGImageAlphaInfo = (ai == .first || ai == .premultipliedFirst) ? .noneSkipFirst : .noneSkipLast
        let info = CGBitmapInfo(rawValue: skip.rawValue).union(img.bitmapInfo.intersection(.byteOrderMask))
        return CGImage(width: img.width, height: img.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: img.bytesPerRow, space: img.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: info, provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }

    /// 缩略图（忽略 Alpha，Alpha 为 0 的照片也能看到实际内容）。
    static func opaqueThumbnail(_ url: URL, maxPixel: Int = 192) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let base = opaqueImage(img) ?? img
        let scale = min(1, Double(maxPixel) / Double(max(img.width, img.height)))
        let w = max(1, Int(Double(img.width) * scale)), h = max(1, Int(Double(img.height) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(base, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    enum RepairError: LocalizedError {
        case unsupported, writeFailed
        var errorDescription: String? {
            switch self {
            case .unsupported: return "这张图片的格式不支持无损修复。"
            case .writeFailed: return "写入修复后的图片失败。"
            }
        }
    }

    /// 无损修复 Alpha=0 的照片：保留原有像素，把 Alpha 标记为“忽略”（不透明），按原格式写回。原图先备份。
    static func repairTransparent(_ url: URL, backupDir: URL) throws {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
              img.bitsPerComponent == 8, img.bitsPerPixel == 32 else { throw RepairError.unsupported }
        guard let opaque = opaqueImage(img) else { throw RepairError.unsupported }

        try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let backup = backupDir.appendingPathComponent(url.lastPathComponent)
        if !FileManager.default.fileExists(atPath: backup.path) {
            try FileManager.default.copyItem(at: url, to: backup)
        }

        let type = CGImageSourceGetType(src) ?? (UTType.png.identifier as CFString)
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).fix")
        guard let dest = CGImageDestinationCreateWithURL(tmp as CFURL, type, 1, nil) else { throw RepairError.writeFailed }
        CGImageDestinationAddImage(dest, opaque, nil)
        guard CGImageDestinationFinalize(dest) else { throw RepairError.writeFailed }
        _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
    }

    // MARK: Vulkan 抓拍

    /// 屏幕录制权限（screencapture 需要）
    static var hasCapturePermission: Bool { CGPreflightScreenCaptureAccess() }

    @discardableResult
    static func requestCapturePermission() -> Bool { CGRequestScreenCaptureAccess() }

    /// 找到游戏的主窗口 ID（同一进程中面积最大的普通窗口）。
    static func gameWindowID(pid: pid_t) -> CGWindowID? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        var best: (CGWindowID, CGFloat)?
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? Int).map({ pid_t($0) }) == pid,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let num = w[kCGWindowNumber as String] as? Int,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
            let area = (b["Width"] ?? 0) * (b["Height"] ?? 0)
            if area > (best?.1 ?? 0) { best = (CGWindowID(num), area) }
        }
        return best?.0
    }

    /// 用系统截图（与 Vulkan 渲染无关）按原生像素抓取游戏窗口，保存为 PNG。
    static func captureGameWindow(pid: pid_t, to folder: URL) throws -> URL {
        guard let wid = gameWindowID(pid: pid) else {
            throw NSError(domain: "ETS2", code: 1, userInfo: [NSLocalizedDescriptionKey: "没有找到游戏窗口。"])
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let out = folder.appendingPathComponent(PhotoScanner.captureFileName())
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // -x 不播放快门声  -o 不带窗口阴影  -l 指定窗口
        p.arguments = ["-x", "-o", "-l\(wid)", "-t", "png", out.path]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0, FileManager.default.fileExists(atPath: out.path) else {
            throw NSError(domain: "ETS2", code: 2, userInfo: [NSLocalizedDescriptionKey: "系统截图失败（退出码 \(p.terminationStatus)）。请确认已在“系统设置 → 隐私与安全性 → 屏幕录制”中允许本工具。"])
        }
        return out
    }
}

/// 全局快捷键（Carbon RegisterEventHotKey，不需要辅助功能权限）。
final class GlobalHotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    /// 默认 ⌃⌥P
    init?(keyCode: UInt32 = UInt32(kVK_ANSI_P), modifiers: UInt32 = UInt32(controlKey | optionKey), action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue().action()
            return noErr
        }, 1, &spec, me, &handler)
        guard status == noErr else { return nil }
        let id = EventHotKeyID(signature: OSType(0x4554_5332), id: 1) // 'ETS2'
        guard RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr else {
            if let handler { RemoveEventHandler(handler) }
            return nil
        }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
#endif
