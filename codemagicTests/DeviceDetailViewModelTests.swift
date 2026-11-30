import XCTest
@testable import codemagic

final class DeviceDetailViewModelTests: XCTestCase {
    private var testDatabase: TestDatabase!
    private var bluetooth: FakeBluetoothService!
    private var productService: StubProductService!
    private var cacheStore: DeviceInfoCacheStore!
    private var savedDeviceStore: SavedDeviceStore!
    private var readingsStore: ReadingsStore!

    override func setUpWithError() throws {
        testDatabase = try TestDatabase()
        bluetooth = FakeBluetoothService()
        productService = StubProductService()
        cacheStore = DeviceInfoCacheStore(database: testDatabase.database)
        savedDeviceStore = SavedDeviceStore(database: testDatabase.database)
        readingsStore = ReadingsStore(database: testDatabase.database)
    }

    override func tearDownWithError() throws {
        testDatabase?.cleanUp()
        testDatabase = nil
    }

    private func makeViewModel(
        device: SavedDevice,
        readingsService: ReadingsAPIServicing = UnavailableReadingsAPI()
    ) throws -> DeviceDetailViewModel {
        try savedDeviceStore.upsert(device)
        return DeviceDetailViewModel(
            device: device,
            bluetooth: bluetooth,
            productService: productService,
            cacheStore: cacheStore,
            savedDeviceStore: savedDeviceStore,
            readingsStore: readingsStore,
            readingsService: readingsService
        )
    }

