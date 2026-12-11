import Foundation
import CoreBluetooth

final class BLEManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var devices: [HygrometerDevice] = []
    @Published var selectedDeviceID: String? {
        didSet {
            defaults.set(selectedDeviceID, forKey: Keys.selectedDeviceID)
        }
    }
    @Published private(set) var reading: TempReading?
    @Published private(set) var phase: ManagerPhase = .idle
    @Published private(set) var nextPollDate: Date?
    @Published private(set) var refreshConfig: RefreshConfig

    private enum Keys {
        static let selectedDeviceID = "selectedDeviceID"
        static let knownMacs = "knownDeviceMacs"
        static let refreshMode = "refreshMode"
        static let refreshIntervalMinutes = "refreshIntervalMinutes"
    }

    private let defaults = UserDefaults.standard
    private let scanDurationSeconds: TimeInterval = 15.0
    private let gattTimeoutSeconds: TimeInterval = 20.0

    private let fe95UUID = CBUUID(string: "FE95")
    private let lywsdServiceUUID = CBUUID(string: "EBE0CCB0-7A0A-4B0C-8A1A-6FF2997DA3A6")
    private let lywsdCharUUID = CBUUID(string: "EBE0CCC1-7A0A-4B0C-8A1A-6FF2997DA3A6")

    private var central: CBCentralManager!
    private var peripherals: [String: CBPeripheral] = [:]
    private var knownMacs: [String: String] = [:]

    private var activePeripheral: CBPeripheral?
    private var didConnectToActive = false
    private var intentionalDisconnect = false
    private var hasPerformedInitialRefresh = false
    private var scanAutoRead = false
    private var hasRetriedWithScanThisCycle = false

    private var scanTimer: Timer?
    private var gattTimer: Timer?
    private var pollTimer: Timer?

    override init() {
        self.selectedDeviceID = defaults.string(forKey: Keys.selectedDeviceID)
        self.knownMacs = (defaults.dictionary(forKey: Keys.knownMacs) as? [String: String]) ?? [:]

        let savedModeRaw = defaults.string(forKey: Keys.refreshMode) ?? RefreshConfig.Mode.auto.rawValue
        let savedMode = RefreshConfig.Mode(rawValue: savedModeRaw) ?? .auto
        let savedMinutes = defaults.integer(forKey: Keys.refreshIntervalMinutes)
        self.refreshConfig = RefreshConfig(
            mode: savedMode,
            intervalMinutes: savedMinutes > 0 ? savedMinutes : 5
        )

        super.init()

        var initialDevices: [HygrometerDevice] = knownMacs.map { id, mac in
            HygrometerDevice(id: id, name: "LYWSD03MMC", mac: mac, rssi: -127, lastSeen: .distantPast)
        }
        if let sel = selectedDeviceID, !initialDevices.contains(where: { $0.id == sel }) {
            initialDevices.append(
                HygrometerDevice(id: sel, name: "LYWSD03MMC", mac: nil, rssi: -127, lastSeen: .distantPast)
            )
        }
        self.devices = initialDevices.sorted { $0.displayName < $1.displayName }

        self.central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionShowPowerAlertKey: true]
        )
    }

    // MARK: - Public Actions

    func updateRefreshConfig(mode: RefreshConfig.Mode, minutes: Int) {
        let clamped = min(RefreshConfig.maxMinutes, max(RefreshConfig.minMinutes, minutes))
        let updated = RefreshConfig(mode: mode, intervalMinutes: clamped)
        defaults.set(updated.mode.rawValue, forKey: Keys.refreshMode)
        defaults.set(updated.intervalMinutes, forKey: Keys.refreshIntervalMinutes)
        refreshConfig = updated

        if updated.mode == .manual {
            pollTimer?.invalidate()
            pollTimer = nil
            nextPollDate = nil
        } else if !phase.isBusy && bluetoothState == .poweredOn {
            scheduleNextPoll()
        }
    }

    func refreshNow() {
        hasRetriedWithScanThisCycle = false
        beginRefreshCycle()
    }

    func scanForDevices() {
        hasRetriedWithScanThisCycle = false
        startDeviceScan(autoReadAfter: false)
    }

    func selectDevice(_ id: String) {
        guard selectedDeviceID != id else { return }
        selectedDeviceID = id
        reading = nil
        refreshNow()
    }

    func shutdown() {
        cancelTimers()
        if central.state == .poweredOn {
            central.stopScan()
        }
        disconnectActivePeripheral()
    }

    // MARK: - Internal Flow

    private func beginRefreshCycle() {
        cancelScanAndGattTimers()
        pollTimer?.invalidate()
        pollTimer = nil

        guard ensurePoweredOn() else { return }

        if let selID = selectedDeviceID, let uuid = UUID(uuidString: selID) {
            let target = peripherals[selID] ?? central.retrievePeripherals(withIdentifiers: [uuid]).first
            if let peripheral = target {
                peripherals[selID] = peripheral
                connectAndRead(peripheral)
                return
            }
        }

        startDeviceScan(autoReadAfter: true)
    }

    private func ensurePoweredOn() -> Bool {
        switch central.state {
        case .poweredOn:
            return true
        case .poweredOff:
            phase = .error("蓝牙未开启，请先打开 Mac 蓝牙")
            return false
        case .unauthorized:
            phase = .error("缺少蓝牙权限，请在 系统设置 → 隐私与安全性 → 蓝牙 中允许")
            return false
        case .unsupported:
            phase = .error("此设备不支持低功耗蓝牙 (BLE)")
            return false
        case .resetting, .unknown:
            phase = .connecting
            return false
        @unknown default:
            phase = .error("蓝牙状态未知")
            return false
        }
    }

    private func startDeviceScan(autoReadAfter: Bool) {
        cancelScanAndGattTimers()
        disconnectActivePeripheral()

        guard ensurePoweredOn() else { return }

        scanAutoRead = autoReadAfter
        phase = .scanning
        central.stopScan()
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )

        scanTimer = Timer.scheduledTimer(withTimeInterval: scanDurationSeconds, repeats: false) { [weak self] _ in
            self?.finishScan()
        }
    }

    private func finishScan() {
        scanTimer?.invalidate()
        scanTimer = nil
        if central.state == .poweredOn {
            central.stopScan()
        }

        if let selID = selectedDeviceID, let target = peripherals[selID] {
            if scanAutoRead || reading == nil {
                connectAndRead(target)
                return
            }
            phase = .idle
            scheduleNextPoll()
            return
        }

        if let best = devices.first(where: { peripherals[$0.id] != nil }), let target = peripherals[best.id] {
            selectedDeviceID = best.id
            if scanAutoRead || reading == nil {
                connectAndRead(target)
                return
            }
            phase = .idle
            scheduleNextPoll()
            return
        }

        phase = .error("未扫到米家温湿度计 2，请靠近电脑或检查电池")
        scheduleNextPoll()
    }

    private func connectAndRead(_ peripheral: CBPeripheral) {
        cancelScanAndGattTimers()
        if central.state == .poweredOn {
            central.stopScan()
        }
        disconnectActivePeripheral()

        activePeripheral = peripheral
        didConnectToActive = false
        intentionalDisconnect = false
        phase = .connecting

        gattTimer = Timer.scheduledTimer(withTimeInterval: gattTimeoutSeconds, repeats: false) { [weak self] _ in
            self?.handleGattTimeout()
        }

        central.connect(peripheral, options: nil)
    }

    private func handleGattTimeout() {
        gattTimer?.invalidate()
        gattTimer = nil

        let wasConnected = didConnectToActive
        disconnectActivePeripheral()

        if !wasConnected && !hasRetriedWithScanThisCycle {
            hasRetriedWithScanThisCycle = true
            startDeviceScan(autoReadAfter: true)
            return
        }

        phase = .error("连接超时，请确认温湿度计在附近且未连手机")
        scheduleNextPoll()
    }

    private func scheduleNextPoll() {
        pollTimer?.invalidate()
        pollTimer = nil

        guard refreshConfig.mode == .auto else {
            nextPollDate = nil
            return
        }

        let interval = refreshConfig.intervalSeconds
        let next = Date().addingTimeInterval(interval)
        nextPollDate = next
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            self?.refreshNow()
        }
    }

    private func cancelScanAndGattTimers() {
        scanTimer?.invalidate()
        scanTimer = nil
        gattTimer?.invalidate()
        gattTimer = nil
    }

    private func cancelTimers() {
        cancelScanAndGattTimers()
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func disconnectActivePeripheral() {
        guard let peripheral = activePeripheral else { return }
        intentionalDisconnect = true
        activePeripheral = nil
        if peripheral.state == .connecting || peripheral.state == .connected {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state

        switch central.state {
        case .poweredOn:
            if !hasPerformedInitialRefresh {
                hasPerformedInitialRefresh = true
                refreshNow()
            } else if case .error = phase {
                refreshNow()
            }
        case .poweredOff:
            cancelTimers()
            disconnectActivePeripheral()
            phase = .error("蓝牙未开启，请先打开 Mac 蓝牙")
        case .unauthorized:
            cancelTimers()
            disconnectActivePeripheral()
            phase = .error("缺少蓝牙权限，请在 系统设置 → 隐私与安全性 → 蓝牙 中允许")
        case .unsupported:
            cancelTimers()
            disconnectActivePeripheral()
            phase = .error("此设备不支持低功耗蓝牙 (BLE)")
        case .unknown, .resetting:
            break
        @unknown default:
            break
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advName ?? peripheral.name ?? ""

        var matchedMiBeaconMAC: String? = nil
        var isTargetModel = name.localizedCaseInsensitiveContains("LYWSD03MMC")

        if let serviceData = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
           let fe95Data = serviceData[fe95UUID],
           let parsed = MiBeaconParser.parse(fe95Data) {
            if parsed.productID == MiBeaconParser.lywsd03mmcProductID {
                isTargetModel = true
                matchedMiBeaconMAC = parsed.mac
            }
        }

        guard isTargetModel else { return }

        let id = peripheral.identifier.uuidString
        let rssiVal = RSSI.intValue == 127 ? -99 : RSSI.intValue
        peripherals[id] = peripheral

        let effectiveMAC = matchedMiBeaconMAC ?? knownMacs[id]
        if let mac = matchedMiBeaconMAC, knownMacs[id] != mac {
            knownMacs[id] = mac
            defaults.set(knownMacs, forKey: Keys.knownMacs)
        }

        let effectiveName = name.isEmpty ? "LYWSD03MMC" : name
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            devices[idx].name = effectiveName
            devices[idx].mac = effectiveMAC
            devices[idx].rssi = rssiVal
            devices[idx].lastSeen = Date()
        } else {
            devices.append(
                HygrometerDevice(
                    id: id,
                    name: effectiveName,
                    mac: effectiveMAC,
                    rssi: rssiVal,
                    lastSeen: Date()
                )
            )
        }

        devices.sort { lhs, rhs in
            if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
            return lhs.displayName < rhs.displayName
        }

        if selectedDeviceID == nil {
            selectedDeviceID = id
        }

        if scanAutoRead, id == selectedDeviceID, phase == .scanning {
            connectAndRead(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        didConnectToActive = true
        phase = .reading
        peripheral.delegate = self
        peripheral.discoverServices([lywsdServiceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        gattTimer?.invalidate()
        gattTimer = nil
        activePeripheral = nil

        if !hasRetriedWithScanThisCycle {
            hasRetriedWithScanThisCycle = true
            startDeviceScan(autoReadAfter: true)
            return
        }

        phase = .error("连接失败：\(error?.localizedDescription ?? "未知错误")")
        scheduleNextPoll()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if intentionalDisconnect {
            intentionalDisconnect = false
            return
        }
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        gattTimer?.invalidate()
        gattTimer = nil
        activePeripheral = nil

        if phase == .connecting || phase == .reading {
            phase = .error("连接意外断开，稍后会自动重试")
            scheduleNextPoll()
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        if let error = error {
            failGatt("读取服务失败：\(error.localizedDescription)")
            return
        }
        guard let service = peripheral.services?.first(where: { $0.uuid == lywsdServiceUUID }) else {
            failGatt("未找到 LYWSD03MMC 数据服务")
            return
        }
        peripheral.discoverCharacteristics([lywsdCharUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        if let error = error {
            failGatt("读取特征值失败：\(error.localizedDescription)")
            return
        }
        guard let char = service.characteristics?.first(where: { $0.uuid == lywsdCharUUID }) else {
            failGatt("未找到温湿度特征值")
            return
        }
        peripheral.setNotifyValue(true, for: char)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral.identifier == activePeripheral?.identifier else { return }
        if let error = error {
            failGatt("接收数据失败：\(error.localizedDescription)")
            return
        }
        guard let data = characteristic.value, data.count >= 5 else { return }

        let bytes = [UInt8](data)
        let rawTemp = Int16(bitPattern: UInt16(bytes[0]) | (UInt16(bytes[1]) << 8))
        let tempC = Double(rawTemp) / 100.0
        let humidity = Int(bytes[2])
        let voltageMv = Int(UInt16(bytes[3]) | (UInt16(bytes[4]) << 8))
        let batteryPct = min(100, max(0, Int(round(Double(voltageMv - 2100) / 10.0))))

        let rssiVal = devices.first(where: { $0.id == peripheral.identifier.uuidString })?.rssi
        let effectiveRSSI = (rssiVal == nil || rssiVal == -127) ? nil : rssiVal

        gattTimer?.invalidate()
        gattTimer = nil

        reading = TempReading(
            temperatureC: tempC,
            humidity: humidity,
            voltageMv: voltageMv,
            batteryPercent: batteryPct,
            timestamp: Date(),
            rssi: effectiveRSSI
        )

        disconnectActivePeripheral()
        phase = .idle
        hasRetriedWithScanThisCycle = false
        scheduleNextPoll()
    }

    private func failGatt(_ message: String) {
        gattTimer?.invalidate()
        gattTimer = nil
        disconnectActivePeripheral()
        phase = .error(message)
        scheduleNextPoll()
    }
}
