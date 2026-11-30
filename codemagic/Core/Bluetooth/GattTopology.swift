import Foundation

/// GATT characteristic 属性位；数值与 `CBCharacteristicProperties` / Android 属性位一致。
struct GattProperty: OptionSet, Hashable {
    let rawValue: UInt

    init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    static let broadcast = GattProperty(rawValue: 0x01)
    static let read = GattProperty(rawValue: 0x02)
    static let writeWithoutResponse = GattProperty(rawValue: 0x04)
    static let write = GattProperty(rawValue: 0x08)
    static let notify = GattProperty(rawValue: 0x10)
    static let indicate = GattProperty(rawValue: 0x20)
    static let authenticatedSignedWrites = GattProperty(rawValue: 0x40)

    /// 按系统属性位从低到高返回已知位，未知位（如扩展属性）不伪造标签。
    var ordered: [GattProperty] {
        [.broadcast, .read, .writeWithoutResponse, .write, .notify, .indicate, .authenticatedSignedWrites]
            .filter { contains($0) }
    }

    var title: String {
        switch self {
        case .broadcast: return L10n.t("device.detail.gatt.prop.broadcast")
        case .read: return L10n.t("device.detail.gatt.prop.read")
        case .writeWithoutResponse: return L10n.t("device.detail.gatt.prop.writeNoResponse")
        case .write: return L10n.t("device.detail.gatt.prop.write")
        case .notify: return L10n.t("device.detail.gatt.prop.notify")
        case .indicate: return L10n.t("device.detail.gatt.prop.indicate")
        case .authenticatedSignedWrites: return L10n.t("device.detail.gatt.prop.signedWrite")
        default: return ""
        }
    }
}

/// 服务发现得到的一个特征；[name] 由标准 UUID 表解读，未知 UUID 留空由界面兜底。
struct GattCharacteristicInfo: Hashable {
    let uuid: String
    let name: String
    let properties: GattProperty

    var readable: Bool { properties.contains(.read) }

    /// 两种写属性都算可写；是否等响应由 [writableWithResponse] 决定。
    var writable: Bool {
        properties.contains(.write) || properties.contains(.writeWithoutResponse)
    }

    var writableWithResponse: Bool { properties.contains(.write) }

    var propertyText: String {
        let labels = properties.ordered.map(\.title).filter { !$0.isEmpty }
        return labels.isEmpty ? "—" : labels.joined(separator: " / ")
    }
}

/// 服务发现得到的一个服务，特征顺序保持系统返回顺序。
struct GattServiceInfo: Hashable {
    let uuid: String
    let name: String
    let characteristics: [GattCharacteristicInfo]
}

/// 一次 GATT 特征读取的原始结果；失败时 [hex] 为空、[size] 为 0，界面只能提示状态码。
struct GattCharacteristicValue: Equatable {
    let hex: String
    let size: Int
    let status: Int
    let updatedAt: Date

    var success: Bool { status == GattStatus.success }
}

/// 读取结果展示语义；失败永远不会被当成一次成功读数。
enum GattReadDisplay: Equatable {
    case value(hex: String, size: Int, updatedAt: Date)
    case failed(status: Int)
}

/// 一次 GATT 特征写入的结果；失败只保留状态码，不保留写入内容。
struct GattWriteResult: Equatable {
    let status: Int
    let byteCount: Int
    let updatedAt: Date

    var success: Bool { status == GattStatus.success }
}

/// 写入结果的展示语义；失败永远不会被当成一次成功写入。
enum GattWriteDisplay: Equatable {
    case value(byteCount: Int, updatedAt: Date)
    case failed(status: Int)
}

/// 实况服务区块的三种展示态：未连接、已连接但服务为空、可展示服务列表。
enum GattServicesState: Equatable {
    case disconnected
    case empty
    case ready
}

/// 与 `GATT_SUCCESS` 对齐的常量；领域层不直接依赖 CoreBluetooth。
enum GattStatus {
    static let success = 0
}

/// 读取被拒绝或底层失败的原因；[statusCode] 用于界面展示与断言。
enum GattReadError: Error, Equatable {
    case notConnected
    case notReadable
    case notFound
    case superseded
    case timedOut
    case failed(status: Int, message: String)

    var statusCode: Int {
        switch self {
        case .notConnected: return -1
        case .notReadable: return -2
        case .notFound: return -3
        case .superseded: return -4
        case .timedOut: return -5
        case .failed(let status, _): return status
        }
    }
}

/// 写入被拒绝或底层失败的原因；[statusCode] 用于界面展示与断言。
enum GattWriteError: Error, Equatable {
    case notConnected
    case notWritable
    case notFound
    case invalidLength
    case timedOut
    case failed(status: Int, message: String)

