import XCTest
@testable import codemagic

/// GATT 服务 / 特征映射：标准 UUID 解读、属性位与原始字节展示都必须确定。
final class GattTopologyTests: XCTestCase {
    private let deviceInfo = "0000180a-0000-1000-8000-00805f9b34fb"
    private let firmwareRevision = "00002a26-0000-1000-8000-00805f9b34fb"
    private let nusService = "6e400001-b5a3-f393-e0a9-e50e24dcca9e"
    private let nusTX = "6e400003-b5a3-f393-e0a9-e50e24dcca9e"

    func testStandardUUIDsGetNamesAndShortForm() {
        XCTAssertEqual(GattTopology.serviceName(uuid: deviceInfo), "Device Information")
        XCTAssertEqual(GattTopology.shortUUID(deviceInfo.uppercased()), "180A")
        XCTAssertEqual(GattTopology.shortUUID("180d"), "180D")
        XCTAssertEqual(GattTopology.characteristicName(uuid: firmwareRevision), "Firmware Revision String")
        XCTAssertNil(GattTopology.shortUUID(nusService))
        XCTAssertEqual(GattTopology.serviceName(uuid: nusService), "Nordic UART Service")
        XCTAssertEqual(GattTopology.characteristicName(uuid: nusTX), "NUS TX")
    }

    func testPropertyBitsMapToReadableFlags() {
        XCTAssertEqual(GattTopology.properties(rawValue: 0x02), GattProperty.read)
        XCTAssertEqual(GattTopology.properties(rawValue: 0x02 | 0x10), GattProperty.read.union(.notify))
        XCTAssertEqual(
            GattTopology.properties(rawValue: 0x01 | 0x04 | 0x08 | 0x20 | 0x40),
            GattProperty.broadcast
                .union(.writeWithoutResponse)
                .union(.write)
                .union(.indicate)
                .union(.authenticatedSignedWrites)
        )
        XCTAssertEqual(GattTopology.properties(rawValue: 0), [])
        XCTAssertTrue(GattTopology.properties(rawValue: 0x02).contains(.read))
        XCTAssertFalse(GattTopology.properties(rawValue: 0x02).contains(.notify))
    }

    func testServiceSnapshotKeepsOrderNamesAndReadability() {
        let service = GattTopology.service(
            serviceUUID: deviceInfo,
            characteristics: [
                (uuid: firmwareRevision, properties: 0x02),
                (uuid: "00002a05-0000-1000-8000-00805f9b34fb", properties: 0x20),
            ]
        )

        XCTAssertEqual(service.uuid, deviceInfo)
        XCTAssertEqual(service.name, "Device Information")
        XCTAssertEqual(
            service.characteristics.map(\.name),
            ["Firmware Revision String", "Service Changed"]
        )
        XCTAssertTrue(service.characteristics[0].readable)
        XCTAssertFalse(service.characteristics[1].readable)
        XCTAssertEqual(service.characteristics[1].properties, GattProperty.indicate)
    }

    func testUnknownUUIDKeepsEmptyNameButStillListsProperties() {
        let service = GattTopology.service(
            serviceUUID: "12345678-1234-1234-1234-123456789abc",
            characteristics: [(uuid: "87654321-4321-4321-4321-cba987654321", properties: 0x02)]
        )
        XCTAssertEqual(service.name, "")
        XCTAssertEqual(service.characteristics[0].name, "")
        XCTAssertTrue(service.characteristics[0].readable)
    }

    func testHexIsUppercaseSpaceSeparatedAndEmptyForEmptyData() {
        XCTAssertEqual(GattTopology.hex(Data([0x0A, 0xFF, 0x00])), "0A FF 00")
        XCTAssertEqual(GattTopology.hex(Data()), "")
    }

    func testPropertyTextUsesLocalizedLabelsAndFallsBackForUnknownBits() {
        let read = GattCharacteristicInfo(
            uuid: "2a19",
            name: "Battery Level",
            properties: [.read, .notify]
        )
        XCTAssertFalse(read.propertyText.isEmpty)
        XCTAssertFalse(read.propertyText.contains("device.detail"), "属性标签不得回退成 key")

        let unknown = GattCharacteristicInfo(uuid: "abcd", name: "", properties: [])
        XCTAssertEqual(unknown.propertyText, "—")
    }