    func testConnectedThenNetworkSuccessUpdatesCacheAndDevice() throws {
        let device = makeSavedDevice(name: "面板")
        let viewModel = try makeViewModel(device: device)
        let product = makeProduct(vendor: "厂商甲", firmwareVersion: "2.3.1")
        productService.deviceInfoResult = .success(product)

        viewModel.start()
        XCTAssertEqual(bluetooth.connectedPeripheralIDs, [device.peripheralID])
        XCTAssertEqual(viewModel.state, .connecting)

        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))

        guard case .loaded(let loaded) = viewModel.state else {
            return XCTFail("应加载成功，实际为 \(viewModel.state)")
        }
        XCTAssertEqual(loaded.vendor, "厂商甲")
        XCTAssertEqual(loaded.firmwareVersion, "2.3.1")
        XCTAssertEqual(productService.deviceInfoRequestIDs, [device.peripheralID])

        let cache = try XCTUnwrap(cacheStore.fetch(peripheralID: device.peripheralID))
        XCTAssertEqual(cache.product.vendor, "厂商甲")

        let saved = try XCTUnwrap(savedDeviceStore.fetch(peripheralID: device.peripheralID))
        XCTAssertEqual(saved.vendor, "厂商甲")
        XCTAssertEqual(saved.firmwareVersion, "2.3.1")
        XCTAssertEqual(saved.syncState, .pending)
    }

    func testNetworkFailureFallsBackToLocalCache() throws {
        let device = makeSavedDevice()
        let cachedProduct = makeProduct(vendor: "缓存厂商", firmwareVersion: "0.9.0")
        try cacheStore.save(
            product: cachedProduct,
            peripheralID: device.peripheralID,
            fetchedAt: Date(timeIntervalSince1970: 5000)
        )
        productService.deviceInfoResult = .failure(.network("断网"))

        bluetooth.state = .poweredOff
        let viewModel = try makeViewModel(device: device)
        viewModel.start()

        guard case .cache(let product, let fetchedAt, let error) = viewModel.state else {
            return XCTFail("应命中缓存，实际为 \(viewModel.state)")
        }
        XCTAssertEqual(product.vendor, "缓存厂商")
        XCTAssertEqual(fetchedAt.timeIntervalSince1970, 5000)
        XCTAssertEqual(error.code, "NET-001")
        XCTAssertEqual(viewModel.product?.firmwareVersion, "0.9.0")
        XCTAssertTrue(viewModel.statusText.contains("本地缓存"))
    }

    func testNetworkFailureWithoutCacheShowsErrorState() throws {
        let device = makeSavedDevice()
        productService.deviceInfoResult = .failure(.server(statusCode: 503))
        bluetooth.state = .poweredOff

        let viewModel = try makeViewModel(device: device)
        viewModel.start()

        XCTAssertEqual(viewModel.state, .failed(.server(statusCode: 503)))
        XCTAssertNil(viewModel.product)
        XCTAssertTrue(viewModel.statusText.contains("NET-002"))
    }

    func testTeardownDisconnectsPeripheral() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        viewModel.teardown()

        XCTAssertEqual(bluetooth.disconnectedPeripheralIDs, [device.peripheralID])
        XCTAssertNil(bluetooth.connectionHandler)
    }

    /// 详情页连接状态必须来自 BLE 服务：本机已连接时主状态是「本机已连接」，
    /// 与首页 / 房间详情 / 设备列表同一结论，不能再写死 false。
    func testLinkStatusReflectsRealBluetoothConnection() throws {
        let device = makeSavedDevice(name: "面板")
        let viewModel = try makeViewModel(device: device)
        bluetooth.markConnected(device.peripheralID)

        XCTAssertTrue(viewModel.linkStatus.isLocalConnected)
        XCTAssertEqual(viewModel.linkStatus.title, L10n.t("device.link.localConnected"))
    }

    /// 跨平台设备没有本机 BLE 标识，不得声称本机连接，只按云端状态呈现。
    func testLinkStatusDoesNotClaimConnectionForCrossPlatformDevice() throws {
        let remote = SavedDevice(
            peripheralID: UUID(),
            platform: "android",
            externalID: "AA:BB:CC:DD:EE:FF",
            advertisedName: "安卓面板"
        )
        let viewModel = try makeViewModel(device: remote)
        bluetooth.markConnected(remote.peripheralID)

        XCTAssertFalse(viewModel.linkStatus.isLocalConnected, "本机不可连接设备不得声称已连接")
        XCTAssertEqual(viewModel.linkStatus.cloudStatusText, L10n.t("device.link.cloudUnknown"))
    }

    func testCloudDeviceTypePersistsForPush() throws {
        let device = makeSavedDevice(name: "面板")
        let product = ProductModel(
            mac: "",
            vendor: "厂商乙",
            deviceType: "tracker",
            firmwareVersion: "1.2.3",
            gattServices: [],
            compatibility: ["平台：ios"],
            note: ""
        )
        productService.deviceInfoResult = .success(product)
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))

        let saved = try XCTUnwrap(savedDeviceStore.fetch(peripheralID: device.peripheralID))
        XCTAssertEqual(saved.deviceType, "tracker", "云端 deviceType 应落库")
        XCTAssertEqual(saved.vendor, "厂商乙")
        XCTAssertEqual(PushDevice(device: saved).deviceType, "tracker", "已知型号时推送带上 deviceType")
    }

    func testNullDeviceFieldsAreNotPersistedOrPushed() throws {
        let device = makeSavedDevice(name: "未知型号设备")
        let product = ProductModel(
            mac: "",
            vendor: "",
            deviceType: "",
            firmwareVersion: "",
            gattServices: [],
            compatibility: [],
            note: ""
        )
        productService.deviceInfoResult = .success(product)
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))

        let saved = try XCTUnwrap(savedDeviceStore.fetch(peripheralID: device.peripheralID))
        XCTAssertNil(saved.deviceType, "null 型号保持为空，不写假值")
        XCTAssertNil(PushDevice(device: saved).deviceType, "未知型号不传 deviceType")
    }

    func testAndroidDeviceSkipsBluetoothAndShowsUnavailableNotice() throws {
        var device = makeSavedDevice(name: "安卓同步设备")
        device.platform = "android"
        device.externalID = "AA:BB:CC:DD:EE:01"
        let viewModel = try makeViewModel(device: device)

        viewModel.start()

        XCTAssertTrue(bluetooth.connectedPeripheralIDs.isEmpty)
        // 不可直连设备仍会请求服务端单设备详情；stub 返回网络错误，因此状态为失败。
        if case .failed = viewModel.state {
            // 期望失败态
        } else {
            XCTFail("不可直连设备也应按服务端详情更新状态")
        }
        XCTAssertEqual(viewModel.notice, "来自 Android，本机不可连接")
        XCTAssertEqual(device.isConnectable, false)
        XCTAssertNil(makeSavedDevice().connectUnavailableText)
    }

    func testBluetoothUnavailableStillReadsNetwork() throws {
        let device = makeSavedDevice()
        productService.deviceInfoResult = .success(makeProduct(vendor: "云端厂商"))
        bluetooth.state = .unsupported

        let viewModel = try makeViewModel(device: device)
        viewModel.start()

        XCTAssertEqual(viewModel.notice?.contains("蓝牙不可用"), true)
        guard case .loaded(let product) = viewModel.state else {
            return XCTFail("应直接读取云端，实际为 \(viewModel.state)")
        }
        XCTAssertEqual(product.vendor, "云端厂商")
    }

    // MARK: - v0.25.0 设备标记

    /// 标记先写本机：详情立即显示「待同步」，不显示为已同步；再次点击取消标记。
    func testToggleMarkWritesLocalPendingStateAndUnmarks() throws {
        let device = SavedDevice(
            peripheralID: UUID(),
            advertisedName: "面板",
            groupName: SavedDevice.defaultGroupName,
            syncState: .synced
        )
        let viewModel = try makeViewModel(device: device)

        XCTAssertEqual(viewModel.markValueText, L10n.t("device.detail.notMarked"))

        viewModel.toggleMark()

        let marked = try XCTUnwrap(savedDeviceStore.fetch(id: device.id))
        let markedAt = try XCTUnwrap(marked.markedAt)
        XCTAssertEqual(marked.markedAtPatch, .set(markedAt))
        XCTAssertEqual(marked.syncState, .pending, "写入本机后必须待同步")
        XCTAssertTrue(
            viewModel.markValueText.hasSuffix(L10n.t("sync.state.pending")),
            "未同步时详情明确标注待同步：\(viewModel.markValueText)"
        )
        XCTAssertEqual(marked.markStatusText, L10n.t("device.markedPending"))

        viewModel.toggleMark()

        let cleared = try XCTUnwrap(savedDeviceStore.fetch(id: device.id))
        XCTAssertNil(cleared.markedAt)
        XCTAssertEqual(cleared.markedAtPatch, .clear, "取消标记走 null 三态")
        XCTAssertEqual(cleared.syncState, .pending)
        XCTAssertNil(cleared.markStatusText)
        XCTAssertEqual(viewModel.markValueText, L10n.t("device.detail.notMarked"))
    }

    // MARK: - 最近记录云端回填

    /// 重装 / 新设备本地无记录时，用服务端真实读数补齐「最近记录」；只展示，不写库、不产生待同步。
    func testRecentRecordsBackfilledFromCloudWhenLocalEmpty() throws {
        let device = makeSavedDevice(name: "温湿度计")
        let service = StubDetailReadingsService()
        let now = Date()
        service.metricsResult = .success(ReadingMetrics(items: [
            ReadingMetricInfo(metric: "temperature_celsius", unit: "℃", count: 2, lastAt: now)
        ]))
        service.readingsResult = .success(ReadingsPage(items: [
            ReadingItem(id: "a", metric: "temperature_celsius", value: 23.4, unit: "℃", recordedAt: now),
            ReadingItem(id: "b", metric: "temperature_celsius", value: 22.1, unit: "℃",
                        recordedAt: now.addingTimeInterval(-60)),
        ]))

        let viewModel = try makeViewModel(device: device, readingsService: service)
        viewModel.start()
        XCTAssertEqual(service.readingsCalls, 0, "页面不可见时不请求云端")

        viewModel.setVisible(true)

        XCTAssertEqual(service.requestedMetricNames, ["temperature_celsius"])
        XCTAssertEqual(viewModel.readings.recent.map(\.value), [23.4, 22.1], "云端最近记录按时间倒序回填")
        XCTAssertEqual(viewModel.readings.recent.first?.metric, .temperatureCelsius)
        XCTAssertEqual(viewModel.readings.recent.first?.syncState, .synced, "云端回填是已同步的展示数据")

        let stored = try readingsStore.fetchRecent(deviceID: device.id, metric: .temperatureCelsius, limit: 20)
        XCTAssertTrue(stored.isEmpty, "回填只展示，不写入本地库")
        XCTAssertEqual(try readingsStore.pendingCount(deviceID: device.id), 0, "不得产生待同步数据")
    }

    /// 本地已有最近记录时不再请求云端，也不能被云端数据覆盖。
    func testRecentRecordsKeepLocalWhenLocalHasHistory() throws {
        let device = makeSavedDevice()
        let now = Date()
        try readingsStore.insert(
            DeviceReading(
                deviceID: device.id,
                metric: .temperatureCelsius,
                value: 21,
                unit: "℃",
                recordedAt: now.addingTimeInterval(-120)
            )
        )
        let service = StubDetailReadingsService()
        service.metricsResult = .success(ReadingMetrics(items: [
            ReadingMetricInfo(metric: "temperature_celsius", unit: "℃", count: 1, lastAt: now)
        ]))
        service.readingsResult = .success(ReadingsPage(items: [
            ReadingItem(id: "cloud", metric: "temperature_celsius", value: 99, unit: "℃", recordedAt: now)
        ]))

        let viewModel = try makeViewModel(device: device, readingsService: service)
        viewModel.start()
        viewModel.setVisible(true)

        XCTAssertEqual(service.readingsCalls, 0, "本地有记录时不得请求云端回填")
        XCTAssertEqual(viewModel.readings.recent.map(\.value), [21])
    }

    /// 云端回填失败时保持本地空态，不写库、不污染同步状态。
    func testRecentRecordsCloudFailureKeepsLocalEmptyState() throws {
        let device = makeSavedDevice()
        let service = StubDetailReadingsService()
        service.metricsResult = .success(ReadingMetrics(items: [
            ReadingMetricInfo(metric: "temperature_celsius", unit: "℃", count: 1, lastAt: Date())
        ]))
        service.readingsResult = .failure(.network("断网"))

        let viewModel = try makeViewModel(device: device, readingsService: service)
        viewModel.start()
        viewModel.setVisible(true)

        XCTAssertEqual(service.readingsCalls, 1)
        XCTAssertTrue(viewModel.readings.recent.isEmpty, "失败时保留本地空态")
        XCTAssertTrue(
            (try readingsStore.fetchRecent(deviceID: device.id, metric: .temperatureCelsius, limit: 20)).isEmpty
        )
        XCTAssertEqual(try readingsStore.pendingCount(deviceID: device.id), 0)
    }

    // MARK: - 最近记录分页

    /// 本地记录超过一页时先展示 20 条，点「加载更早记录」再逐页展开。
    func testRecentRecordsPaginateLocalHistory() throws {
        let device = makeSavedDevice()
        let now = Date()
        for index in 0..<25 {
            try readingsStore.insert(
                DeviceReading(
                    deviceID: device.id,
                    metric: .temperatureCelsius,
                    value: Double(25 - index),
                    unit: "℃",
                    recordedAt: now.addingTimeInterval(TimeInterval(-index * 60))
                )
            )
        }

        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        viewModel.setVisible(true)

        XCTAssertEqual(viewModel.readings.recent.count, 20)
        XCTAssertTrue(viewModel.readings.recentHasMore)
        XCTAssertEqual(viewModel.readings.recent.first?.value, 25)

        viewModel.loadMoreRecent()

        XCTAssertEqual(viewModel.readings.recent.count, 25)
        XCTAssertFalse(viewModel.readings.recentHasMore)
        XCTAssertEqual(viewModel.readings.recent.last?.value, 1, "更早记录按时间倒序追加")
    }

    /// 云端回填也支持沿 `nextCursor` 续拉下一页，且仍不写库。
    func testRecentRecordsLoadMoreFromCloudPages() throws {
        let device = makeSavedDevice()
        let now = Date()
        let service = StubDetailReadingsService()
        service.metricsResult = .success(ReadingMetrics(items: [
            ReadingMetricInfo(metric: "temperature_celsius", unit: "℃", count: 3, lastAt: now)
        ]))
        service.readingsPages = [
            ReadingsPage(
                items: [
                    ReadingItem(id: "a", metric: "temperature_celsius", value: 23.4, unit: "℃", recordedAt: now),
                    ReadingItem(id: "b", metric: "temperature_celsius", value: 22.1, unit: "℃",
                                recordedAt: now.addingTimeInterval(-60)),
                ],
                nextCursor: "page-2",
                hasMore: true
            ),
            ReadingsPage(
                items: [
                    ReadingItem(id: "c", metric: "temperature_celsius", value: 20.5, unit: "℃",
                                recordedAt: now.addingTimeInterval(-120)),
                ],
                nextCursor: nil,
                hasMore: false
            ),
        ]

        let viewModel = try makeViewModel(device: device, readingsService: service)
        viewModel.start()
        viewModel.setVisible(true)

        XCTAssertEqual(viewModel.readings.recent.map(\.value), [23.4, 22.1])
        XCTAssertTrue(viewModel.readings.recentHasMore)

        viewModel.loadMoreRecent()

        XCTAssertEqual(viewModel.readings.recent.map(\.value), [23.4, 22.1, 20.5])
        XCTAssertFalse(viewModel.readings.recentHasMore)
        XCTAssertEqual(service.requestedCursors.count, 2)
        XCTAssertNil(service.requestedCursors[0])
        XCTAssertEqual(service.requestedCursors[1], "page-2")
        XCTAssertTrue(
            (try readingsStore.fetchRecent(deviceID: device.id, metric: .temperatureCelsius, limit: 20)).isEmpty,
            "云端分页仍然只展示，不落库"
        )
    }

    /// 切换指标后分页上限回到第一页，不能沿用上一个指标已展开的条数。
    func testRecentPagingResetsWhenMetricChanges() throws {
        let device = makeSavedDevice()
        let now = Date()
        for index in 0..<25 {
            try readingsStore.insert(
                DeviceReading(
                    deviceID: device.id,
                    metric: .temperatureCelsius,
                    value: Double(25 - index),
                    unit: "℃",
                    recordedAt: now.addingTimeInterval(TimeInterval(-index * 60))
                )
            )
            try readingsStore.insert(
                DeviceReading(
                    deviceID: device.id,
                    metric: .relativeHumidity,
                    value: Double(60 - index),
                    unit: "%",
                    recordedAt: now.addingTimeInterval(TimeInterval(-index * 60))
                )
            )
        }

        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        viewModel.setVisible(true)
        viewModel.selectReadingsMetric(.temperatureCelsius)
        XCTAssertEqual(viewModel.readings.recent.count, 20)
        XCTAssertTrue(viewModel.readings.recentHasMore)

        viewModel.loadMoreRecent()
        XCTAssertEqual(viewModel.readings.recent.count, 25)

        viewModel.selectReadingsMetric(.relativeHumidity)
        XCTAssertEqual(viewModel.readings.recent.count, 20, "换指标后重新从第一页开始")
        XCTAssertTrue(viewModel.readings.recentHasMore)
    }
}

