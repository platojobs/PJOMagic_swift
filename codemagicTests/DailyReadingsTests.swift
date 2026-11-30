import UserNotifications
import XCTest
@testable import codemagic

/// 今日读数：契约解码、本地日期、请求参数、首页展示 / 节流 / 换家庭。
final class DailyReadingsTests: XCTestCase {
    private let baseURL = URL(string: "http://127.0.0.1:8080")!
    private let callbackQueue = DispatchQueue(label: "DailyReadingsTests.callback")

    private var testDatabase: TestDatabase!
    private var database: SQLiteDatabase!
    private var deviceStore: SavedDeviceStore!
    private var roomStore: RoomStore!
    private var householdStore: HouseholdStore!
    private var metadata: SyncMetadataStore!
    private var settings: SettingsStore!
    private var settingsSuiteName: String!
    private var defaultsSuiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        testDatabase = try TestDatabase()
        database = testDatabase.database
        deviceStore = SavedDeviceStore(database: database)
        roomStore = RoomStore(database: database)
        householdStore = HouseholdStore(database: database)
        let settingsSuite = "daily-tests-settings-\(UUID().uuidString)"
        settingsSuiteName = settingsSuite
        settings = SettingsStore(defaults: UserDefaults(suiteName: settingsSuite)!)
        let defaultsSuite = "daily-tests-defaults-\(UUID().uuidString)"
        defaultsSuiteName = defaultsSuite
        metadata = SyncMetadataStore(defaults: UserDefaults(suiteName: defaultsSuite)!)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: settingsSuiteName)
        UserDefaults().removePersistentDomain(forName: defaultsSuiteName)
        testDatabase?.cleanUp()
        testDatabase = nil
        super.tearDown()
    }

    // MARK: - 解码

    func testDecodesSummaryWithUnitMappingAndUnknownMetric() throws {
        let json = """
        {
          "scope": "account",
          "householdId": null,
          "date": "2026-11-29",
          "timezone": "Asia/Shanghai",
          "windowStart": "2026-11-28T16:00:00Z",
          "windowEnd": "2026-11-29T16:00:00Z",
          "items": [
            {"metric":"temperature_celsius","unit":"celsius","count":96,"deviceCount":2,
             "min":18.2,"max":26.7,"avg":22.9,"last":23.1,"lastAt":"2026-11-29T10:15:00Z"},
            {"metric":"custom_metric","unit":"ppm","count":48,"deviceCount":1,
             "min":400,"max":900,"avg":500.2,"last":480,"lastAt":"2026-11-29T10:12:00Z"}
          ]
        }
        """
        let summary = try JSONDecoder().decode(DailyReadingsSummary.self, from: Data(json.utf8))

        XCTAssertEqual(summary.scope, .account)
        XCTAssertNil(summary.householdID)
        XCTAssertEqual(summary.date, "2026-11-29")
        XCTAssertEqual(summary.timezone, "Asia/Shanghai")
        XCTAssertEqual(summary.windowStart, SyncDateCodec.parse("2026-11-28T16:00:00Z"))
        XCTAssertEqual(summary.items.count, 2)

        let temperature = summary.items[0]
        XCTAssertEqual(temperature.metricTitle, L10n.t("metric.temperature"))
        XCTAssertEqual(temperature.displayUnit, "℃")
        XCTAssertEqual(temperature.averageValueText, "22.9 ℃")
        XCTAssertEqual(temperature.latestValueText, "23.1 ℃")
        XCTAssertEqual(temperature.lastAt, SyncDateCodec.parse("2026-11-29T10:15:00Z"))

        let unknown = summary.items[1]
        XCTAssertEqual(unknown.metricTitle, "custom_metric", "未知指标原样展示，不折叠成 other")
        XCTAssertEqual(unknown.displayUnit, "ppm")
    }

    func testDecodesEmptyItemsAndHouseholdScope() throws {
        let json = """
        {"scope":"household","householdId":"hh-1","date":"2026-11-30","timezone":"UTC",
         "windowStart":"2026-11-30T00:00:00Z","windowEnd":"2026-12-01T00:00:00Z","items":[]}
        """
        let summary = try JSONDecoder().decode(DailyReadingsSummary.self, from: Data(json.utf8))

        XCTAssertEqual(summary.scope, .household)
        XCTAssertEqual(summary.householdID, "hh-1")
        XCTAssertTrue(summary.items.isEmpty)
    }

    // MARK: - 本地日期

    func testDailyDateUsesRequestedTimeZone() throws {
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-29T16:30:00Z"))
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let shanghai = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let losAngeles = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))

        XCTAssertEqual(DailyReadingsDay.string(for: instant, timeZone: utc), "2026-11-29")
        XCTAssertEqual(DailyReadingsDay.string(for: instant, timeZone: shanghai), "2026-11-30")
        XCTAssertEqual(DailyReadingsDay.string(for: instant, timeZone: losAngeles), "2026-11-29")

        let midnight = try XCTUnwrap(SyncDateCodec.parse("2026-11-29T16:00:00Z"))
        XCTAssertEqual(
            DailyReadingsDay.string(for: midnight, timeZone: shanghai),
            "2026-11-30",
            "上海本地 00:00 必须归到当天而不是前一天"
        )
    }

    // MARK: - 请求参数

    func testAccountRequestOmitsHouseholdID() throws {
        let client = StubHTTPClient { _ in .success(Data(#"{"scope":"account","date":"2026-11-30","timezone":"Asia/Shanghai","items":[]}"#.utf8)) }
        let api = makeClient(client)

        let result = waitForDaily { completion in
            api.fetchDailyReadings(
                scope: .account,
                householdID: nil,
                date: "2026-11-30",
                timeZone: "Asia/Shanghai",
                metric: nil,
                completion: completion
            )
        }
        XCTAssertNoThrow(try result.get())

        let request = try XCTUnwrap(client.requests.first)
        XCTAssertEqual(request.url.path, "/api/v1/my/readings/daily")
        XCTAssertEqual(request.headers["Authorization"], "Bearer test-token")
        let items = try queryItems(of: request)
        XCTAssertEqual(items.map(\.name), ["scope", "date", "tz"])
        XCTAssertEqual(items.map(\.value), ["account", "2026-11-30", "Asia/Shanghai"])
    }

    func testHouseholdRequestIncludesHouseholdID() throws {
        let client = StubHTTPClient { _ in .success(Data(#"{"scope":"household","householdId":"hh-1","date":"2026-11-30","timezone":"UTC","items":[]}"#.utf8)) }
        let api = makeClient(client)

        let result = waitForDaily { completion in
            api.fetchDailyReadings(
                scope: .household,
                householdID: "hh-1",
                date: "2026-11-30",
                timeZone: "UTC",
                metric: nil,
                completion: completion
            )
        }
        XCTAssertNoThrow(try result.get())

        let request = try XCTUnwrap(client.requests.first)
        let items = try queryItems(of: request)
        XCTAssertEqual(items.map(\.name), ["scope", "householdId", "date", "tz"])
        XCTAssertEqual(items.map(\.value), ["household", "hh-1", "2026-11-30", "UTC"])
    }

    // MARK: - 首页

    func testHomeLoadsAccountDailyReadingsAndSortsHighlights() throws {
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [
            makeItem(metric: "temperature_celsius", unit: "celsius", count: 10, avg: 22.5, last: 23),
            makeItem(metric: "heart_rate", unit: "bpm", count: 30, avg: 72, last: 75),
            makeItem(metric: "relative_humidity", unit: "%", count: 30, avg: 50, last: 49),
            makeItem(metric: "pressure_hpa", unit: "hPa", count: 5, avg: 1013, last: 1012),
        ]))
        let viewModel = makeViewModel(dailyAPI: api, now: { instant })

        viewModel.reload()

        XCTAssertEqual(api.requests.count, 1)
        XCTAssertEqual(api.requests[0].scope, .account)
        XCTAssertNil(api.requests[0].householdID)
        XCTAssertEqual(api.requests[0].date, "2026-11-30")
        XCTAssertEqual(api.requests[0].timeZone, "Asia/Shanghai")

        XCTAssertTrue(viewModel.hasDailyReadings)
        XCTAssertEqual(viewModel.dailyTotalCount, 75)
        XCTAssertEqual(viewModel.dailyMetricCount, 4)
        XCTAssertEqual(
            viewModel.dailyHighlights.map(\.metric),
            ["heart_rate", "relative_humidity", "temperature_celsius"],
            "按条数降序、同条数按指标名升序，最多 3 项"
        )
    }

    func testDailySuccessRecordsUpdateTimeAndText() throws {
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        var current = instant
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [makeItem(metric: "heart_rate", count: 6)]))
        let viewModel = makeViewModel(dailyAPI: api, now: { current })

        viewModel.reload()

        XCTAssertEqual(viewModel.dailyLastSucceededAt, instant)
        XCTAssertEqual(
            viewModel.dailyUpdatedText,
            L10n.f("home.daily.updated", L10n.t("home.daily.justNow")),
            "1 分钟内显示「刚刚」，不出现 0 秒后"
        )

        current = current.addingTimeInterval(120)
        XCTAssertEqual(
            viewModel.dailyUpdatedText,
            L10n.f("home.daily.updated", RelativeTimeText.short(for: instant, relativeTo: current)),
            "超过 1 分钟改为相对时间"
        )
    }

    func testDailyFailureKeepsLastSuccessTimeAndSummary() throws {
        var current = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [makeItem(metric: "heart_rate", count: 6)]))
        let viewModel = makeViewModel(dailyAPI: api, now: { current })
        viewModel.reload()
        let succeededAt = try XCTUnwrap(viewModel.dailyLastSucceededAt)

        current = current.addingTimeInterval(61)
        api.result = .failure(.network("offline"))
        viewModel.reload()

        XCTAssertTrue(viewModel.hasDailyReadings, "失败保留上次成功汇总")
        XCTAssertEqual(viewModel.dailyLastSucceededAt, succeededAt, "失败不刷新成功时间")
        XCTAssertNotNil(viewModel.dailyUpdatedText, "仍有可展示数据时保留更新时间文案")
    }

    func testDailyContextChangeClearsUpdateTime() throws {
        let personal = try seedHousehold(name: "我的家", personal: true)
        let shared = try seedHousehold(name: "共享家", personal: false)
        metadata.currentHouseholdRemoteID = personal.remoteID
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [makeItem(metric: "heart_rate", count: 6)]))
        let viewModel = makeViewModel(
            dailyAPI: api,
            householdService: makeHouseholdService(),
            now: { instant }
        )
        viewModel.reload()
        XCTAssertNotNil(viewModel.dailyLastSucceededAt)

        api.defersCompletion = true
        viewModel.switchHousehold(localID: shared.id) {}

        XCTAssertNil(viewModel.dailyLastSucceededAt, "换家庭立即清空上次成功时间")
        XCTAssertNil(viewModel.dailyUpdatedText, "清空后不再展示旧家庭的更新时间")
    }

    func testDailyCardExpandsAllMetricsAndCollapses() throws {
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [
            makeItem(metric: "heart_rate", count: 50),
            makeItem(metric: "relative_humidity", unit: "%", count: 40),
            makeItem(metric: "temperature_celsius", unit: "celsius", count: 30),
            makeItem(metric: "pressure_hpa", unit: "hPa", count: 20),
            makeItem(metric: "blood_oxygen", unit: "%", count: 10),
        ]))
        let viewModel = makeViewModel(dailyAPI: api, now: { instant })

        viewModel.reload()

        XCTAssertTrue(viewModel.hasDailyReadings)
        XCTAssertTrue(viewModel.showsDailyExpand, "超过 3 项才显示展开控件")
        XCTAssertEqual(viewModel.dailyVisibleItems.count, 3, "默认收起只展示 3 项")
        XCTAssertEqual(viewModel.dailyVisibleItems.map(\.count), [50, 40, 30])

        viewModel.toggleDailyExpanded()
        XCTAssertTrue(viewModel.isDailyExpanded)
        XCTAssertEqual(
            viewModel.dailyVisibleItems.map(\.metric),
            ["heart_rate", "relative_humidity", "temperature_celsius", "pressure_hpa", "blood_oxygen"],
            "展开后按条数降序展示全部指标"
        )
        XCTAssertEqual(viewModel.dailyHighlights.count, 5, "旧入口同步返回全部可见项")

        viewModel.toggleDailyExpanded()
        XCTAssertFalse(viewModel.isDailyExpanded)
        XCTAssertEqual(viewModel.dailyVisibleItems.count, 3)
    }

    func testDailyExpandControlHiddenForThreeOrFewerItems() throws {
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [
            makeItem(metric: "heart_rate", count: 3),
            makeItem(metric: "relative_humidity", unit: "%", count: 2),
            makeItem(metric: "temperature_celsius", unit: "celsius", count: 1),
        ]))
        let viewModel = makeViewModel(dailyAPI: api, now: { instant })

        viewModel.reload()

        XCTAssertFalse(viewModel.showsDailyExpand, "≤3 项不增加展开控件")
        viewModel.toggleDailyExpanded()
        XCTAssertFalse(viewModel.isDailyExpanded, "无展开控件时切换不生效")
        XCTAssertEqual(viewModel.dailyVisibleItems.count, 3)
    }

    func testDailyExpansionResetsWhenHouseholdChanges() throws {
        let personal = try seedHousehold(name: "我的家", personal: true)
        let shared = try seedHousehold(name: "共享家", personal: false)
        metadata.currentHouseholdRemoteID = personal.remoteID
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [
            makeItem(metric: "heart_rate", count: 5),
            makeItem(metric: "relative_humidity", unit: "%", count: 4),
            makeItem(metric: "temperature_celsius", unit: "celsius", count: 3),
            makeItem(metric: "pressure_hpa", unit: "hPa", count: 2),
        ]))
        let viewModel = makeViewModel(
            dailyAPI: api,
            householdService: makeHouseholdService(),
            now: { instant }
        )

        viewModel.reload()
        viewModel.toggleDailyExpanded()
        XCTAssertTrue(viewModel.isDailyExpanded)

        viewModel.switchHousehold(localID: shared.id) {}

        XCTAssertFalse(viewModel.isDailyExpanded, "换家庭先收起，避免沿用旧家庭展开态")
    }

    func testHomeHidesDailyWhenEmptyOrFailed() throws {
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let emptyAPI = FakeDailyReadingsAPI()
        emptyAPI.result = .success(makeSummary(items: []))
        let emptyViewModel = makeViewModel(dailyAPI: emptyAPI, now: { instant })
        emptyViewModel.reload()
        XCTAssertFalse(emptyViewModel.hasDailyReadings, "空 items 不展示假 0")
        XCTAssertNil(emptyViewModel.dailySummary)

        let failingAPI = FakeDailyReadingsAPI()
        failingAPI.result = .failure(.network("offline"))
        let failingViewModel = makeViewModel(dailyAPI: failingAPI, now: { instant })
        failingViewModel.reload()
        XCTAssertFalse(failingViewModel.hasDailyReadings, "查询失败不展示假 0 / 空态")
    }

    func testHomeThrottlesDailyRequestsForSuccessAndFailureLifetimes() throws {
        var current = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [makeItem(metric: "heart_rate", count: 1)]))
        let viewModel = makeViewModel(dailyAPI: api, now: { current })

        viewModel.reload()
        XCTAssertEqual(api.requests.count, 1)

        current = current.addingTimeInterval(30)
        viewModel.reload()
        XCTAssertEqual(api.requests.count, 1, "成功后 60s 内不重复请求")

        current = current.addingTimeInterval(31)
        viewModel.refreshDailyReadings()
        XCTAssertEqual(api.requests.count, 2, "60s 后自动刷新可重新请求")

        api.result = .failure(.network("offline"))
        current = current.addingTimeInterval(61)
        viewModel.reload()
        XCTAssertEqual(api.requests.count, 3)

        current = current.addingTimeInterval(10)
        viewModel.reload()
        XCTAssertEqual(api.requests.count, 3, "失败后 20s 内不重试")

        current = current.addingTimeInterval(11)
        viewModel.reload()
        XCTAssertEqual(api.requests.count, 4, "失败 20s 后允许重试")
    }

    func testPullToRefreshBypassesThrottleAndCompletes() throws {
        var current = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))
        let api = FakeDailyReadingsAPI()
        api.result = .success(makeSummary(items: [makeItem(metric: "heart_rate", count: 1)]))
        let viewModel = makeViewModel(dailyAPI: api, now: { current })
        viewModel.reload()
        XCTAssertEqual(api.requests.count, 1)

        current = current.addingTimeInterval(10)
        var completions = 0
        viewModel.refreshAll { completions += 1 }

        XCTAssertEqual(api.requests.count, 2, "下拉刷新绕过节流窗口")
        XCTAssertEqual(completions, 1, "远端返回后结束刷新指示器")
    }

    func testPullToRefreshCompletesWithoutDailyAPI() {
        let viewModel = makeViewModel(dailyAPI: nil, now: { Date() })
        var completed = false

        viewModel.refreshAll { completed = true }

        XCTAssertTrue(completed, "未配置读数接口时也要结束刷新指示器")
    }

    func testHomeSwitchesHouseholdAndDropsLateSummary() throws {
        let personal = try seedHousehold(name: "我的家", personal: true)
        let shared = try seedHousehold(name: "共享家", personal: false)
        metadata.currentHouseholdRemoteID = personal.remoteID
        let service = makeHouseholdService()
        let instant = try XCTUnwrap(SyncDateCodec.parse("2026-11-30T02:00:00Z"))

        let api = FakeDailyReadingsAPI()
        api.defersCompletion = true
        let viewModel = makeViewModel(dailyAPI: api, householdService: service, now: { instant })
        viewModel.reload()

        XCTAssertEqual(api.requests.count, 1)
        XCTAssertEqual(api.requests[0].scope, .household)
        XCTAssertEqual(api.requests[0].householdID, personal.remoteID)

        viewModel.switchHousehold(localID: shared.id) {}

        XCTAssertEqual(api.requests.count, 2)
        XCTAssertEqual(api.requests[1].householdID, shared.remoteID)
        XCTAssertFalse(viewModel.hasDailyReadings, "换家庭先清空旧家庭汇总")

        api.complete(at: 0, with: .success(makeSummary(items: [makeItem(metric: "heart_rate", count: 9)])))
        XCTAssertFalse(viewModel.hasDailyReadings, "旧家庭迟到回调被丢弃")

        api.complete(at: 1, with: .success(makeSummary(items: [makeItem(metric: "heart_rate", count: 3)])))
        XCTAssertTrue(viewModel.hasDailyReadings)
        XCTAssertEqual(viewModel.dailyHighlights.first?.metric, "heart_rate")
    }

    // MARK: - 首页未读提示

    func testHomeUnreadIsZeroWithoutReadBaseline() throws {
        try appendAlert(level: .warning, at: Date())
        let viewModel = makeViewModel(dailyAPI: nil, now: { Date() })

        viewModel.reload()

        XCTAssertNil(settings.alertsLastViewedAt)
        XCTAssertEqual(viewModel.unreadAlertCount, 0, "尚未建立已读基线时不提示未读")
    }

    func testHomeUnreadCountsOnlyWarningsAfterReadCutoff() throws {
        let cutoff = Date().addingTimeInterval(-3600)
        settings.alertsLastViewedAt = cutoff
        try appendAlert(level: .warning, at: cutoff.addingTimeInterval(600))
        try appendAlert(level: .warning, at: cutoff.addingTimeInterval(-600))
        try appendAlert(level: .info, at: cutoff.addingTimeInterval(60))
        let viewModel = makeViewModel(dailyAPI: nil, now: { Date() })

        viewModel.reload()

        XCTAssertEqual(viewModel.unreadAlertCount, 1, "只统计基线之后的 warning 告警")
    }

    func testTodayAlertCountIsIndependentOfReadBaseline() throws {
        settings.alertsLastViewedAt = Date().addingTimeInterval(3600)
        try appendAlert(level: .warning, at: Date())
        let viewModel = makeViewModel(dailyAPI: nil, now: { Date() })

        viewModel.reload()

        XCTAssertEqual(viewModel.todayAlertCount, 1, "今日计数只看当天真实触发条数")
        XCTAssertEqual(viewModel.unreadAlertCount, 0, "未读仅看已读基线之后，二者互不影响")
    }

    // MARK: - Helpers

    private func appendAlert(level: ScanLogLevel, at date: Date) throws {
        try ScanLogStore(database: database).append(
            ScanLogEntry(
                occurredAt: date,
                category: .rule,
                level: level,
                message: "测试告警",
                updatedAt: date
            )
        )
    }

    private func makeClient(_ http: StubHTTPClient) -> ReadingsAPIClient {
        let tokenStore = InMemoryTokenStore()
        tokenStore.session = AnonymousSession(userID: "user-1", token: "test-token")
        return ReadingsAPIClient(
            configuration: APIConfiguration(baseURL: baseURL),
            httpClient: http,
            tokenStore: tokenStore,
            callbackQueue: callbackQueue
        )
    }

    private func waitForDaily(
        _ call: (@escaping (Result<DailyReadingsSummary, AppError>) -> Void) -> Void
    ) -> Result<DailyReadingsSummary, AppError> {
        var captured: Result<DailyReadingsSummary, AppError>?
        let expectation = expectation(description: "daily readings")
        call { result in
            captured = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return captured ?? .failure(.network("no callback"))
    }

    private func queryItems(of request: HTTPRequest) throws -> [URLQueryItem] {
        let components = try XCTUnwrap(URLComponents(url: request.url, resolvingAgainstBaseURL: false))
        return components.queryItems ?? []
    }

    private func makeViewModel(
        dailyAPI: DailyReadingsAPIServicing?,
        householdService: HouseholdService? = nil,
        now: @escaping () -> Date
    ) -> HomeDashboardViewModel {
        let coordinator = RuleAlertCoordinator(settingsStore: settings, notifications: DailyReadingsNoopNotifications())
        let executor = ScenarioExecutor(
            dependencies: ScenarioExecutor.Dependencies(
                bluetooth: FakeBluetoothService(),
                savedDeviceStore: deviceStore,
                settingsStore: settings,
                alertCoordinator: coordinator,
                syncAction: { completion in completion(.success("")) },
                now: { Date() }
            )
        )
        return HomeDashboardViewModel(
            bluetooth: FakeBluetoothService(),
            savedDeviceStore: deviceStore,
            recentDeviceStore: RecentDeviceStore(database: database),
            settingsStore: settings,
            scanLogStore: ScanLogStore(database: database),
            readingsStore: ReadingsStore(database: database),
            scenarioStore: ScenarioStore(database: database),
            roomStore: roomStore,
            executor: executor,
            householdService: householdService,
            cloudReadings: nil,
            dailyReadingsAPI: dailyAPI,
            dailyTimeZone: { TimeZone(identifier: "Asia/Shanghai")! },
            now: now
        )
    }

    private func makeHouseholdService() -> HouseholdService {
        HouseholdService(
            api: FakeHouseholdAPI(),
            tokenStore: StubTokenStore(token: "token-a"),
            householdStore: householdStore,
            roomStore: roomStore,
            deviceStore: deviceStore,
            pendingStore: DeviceAssignmentPendingStore(database: database),
            metadataStore: metadata,
            logStore: ScanLogStore(database: database),
            now: { Date(timeIntervalSince1970: 1_700_000_000) }
        )
    }

    private func seedHousehold(name: String, personal: Bool) throws -> Household {
        let household = Household(
            id: UUID(),
            remoteID: UUID().uuidString.lowercased(),
            name: name,
            isPersonal: personal,
            role: .owner,
            memberCount: 1,
            deviceCount: 0,
            roomCount: 0,
            createdAt: Date(timeIntervalSince1970: 1_600_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_600_000_000)
        )
        try householdStore.upsert(household)
        return household
    }

    private func makeItem(
        metric: String,
        unit: String = "bpm",
        count: Int,
        deviceCount: Int = 1,
        avg: Double? = nil,
        last: Double? = nil
    ) -> DailyMetricSummary {
        DailyMetricSummary(
            metric: metric,
            unit: unit,
            count: count,
            deviceCount: deviceCount,
            minValue: nil,
            maxValue: nil,
            avg: avg,
            last: last,
            lastAt: nil
        )
    }

    private func makeSummary(
        items: [DailyMetricSummary],
        scope: DailyReadingsScope = .account,
        householdID: String? = nil
    ) -> DailyReadingsSummary {
        DailyReadingsSummary(
            scope: scope,
            householdID: householdID,
            date: "2026-11-30",
            timezone: "Asia/Shanghai",
            windowStart: SyncDateCodec.parse("2026-11-29T16:00:00Z"),
            windowEnd: SyncDateCodec.parse("2026-11-30T16:00:00Z"),
            items: items
        )
    }
}

