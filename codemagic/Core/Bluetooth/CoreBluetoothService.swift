import CoreBluetooth
import Foundation

/// 蓝牙服务抽象，UI 与视图模型只依赖该协议，测试可注入假实现。
protocol BluetoothServicing: AnyObject {
    var state: BluetoothState { get }
    var stateChangeHandler: ((BluetoothState) -> Void)? { get set }
    var discoveryHandler: ((ScannedDevice) -> Void)? { get set }
    var connectionHandler: ((BluetoothConnectionEvent) -> Void)? { get set }
    /// notify 特征原始数据回调；解析与存储由上层完成。
    var readingHandler: ((BluetoothReadingSample) -> Void)? { get set }
    /// 实况 GATT 服务发现回调：每次发现新服务 / 特征都推送当前设备的完整拓扑，回调在主线程。
    var gattTopologyHandler: ((UUID, [GattServiceInfo]) -> Void)? { get set }

    /// 显式激活：首次调用才会创建 `CBCentralManager` 并触发系统蓝牙授权框。
    /// 用于首启引导「先说明后申请」；查看授权状态不需要激活。
    func activate()
    func currentAuthorization() -> BluetoothAuthorization
    func startScanning()
    func stopScanning()
    func connect(peripheralID: UUID)
    func disconnect(peripheralID: UUID)
    /// 连接后订阅心率 / 电池 / 温度 / Nordic UART TX（0x2A37 / 0x2A19 / 0x2A6E / 6E400003…）。
    func startReading(peripheralID: UUID)
    func stopReading(peripheralID: UUID)
    /// 读取任意可读特征；回调在主线程。未连接 / 特征不可读 / 外设找不到时立即失败。
    func readCharacteristic(
        peripheralID: UUID,
        characteristicUUID: String,
        completion: @escaping (Result<Data, GattReadError>) -> Void
    )
    /// 写入任意可写特征；有 WRITE 属性时等回调，否则用无响应写。
    /// 返回 false 表示本地拒绝（未连接 / 不可写 / 长度非法），不会发起任何 BLE 操作。
    @discardableResult
    func writeCharacteristic(
        peripheralID: UUID,
        characteristicUUID: String,
        data: Data,
        completion: @escaping (Result<Int, GattWriteError>) -> Void
    ) -> Bool
    /// 当前已连接外设数量，用于「我的」页展示后台采集状态。
    var connectedPeripheralCount: Int { get }
    /// 指定外设是否已连接；场景执行前用于判断「重复连接 / 未连接」。
    func isConnected(peripheralID: UUID) -> Bool
    /// 读取已连接外设的当前 RSSI；回调在主线程，失败表示未连接或读取异常。
    func readRSSI(peripheralID: UUID, completion: @escaping (Result<Int, Error>) -> Void)
    /// 关闭后台采集或进入后台时断开全部连接，不再保持 BLE 链路。
    func disconnectAll()
}

extension BluetoothServicing {
    /// 假实现与不支持激活的适配器默认不需要额外动作。
    func activate() {}
}

/// CoreBluetooth 实现：真实扫描、连接与 RSSI 回调，回调统一在主线程投递。
final class CoreBluetoothService: NSObject, BluetoothServicing {
    // MARK: - Callbacks

    var stateChangeHandler: ((BluetoothState) -> Void)?
    var discoveryHandler: ((ScannedDevice) -> Void)?
    var connectionHandler: ((BluetoothConnectionEvent) -> Void)?
    var readingHandler: ((BluetoothReadingSample) -> Void)?
    var gattTopologyHandler: ((UUID, [GattServiceInfo]) -> Void)?

    // MARK: - State

    private(set) var state: BluetoothState = .unknown {
        didSet {
            guard oldValue != state else { return }
            stateChangeHandler?(state)
        }
    }