    func testWritableFlagsFollowWriteProperties() {
        let withResponse = GattTopology.service(
            serviceUUID: "180d",
            characteristics: [(uuid: "2a39", properties: 0x08)]
        ).characteristics[0]
        XCTAssertTrue(withResponse.writable)
        XCTAssertTrue(withResponse.writableWithResponse)

        let withoutResponse = GattTopology.service(
            serviceUUID: "180d",
            characteristics: [(uuid: "2a39", properties: 0x04)]
        ).characteristics[0]
        XCTAssertTrue(withoutResponse.writable)
        XCTAssertFalse(withoutResponse.writableWithResponse)

        let notifyOnly = GattTopology.service(
            serviceUUID: "180d",
            characteristics: [(uuid: "2a37", properties: 0x10)]
        ).characteristics[0]
        XCTAssertFalse(notifyOnly.writable)
    }

    func testParseHexAcceptsSpacesCommasAndPrefixes() {
        XCTAssertEqual(GattTopology.parseHex("0A FF"), Data([0x0A, 0xFF]))
        XCTAssertEqual(GattTopology.parseHex("0aff"), Data([0x0A, 0xFF]))
        XCTAssertEqual(GattTopology.parseHex("0x0A, 0x0F"), Data([0x0A, 0x0F]))
    }

    func testParseHexRejectsEmptyOddInvalidAndOversizedInput() {
        XCTAssertNil(GattTopology.parseHex(""))
        XCTAssertNil(GattTopology.parseHex("   "))
        XCTAssertNil(GattTopology.parseHex("A"))
        XCTAssertNil(GattTopology.parseHex("0A 0"))
        XCTAssertNil(GattTopology.parseHex("GG"))
        XCTAssertNil(
            GattTopology.parseHex(String(repeating: "AA", count: GattTopology.maxWriteBytes + 1))
        )
    }

    func testDisplayUUIDAddsShortCodeOnlyForStandardUUIDs() {
        XCTAssertEqual(
            GattTopology.displayUUID(deviceInfo.uppercased()),
            "180A · \(deviceInfo)"
        )
        XCTAssertEqual(GattTopology.displayUUID(nusService), nusService)
    }
}

/// 实况 GATT 会话：断开清空、换设备丢弃、读取失败不冒充成功。
final class GattLiveSessionTests: XCTestCase {
    private let heartRate = GattTopology.service(
        serviceUUID: "180d",
        characteristics: [(uuid: "2a37", properties: 0x10)]
    )

    private let battery = GattTopology.service(
        serviceUUID: "180f",
        characteristics: [(uuid: "2a19", properties: 0x02)]
    )

    func testDisconnectedStateNeverRendersServices() {
        XCTAssertEqual(
            GattLiveSession.servicesState(connected: false, services: [heartRate]),
            .disconnected
        )
        XCTAssertEqual(
            GattLiveSession.servicesState(connected: true, services: []),
            .empty
        )
        XCTAssertEqual(
            GattLiveSession.servicesState(connected: true, services: [heartRate]),
            .ready
        )
    }

    func testDisconnectClearsDiscoveredServicesAndReads() {
        let session = GattLiveSession()
        session.onServicesDiscovered(deviceID: "AA:BB", services: [heartRate])
        session.onRead(
            uuid: "2a37",
            data: Data([0x01]),
            status: GattStatus.success,
            at: Date(timeIntervalSince1970: 1)
        )
        XCTAssertFalse(session.snapshot.services.isEmpty)
        XCTAssertFalse(session.snapshot.reads.isEmpty)

        session.onDisconnected()

        XCTAssertEqual(session.snapshot, .empty)
    }

    func testSwitchingDeviceDropsOldServicesAndReads() {
        let session = GattLiveSession()
        session.onServicesDiscovered(deviceID: "AA:BB", services: [heartRate])
        session.onRead(
            uuid: "2a37",
            data: Data([0x01]),
            status: GattStatus.success,
            at: Date(timeIntervalSince1970: 1)
        )

        session.onServicesDiscovered(deviceID: "CC:DD", services: [battery])

        XCTAssertEqual(session.snapshot.deviceID, "CC:DD")
        XCTAssertEqual(session.snapshot.services, [battery])
        XCTAssertTrue(session.snapshot.reads.isEmpty)
    }