    var statusCode: Int {
        switch self {
        case .notConnected: return -1
        case .notWritable: return -2
        case .notFound: return -3
        case .invalidLength: return -4
        case .timedOut: return -5
        case .failed(let status, _): return status
        }
    }
}

/// GATT 服务 / 特征的纯映射：把系统 UUID + 属性位转成可展示、可断言的领域模型。
enum GattTopology {
    private static let baseSuffix = "-0000-1000-8000-00805f9b34fb"

    private static let serviceNames: [String: String] = [
        "1800": "Generic Access",
        "1801": "Generic Attribute",
        "1808": "Glucose",
        "1809": "Health Thermometer",
        "180a": "Device Information",
        "180d": "Heart Rate",
        "180f": "Battery Service",
        "1810": "Blood Pressure",
        "1812": "Human Interface Device",
        "1816": "Cycling Speed and Cadence",
        "1818": "Cycling Power",
        "181a": "Environmental Sensing",
        "181c": "User Data",
        "181d": "Weight Scale",
        "181e": "Bond Management",
        "1826": "Fitness Machine",
        "6e400001-b5a3-f393-e0a9-e50e24dcca9e": "Nordic UART Service",
    ]

    private static let characteristicNames: [String: String] = [
        "2a00": "Device Name",
        "2a01": "Appearance",
        "2a02": "Peripheral Privacy Flag",
        "2a04": "Peripheral Preferred Connection Parameters",
        "2a05": "Service Changed",
        "2a19": "Battery Level",
        "2a1c": "Temperature Measurement",
        "2a24": "Model Number String",
        "2a25": "Serial Number String",
        "2a26": "Firmware Revision String",
        "2a27": "Hardware Revision String",
        "2a28": "Software Revision String",
        "2a29": "Manufacturer Name String",
        "2a2a": "IEEE 11073-20601 Regulatory Certification Data List",
        "2a35": "Blood Pressure Measurement",
        "2a37": "Heart Rate Measurement",
        "2a38": "Body Sensor Location",
        "2a43": "Alert Category ID",
        "2a44": "Alert Notification Control Point",
        "2a46": "New Alert",
        "2a47": "Supported New Alert Category",
        "2a48": "Supported Unread Alert Category",
        "2a49": "Blood Pressure Feature",
        "2a50": "PnP ID",
        "2a5b": "CSC Measurement",
        "2a5c": "CSC Feature",
        "2a5d": "Sensor Location",
        "2a6d": "Pressure",
        "2a6e": "Temperature",
        "2a6f": "Humidity",
        "2a9b": "Body Fat Percentage",
        "2a9c": "BMI",
        "2a9d": "Weight Measurement",
        "6e400002-b5a3-f393-e0a9-e50e24dcca9e": "NUS RX",
        "6e400003-b5a3-f393-e0a9-e50e24dcca9e": "NUS TX",
    ]

