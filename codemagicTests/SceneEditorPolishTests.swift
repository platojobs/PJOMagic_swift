import XCTest
@testable import codemagic

/// 产品走查修复：服务端场景编辑器的布局与指标回写。
final class SceneEditorPolishTests: XCTestCase {
    private let reference = SceneDeviceReference(platform: "android", externalID: "AA:BB:CC:00:00:01")

    private func makeDevice() -> SavedDevice {
        SavedDevice(
            peripheralID: UUID(),
            platform: "android",
            externalID: "AA:BB:CC:00:00:01",
            advertisedName: "客厅温湿度计",
            deviceType: "environmental_sensor"
        )
    }

    private func makeMetricScene() -> Scene {
        Scene(
            remoteID: "scene-temperature",
            name: "客厅温度过高提醒",
            trigger: .metricThreshold(
                device: reference,
                deviceType: "environmental_sensor",
                metric: "temperature_celsius",
                comparator: .gte,
                threshold: 28,
                consecutive: 3
            ),
            actions: [.log(message: "客厅温度超过阈值", level: .warn)],
            version: 4
        )
    }

    /// 编辑后保存必须原样写回服务端指标键，不能折叠成客户端枚举或「其他」。
    func testSavingExistingScenePreservesServerMetricKey() {
        let scene = makeMetricScene()
        var saved: Scene?
        let controller = SceneEditorViewController(
            scene: scene,
            devices: [makeDevice()]
        ) { saved = $0 }
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        controller.view.layoutIfNeeded()

        _ = controller.perform(NSSelectorFromString("saveTapped"))

        XCTAssertEqual(saved?.trigger.metricKey, "temperature_celsius")
        if case .metricThreshold(_, let deviceType, _, _, _, _) = saved?.trigger {
            XCTAssertEqual(deviceType, "environmental_sensor")
        } else {
            XCTFail("应保留指标阈值触发条件")
        }
        XCTAssertEqual(saved?.id, scene.id)
    }

    /// 目录类型在界面上必须是可读名，而不是服务端原始键。
    func testDeviceTypeDisplayName() {
        XCTAssertEqual(
            SceneDeviceTypeName.displayName("environmental_sensor"),
            L10n.t("scene.deviceType.environmentalSensor")
        )
        XCTAssertEqual(SceneDeviceTypeName.displayName("vendor_special_type"), "vendor_special_type")
    }

    /// 指标可读名：服务端别名与 iOS 白名单之外的指标都不能直接显示原始键。
    func testMetricTitleUsesReadableNames() {
        XCTAssertEqual(
            SceneEditorViewController.metricTitle(for: "temperature_celsius"),
            L10n.t("metric.temperature")
        )
        XCTAssertEqual(
            SceneEditorViewController.metricTitle(for: "cadence_rpm"),
            L10n.t("metric.cadence")
        )
        XCTAssertEqual(
            SceneEditorViewController.metricTitle(for: "vendor_custom_metric"),
            "vendor_custom_metric"
        )
    }

    /// 条件分区的字段必须纵向排列，不能横向挤压后被屏幕裁掉。
    func testTriggerFieldsStayInsideScreenWidth() {
        let controller = SceneEditorViewController(
            scene: makeMetricScene(),
            devices: [makeDevice()]
        ) { _ in }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        let width = controller.view.bounds.width
        XCTAssertEqual(width, 393, accuracy: 0.5)

        var controls: [UIView] = []
        func collect(_ view: UIView) {
            if view is UISegmentedControl || view is UITextField || view is UIButton {
                controls.append(view)
            }
            view.subviews.forEach(collect)
        }
        collect(controller.view)

        for control in controls where !control.isHidden {
            let frame = control.convert(control.bounds, to: controller.view)
            XCTAssertLessThanOrEqual(
                frame.maxX,
                width + 1,
                "\(type(of: control)) 超出屏幕：\(frame)"
            )
        }
    }
}

/// AppError 作为 `localizedDescription` 使用时不能再泄漏 Swift 枚举描述。
final class AppErrorDescriptionTests: XCTestCase {
    func testLocalizedDescriptionIsHumanReadable() {
        let error = AppError.sync("同步凭据写入失败")
        XCTAssertEqual(error.localizedDescription, "同步凭据写入失败")
        XCTAssertFalse(error.localizedDescription.contains("codemagic.AppError"))
    }
}