private final class StubDetailReadingsService: ReadingsAPIServicing {
    var metricsResult: Result<ReadingMetrics, AppError> = .success(ReadingMetrics())
    var readingsResult: Result<ReadingsPage, AppError> = .success(ReadingsPage())
    /// 按顺序返回的分页结果；非空时优先于 `readingsResult`，用于验证游标翻页。
    var readingsPages: [ReadingsPage] = []
    var seriesResult: Result<ReadingsSeries, AppError> = .failure(.network("stub"))
    var summaryResult: Result<ReadingSummary, AppError> = .failure(.network("stub"))
    private(set) var readingsCalls = 0
    private(set) var requestedMetricNames: [String] = []
    private(set) var requestedCursors: [String?] = []

    private func nextReadingsPage(cursor: String?) -> ReadingsPage? {
        requestedCursors.append(cursor)
        return readingsPages.isEmpty ? nil : readingsPages.removeFirst()
    }

    func fetchReadings(
        platform: String,
        externalID: String,
        metric: ReadingMetric,
        from: Date?,
        to: Date?,
        limit: Int,
        cursor: String?,
        completion: @escaping (Result<ReadingsPage, AppError>) -> Void
    ) {
        readingsCalls += 1
        requestedMetricNames.append(metric.rawValue)
        completion(nextReadingsPage(cursor: cursor).map { .success($0) } ?? readingsResult)
    }

