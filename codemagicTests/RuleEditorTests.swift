import XCTest
@testable import codemagic

/// 规则编辑：预填、保存沿用原身份、目标设备缺失时不静默改绑。
final class RuleEditorTests: XCTestCase {
    private let deviceID = UUID()
    private var savedRules: [DeviceRule] = []

    private func makeEditor(_ rule: DeviceRule?) -> RuleEditorViewController {
        RuleEditorViewController(
            rule: rule,
            deviceOptions: [(nil, "全部已保存设备"), (deviceID, "客厅温湿度")]
        ) { [weak self] rule in
            self?.savedRules.append(rule)
        }
    }

    func testEditingRulePrefillsEveryField() {
        let createdAt = Date(timeIntervalSince1970: 1000)
        let rule = DeviceRule(
            id: UUID(),
            name: "高温提醒",
            trigger: .readingThreshold,
            threshold: -70,
            metric: .temperatureCelsius,
            comparison: .lessOrEqual,
            readingThreshold: 18.5,
            consecutive: 3,
            deviceID: deviceID,
            isEnabled: false,
            createdAt: createdAt,
            updatedAt: createdAt.addingTimeInterval(10),
            syncState: .synced
        )

        let editor = makeEditor(rule)
        editor.loadViewIfNeeded()

        XCTAssertEqual(editor.title, L10n.t("rule.editor.editRule"))
        XCTAssertEqual(editor.nameForTesting, "高温提醒")
        XCTAssertEqual(editor.triggerForTesting, .readingThreshold)
        XCTAssertEqual(editor.triggerIndexForTesting, 2)
        XCTAssertEqual(editor.thresholdForTesting, -70)
        XCTAssertEqual(editor.metricForTesting, .temperatureCelsius)
        XCTAssertEqual(editor.comparisonForTesting, .lessOrEqual)
        XCTAssertEqual(editor.readingThresholdTextForTesting, "18.5")
        XCTAssertEqual(editor.consecutiveForTesting, 3)
        XCTAssertEqual(editor.selectedDeviceIDForTesting, deviceID)
        XCTAssertEqual(editor.targetTitleForTesting, "客厅温湿度")
    }

    func testSavingEditedRuleKeepsIdentityAndEnabledState() {
        let createdAt = Date(timeIntervalSince1970: 1000)
        let rule = DeviceRule(
            id: UUID(),
            name: "弱信号",
            trigger: .rssiBelowThreshold,
            threshold: -20,
            deviceID: deviceID,
            isEnabled: false,
            createdAt: createdAt,
            updatedAt: createdAt.addingTimeInterval(10),
            syncState: .synced
        )
        let editor = makeEditor(rule)
        editor.loadViewIfNeeded()
        // 阈值滑块范围覆盖到 -20，编辑不会把原值截断成 -30。
        XCTAssertEqual(editor.thresholdForTesting, -20)

        editor.saveForTesting()

        XCTAssertEqual(savedRules.count, 1)
        let saved = savedRules[0]
        XCTAssertEqual(saved.id, rule.id)
        XCTAssertEqual(saved.createdAt, createdAt)
        XCTAssertFalse(saved.isEnabled)
        XCTAssertEqual(saved.syncState, .pending)
        XCTAssertGreaterThan(saved.updatedAt, createdAt)
        XCTAssertEqual(saved.name, "弱信号")
        XCTAssertEqual(saved.trigger, .rssiBelowThreshold)
        XCTAssertEqual(saved.threshold, -20)
        XCTAssertEqual(saved.deviceID, deviceID)
    }

    func testSavingNewRuleStillCreatesEnabledRule() {
        let editor = makeEditor(nil)
        editor.loadViewIfNeeded()
        XCTAssertEqual(editor.title, L10n.t("rule.editor.newRule"))

        editor.saveForTesting()

        XCTAssertEqual(savedRules.count, 1)
        XCTAssertTrue(savedRules[0].isEnabled)
        XCTAssertNil(savedRules[0].deviceID)
        XCTAssertEqual(savedRules[0].trigger, .disconnect)
        XCTAssertEqual(savedRules[0].name, L10n.t("rule.editor.disconnectName"))
    }

    func testEditingRuleWithDeletedTargetKeepsDeviceID() {
        let missingDeviceID = UUID()
        let rule = DeviceRule(
            name: "已删除设备",
            trigger: .disconnect,
            deviceID: missingDeviceID,
            isEnabled: true,
            syncState: .synced
        )
        let editor = makeEditor(rule)
        editor.loadViewIfNeeded()

        XCTAssertEqual(editor.selectedDeviceIDForTesting, missingDeviceID)
        XCTAssertEqual(editor.targetTitleForTesting, L10n.t("common.deviceDeleted"))

        editor.saveForTesting()

        XCTAssertEqual(savedRules.first?.deviceID, missingDeviceID)
    }
}
