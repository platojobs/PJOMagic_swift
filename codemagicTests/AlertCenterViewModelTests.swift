import XCTest
@testable import codemagic

final class AlertCenterViewModelTests: XCTestCase {
    private var testDatabase: TestDatabase!
    private var store: ScanLogStore!
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var settingsStore: SettingsStore!

    private let calendar = Calendar.current

    private var fixedNow: Date {
        calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
            .addingTimeInterval(15 * 3600)
    }

    override func setUpWithError() throws {
        testDatabase = try TestDatabase()
        store = ScanLogStore(database: testDatabase.database)
        suiteName = "AlertCenterViewModelTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        settingsStore = SettingsStore(defaults: defaults)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        settingsStore = nil
        testDatabase?.cleanUp()
        testDatabase = nil
        store = nil
    }

    func testReloadKeepsRuleAlertsOnlyAndFiltersByLevel() throws {
        try append(level: .warning, message: "心率过高", at: fixedNow)
        try append(level: .warning, message: "电量过低", at: fixedNow.addingTimeInterval(-60))
        try append(level: .warning, message: "设备断开", at: fixedNow.addingTimeInterval(-120))
        try append(level: .info, message: "已恢复", at: fixedNow.addingTimeInterval(-180))
        try append(level: .info, message: "场景已执行", at: fixedNow.addingTimeInterval(-240))
        try append(category: .session, level: .warning, message: "扫描会话", at: fixedNow.addingTimeInterval(-300))

        let viewModel = AlertCenterViewModel(store: store, now: { self.fixedNow })
        viewModel.reload()

        XCTAssertEqual(viewModel.entries.count, 5)
        XCTAssertEqual(viewModel.totalCount, 5)
        XCTAssertTrue(viewModel.canClear)
        XCTAssertTrue(viewModel.sections.flatMap(\.entries).allSatisfy { $0.category == .rule })

        viewModel.updateFilter(.alert)
        XCTAssertEqual(viewModel.filter, .alert)
        XCTAssertEqual(viewModel.entries.count, 3)
        XCTAssertTrue(viewModel.entries.allSatisfy { $0.level == .warning })

        viewModel.updateFilter(.info)
        XCTAssertEqual(viewModel.entries.count, 2)
        XCTAssertTrue(viewModel.entries.allSatisfy { $0.level == .info })
        XCTAssertEqual(viewModel.totalCount, 5)
    }

    func testLoadMoreUsesDeterministicPagination() throws {
        for index in 0..<5 {
            try append(
                level: .warning,
                message: "告警 \(index)",
                at: fixedNow.addingTimeInterval(TimeInterval(-index * 60))
            )
        }

        let viewModel = AlertCenterViewModel(store: store, pageSize: 2, now: { self.fixedNow })
        viewModel.reload()
        XCTAssertEqual(viewModel.entries.map(\.message), ["告警 0", "告警 1"])
        XCTAssertTrue(viewModel.hasMore)

        viewModel.loadMore()
        XCTAssertEqual(viewModel.entries.map(\.message), ["告警 0", "告警 1", "告警 2", "告警 3"])
        XCTAssertTrue(viewModel.hasMore)

        viewModel.loadMore()
        XCTAssertEqual(viewModel.entries.count, 5)
        XCTAssertFalse(viewModel.hasMore)

        viewModel.loadMore()
        XCTAssertEqual(viewModel.entries.count, 5)
    }