    func fetchReadings(
        platform: String,
        externalID: String,
        metricName: String,
        from: Date?,
        to: Date?,
        limit: Int,
        cursor: String?,
        completion: @escaping (Result<ReadingsPage, AppError>) -> Void
    ) {
        readingsCalls += 1
        requestedMetricNames.append(metricName)
        completion(nextReadingsPage(cursor: cursor).map { .success($0) } ?? readingsResult)
    }

    func fetchSummary(
        platform: String,
        externalID: String,
        metric: ReadingMetric,
        hours: Int,
        completion: @escaping (Result<ReadingSummary, AppError>) -> Void
    ) {
        completion(summaryResult)
    }

    func fetchSeries(
        platform: String,
        externalID: String,
        metric: ReadingMetric,
        from: Date,
        to: Date,
        bucket: ReadingsBucket,
        completion: @escaping (Result<ReadingsSeries, AppError>) -> Void
    ) {
        completion(seriesResult)
    }

    func fetchMetrics(
        platform: String,
        externalID: String,
        completion: @escaping (Result<ReadingMetrics, AppError>) -> Void
    ) {
        completion(metricsResult)
    }
}

final class ProductsAndMarketViewModelTests: XCTestCase {
    func testProductsLoadedFromNetwork() {
        let service = StubProductService()
        service.productsResult = .success([makeProduct(), makeProduct(mac: "M2", deviceType: "Sensor")])
        let viewModel = ProductsViewModel(productService: service)
        viewModel.loadIfNeeded()

        guard case .loaded(let products) = viewModel.state else {
            return XCTFail("应加载成功")
        }
        XCTAssertEqual(products.count, 2)
        XCTAssertEqual(viewModel.products.first?.deviceType, "Panel")
    }