private final class FakeDailyReadingsAPI: DailyReadingsAPIServicing {
    struct Request: Equatable {
        let scope: DailyReadingsScope
        let householdID: String?
        let date: String
        let timeZone: String
        let metric: String?
    }

    var result: Result<DailyReadingsSummary, AppError> = .failure(.network("stub"))
    var defersCompletion = false
    private(set) var requests: [Request] = []
    private var pending: [(Result<DailyReadingsSummary, AppError>) -> Void] = []

    func fetchDailyReadings(
        scope: DailyReadingsScope,
        householdID: String?,
        date: String,
        timeZone: String,
        metric: String?,
        completion: @escaping (Result<DailyReadingsSummary, AppError>) -> Void
    ) {
        requests.append(Request(scope: scope, householdID: householdID, date: date, timeZone: timeZone, metric: metric))
        if defersCompletion {
            pending.append(completion)
        } else {
            completion(result)
        }
    }

    func complete(at index: Int, with result: Result<DailyReadingsSummary, AppError>) {
        pending[index](result)
    }
}

private final class DailyReadingsNoopNotifications: LocalNotificationServing {
    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void) {
        completion(.denied)
    }

    func requestAuthorizationIfNeeded(completion: @escaping (Bool) -> Void) {
        completion(false)
    }

    func schedule(event: RuleTriggerEvent, completion: ((Error?) -> Void)?) {
        completion?(nil)
    }
}