    func testSectionsGroupByDayWithTodayAndYesterdayTitles() throws {
        let today = calendar.startOfDay(for: fixedNow)
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: today))
        let older = try XCTUnwrap(calendar.date(byAdding: .day, value: -3, to: today))

        try append(level: .warning, message: "今天较早", at: today.addingTimeInterval(9 * 3600))
        try append(level: .warning, message: "今天较晚", at: today.addingTimeInterval(10 * 3600))
        try append(level: .info, message: "昨天", at: yesterday.addingTimeInterval(12 * 3600))
        try append(level: .info, message: "更早", at: older.addingTimeInterval(8 * 3600))

        let viewModel = AlertCenterViewModel(store: store, now: { self.fixedNow })
        viewModel.reload()

        XCTAssertEqual(viewModel.sections.count, 3)
        XCTAssertEqual(viewModel.sections[0].title, L10n.t("alerts.day.today"))
        XCTAssertEqual(viewModel.sections[1].title, L10n.t("alerts.day.yesterday"))
        XCTAssertEqual(viewModel.sections[2].title, AppDateFormat.day(older))
        XCTAssertEqual(viewModel.sections[0].entries.map(\.message), ["今天较晚", "今天较早"])
    }

    func testClearAllRemovesOnlyRuleAlerts() throws {
        try append(level: .warning, message: "告警", at: fixedNow)
        try append(level: .info, message: "恢复", at: fixedNow.addingTimeInterval(-60))
        try append(category: .session, level: .info, message: "扫描日志", at: fixedNow)

        let viewModel = AlertCenterViewModel(store: store, now: { self.fixedNow })
        var cleared = false
        viewModel.onCleared = { cleared = true }
        viewModel.reload()
        XCTAssertEqual(viewModel.totalCount, 2)

        viewModel.clearAll()

        XCTAssertTrue(cleared)
        XCTAssertTrue(viewModel.entries.isEmpty)
        XCTAssertEqual(viewModel.totalCount, 0)
        XCTAssertFalse(viewModel.canClear)
        XCTAssertEqual(try store.fetchRecent().map(\.category), [.session])
    }

    func testFilteredEmptyStateKeepsTotalCount() throws {
        try append(level: .warning, message: "告警", at: fixedNow)
        try append(level: .warning, message: "告警 2", at: fixedNow.addingTimeInterval(-60))

        let viewModel = AlertCenterViewModel(store: store, now: { self.fixedNow })
        viewModel.reload()
        viewModel.updateFilter(.info)

        XCTAssertTrue(viewModel.isEmpty)
        XCTAssertTrue(viewModel.isFilteredEmpty)
        XCTAssertEqual(viewModel.totalCount, 2)
        XCTAssertTrue(viewModel.canClear)
    }

    func testFirstOpenEstablishesBaselineAndTreatsExistingAlertsAsRead() throws {
        try append(level: .warning, message: "旧告警", at: fixedNow.addingTimeInterval(-600))
        XCTAssertNil(settingsStore.alertsLastViewedAt)

        let viewModel = AlertCenterViewModel(
            store: store,
            now: { self.fixedNow },
            settingsStore: settingsStore
        )
        viewModel.reload()

        XCTAssertEqual(viewModel.unreadCount, 0)
        XCTAssertFalse(viewModel.hasUnread)
        XCTAssertFalse(viewModel.isUnread(viewModel.entries[0]))
        XCTAssertEqual(settingsStore.alertsLastViewedAt, fixedNow, "首次进入应写入基线，旧告警不提示未读")
    }

    func testUnreadCountsWarningsAfterBaselineAcrossFiltersAndPages() throws {
        settingsStore.alertsLastViewedAt = fixedNow.addingTimeInterval(-3600)
        try append(level: .warning, message: "未读 1", at: fixedNow.addingTimeInterval(-60))
        try append(level: .warning, message: "未读 2", at: fixedNow.addingTimeInterval(-120))
        try append(level: .warning, message: "已读", at: fixedNow.addingTimeInterval(-7200))
        try append(level: .info, message: "恢复记录", at: fixedNow.addingTimeInterval(-30))

        let viewModel = AlertCenterViewModel(
            store: store,
            pageSize: 2,
            now: { self.fixedNow },
            settingsStore: settingsStore
        )
        viewModel.reload()
        XCTAssertEqual(viewModel.entries.count, 2, "分页只加载首页")
        XCTAssertEqual(viewModel.unreadCount, 2, "未读计数不受分页影响，且只统计 warning")

        viewModel.updateFilter(.alert)
        XCTAssertEqual(viewModel.unreadCount, 2)

        viewModel.updateFilter(.info)
        XCTAssertEqual(viewModel.unreadCount, 2, "未读计数不随筛选变化")
        XCTAssertTrue(viewModel.entries.allSatisfy { !viewModel.isUnread($0) }, "info 记录不计为未读")
    }

    func testMarkAllReadPersistsAndClearsUnread() throws {
        settingsStore.alertsLastViewedAt = fixedNow.addingTimeInterval(-3600)
        try append(level: .warning, message: "未读", at: fixedNow.addingTimeInterval(-60))

        let viewModel = AlertCenterViewModel(
            store: store,
            now: { self.fixedNow },
            settingsStore: settingsStore
        )
        var markedRead = false
        viewModel.onMarkedRead = { markedRead = true }
        viewModel.reload()
        XCTAssertEqual(viewModel.unreadCount, 1)
        XCTAssertTrue(viewModel.isUnread(viewModel.entries[0]))

        viewModel.markAllRead()

        XCTAssertTrue(markedRead)
        XCTAssertEqual(viewModel.unreadCount, 0)
        XCTAssertFalse(viewModel.isUnread(viewModel.entries[0]))
        XCTAssertEqual(settingsStore.alertsLastViewedAt, fixedNow)

        let reopened = AlertCenterViewModel(
            store: store,
            now: { self.fixedNow.addingTimeInterval(60) },
            settingsStore: settingsStore
        )
        reopened.reload()
        XCTAssertEqual(reopened.unreadCount, 0, "重新进入应读取持久化的已读基线")
    }

    func testClearAllMarksBaselineAndResetsUnread() throws {
        settingsStore.alertsLastViewedAt = fixedNow.addingTimeInterval(-3600)
        try append(level: .warning, message: "未读", at: fixedNow.addingTimeInterval(-60))

        let viewModel = AlertCenterViewModel(
            store: store,
            now: { self.fixedNow },
            settingsStore: settingsStore
        )
        viewModel.reload()
        XCTAssertEqual(viewModel.unreadCount, 1)

        viewModel.clearAll()

        XCTAssertEqual(viewModel.unreadCount, 0)
        XCTAssertEqual(settingsStore.alertsLastViewedAt, fixedNow, "清空后应同步已读基线")
    }

    func testUnreadFilterShowsOnlyWarningsAfterBaselineAndPaginates() throws {
        settingsStore.alertsLastViewedAt = fixedNow.addingTimeInterval(-3600)
        try append(level: .warning, message: "未读 1", at: fixedNow.addingTimeInterval(-60))
        try append(level: .warning, message: "未读 2", at: fixedNow.addingTimeInterval(-120))
        try append(level: .warning, message: "未读 3", at: fixedNow.addingTimeInterval(-180))
        try append(level: .warning, message: "已读", at: fixedNow.addingTimeInterval(-7200))
        try append(level: .info, message: "恢复记录", at: fixedNow.addingTimeInterval(-30))

        let viewModel = AlertCenterViewModel(
            store: store,
            pageSize: 2,
            now: { self.fixedNow },
            settingsStore: settingsStore
        )
        viewModel.reload()
        viewModel.updateFilter(.unread)

        XCTAssertEqual(viewModel.entries.map(\.message), ["未读 1", "未读 2"])
        XCTAssertTrue(viewModel.hasMore)
        XCTAssertEqual(viewModel.unreadCount, 3)
        XCTAssertTrue(viewModel.entries.allSatisfy { $0.level == .warning && viewModel.isUnread($0) })

        viewModel.loadMore()
        XCTAssertEqual(viewModel.entries.map(\.message), ["未读 1", "未读 2", "未读 3"])
        XCTAssertFalse(viewModel.hasMore)
        XCTAssertEqual(viewModel.totalCount, 5, "清空判断仍按全部告警")
    }

    func testUnreadFilterWithoutBaselineIsEmpty() throws {
        try append(level: .warning, message: "告警", at: fixedNow.addingTimeInterval(-60))
        let viewModel = AlertCenterViewModel(store: store, now: { self.fixedNow })

        viewModel.reload()
        viewModel.updateFilter(.unread)

        XCTAssertTrue(viewModel.entries.isEmpty)
        XCTAssertEqual(viewModel.unreadCount, 0)
        XCTAssertTrue(viewModel.isFilteredEmpty)
    }

    func testMarkAllReadClearsUnreadFilterList() throws {
        settingsStore.alertsLastViewedAt = fixedNow.addingTimeInterval(-3600)
        try append(level: .warning, message: "未读", at: fixedNow.addingTimeInterval(-60))

        let viewModel = AlertCenterViewModel(
            store: store,
            now: { self.fixedNow },
            settingsStore: settingsStore
        )
        viewModel.reload()
        viewModel.updateFilter(.unread)
        XCTAssertEqual(viewModel.entries.count, 1)

        viewModel.markAllRead()

        XCTAssertTrue(viewModel.entries.isEmpty, "未读筛选下标记已读后列表应立即清空")
        XCTAssertEqual(viewModel.unreadCount, 0)
        XCTAssertEqual(settingsStore.alertsLastViewedAt, fixedNow)
    }

    // MARK: - Helpers

    @discardableResult
    private func append(
        category: ScanLogCategory = .rule,
        level: ScanLogLevel,
        message: String,
        at date: Date
    ) throws -> ScanLogEntry {
        let entry = ScanLogEntry(
            occurredAt: date,
            category: category,
            level: level,
            message: message,
            updatedAt: date
        )
        try store.append(entry)
        return entry
    }
}
