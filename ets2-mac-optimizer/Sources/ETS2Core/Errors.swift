import Foundation

public enum OptimizerError: LocalizedError, Equatable {
    case gameNotFound
    case userDataNotFound(String)
    case unreadableFile(String)
    case gameRunning
    case steamRunning
    case vdfParse(String)
    case steamUserNotFound
    case noBackup
    case backupCorrupted(String)

    public var errorDescription: String? {
        switch self {
        case .gameNotFound:
            return "未找到《欧洲卡车模拟2》的游戏程序。请确认已通过 Steam 安装，或手动选择游戏位置。"
        case let .userDataNotFound(p):
            return "未找到游戏用户数据目录：\(p)\n请至少启动一次游戏并正常退出后再试。"
        case let .unreadableFile(p):
            return "无法读取文件：\(p)"
        case .gameRunning:
            return "游戏正在运行。游戏退出时会覆盖 config.cfg，请先退出游戏再优化或还原。"
        case .steamRunning:
            return "Steam 正在运行。Steam 退出时会覆盖启动选项文件，请先完全退出 Steam（菜单栏 Steam → 退出）。"
        case let .vdfParse(m):
            return "解析 Steam 配置失败：\(m)"
        case .steamUserNotFound:
            return "未找到 Steam 用户配置（userdata/*/config/localconfig.vdf）。请先登录 Steam 一次。"
        case .noBackup:
            return "没有可用的备份。"
        case let .backupCorrupted(m):
            return "备份不完整或已损坏：\(m)"
        }
    }
}