    private var centralManager: CBCentralManager?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var lastEmit: [UUID: (rssi: Int, date: Date)] = [:]
    private var wantsScanning = false
    private var pendingConnectID: UUID?
    private var connectTimeoutWorkItem: DispatchWorkItem?
    /// 需要订阅读数的外设；连接成功或已连接时开始服务发现。
    private var readingPeripheralID: UUID?
    private var notifiedCharacteristics: [CBUUID: CBCharacteristic] = [:]
    /// 已主动读取过的特征，避免重复服务发现触发重复读数。
    private var readCharacteristics: Set<CBUUID> = []
    /// 每个外设同一时间只挂一个 RSSI 读取请求，避免轮询重叠时回调悬挂。
    private var rssiCompletions: [UUID: (Result<Int, Error>) -> Void] = [:]
    /// 实况 GATT 拓扑缓存；按服务发现顺序展示，断开 / 停止读取即清空。
    private var gattServicesByID: [CBUUID: GattServiceInfo] = [:]
    private var gattServiceOrder: [CBUUID] = []
    private var gattCharacteristics: [String: CBCharacteristic] = [:]
    /// 手动读取 / 写入共用一条串行队列：同一时刻只允许一个 GATT 操作在途。
    private struct GattReadOperation {
        let key: String
        let characteristic: CBCharacteristic
        let completion: (Result<Data, GattReadError>) -> Void
    }

    private struct GattWriteOperation {
        let key: String
        let characteristic: CBCharacteristic
        let data: Data
        let withResponse: Bool
        let completion: (Result<Int, GattWriteError>) -> Void
    }

    private var gattReadQueue: [GattReadOperation] = []
    private var gattWriteQueue: [GattWriteOperation] = []
    private var gattReadInFlight: GattReadOperation?
    private var gattWriteInFlight: GattWriteOperation?
    /// 回调丢失时 8 秒超时复位，避免串行队列被永久堵死。
    private let gattWatchdog = GattOperationWatchdog()

    // MARK: - Init

    override init() {
        super.init()
    }

    // MARK: - BluetoothServicing

    func activate() {
        _ = activatedManager()
    }

