import XCTest
@testable import codemagic

/// 契约 0.24.0 指标 id 归一的单测：别名命中、未知保留、旧数据合并与场景 canonical 落库。
final class MetricCatalogTests: XCTestCase {
    private var testDatabase: TestDatabase!
    private var readingsStore: ReadingsStore!
    private var sceneStore: SceneStore!

    override func setUpWithError() throws {
        testDatabase = try TestDatabase()
        readingsStore = ReadingsStore(database: testDatabase.database)
        sceneStore = SceneStore(database: testDatabase.database)
    }

    override func tearDownWithError() throws {
        testDatabase?.cleanUp()
        testDatabase = nil
    }

    // MARK: - 归一规则

    func testNormalizationMatchesContractRules() {
        let cases: [(String, String)] = [
            (" Temperature ", "temperature_celsius"),
            ("TEMP-C", "temperature_celsius"),
            ("relative  humidity", "relative_humidity"),
            ("__heart--rate__", "heart_rate"),
            ("Body Mass Index", "bmi"),
            ("cadence_per_min", "cadence_rpm"),
            ("speed_kmh", "wheel_speed_kmh"),
            ("weight-kilograms", "weight_kg"),
        ]
        for (raw, expected) in cases {
            XCTAssertEqual(MetricCatalog.canonicalOrPreserved(raw), expected, "\(raw) 应归一为 \(expected)")
        }
    }

    func testUnknownMetricIsPreservedNotFoldedToOther() {
        XCTAssertEqual(MetricCatalog.canonicalOrPreserved(" Blood-Glucose "), "blood_glucose")
        XCTAssertEqual(MetricCatalog.canonicalOrPreserved("lux"), "lux")

        let glucose = ReadingMetric.normalized("Blood Glucose")
        XCTAssertEqual(glucose.rawValue, "blood_glucose")
        XCTAssertEqual(glucose.displayName, "blood_glucose", "未知指标原样展示，不编造中文名")
        XCTAssertEqual(glucose.defaultUnit, "", "未知指标没有单位，不编造")
        XCTAssertNotEqual(glucose, .other)
    }

    func testKnownMetricsUseCanonicalDisplayAndUnit() {
        XCTAssertEqual(ReadingMetric.normalized("temperature"), .temperatureCelsius)
        XCTAssertEqual(ReadingMetric.temperatureCelsius.displayName, L10n.t("metric.temperature"))
        XCTAssertEqual(ReadingMetric.temperatureCelsius.defaultUnit, "℃")
        XCTAssertEqual(ReadingMetric.normalized("humidity").defaultUnit, "%")
        XCTAssertEqual(ReadingMetric.normalized("bpm").rawValue, "heart_rate")
    }

    // MARK: - 旧本地读数按别名合并

    func testLegacyAliasReadingIsMergedWithCanonicalRows() throws {
        let deviceID = UUID()
        let base = Date(timeIntervalSince1970: 1_000)
        try readingsStore.insert(
            DeviceReading(deviceID: deviceID, metric: .temperatureCelsius, value: 20, unit: "℃", recordedAt: base)
        )
        // v0.31.21 及更早版本把温度写成短名 `temperature`。
        try testDatabase.database.execute(
            """
            INSERT INTO readings (id, device_id, metric, value, unit, recorded_at, sync_state)
            VALUES (?, ?, ?, ?, ?, ?, ?);
            """,
            [
                .text(UUID().uuidString),
                .text(deviceID.uuidString),
                .text("temperature"),
                .double(22),
                .text("℃"),
                .double(base.addingTimeInterval(60).timeIntervalSince1970),
                .text(SyncState.synced.rawValue),
            ]
        )

        let infos = try readingsStore.metricInfos(deviceID: deviceID)
        XCTAssertEqual(infos.count, 1, "别名与 canonical 必须合并成一个指标")
        XCTAssertEqual(infos.first?.metric, "temperature_celsius")
        XCTAssertEqual(infos.first?.count, 2)
        XCTAssertEqual(try readingsStore.availableMetrics(deviceID: deviceID), [.temperatureCelsius])

        let window = try readingsStore.fetch(
            deviceID: deviceID,
            metric: .temperatureCelsius,
            from: base.addingTimeInterval(-1)
        )
        XCTAssertEqual(window.map(\.value), [20, 22], "按别名查询要同时命中旧行")
        XCTAssertTrue(window.allSatisfy { $0.metric == .temperatureCelsius })
    }

