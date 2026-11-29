import Foundation

public struct BackupManifest: Codable, Equatable, Identifiable {
    public struct FileEntry: Codable, Equatable {
        public var originalPath: String
        public var storedName: String
        /// 优化前文件是否存在；不存在则还原时删除。
        public var existed: Bool
    }

    public struct LaunchOptionEntry: Codable, Equatable {
        public var vdfPath: String
        /// 优化前的启动选项（nil 表示原本未设置）
        public var original: String?
    }

    public var id: String
    public var created: Date
    public var profile: String
    public var note: String
    public var files: [FileEntry]
    public var launchOptions: [LaunchOptionEntry]
}

/// 优化前自动备份；支持一键还原到任意一次备份。
/// 存储位置：`~/Library/Application Support/ETS2MacOptimizer/backups/<时间戳>/`
public struct BackupManager {
    public let root: URL
    public var maxBackups = 15
    private var fm: FileManager { .default }

    public init(toolData: URL) {
        root = toolData.appendingPathComponent("backups", isDirectory: true)
    }

    static let idFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// 创建一次备份：复制文件并记录启动选项原值。
    @discardableResult
    public func createBackup(files: [URL], launchOptions: [(URL, String?)], profile: String, note: String) throws -> BackupManifest {
        let now = Date()
        let id = Self.idFormatter.string(from: now)
        let dir = root.appendingPathComponent(id, isDirectory: true)
        let store = dir.appendingPathComponent("files", isDirectory: true)
        try fm.createDirectory(at: store, withIntermediateDirectories: true)

        var entries: [BackupManifest.FileEntry] = []
        for (i, url) in files.enumerated() {
            let stored = "\(i)-\(url.lastPathComponent)"
            let exists = fm.fileExists(atPath: url.path)
            if exists {
                try fm.copyItem(at: url, to: store.appendingPathComponent(stored))
            }
            entries.append(.init(originalPath: url.path, storedName: stored, existed: exists))
        }
        let manifest = BackupManifest(
            id: id, created: now, profile: profile, note: note, files: entries,
            launchOptions: launchOptions.map { .init(vdfPath: $0.0.path, original: $0.1) })
        try Self.encoder.encode(manifest).write(to: dir.appendingPathComponent("manifest.json"), options: .atomic)
        try prune()
        return manifest
    }

    /// 按时间倒序列出备份。
    public func list() -> [BackupManifest] {
        guard let dirs = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        return dirs.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("manifest.json")) else { return nil }
            return try? Self.decoder.decode(BackupManifest.self, from: data)
        }.sorted { $0.id > $1.id }
    }

    /// 最早的一次备份 = 本工具第一次修改前的原始状态，永不自动删除。
    public var original: BackupManifest? { list().last }

    public func storedFile(_ manifest: BackupManifest, _ entry: BackupManifest.FileEntry) -> URL {
        root.appendingPathComponent(manifest.id).appendingPathComponent("files").appendingPathComponent(entry.storedName)
    }

    /// 还原备份中的文件（启动选项由 Optimizer 处理，因为需要检查 Steam 状态）。
    public func restoreFiles(_ manifest: BackupManifest) throws {
        // 先校验，再动手，避免还原到一半
        for e in manifest.files where e.existed {
            let src = storedFile(manifest, e)
            guard fm.fileExists(atPath: src.path) else {
                throw OptimizerError.backupCorrupted("缺少 \(e.storedName)")
            }
        }
        for e in manifest.files {
            let dst = URL(fileURLWithPath: e.originalPath)
            if e.existed {
                let src = storedFile(manifest, e)
                let tmp = dst.deletingLastPathComponent().appendingPathComponent(".\(dst.lastPathComponent).restore-tmp")
                try? fm.removeItem(at: tmp)
                try fm.copyItem(at: src, to: tmp)
                // rename(2) 在同一卷上是原子替换，不会留下半写的文件
                if rename(tmp.path, dst.path) != 0 {
                    try? fm.removeItem(at: tmp)
                    throw OptimizerError.backupCorrupted("无法写回 \(dst.path)（errno \(errno)）")
                }
            } else if fm.fileExists(atPath: dst.path) {
                try fm.removeItem(at: dst)
            }
        }
    }

    public func delete(_ manifest: BackupManifest) throws {
        try fm.removeItem(at: root.appendingPathComponent(manifest.id))
    }

    /// 保留最近 maxBackups 份 + 最早的原始备份。
    func prune() throws {
        let all = list()
        guard all.count > maxBackups else { return }
        let keepOriginal = all.last
        for m in all.dropFirst(maxBackups - 1) where m.id != keepOriginal?.id {
            try? delete(m)
        }
    }
}
