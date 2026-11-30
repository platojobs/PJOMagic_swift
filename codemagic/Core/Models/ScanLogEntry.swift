import Foundation

/// 本地扫描日志分类。
enum ScanLogCategory: String, Codable, CaseIterable {
    case session
    case device
    case rule
    case sync
    case reading

    var title: String {
        switch self {
        case .session: return L10n.t("log.category.scan")
        case .device: return L10n.t("log.category.device")
        case .rule: return L10n.t("log.category.rule")
        case .sync: return L10n.t("log.category.sync")
        case .reading: return L10n.t("log.category.reading")
        }
    }
}

enum ScanLogLevel: String, Codable {
    case info
    case warning

    /// 告警中心列表里的级别标签；warning 是规则 / 场景触发，info 是恢复或其他记录。
    var title: String {
        switch self {
        case .warning: return L10n.t("alerts.level.alert")
        case .info: return L10n.t("alerts.level.info")
        }
    }
}

/// 一条本地扫描日志，参与同步字段与业务表一致。
struct ScanLogEntry: Identifiable, Equatable {
    let id: UUID
    let occurredAt: Date
    let category: ScanLogCategory
    let level: ScanLogLevel
    let message: String
    var updatedAt: Date
    var deletedAt: Date?
    var syncState: SyncState

    init(
        id: UUID = UUID(),
        occurredAt: Date = Date(),
        category: ScanLogCategory,
        level: ScanLogLevel = .info,
        message: String,
        updatedAt: Date = Date(),
        deletedAt: Date? = nil,
        syncState: SyncState = .pending
    ) {
        self.id = id
        self.occurredAt = occurredAt
        self.category = category
        self.level = level
        self.message = message
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
        self.syncState = syncState
    }
}
