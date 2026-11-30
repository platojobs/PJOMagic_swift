import XCTest
@testable import codemagic

final class AlertCenterViewModelTests: XCTestCase {
    private var testDatabase: TestDatabase!
    private var store: ScanLogStore!

    private let calendar = Calendar.current

    private var fixedNow: Date {
        calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
            .addingTimeInterval(15 * 3600)
    }

    override func setUpWithError() throws {
        testDatabase = try TestDatabase()
        store = ScanLogStore(database: testDatabase.database)
    }

    override func tearDownWithError() throws {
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