    /// 首次访问才创建系统蓝牙管理器：冷启动不弹授权框，由首启引导或真实扫描触发。
    @discardableResult
    private func activatedManager() -> CBCentralManager {
        if let centralManager { return centralManager }
        let manager = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionShowPowerAlertKey: false]
        )
        centralManager = manager
        return manager
    }

    func currentAuthorization() -> BluetoothAuthorization {
        switch CBManager.authorization {
        case .allowedAlways: return .allowed
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .unknown
        }
    }

    func startScanning() {
        wantsScanning = true
        let manager = activatedManager()
        guard manager.state == .poweredOn else {
            stateChangeHandler?(state)
            return
        }
        manager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    func stopScanning() {
        wantsScanning = false
        if let centralManager, centralManager.state == .poweredOn {
            centralManager.stopScan()
        }
    }

    func connect(peripheralID: UUID) {
        let manager = activatedManager()
        guard manager.state == .poweredOn else {
            if manager.state == .unknown || manager.state == .resetting {
                // 管理器刚创建（授权框 / 蓝牙开关初始化中），等 poweredOn 后继续。
                pendingConnectID = peripheralID
            } else {
                connectionHandler?(
                    .failed(peripheralID: peripheralID, errorMessage: state.title)
                )
            }
            return
        }
        connect(peripheralID: peripheralID, using: manager)
    }

    private func connect(peripheralID: UUID, using manager: CBCentralManager) {
        guard let peripheral = peripheral(for: peripheralID) else {
            connectionHandler?(
                .failed(peripheralID: peripheralID, errorMessage: L10n.t("bluetooth.deviceNotFound"))
            )
            return
        }

        peripheral.delegate = self
        manager.connect(peripheral, options: nil)

        connectTimeoutWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, peripheral.state != .connected else { return }
            self.centralManager?.cancelPeripheralConnection(peripheral)
            self.connectionHandler?(
                .failed(peripheralID: peripheralID, errorMessage: L10n.t("bluetooth.connectionTimeout"))
            )
        }
        connectTimeoutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: workItem)
    }

    func disconnect(peripheralID: UUID) {
        guard let peripheral = peripheral(for: peripheralID) else { return }
        centralManager?.cancelPeripheralConnection(peripheral)
    }

    var connectedPeripheralCount: Int {
        var count = 0
        for peripheral in discoveredPeripherals.values where peripheral.state == .connected {
            count += 1
        }
        return count
    }

    func isConnected(peripheralID: UUID) -> Bool {
        peripheral(for: peripheralID)?.state == .connected
    }

    func readRSSI(peripheralID: UUID, completion: @escaping (Result<Int, Error>) -> Void) {
        guard let peripheral = peripheral(for: peripheralID), peripheral.state == .connected else {
            completion(.failure(BluetoothRSSIError.notConnected))
            return
        }
        if let pending = rssiCompletions.removeValue(forKey: peripheral.identifier) {
            pending(.failure(BluetoothRSSIError.superseded))
        }
        rssiCompletions[peripheral.identifier] = completion
        peripheral.delegate = self
        peripheral.readRSSI()
    }

    /// 后台采集关闭/进入后台：断开所有已知连接并停止读取。
    /// 使用 `retrieveConnectedPeripherals` 兜底覆盖本次进程未在扫描表中、但系统仍保持链路的外设。
    func disconnectAll() {
        readingPeripheralID = nil
        resetGattState()
        var targets: [UUID: CBPeripheral] = discoveredPeripherals
        if let centralManager, centralManager.state == .poweredOn {
            for peripheral in centralManager.retrieveConnectedPeripherals(withServices: []) {
                targets[peripheral.identifier] = peripheral
            }
        }
        for (_, peripheral) in targets where peripheral.state == .connected || peripheral.state == .connecting {
            centralManager?.cancelPeripheralConnection(peripheral)
        }
    }

    func startReading(peripheralID: UUID) {
        if readingPeripheralID != peripheralID {
            resetGattState()
        }
        readingPeripheralID = peripheralID
        guard let peripheral = peripheral(for: peripheralID), peripheral.state == .connected else {
            // 尚未连接：didConnect 后统一开始服务发现。
            return
        }
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func stopReading(peripheralID: UUID) {
        if readingPeripheralID == peripheralID {
            readingPeripheralID = nil
        }
        let target = peripheral(for: peripheralID)
        for (_, characteristic) in notifiedCharacteristics {
            if characteristic.service?.peripheral === target {
                target?.setNotifyValue(false, for: characteristic)
            }
        }
        notifiedCharacteristics.removeAll()
        readCharacteristics.removeAll()
        resetGattState()
        gattTopologyHandler?(peripheralID, [])
    }

    func readCharacteristic(
        peripheralID: UUID,
        characteristicUUID: String,
        completion: @escaping (Result<Data, GattReadError>) -> Void
    ) {
        guard let peripheral = peripheral(for: peripheralID), peripheral.state == .connected else {
            completion(.failure(.notConnected))
            return
        }
        let key = GattTopology.normalize(uuid: characteristicUUID)
        guard let characteristic = characteristic(for: key, on: peripheral) else {
            completion(.failure(.notFound))
            return
        }
        guard characteristic.properties.contains(.read) else {
            completion(.failure(.notReadable))
            return
        }
        gattReadQueue.append(
            GattReadOperation(key: key, characteristic: characteristic, completion: completion)
        )
        peripheral.delegate = self
        startNextGattOperation()
    }

    func writeCharacteristic(
        peripheralID: UUID,
        characteristicUUID: String,
        data: Data,
        completion: @escaping (Result<Int, GattWriteError>) -> Void
    ) -> Bool {
        guard !data.isEmpty, data.count <= GattTopology.maxWriteBytes else {
            return false
        }
        guard let peripheral = peripheral(for: peripheralID), peripheral.state == .connected else {
            return false
        }
        let key = GattTopology.normalize(uuid: characteristicUUID)
        guard let characteristic = characteristic(for: key, on: peripheral) else {
            return false
        }
        guard characteristic.properties.contains(.write)
            || characteristic.properties.contains(.writeWithoutResponse)
        else {
            return false
        }
        gattWriteQueue.append(
            GattWriteOperation(
                key: key,
                characteristic: characteristic,
                data: data,
                withResponse: characteristic.properties.contains(.write),
                completion: completion
            )
        )
        peripheral.delegate = self
        startNextGattOperation()
        return true
    }

    // MARK: - Private

    /// 清空实况拓扑并让在途读取 / 写入立即失败，避免断开后回调悬挂。
    private func resetGattState() {
        gattWatchdog.disarm()
        gattServicesByID.removeAll()
        gattServiceOrder.removeAll()
        gattCharacteristics.removeAll()
        let reads = gattReadQueue
        let writes = gattWriteQueue
        let inFlightRead = gattReadInFlight
        let inFlightWrite = gattWriteInFlight
        gattReadQueue.removeAll()
        gattWriteQueue.removeAll()
        gattReadInFlight = nil
        gattWriteInFlight = nil
        for operation in reads {
            operation.completion(.failure(.notConnected))
        }
        inFlightRead?.completion(.failure(.notConnected))
        for operation in writes {
            operation.completion(.failure(.notConnected))
        }
        inFlightWrite?.completion(.failure(.notConnected))
    }

    /// 串行执行：用户写入优先于读取，同一时刻只发起一个 GATT 操作。
    private func startNextGattOperation() {
        guard gattReadInFlight == nil, gattWriteInFlight == nil else { return }
        guard let peripheral = gattPeripheral(), peripheral.state == .connected else {
            resetGattState()
            return
        }
        if !gattWriteQueue.isEmpty {
            let operation = gattWriteQueue.removeFirst()
            gattWriteInFlight = operation
            if operation.withResponse {
                armGattTimeout()
                peripheral.writeValue(operation.data, for: operation.characteristic, type: .withResponse)
                return
            }
            guard peripheral.canSendWriteWithoutResponse else {
                // 等系统 `peripheralIsReady` 再发，期间不让读取插队。
                gattWriteInFlight = nil
                gattWriteQueue.insert(operation, at: 0)
                return
            }
            peripheral.writeValue(operation.data, for: operation.characteristic, type: .withoutResponse)
            gattWriteInFlight = nil
            operation.completion(.success(operation.data.count))
            startNextGattOperation()
            return
        }
        guard !gattReadQueue.isEmpty else { return }
        let operation = gattReadQueue.removeFirst()
        gattReadInFlight = operation
        armGattTimeout()
        peripheral.readValue(for: operation.characteristic)
    }

    private func armGattTimeout() {
        gattWatchdog.arm { [weak self] in
            self?.handleGattTimeout()
        }
    }

    /// 超时只放弃当前操作并继续队列，不清空已发现拓扑。
    private func handleGattTimeout() {
        if let operation = gattReadInFlight {
            gattReadInFlight = nil
            operation.completion(.failure(.timedOut))
            startNextGattOperation()
            return
        }
        if let operation = gattWriteInFlight {
            gattWriteInFlight = nil
            operation.completion(.failure(.timedOut))
            startNextGattOperation()
        }
    }

    private func gattPeripheral() -> CBPeripheral? {
        guard let readingPeripheralID else { return nil }
        return peripheral(for: readingPeripheralID)
    }

    private func emitGattTopology(for peripheralID: UUID) {
        let services = gattServiceOrder.compactMap { gattServicesByID[$0] }
        gattTopologyHandler?(peripheralID, services)
    }

    /// 已发现特征优先走缓存；服务刚发现但详情回调尚未到达时回退遍历。
    private func characteristic(for key: String, on peripheral: CBPeripheral) -> CBCharacteristic? {
        if let cached = gattCharacteristics[key] { return cached }
        for service in peripheral.services ?? [] {
            for characteristic in service.characteristics ?? []
            where GattTopology.normalize(uuid: characteristic.uuid.uuidString) == key {
                gattCharacteristics[key] = characteristic
                return characteristic
            }
        }
        return nil
    }

    private func peripheral(for peripheralID: UUID) -> CBPeripheral? {
        if let discovered = discoveredPeripherals[peripheralID] {
            return discovered
        }
        // 应用重启后扫描缓存为空，用已知标识符向系统取回外设。
        guard let centralManager else { return nil }
        let retrieved = centralManager.retrievePeripherals(withIdentifiers: [peripheralID])
        if let first = retrieved.first {
            discoveredPeripherals[peripheralID] = first
            return first
        }
        return nil
    }

    private func shouldEmit(rssi: Int, for peripheralID: UUID, now: Date) -> Bool {
        guard let last = lastEmit[peripheralID] else {
            lastEmit[peripheralID] = (rssi, now)
            return true
        }
        let significantChange = abs(last.rssi - rssi) >= 2
        let elapsed = now.timeIntervalSince(last.date) >= 3
        if significantChange || elapsed {
            lastEmit[peripheralID] = (rssi, now)
            return true
        }
        return false
    }
}

