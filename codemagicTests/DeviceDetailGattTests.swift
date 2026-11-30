import XCTest
@testable import codemagic

/// 详情页实况 GATT：拓扑来自真实服务发现，读取只在已连接时可发起，
/// 断开 / 换设备清空，迟到回调不得写回。
final class DeviceDetailGattTests: XCTestCase {
    private var testDatabase: TestDatabase!
    private var bluetooth: FakeBluetoothService!
    private var productService: StubProductService!
    private var cacheStore: DeviceInfoCacheStore!
    private var savedDeviceStore: SavedDeviceStore!
    private var readingsStore: ReadingsStore!

    private let fixedNow = Date(timeIntervalSince1970: 1_000)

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

    private func makeViewModel(device: SavedDevice) throws -> DeviceDetailViewModel {
        try savedDeviceStore.upsert(device)
        return DeviceDetailViewModel(
            device: device,
            bluetooth: bluetooth,
            productService: productService,
            cacheStore: cacheStore,
            savedDeviceStore: savedDeviceStore,
            readingsStore: readingsStore,
            now: { [fixedNow] in fixedNow }
        )
    }

    private var batteryService: GattServiceInfo {
        GattTopology.service(
            serviceUUID: "180f",
            characteristics: [(uuid: "2a19", properties: 0x02)]
        )
    }

    private var batteryCharacteristic: GattCharacteristicInfo {
        batteryService.characteristics[0]
    }

    func testReadRejectedWhenNotConnected() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        // 连接尚未建立 / 已断开时都不允许发起读取。
        bluetooth.disconnect(peripheralID: device.peripheralID)

        XCTAssertFalse(viewModel.readCharacteristic(batteryCharacteristic))
        XCTAssertTrue(bluetooth.gattReadRequests.isEmpty)
        XCTAssertEqual(viewModel.notice, L10n.t("device.detail.gatt.readUnavailable"))
    }

    func testReadRejectedForNonReadableCharacteristic() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.markConnected(device.peripheralID)
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))

        let notifyOnly = GattCharacteristicInfo(uuid: "2a37", name: "Heart Rate", properties: [.notify])
        XCTAssertFalse(viewModel.readCharacteristic(notifyOnly))
        XCTAssertTrue(bluetooth.gattReadRequests.isEmpty)
    }

    func testTopologyAndSuccessfulReadUpdateSnapshot() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.markConnected(device.peripheralID)
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))

        bluetooth.emitGattTopology(device.peripheralID, services: [batteryService])

        XCTAssertEqual(viewModel.gattServicesState, .ready)
        XCTAssertEqual(viewModel.gattSnapshot.services, [batteryService])

        bluetooth.gattReadResult = .success(Data([0x64]))
        XCTAssertTrue(viewModel.readCharacteristic(batteryCharacteristic))

        XCTAssertEqual(bluetooth.gattReadRequests.count, 1)
        XCTAssertEqual(bluetooth.gattReadRequests[0].peripheralID, device.peripheralID)
        XCTAssertEqual(bluetooth.gattReadRequests[0].characteristicUUID, "2a19")
        XCTAssertEqual(
            viewModel.gattReadDisplay(for: batteryCharacteristic),
            .value(hex: "64", size: 1, updatedAt: fixedNow)
        )
    }

    func testFailedReadShowsStatusAndKeepsNoBytes() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.markConnected(device.peripheralID)
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))
        bluetooth.emitGattTopology(device.peripheralID, services: [batteryService])

        bluetooth.gattReadResult = .failure(.failed(status: 133, message: "GATT_ERROR"))
        XCTAssertTrue(viewModel.readCharacteristic(batteryCharacteristic))

        XCTAssertEqual(
            viewModel.gattReadDisplay(for: batteryCharacteristic),
            .failed(status: 133)
        )
        XCTAssertEqual(viewModel.gattSnapshot.reads["2a19"]?.hex, "")
    }

    func testDisconnectClearsTopologyAndReads() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.markConnected(device.peripheralID)
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))
        bluetooth.emitGattTopology(device.peripheralID, services: [batteryService])
        bluetooth.gattReadResult = .success(Data([0x64]))
        XCTAssertTrue(viewModel.readCharacteristic(batteryCharacteristic))

        bluetooth.emitConnection(.disconnected(peripheralID: device.peripheralID, errorMessage: nil))
        bluetooth.disconnect(peripheralID: device.peripheralID)

        XCTAssertEqual(viewModel.gattServicesState, .disconnected)
        XCTAssertTrue(viewModel.gattSnapshot.services.isEmpty)
        XCTAssertTrue(viewModel.gattSnapshot.reads.isEmpty)
    }

    func testLateReadAfterDisconnectIsDropped() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.markConnected(device.peripheralID)
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))
        bluetooth.emitGattTopology(device.peripheralID, services: [batteryService])

        bluetooth.defersGattReads = true
        bluetooth.gattReadResult = .success(Data([0x64]))
        XCTAssertTrue(viewModel.readCharacteristic(batteryCharacteristic))

        bluetooth.emitConnection(.disconnected(peripheralID: device.peripheralID, errorMessage: nil))
        bluetooth.completePendingGattReads()

        XCTAssertTrue(viewModel.gattSnapshot.reads.isEmpty, "断开后才返回的读取结果不得写回")
    }

    func testTeardownClearsTopologyAndTopologyHandler() throws {
        let device = makeSavedDevice()
        let viewModel = try makeViewModel(device: device)
        viewModel.start()
        bluetooth.markConnected(device.peripheralID)
        bluetooth.emitConnection(.connected(peripheralID: device.peripheralID))
        bluetooth.emitGattTopology(device.peripheralID, services: [batteryService])

        viewModel.teardown()

        XCTAssertTrue(viewModel.gattSnapshot.services.isEmpty)
        XCTAssertNil(bluetooth.gattTopologyHandler)
    }
}