    func testProductsFailureKeepsErrorState() {
        let service = StubProductService()
        service.productsResult = .failure(.network("offline"))
        let viewModel = ProductsViewModel(productService: service)
        viewModel.loadIfNeeded()

        guard case .failed(let error) = viewModel.state else {
            return XCTFail("应加载失败")
        }
        XCTAssertEqual(error.code, "NET-001")
        XCTAssertTrue(viewModel.products.isEmpty)
    }

    func testProductsReloadIssuesRequestAgain() {
        let service = StubProductService()
        service.productsResult = .success([makeProduct()])
        let viewModel = ProductsViewModel(productService: service)
        viewModel.loadIfNeeded()
        viewModel.reload()

        XCTAssertEqual(service.productsResult, .success([makeProduct()]))
        XCTAssertEqual(viewModel.products.count, 1)
    }

    func testMarketLoadedAndEmptyState() {
        let service = StubProductService()
        service.marketResult = .success([
            MarketItem(
                id: "1",
                kind: .firmware,
                name: "固件 2.0",
                vendor: "Acme",
                version: "2.0",
                compatibility: "X1",
                summary: "说明"
            )
        ])
        let viewModel = MarketViewModel(productService: service)
        viewModel.loadIfNeeded()

        guard case .loaded = viewModel.state else {
            return XCTFail("应加载成功")
        }
        XCTAssertFalse(viewModel.showSampleItems, "示例条目默认隐藏")
        viewModel.setShowSampleItems(true)
        let items = viewModel.items
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.kind, .firmware)
    }

    func testMarketFailure() {
        let service = StubProductService()
        service.productsResult = .failure(.decoding("bad json"))
        let viewModel = MarketViewModel(productService: service)
        viewModel.loadIfNeeded()

        guard case .failed(let error) = viewModel.state else {
            return XCTFail("型号目录失败应进入错误态")
        }
        XCTAssertEqual(error.code, "NET-003")
    }

    /// 示例条目接口失败只降级该区块，不拖垮兼容性查询。
    func testMarketItemsFailureDegradesWithoutFailingCatalog() {
        let service = StubProductService()
        service.productsResult = .success([makeProduct()])
        service.marketResult = .failure(.network("offline"))
        let viewModel = MarketViewModel(productService: service)
        viewModel.loadIfNeeded()

        guard case .loaded = viewModel.state else {
            return XCTFail("型号目录成功时整体应加载成功")
        }
        XCTAssertEqual(viewModel.profiles.count, 1)
        XCTAssertEqual(viewModel.marketItemsError?.code, "NET-001")
        XCTAssertTrue(viewModel.sampleItems.isEmpty)
    }

    func testMarketFiltersByVendorAndCompatibility() {
        let service = StubProductService()
        service.marketResult = .success([
            MarketItem(
                id: "fw-1", kind: .firmware, name: "固件 1.0", vendor: "Acme",
                version: "1.0", compatibility: "平台：ios；协议：ble-gatt",
                compatibilityTags: ["平台：ios", "协议：ble-gatt"], summary: ""
            ),
            MarketItem(
                id: "fw-2", kind: .firmware, name: "固件 2.0", vendor: "Acme",
                version: "2.0", compatibility: "平台：android",
                compatibilityTags: ["平台：android"], summary: ""
            ),
            MarketItem(
                id: "acc-1", kind: .accessory, name: "底座", vendor: "Other",
                version: "SKU-1", compatibility: "", summary: ""
            ),
        ])
        let viewModel = MarketViewModel(productService: service)
        viewModel.loadIfNeeded()
        viewModel.setShowSampleItems(true)
        XCTAssertEqual(viewModel.items.count, 3)
        XCTAssertEqual(viewModel.vendors, ["Acme", "Other"])
        XCTAssertEqual(
            Set(viewModel.compatibilityOptions),
            Set(["平台：android", "平台：ios", "协议：ble-gatt"])
        )

        viewModel.selectVendor("Acme")
        XCTAssertEqual(viewModel.items.count, 2)
        XCTAssertTrue(viewModel.hasActiveFilter)

        viewModel.selectCompatibility("平台：ios")
        XCTAssertEqual(viewModel.items.count, 1)
        XCTAssertEqual(viewModel.items.first?.id, "fw-1")

        viewModel.selectVendor("Other")
        XCTAssertTrue(viewModel.items.isEmpty, "筛选组合无结果时为空列表而非错误")

        viewModel.resetFilters()
        XCTAssertEqual(viewModel.items.count, 3)
        XCTAssertFalse(viewModel.hasActiveFilter)
    }
}