    static func normalize(uuid: String) -> String {
        uuid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// 16 位标准 UUID 返回大写短码（如 `180A`）；自定义 128 位 UUID 返回 nil。
    /// CoreBluetooth 既可能返回 `180D`，也可能返回完整 128 位，两者都要识别。
    static func shortUUID(_ uuid: String) -> String? {
        let normalized = normalize(uuid: uuid)
        if normalized.count == 4, normalized.allSatisfy(isHexDigit) {
            return normalized.uppercased()
        }
        guard normalized.count == 36, normalized.hasSuffix(baseSuffix) else { return nil }
        return String(normalized.prefix(8).dropFirst(4)).uppercased()
    }

    static func serviceName(uuid: String) -> String? {
        let normalized = normalize(uuid: uuid)
        if let direct = serviceNames[normalized] { return direct }
        guard let short = shortUUID(normalized) else { return nil }
        return serviceNames[short.lowercased()]
    }

    static func characteristicName(uuid: String) -> String? {
        let normalized = normalize(uuid: uuid)
        if let direct = characteristicNames[normalized] { return direct }
        guard let short = shortUUID(normalized) else { return nil }
        return characteristicNames[short.lowercased()]
    }

    static func properties(rawValue: UInt) -> GattProperty {
        GattProperty(rawValue: rawValue)
    }

    /// 服务发现结果 -> 领域快照；特征顺序保持系统返回顺序。
    static func service(
        serviceUUID: String,
        characteristics: [(uuid: String, properties: UInt)]
    ) -> GattServiceInfo {
        GattServiceInfo(
            uuid: normalize(uuid: serviceUUID),
            name: serviceName(uuid: serviceUUID) ?? "",
            characteristics: characteristics.map { item in
                GattCharacteristicInfo(
                    uuid: normalize(uuid: item.uuid),
                    name: characteristicName(uuid: item.uuid) ?? "",
                    properties: properties(rawValue: item.properties)
                )
            }
        )
    }

    /// 原始字节的十六进制展示；空数据返回空串，不伪造占位值。
    static func hex(_ data: Data) -> String {
        data.map { String(format: "%02X", Int($0)) }.joined(separator: " ")
    }

    /// 单次 GATT 写入上限；超过 MTU 协商范围的值直接拒绝，不做截断。
    static let maxWriteBytes = 512

    /// 解析用户输入的十六进制写入内容：
    /// - 允许空格 / 逗号分隔与 `0x` 前缀，如 `0A FF`、`0aff`、`0x0A,0x0F`；
    /// - 空串、奇数长度、非法字符、超过 [maxWriteBytes] 一律返回 nil。
    static func parseHex(_ input: String) -> Data? {
        let tokens = input
            .split(whereSeparator: { $0.isWhitespace || $0 == "," })
        guard !tokens.isEmpty else { return nil }

        var bytes: [UInt8] = []
        for token in tokens {
            var digits = String(token)
            if digits.lowercased().hasPrefix("0x") {
                digits.removeFirst(2)
            }
            guard !digits.isEmpty, digits.count % 2 == 0 else { return nil }
            var index = digits.startIndex
            while index < digits.endIndex {
                let next = digits.index(index, offsetBy: 2)
                guard let value = UInt8(digits[index..<next], radix: 16) else { return nil }
                bytes.append(value)
                if bytes.count > maxWriteBytes { return nil }
                index = next
            }
        }
        return Data(bytes)
    }

    /// 展示用 UUID：标准 UUID 追加短码，自定义 UUID 只显示完整值（小写，与归一化一致）。
    static func displayUUID(_ uuid: String) -> String {
        let normalized = normalize(uuid: uuid)
        guard let short = shortUUID(normalized) else { return normalized }
        return "\(short) · \(normalized)"
    }

    private static func isHexDigit(_ character: Character) -> Bool {
        character.isHexDigit
    }
}

/// 当前连接的实况 GATT 会话（纯 Swift，可在单测中直接构造）。
///
/// 语义：
/// - 服务发现只对当前设备生效；换设备时旧服务与旧读数一起丢弃。
/// - 断开即清空，避免把上一台设备的拓扑带到下一次连接。
/// - 读取失败只记录状态码，不保留任何字节。
final class GattLiveSession {
    struct Snapshot: Equatable {
        var deviceID: String?
        var services: [GattServiceInfo] = []
        var reads: [String: GattCharacteristicValue] = [:]
        var writes: [String: GattWriteResult] = [:]

        static let empty = Snapshot()
    }

    private(set) var snapshot: Snapshot = .empty

    func onServicesDiscovered(deviceID: String, services: [GattServiceInfo]) {
        if snapshot.deviceID == deviceID {
            snapshot.services = services
        } else {
            // 切设备：旧设备的读数不能挂到新设备的特征上。
            snapshot = Snapshot(deviceID: deviceID, services: services)
        }
    }

    func onRead(uuid: String, data: Data?, status: Int, at: Date) {
        let success = status == GattStatus.success
        let entry = GattCharacteristicValue(
            hex: success ? GattTopology.hex(data ?? Data()) : "",
            size: success ? (data?.count ?? 0) : 0,
            status: status,
            updatedAt: at
        )
        snapshot.reads[GattTopology.normalize(uuid: uuid)] = entry
    }

    func onWrite(uuid: String, byteCount: Int, status: Int, at: Date) {
        let entry = GattWriteResult(
            status: status,
            byteCount: status == GattStatus.success ? byteCount : 0,
            updatedAt: at
        )
        snapshot.writes[GattTopology.normalize(uuid: uuid)] = entry
    }

    func onDisconnected() {
        snapshot = .empty
    }

    /// 未连接时即使还残留着服务，也必须按「未连接」展示。
    static func servicesState(connected: Bool, services: [GattServiceInfo]) -> GattServicesState {
        if !connected { return .disconnected }
        return services.isEmpty ? .empty : .ready
    }

    static func readDisplay(_ value: GattCharacteristicValue?) -> GattReadDisplay? {
        guard let value else { return nil }
        return value.success
            ? .value(hex: value.hex, size: value.size, updatedAt: value.updatedAt)
            : .failed(status: value.status)
    }

    static func writeDisplay(_ value: GattWriteResult?) -> GattWriteDisplay? {
        guard let value else { return nil }
        return value.success
            ? .value(byteCount: value.byteCount, updatedAt: value.updatedAt)
            : .failed(status: value.status)
    }
}