// MARK: - CBCentralManagerDelegate

extension CoreBluetoothService: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            state = .poweredOn
            if let pendingConnectID {
                self.pendingConnectID = nil
                connect(peripheralID: pendingConnectID, using: central)
            }
            if wantsScanning {
                startScanning()
            }
        case .poweredOff:
            state = .poweredOff
            failPendingConnectIfNeeded()
        case .unauthorized:
            state = .unauthorized
            failPendingConnectIfNeeded()
        case .unsupported:
            state = .unsupported
            failPendingConnectIfNeeded()
        case .resetting:
            state = .resetting
        case .unknown:
            state = .unknown
        @unknown default:
            state = .unknown
        }
    }

    /// 管理器初始化期间排队的连接请求，在蓝牙不可用时给出明确失败，避免一直等待。
    private func failPendingConnectIfNeeded() {
        guard let pendingConnectID else { return }
        self.pendingConnectID = nil
        connectionHandler?(
            .failed(peripheralID: pendingConnectID, errorMessage: state.title)
        )
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let peripheralID = peripheral.identifier
        discoveredPeripherals[peripheralID] = peripheral

        let now = Date()
        guard shouldEmit(rssi: RSSI.intValue, for: peripheralID, now: now) else { return }

        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advertisedName ?? L10n.t("bluetooth.unnamedDevice")
        discoveryHandler?(
            ScannedDevice(
                peripheralID: peripheralID,
                name: name,
                rssi: RSSI.intValue,
                lastSeenAt: now,
                isSaved: false
            )
        )
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectTimeoutWorkItem?.cancel()
        connectTimeoutWorkItem = nil
        peripheral.delegate = self
        if readingPeripheralID == peripheral.identifier {
            // 只订阅已知读数特征；服务发现失败由 CoreBluetooth 回调，不影响连接事件。
            peripheral.discoverServices(nil)
        }
        connectionHandler?(.connected(peripheralID: peripheral.identifier))
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        connectTimeoutWorkItem?.cancel()
        connectTimeoutWorkItem = nil
        connectionHandler?(
            .failed(
                peripheralID: peripheral.identifier,
                errorMessage: error?.localizedDescription ?? L10n.t("bluetooth.connectionFailed")
            )
        )
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        connectTimeoutWorkItem?.cancel()
        connectTimeoutWorkItem = nil
        if let pending = rssiCompletions.removeValue(forKey: peripheral.identifier) {
            pending(.failure(BluetoothRSSIError.notConnected))
        }
        if peripheral.identifier == readingPeripheralID {
            notifiedCharacteristics.removeAll()
            readCharacteristics.removeAll()
            resetGattState()
            gattTopologyHandler?(peripheral.identifier, [])
        }
        connectionHandler?(
            .disconnected(
                peripheralID: peripheral.identifier,
                errorMessage: error?.localizedDescription
            )
        )
    }
}