    func testUnknownReadingMetricIsListedAsItself() throws {
        let deviceID = UUID()
        try testDatabase.database.execute(
            """
            INSERT INTO readings (id, device_id, metric, value, unit, recorded_at, sync_state)
            VALUES (?, ?, ?, ?, ?, ?, ?);
            """,
            [
                .text(UUID().uuidString),
                .text(deviceID.uuidString),
                .text("custom_glucose"),
                .double(5.6),
                .text("mmol/L"),
                .double(Date().timeIntervalSince1970),
                .text(SyncState.synced.rawValue),
            ]
        )

        XCTAssertEqual(try readingsStore.metricInfos(deviceID: deviceID).first?.metric, "custom_glucose")
        XCTAssertEqual(try readingsStore.availableMetrics(deviceID: deviceID), [ReadingMetric(rawValue: "custom_glucose")])
    }

    // MARK: - 场景指标 canonical

    func testSceneStoreWritesCanonicalMetricForLegacyAlias() throws {
        let trigger = SceneTrigger.metricThreshold(
            device: makeSceneReference(externalID: "DEV-1"),
            deviceType: "environmental_sensor",
            metric: "temperature",
            comparator: .gte,
            threshold: 30,
            consecutive: 1
        )
        let inserted = try sceneStore.insert(makeScene(name: "高温", trigger: trigger))

        let loaded = try XCTUnwrap(sceneStore.fetch(id: inserted.id))
        XCTAssertEqual(loaded.trigger.metricKey, "temperature_celsius")

        let row = try XCTUnwrap(
            testDatabase.database.query("SELECT trigger FROM scenarios WHERE id = ?;", [.text(inserted.id.uuidString)]).first
        )
        let stored = try XCTUnwrap(row.text("trigger"))
        XCTAssertTrue(stored.contains("\"temperature_celsius\""), "落库必须是 canonical：\(stored)")
        XCTAssertFalse(stored.contains("\"metric\":\"temperature\""), "不得把短名写回本地：\(stored)")
    }

    func testSceneUploadPayloadUsesCanonicalMetric() throws {
        let trigger = SceneTrigger.metricThreshold(
            device: makeSceneReference(externalID: "DEV-1"),
            deviceType: "environmental_sensor",
            metric: "temp",
            comparator: .gte,
            threshold: 30,
            consecutive: 1
        )
        let input = SceneCreateInput(
            name: "高温",
            enabled: true,
            cooldownSeconds: 300,
            trigger: trigger,
            actions: [.notify(title: "高温", body: "{device}")]
        )
        let data = try JSONEncoder().encode(input)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let triggerObject = try XCTUnwrap(object["trigger"] as? [String: Any])
        let metricObject = try XCTUnwrap(triggerObject["metric"] as? [String: Any])
        XCTAssertEqual(metricObject["metric"] as? String, "temperature_celsius")
    }

    /// 本轮核心收益：iOS 选「温度」创建的场景与 Android 用同义旧 id 创建的场景指向同一指标。
    func testIOSSceneMatchesAndroidSynonymScene() throws {
        let iosTrigger = SceneTrigger.metricThreshold(
            device: makeSceneReference(externalID: "DEV-1"),
            deviceType: "environmental_sensor",
            metric: ReadingMetric.temperatureCelsius.rawValue,
            comparator: .gte,
            threshold: 30,
            consecutive: 1
        )
        let androidJSON = """
        {"kind":"metric_threshold","device":{"platform":"ios","externalId":"DEV-1"},
         "deviceType":"environmental_sensor",
         "metric":{"metric":"temperature","comparator":"gte","threshold":30,"consecutive":1}}
        """
        let androidTrigger = try JSONDecoder().decode(SceneTrigger.self, from: Data(androidJSON.utf8))

        XCTAssertEqual(iosTrigger.metricKey, androidTrigger.metricKey)
        XCTAssertEqual(iosTrigger.metricKey, "temperature_celsius")
        XCTAssertEqual(
            Scene.signature(name: "高温", enabled: true, cooldownSeconds: 300, trigger: iosTrigger, actions: []),
            Scene.signature(name: "高温", enabled: true, cooldownSeconds: 300, trigger: androidTrigger, actions: []),
            "同义场景的内容签名应一致，避免两端重复创建"
        )
    }

    func testUnknownSceneMetricIsPreserved() throws {
        let androidJSON = """
        {"kind":"metric_threshold","device":{"platform":"ios","externalId":"DEV-1"},
         "deviceType":"environmental_sensor",
         "metric":{"metric":"custom-glucose","comparator":"gte","threshold":5.6,"consecutive":1}}
        """
        let trigger = try JSONDecoder().decode(SceneTrigger.self, from: Data(androidJSON.utf8))
        XCTAssertEqual(trigger.metricKey, "custom_glucose", "未知场景指标归一后原样保留，不折叠成 other")
    }
}
