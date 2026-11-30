import Foundation

/// 告警中心：规则 / 场景告警记录，支持按级别筛选、按天分组与分页。
///
/// 数据只来自本机 `scan_logs` 中 `category = rule` 的记录，不查询云端；
/// 扫描与同步日志仍留在「我的 → 本地扫描日志」，清空这里不会影响它们。
final class AlertCenterViewModel {
    enum Filter: Int, CaseIterable {
        case all
        case alert
        case info
        case unread

        var level: ScanLogLevel? {
            switch self {
            case .all: return nil
            case .alert, .unread: return .warning
            case .info: return .info
            }
        }

        var title: String {
            switch self {
            case .all: return L10n.t("alerts.filter.all")
            case .alert: return L10n.t("alerts.filter.alert")
            case .info: return L10n.t("alerts.filter.info")
            case .unread: return L10n.t("alerts.filter.unread")
            }
        }
    }

    struct DaySection: Equatable {
        let day: Date
        let title: String
        let entries: [ScanLogEntry]
    }

    private(set) var entries: [ScanLogEntry] = []
    private(set) var filter: Filter = .all
    private(set) var totalCount = 0
    private(set) var hasMore = false
    private(set) var isLoading = false
    private(set) var lastErrorMessage: String?
    /// 上次标记已读之后新增的告警条数（仅 warning，与首页今日告警口径一致）。
    private(set) var unreadCount = 0

    var onChange: (() -> Void)?
    var onCleared: (() -> Void)?
    var onMarkedRead: (() -> Void)?

    private let store: ScanLogStore
    private let settingsStore: SettingsStore?
    private let now: () -> Date
    private let calendar: Calendar
    private let pageSize: Int
    private var readCutoff: Date?

    init(
        store: ScanLogStore,
        pageSize: Int = 50,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init,
        settingsStore: SettingsStore? = nil
    ) {
        self.store = store
        self.pageSize = pageSize
        self.calendar = calendar
        self.now = now
        self.settingsStore = settingsStore
    }

    var isEmpty: Bool { entries.isEmpty }

    var hasUnread: Bool { unreadCount > 0 }

    /// 清空按钮按全部告警记录判断，不受当前筛选影响。
    var canClear: Bool { totalCount > 0 }

    /// 当前筛选下的空态与「全部」空态使用不同文案。
    var isFilteredEmpty: Bool { isEmpty && filter != .all }

    func reload() {
        isLoading = true
        do {
            readCutoff = resolveReadCutoff()
            unreadCount = try currentUnreadCount()
            if filter == .unread, readCutoff == nil {
                // 尚未建立已读基线（无设置存储或首次进入前）：没有可判定的未读。
                entries = []
                hasMore = false
            } else {
                let page = try store.fetchRuleAlerts(
                    level: filter.level,
                    since: filter == .unread ? readCutoff : nil,
                    limit: pageSize + 1,
                    offset: 0
                )
                hasMore = page.count > pageSize
                entries = Array(page.prefix(pageSize))
            }
            totalCount = try store.countRuleAlerts()
            lastErrorMessage = nil
        } catch {
            entries = []
            hasMore = false
            totalCount = 0
            unreadCount = 0
            lastErrorMessage = L10n.f("alerts.loadFailed", String(describing: error))
        }
        isLoading = false
        onChange?()
    }

    /// 未读判定：标记已读时间之后触发的告警（仅 warning）。
    /// 无设置存储或尚未建立基线时不标记未读，保持旧行为。
    func isUnread(_ entry: ScanLogEntry) -> Bool {
        guard entry.level == .warning, let readCutoff else { return false }
        return entry.occurredAt >= readCutoff
    }

    /// 标记全部已读：记录当前时间并清零未读，持久化到设置。
    func markAllRead() {
        guard let settingsStore else { return }
        let timestamp = now()
        settingsStore.alertsLastViewedAt = timestamp
        readCutoff = timestamp
        unreadCount = 0
        if filter == .unread {
            // 未读筛选下标记已读后应立刻清空列表，而不是留下已读行。
            reload()
        } else {
            onChange?()
        }
        onMarkedRead?()
    }

    func loadMore() {
        guard hasMore, !isLoading else { return }
        isLoading = true
        do {
            let page = try store.fetchRuleAlerts(
                level: filter.level,
                since: filter == .unread ? readCutoff : nil,
                limit: pageSize + 1,
                offset: entries.count
            )
            hasMore = page.count > pageSize
            entries.append(contentsOf: page.prefix(pageSize))
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = L10n.f("alerts.loadFailed", String(describing: error))
        }
        isLoading = false
        onChange?()
    }

    func updateFilter(_ newFilter: Filter) {
        guard newFilter != filter else { return }
        filter = newFilter
        reload()
    }

    /// 清空全部告警记录（不只当前筛选）；扫描 / 同步日志不受影响。
    func clearAll() {
        do {
            try store.softDeleteRuleAlerts()
            entries = []
            totalCount = 0
            hasMore = false
            unreadCount = 0
            // 清空即视为全部已读，避免下次进入仍提示未读。
            if let settingsStore {
                let timestamp = now()
                settingsStore.alertsLastViewedAt = timestamp
                readCutoff = timestamp
            }
            lastErrorMessage = nil
            onCleared?()
        } catch {
            lastErrorMessage = L10n.f("alerts.clearFailed", String(describing: error))
        }
        onChange?()
    }

    /// 按自然日分组，日期倒序；同一分组内保持查询的倒序结果。
    var sections: [DaySection] {
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.occurredAt) }
        return grouped.keys.sorted(by: >).map { day in
            DaySection(day: day, title: dayTitle(for: day), entries: grouped[day] ?? [])
        }
    }

    /// 首次进入且没有基线时，把当前已有告警视为已读并落盘。
    private func resolveReadCutoff() -> Date? {
        guard let settingsStore else { return nil }
        if let stored = settingsStore.alertsLastViewedAt { return stored }
        let timestamp = now()
        settingsStore.alertsLastViewedAt = timestamp
        return timestamp
    }

    private func currentUnreadCount() throws -> Int {
        guard let readCutoff else { return 0 }
        return try store.countRuleAlerts(since: readCutoff)
    }

    private func dayTitle(for day: Date) -> String {
        let today = calendar.startOfDay(for: now())
        if day == today { return L10n.t("alerts.day.today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), day == yesterday {
            return L10n.t("alerts.day.yesterday")
        }
        return AppDateFormat.day(day)
    }
}