    func testRediscoveringSameDeviceKeepsReads() {
        let session = GattLiveSession()
        session.onServicesDiscovered(deviceID: "AA:BB", services: [heartRate])
        session.onRead(
            uuid: "2a37",
            data: Data([0x01]),
            status: GattStatus.success,
            at: Date(timeIntervalSince1970: 1)
        )

        session.onServicesDiscovered(deviceID: "AA:BB", services: [heartRate, battery])

        XCTAssertEqual(session.snapshot.services, [heartRate, battery])
        XCTAssertEqual(session.snapshot.reads.count, 1)
    }

    func testSuccessfulReadKeepsRawBytes() {
        let session = GattLiveSession()
        let now = Date(timeIntervalSince1970: 42)

        session.onRead(uuid: "2A37", data: Data([0x10, 0x2A]), status: GattStatus.success, at: now)

        guard let value = session.snapshot.reads["2a37"] else {
            return XCTFail("应保留读取结果")
        }
        XCTAssertEqual(value.hex, "10 2A")
        XCTAssertEqual(value.size, 2)
        XCTAssertEqual(value.updatedAt, now)
        XCTAssertTrue(value.success)
        XCTAssertEqual(
            GattLiveSession.readDisplay(value),
            GattReadDisplay.value(hex: "10 2A", size: 2, updatedAt: now)
        )
    }

    func testFailedReadOverwritesPreviousSuccessAndExposesNoBytes() {
        let session = GattLiveSession()
        session.onRead(
            uuid: "2a37",
            data: Data([0x10]),
            status: GattStatus.success,
            at: Date(timeIntervalSince1970: 1)
        )

        // 失败回调可能带着旧数据，必须丢弃，不能冒充成功读数。
        session.onRead(
            uuid: "2a37",
            data: Data([0x10, 0x2A]),
            status: 133,
            at: Date(timeIntervalSince1970: 2)
        )

        guard let value = session.snapshot.reads["2a37"] else {
            return XCTFail("应保留失败记录")
        }
        XCTAssertFalse(value.success)
        XCTAssertEqual(value.status, 133)
        XCTAssertEqual(value.hex, "")
        XCTAssertEqual(value.size, 0)
        XCTAssertEqual(GattLiveSession.readDisplay(value), .failed(status: 133))
    }

    func testNoReadYetHasNoDisplay() {
        XCTAssertNil(GattLiveSession.readDisplay(nil))
    }

    func testSuccessfulWriteKeepsByteCount() {
        let session = GattLiveSession()
        session.onServicesDiscovered(deviceID: "AA:BB", services: [heartRate])
        let now = Date(timeIntervalSince1970: 7)

        session.onWrite(uuid: "2A39", byteCount: 2, status: GattStatus.success, at: now)

        guard let result = session.snapshot.writes["2a39"] else {
            return XCTFail("应保留写入结果")
        }
        XCTAssertTrue(result.success)
        XCTAssertEqual(result.byteCount, 2)
        XCTAssertEqual(GattLiveSession.writeDisplay(result), .value(byteCount: 2, updatedAt: now))
    }

    func testFailedWriteOverwritesPreviousSuccessAndDropsByteCount() {
        let session = GattLiveSession()
        session.onWrite(
            uuid: "2a39",
            byteCount: 2,
            status: GattStatus.success,
            at: Date(timeIntervalSince1970: 1)
        )

        session.onWrite(
            uuid: "2a39",
            byteCount: 2,
            status: 133,
            at: Date(timeIntervalSince1970: 2)
        )

        guard let result = session.snapshot.writes["2a39"] else {
            return XCTFail("应保留失败记录")
        }
        XCTAssertFalse(result.success)
        XCTAssertEqual(result.status, 133)
        XCTAssertEqual(result.byteCount, 0)
        XCTAssertEqual(GattLiveSession.writeDisplay(result), .failed(status: 133))
        XCTAssertNil(GattLiveSession.writeDisplay(nil))
    }

    func testSwitchAndDisconnectClearWriteResults() {
        let session = GattLiveSession()
        session.onServicesDiscovered(deviceID: "AA:BB", services: [heartRate])
        session.onWrite(
            uuid: "2a39",
            byteCount: 1,
            status: GattStatus.success,
            at: Date(timeIntervalSince1970: 1)
        )

        session.onServicesDiscovered(deviceID: "CC:DD", services: [battery])
        XCTAssertTrue(session.snapshot.writes.isEmpty)

        session.onWrite(
            uuid: "2a19",
            byteCount: 1,
            status: GattStatus.success,
            at: Date(timeIntervalSince1970: 2)
        )
        session.onDisconnected()
        XCTAssertEqual(session.snapshot, .empty)
    }
}
