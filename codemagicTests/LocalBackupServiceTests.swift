import XCTest
@testable import codemagic

final class LocalBackupServiceTests: XCTestCase {
    private var testDatabase: TestDatabase!
    private var ruleStore: DeviceRuleStore!
    private var scenarioStore: ScenarioStore!
    private var service: LocalBackupService!

    private let timestamp = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        testDatabase = try TestDatabase()
        ruleStore = DeviceRuleStore(database: testDatabase.database)
        scenarioStore = ScenarioStore(database: testDatabase.database)
        service = LocalBackupService(
            ruleStore: ruleStore,
            scenarioStore: scenarioStore,
            appVersion: "0.31.25",
            now: { self.timestamp }
        )
    }

    override func tearDownWithError() throws {
        service = nil
        scenarioStore = nil
        ruleStore = nil
        testDatabase?.cleanUp()
        try super.tearDownWithError()
    }

    func testExportIncludesActiveRulesAndManualScenarios() throws {
        try ruleStore.upsert(makeRule(name: "保留"))
        let deleted = makeRule(name: "已删除")
        try ruleStore.upsert(deleted)
        try ruleStore.softDelete(id: deleted.id, at: timestamp)
        try scenarioStore.upsert(makeScenario(name: "场景一"))
        try scenarioStore.upsert(makeScenario(name: "场景二"))

        let backup = try service.makeBackup()

        XCTAssertEqual(backup.format, LocalBackupFile.formatIdentifier)
        XCTAssertEqual(backup.schemaVersion, LocalBackupFile.currentSchemaVersion)
        XCTAssertEqual(backup.appVersion, "0.31.25")
        XCTAssertEqual(backup.rules.map(\.name), ["保留"], "软删除规则不进备份")
        XCTAssertEqual(backup.scenarios.map(\.name), ["场景一", "场景二"])
        XCTAssertFalse(backup.isEmpty)
    }

    func testEmptyDataReportsNothingToBackUp() throws {
        let backup = try service.makeBackup()
        XCTAssertTrue(backup.isEmpty)
        XCTAssertThrowsError(try service.writeTemporaryFile()) { error in
            XCTAssertEqual(error as? LocalBackupService.BackupError, .nothingToBackUp)
        }
    }

    func testRoundTripPreservesRuleFieldsAndScenarioActions() throws {
        let deviceID = UUID()
        let rule = DeviceRule(
            name: "高温告警",
            trigger: .readingThreshold,
            metric: .temperatureCelsius,
            comparison: .greaterOrEqual,
            readingThreshold: 31.5,
            consecutive: 3,
            deviceID: deviceID,
            isEnabled: true,
            createdAt: timestamp,
            updatedAt: timestamp.addingTimeInterval(60)
        )
        try ruleStore.upsert(rule)
        let scenario = Scenario(
            name: "回家",
            actions: [.connectDevice(deviceID), .muteAlerts(minutes: 30), .syncNow],
            createdAt: timestamp,
            updatedAt: timestamp
        )
        try scenarioStore.upsert(scenario)

        let data = try service.encode(try service.makeBackup())
        let decoded = try service.decode(data)

        XCTAssertEqual(decoded.rules.count, 1)
        XCTAssertEqual(decoded.rules[0].id, rule.id)
        XCTAssertEqual(decoded.rules[0].metric, "temperature_celsius")
        XCTAssertEqual(decoded.rules[0].deviceID, deviceID)
        XCTAssertEqual(decoded.rules[0].consecutive, 3)
        XCTAssertEqual(decoded.rules[0].updatedAt, rule.updatedAt)
        XCTAssertEqual(decoded.scenarios.count, 1)
        XCTAssertEqual(decoded.scenarios[0].actions, scenario.actions)
        XCTAssertEqual(decoded.scenarios[0].updatedAt, scenario.updatedAt)
    }

    func testImportMergesByIDAndKeepsLocalOnlyEntries() throws {
        let ruleA = makeRule(name: "A")
        let ruleC = makeRule(name: "C")
        try ruleStore.upsert(ruleA)
        try ruleStore.upsert(ruleC)
        let localScenario = makeScenario(name: "本机场景")
        try scenarioStore.upsert(localScenario)

        var importedA = ruleA
        importedA.name = "A-备份"
        let ruleB = makeRule(name: "B")
        let importedScenario = makeScenario(name: "备份场景")
        let backup = LocalBackupFile(
            format: LocalBackupFile.formatIdentifier,
            schemaVersion: LocalBackupFile.currentSchemaVersion,
            exportedAt: timestamp,
            appVersion: "0.31.25",
            rules: [importedA, ruleB].map(makeRuleDTO),
            scenarios: [importedScenario].map(makeScenarioDTO)
        )

        let result = try service.importBackup(data: service.encode(backup))

        XCTAssertEqual(result, LocalBackupService.ImportResult(
            importedRules: 2,
            importedScenarios: 1,
            skippedRules: 0
        ))
        let rules = try ruleStore.fetchAll()
        XCTAssertEqual(rules.count, 3, "本机独有条目保留")
        XCTAssertEqual(rules.first { $0.id == ruleA.id }?.name, "A-备份", "同名以备份为准")
        XCTAssertTrue(rules.contains { $0.id == ruleB.id })
        XCTAssertTrue(rules.contains { $0.id == ruleC.id })
        let scenarios = try scenarioStore.fetchAll()
        XCTAssertEqual(scenarios.count, 2)
        XCTAssertTrue(scenarios.contains { $0.id == localScenario.id })
        XCTAssertTrue(scenarios.contains { $0.id == importedScenario.id })
    }

    func testImportRejectsWrongFormatMalformedDataAndUnsupportedVersion() throws {
        var backup = try service.makeBackup()
        backup.format = "something-else"
        XCTAssertThrowsError(try service.decodeForImport(data: try service.encode(backup))) { error in
            XCTAssertEqual(error as? LocalBackupService.BackupError, .notABackup)
        }

        backup.format = LocalBackupFile.formatIdentifier
        backup.schemaVersion = 2
        XCTAssertThrowsError(try service.decodeForImport(data: try service.encode(backup))) { error in
            XCTAssertEqual(error as? LocalBackupService.BackupError, .unsupportedVersion(2))
        }

        XCTAssertThrowsError(try service.decodeForImport(data: Data("not json".utf8))) { error in
            XCTAssertEqual(error as? LocalBackupService.BackupError, .notABackup)
        }
    }

    func testImportSkipsUnknownRuleEnumsWithoutDroppingValidRules() throws {
        let valid = makeRuleDTO(makeRule(name: "有效"))
        var invalid = valid
        invalid.id = UUID()
        invalid.trigger = "futureTrigger"
        let backup = LocalBackupFile(
            format: LocalBackupFile.formatIdentifier,
            schemaVersion: LocalBackupFile.currentSchemaVersion,
            exportedAt: timestamp,
            appVersion: "0.31.25",
            rules: [invalid, valid],
            scenarios: []
        )

        let result = try service.importBackup(data: service.encode(backup))

        XCTAssertEqual(result.importedRules, 1)
        XCTAssertEqual(result.skippedRules, 1)
        XCTAssertEqual(try ruleStore.fetchAll().map(\.name), ["有效"])
    }

    func testImportKeepsDeviceBindingEvenWhenDeviceIsMissingLocally() throws {
        let missingDeviceID = UUID()
        let rule = DeviceRule(
            name: "绑定已删除设备",
            trigger: .disconnect,
            deviceID: missingDeviceID,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let backup = LocalBackupFile(
            format: LocalBackupFile.formatIdentifier,
            schemaVersion: LocalBackupFile.currentSchemaVersion,
            exportedAt: timestamp,
            appVersion: "0.31.25",
            rules: [makeRuleDTO(rule)],
            scenarios: []
        )

        _ = try service.importBackup(data: service.encode(backup))

        XCTAssertEqual(try ruleStore.fetchAll().first?.deviceID, missingDeviceID)
    }

    // MARK: - Helpers

    private func makeRule(name: String) -> DeviceRule {
        DeviceRule(
            name: name,
            trigger: .rssiBelowThreshold,
            threshold: -80,
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private func makeScenario(name: String) -> Scenario {
        Scenario(
            name: name,
            actions: [.startBackgroundCollection, .syncNow],
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private func makeRuleDTO(_ rule: DeviceRule) -> LocalBackupFile.RuleEntry {
        LocalBackupFile.RuleEntry(
            id: rule.id,
            name: rule.name,
            trigger: rule.trigger.rawValue,
            threshold: rule.threshold,
            metric: rule.metric?.rawValue,
            comparison: rule.comparison.rawValue,
            readingThreshold: rule.readingThreshold,
            consecutive: rule.consecutive,
            deviceID: rule.deviceID,
            isEnabled: rule.isEnabled,
            createdAt: rule.createdAt,
            updatedAt: rule.updatedAt
        )
    }

    private func makeScenarioDTO(_ scenario: Scenario) -> LocalBackupFile.ScenarioEntry {
        LocalBackupFile.ScenarioEntry(
            id: scenario.id,
            name: scenario.name,
            actions: scenario.actions,
            createdAt: scenario.createdAt,
            updatedAt: scenario.updatedAt
        )
    }
}
