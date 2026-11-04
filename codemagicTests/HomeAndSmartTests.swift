import XCTest
@testable import codemagic

final class HomeViewModelTests: XCTestCase {
    @MainActor
    func testExecuteScenePersistsActivity() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let store = JSONItemStore(fileURL: directory.fileURL(named: "items.json"))
        let activityViewModel = ContentViewModel(store: store)
        let viewModel = HomeViewModel(
            service: MockHomeService(summaryProvider: { .empty }),
            activityViewModel: activityViewModel
        )

        let scene = try XCTUnwrap(viewModel.scenes.first)
        viewModel.executeScene(scene)

        XCTAssertEqual(viewModel.recentItems.count, 1)
        XCTAssertEqual(try store.load().count, 1)
        XCTAssertEqual(try store.load().first?.title, "执行场景 · \(scene.name)")
    }

    @MainActor
    func testRecentItemsLimitedToThree() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let store = JSONItemStore(fileURL: directory.fileURL(named: "items.json"))
        let activityViewModel = ContentViewModel(store: store)
        for index in 0..<4 {
            activityViewModel.addItem(title: "动态 \(index)", subtitle: "")
        }

        let viewModel = HomeViewModel(
            service: MockHomeService(summaryProvider: { .empty }),
            activityViewModel: activityViewModel
        )

        XCTAssertEqual(viewModel.recentItems.count, 3)
    }

    @MainActor
    func testRefreshSummaryReadsInjectedSnapshot() throws {
        var summary = HomeSummary(
            deviceCount: 5,
            onlineDeviceCount: 4,
            enabledRuleCount: 2,
            promotionCount: 3,
            activityCount: 1,
            notificationsEnabled: true
        )
        let service = MockHomeService(summaryProvider: { summary })
        let viewModel = HomeViewModel(
            service: service,
            activityViewModel: ContentViewModel(store: InMemoryItemStore())
        )
        XCTAssertEqual(viewModel.summary, summary)

        summary = HomeSummary(
            deviceCount: 6,
            onlineDeviceCount: 5,
            enabledRuleCount: 3,
            promotionCount: 4,
            activityCount: 2,
            notificationsEnabled: false
        )
        viewModel.refreshSummary()
        XCTAssertEqual(viewModel.summary, summary)
    }
}

final class SmartViewModelTests: XCTestCase {
    @MainActor
    func testFirstLaunchSeedsRulesAndPersists() {
        let store = InMemoryAutomationRuleStore()
        let viewModel = SmartViewModel(store: store)

        XCTAssertEqual(viewModel.rules.count, AutomationRule.samples.count)
        XCTAssertEqual(store.rules.count, AutomationRule.samples.count)
        XCTAssertEqual(store.saveCount, 1)
    }

    @MainActor
    func testToggleRulePersists() {
        let store = InMemoryAutomationRuleStore()
        let viewModel = SmartViewModel(store: store)
        let rule = viewModel.rules[0]

        viewModel.setEnabled(false, forRuleID: rule.id)

        XCTAssertFalse(viewModel.rules[0].isEnabled)
        XCTAssertEqual(store.rules.first(where: { $0.id == rule.id })?.isEnabled, false)
        XCTAssertTrue(store.saveCount > 1)
    }

    @MainActor
    func testAddedRuleSurvivesNewViewModel() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let store = JSONAutomationRuleStore(fileURL: directory.fileURL(named: "rules.json"))

        let first = SmartViewModel(store: store, seedRules: [])
        let added = try XCTUnwrap(first.addRule(
            name: "  起床开窗帘  ",
            triggerDescription: "每天 07:00",
            actionDescription: "打开窗帘"
        ))
        XCTAssertEqual(added.name, "起床开窗帘")

        let second = SmartViewModel(store: store, seedRules: [])
        XCTAssertEqual(second.rules.count, 1)
        XCTAssertEqual(second.rules.first?.id, added.id)
    }

    @MainActor
    func testCorruptedRuleFileIsBackedUpAndFallsBackToSeeds() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let fileURL = directory.fileURL(named: "rules.json")
        try Data("not json".utf8).write(to: fileURL)

        let viewModel = SmartViewModel(
            store: JSONAutomationRuleStore(fileURL: fileURL),
            seedRules: AutomationRule.samples
        )

        XCTAssertEqual(viewModel.rules.count, AutomationRule.samples.count)
        // 损坏文件被归档后，视图模型重新写入种子数据，原路径恢复为可用 JSON。
        let reloaded = try JSONAutomationRuleStore(fileURL: fileURL).load()
        XCTAssertEqual(reloaded.count, AutomationRule.samples.count)
        let backup = try XCTUnwrap(
            FileManager.default.contentsOfDirectory(atPath: directory.url.path)
                .first { $0.contains("rules-corrupt-") }
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.fileURL(named: backup).path))
    }

    @MainActor
    func testRemoveRulePersists() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let store = JSONAutomationRuleStore(fileURL: directory.fileURL(named: "rules.json"))
        let viewModel = SmartViewModel(store: store, seedRules: [])
        viewModel.addRule(name: "临时规则", triggerDescription: "手动", actionDescription: "无")
        let id = try XCTUnwrap(viewModel.rules.first?.id)

        viewModel.removeRule(withID: id)

        XCTAssertTrue(viewModel.rules.isEmpty)
        XCTAssertTrue(try store.load().isEmpty)
    }
}
