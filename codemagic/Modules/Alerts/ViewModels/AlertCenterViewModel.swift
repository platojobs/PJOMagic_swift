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

        var level: ScanLogLevel? {
            switch self {
            case .all: return nil
            case .alert: return .warning
            case .info: return .info
            }
        }

        var title: String {
            switch self {
            case .all: return L10n.t("alerts.filter.all")
            case .alert: return L10n.t("alerts.filter.alert")
            case .info: return L10n.t("alerts.filter.info")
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

    var onChange: (() -> Void)?
    var onCleared: (() -> Void)?

    private let store: ScanLogStore
    private let now: () -> Date
    private let calendar: Calendar
    private let pageSize: Int

    init(
        store: ScanLogStore,
        pageSize: Int = 50,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.pageSize = pageSize
        self.calendar = calendar
        self.now = now
    }

    var isEmpty: Bool { entries.isEmpty }

    /// 清空按钮按全部告警记录判断，不受当前筛选影响。
    var canClear: Bool { totalCount > 0 }

    /// 当前筛选下的空态与「全部」空态使用不同文案。
    var isFilteredEmpty: Bool { isEmpty && filter != .all }

    func reload() {
        isLoading = true
        do {
            let page = try store.fetchRuleAlerts(level: filter.level, limit: pageSize + 1, offset: 0)
            hasMore = page.count > pageSize
            entries = Array(page.prefix(pageSize))
            totalCount = try store.countRuleAlerts()
            lastErrorMessage = nil
        } catch {
            entries = []
            hasMore = false
            totalCount = 0
            lastErrorMessage = L10n.f("alerts.loadFailed", String(describing: error))
        }
        isLoading = false
        onChange?()
    }

    func loadMore() {
        guard hasMore, !isLoading else { return }
        isLoading = true
        do {
            let page = try store.fetchRuleAlerts(
                level: filter.level,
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

    private func dayTitle(for day: Date) -> String {
        let today = calendar.startOfDay(for: now())
        if day == today { return L10n.t("alerts.day.today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), day == yesterday {
            return L10n.t("alerts.day.yesterday")
        }
        return AppDateFormat.day(day)
    }
}