/// RSSI 读取的本机错误；文案只用于日志与无障碍提示，不直接面向业务。
enum BluetoothRSSIError: LocalizedError {
    case notConnected
    case superseded

    var errorDescription: String? {
        switch self {
        case .notConnected: return L10n.t("bluetooth.rssiNotConnected")
        case .superseded: return L10n.t("bluetooth.rssiSuperseded")
        }
    }
}

// MARK: - CBPeripheralDelegate

extension CoreBluetoothService: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard let completion = rssiCompletions.removeValue(forKey: peripheral.identifier) else { return }
        if let error {
            completion(.failure(error))
        } else {
            completion(.success(RSSI.intValue))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard readingPeripheralID == peripheral.identifier else { return }
        guard error == nil else { return }
        let services = peripheral.services ?? []
        gattServiceOrder = services.map(\.uuid)
        gattServicesByID = [:]
        for service in services {
            gattServicesByID[service.uuid] = GattTopology.service(
                serviceUUID: service.uuid.uuidString,
                characteristics: []
            )
        }
        emitGattTopology(for: peripheral.identifier)
        for service in services {
            // 不限定服务 UUID：部分设备把 Nordic UART 放在自定义服务下，
            // 只有特征 UUID 是可靠的。
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard readingPeripheralID == peripheral.identifier else { return }
        guard error == nil else { return }
        let characteristics = service.characteristics ?? []
        gattServicesByID[service.uuid] = GattTopology.service(
            serviceUUID: service.uuid.uuidString,
            characteristics: characteristics.map {
                (uuid: $0.uuid.uuidString, properties: $0.properties.rawValue)
            }
        )
        for characteristic in characteristics {
            gattCharacteristics[GattTopology.normalize(uuid: characteristic.uuid.uuidString)] = characteristic
        }
        emitGattTopology(for: peripheral.identifier)
        for characteristic in characteristics {
            guard ReadingCharacteristic.from(uuid: characteristic.uuid) != nil else { continue }
            let properties = characteristic.properties
            if properties.contains(.notify) || properties.contains(.indicate) {
                notifiedCharacteristics[characteristic.uuid] = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            }
            // 可读特征主动读一次初始值（与 Android 一致）；只读特征（如 BMI）靠这次读取拿数据。
            if properties.contains(.read), readCharacteristics.insert(characteristic.uuid).inserted {
                peripheral.readValue(for: characteristic)
            }
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        let key = GattTopology.normalize(uuid: characteristic.uuid.uuidString)
        if let operation = gattReadInFlight, operation.key == key {
            gattReadInFlight = nil
            gattWatchdog.disarm()
            if let error {
                operation.completion(.failure(.failed(
                    status: (error as NSError).code,
                    message: error.localizedDescription
                )))
            } else {
                operation.completion(.success(characteristic.value ?? Data()))
            }
            startNextGattOperation()
        }
        guard error == nil,
              let data = characteristic.value,
              let kind = ReadingCharacteristic.from(uuid: characteristic.uuid)
        else { return }
        let sample = BluetoothReadingSample(
            peripheralID: peripheral.identifier,
            characteristic: kind,
            data: data,
            receivedAt: Date()
        )
        readingHandler?(sample)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        let key = GattTopology.normalize(uuid: characteristic.uuid.uuidString)
        guard let operation = gattWriteInFlight, operation.key == key else { return }
        gattWriteInFlight = nil
        gattWatchdog.disarm()
        if let error {
            operation.completion(.failure(.failed(
                status: (error as NSError).code,
                message: error.localizedDescription
            )))
        } else {
            operation.completion(.success(operation.data.count))
        }
        startNextGattOperation()
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        startNextGattOperation()
    }
}
