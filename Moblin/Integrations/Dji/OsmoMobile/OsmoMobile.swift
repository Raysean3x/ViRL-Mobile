import CoreBluetooth
import Foundation

private nonisolated(unsafe) let osmoMobileServiceId = CBUUID(string: "FFF0")
private nonisolated(unsafe) let osmoMobileNotifyId = CBUUID(string: "FFF4")
private nonisolated(unsafe) let osmoMobileWriteId = CBUUID(string: "FFF5")
private let savedGimbalSeconds = 6.0
private let notFoundSeconds = 12.0
private let connectSeconds = 10.0

enum OsmoMobileState {
    case off
    case bluetoothOff
    case searching
    case notFound
    case connecting
    case connected
}

protocol OsmoMobileDelegate: AnyObject {
    func osmoMobileState(state: OsmoMobileState)
    func osmoMobileConnected(gimbalId: UUID)
    func osmoMobileEvent(event: OsmoMobileEvent)
}

private func isOsmoMobileName(_ name: String?) -> Bool {
    guard let name = name?.uppercased() else {
        return false
    }
    return name.hasPrefix("OSMO MOBILE") || name.hasPrefix("OMSE")
        || name.range(of: "^OM[0-9]", options: .regularExpression) != nil
}

final class OsmoMobile: NSObject, @unchecked Sendable {
    private let queue: DispatchQueue
    private var state: OsmoMobileState = .off
    private var centralManager: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var otherPeripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var gimbalId: UUID?
    private var parser = OsmoMobileParser()
    private var sequenceNumber: UInt16 = 0
    private let otherGimbalTimer: SimpleTimer
    private let notFoundTimer: SimpleTimer
    private let connectTimer: SimpleTimer
    weak var delegate: (any OsmoMobileDelegate)?

    init(queue: DispatchQueue) {
        self.queue = queue
        otherGimbalTimer = SimpleTimer(queue: queue)
        notFoundTimer = SimpleTimer(queue: queue)
        connectTimer = SimpleTimer(queue: queue)
    }

    func start(gimbalId: UUID?) {
        guard centralManager == nil else {
            return
        }
        self.gimbalId = gimbalId
        setState(state: .searching)
        centralManager = CBCentralManager(delegate: self, queue: queue)
    }

    func stop() {
        stopTimers()
        if let centralManager {
            if centralManager.state == .poweredOn {
                centralManager.stopScan()
                if let peripheral {
                    centralManager.cancelPeripheralConnection(peripheral)
                }
            }
            centralManager.delegate = nil
        }
        centralManager = nil
        clearPeripheral()
        setState(state: .off)
    }

    func isConnected() -> Bool {
        state == .connected
    }

    func move(yaw: Double, pitch: Double) -> Bool {
        guard state == .connected, let peripheral, let writeCharacteristic,
              peripheral.canSendWriteWithoutResponse
        else {
            return false
        }
        sequenceNumber &+= 1
        let message = makeOsmoMobileSpeedMessage(yaw: yaw, pitch: pitch)
        peripheral.writeValue(Data(packOsmoMobileMessage(message, sequenceNumber: sequenceNumber)),
                              for: writeCharacteristic,
                              type: .withoutResponse)
        return true
    }

    private func setState(state: OsmoMobileState) {
        guard state != self.state else {
            return
        }
        logger.info("osmo-mobile: State change \(self.state) -> \(state)")
        self.state = state
        delegate?.osmoMobileState(state: state)
    }

    private func stopTimers() {
        otherGimbalTimer.stop()
        notFoundTimer.stop()
        connectTimer.stop()
    }

    private func clearPeripheral() {
        peripheral?.delegate = nil
        peripheral = nil
        otherPeripheral = nil
        writeCharacteristic = nil
        parser = OsmoMobileParser()
    }

    private func search() {
        guard let centralManager, centralManager.state == .poweredOn else {
            return
        }
        stopTimers()
        clearPeripheral()
        setState(state: .searching)
        let connected = centralManager.retrieveConnectedPeripherals(withServices: [osmoMobileServiceId])
            .filter { isOsmoMobileName($0.name) }
        if let peripheral = connected.first(where: { $0.identifier == gimbalId }) ?? connected.first {
            connect(peripheral)
            return
        }
        centralManager.scanForPeripherals(withServices: nil)
        otherGimbalTimer.startSingleShot(timeout: savedGimbalSeconds) { [weak self] in
            guard let self else {
                return
            }
            gimbalId = nil
            if let otherPeripheral {
                connect(otherPeripheral)
            }
        }
        notFoundTimer.startSingleShot(timeout: notFoundSeconds) { [weak self] in
            self?.setState(state: .notFound)
        }
    }

    private func connect(_ peripheral: CBPeripheral) {
        stopTimers()
        centralManager?.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        setState(state: .connecting)
        centralManager?.connect(peripheral)
        connectTimer.startSingleShot(timeout: connectSeconds) { [weak self] in
            guard let self else {
                return
            }
            logger.info("osmo-mobile: Connect timeout")
            if let peripheral = self.peripheral {
                centralManager?.cancelPeripheralConnection(peripheral)
            }
            search()
        }
    }

    private func isCurrent(_ peripheral: CBPeripheral) -> Bool {
        peripheral.identifier == self.peripheral?.identifier
    }
}

extension OsmoMobile: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            search()
        case .poweredOff, .unauthorized, .unsupported:
            stopTimers()
            clearPeripheral()
            setState(state: .bluetoothOff)
        default:
            break
        }
    }

    func centralManager(
        _: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi _: NSNumber
    ) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        guard self.peripheral == nil, isOsmoMobileName(name) || isOsmoMobileName(peripheral.name) else {
            return
        }
        if gimbalId == nil || peripheral.identifier == gimbalId {
            connect(peripheral)
        } else {
            otherPeripheral = peripheral
        }
    }

    func centralManager(_: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isCurrent(peripheral) else {
            return
        }
        peripheral.discoverServices([osmoMobileServiceId])
    }

    func centralManager(
        _: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error _: (any Error)?
    ) {
        guard isCurrent(peripheral) else {
            return
        }
        search()
    }

    func centralManager(
        _: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error _: (any Error)?
    ) {
        guard isCurrent(peripheral) else {
            return
        }
        search()
    }
}

extension OsmoMobile: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices _: (any Error)?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == osmoMobileServiceId }) else {
            return
        }
        peripheral.discoverCharacteristics([osmoMobileNotifyId, osmoMobileWriteId], for: service)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error _: (any Error)?
    ) {
        guard isCurrent(peripheral) else {
            return
        }
        for characteristic in service.characteristics ?? [] {
            if characteristic.uuid == osmoMobileNotifyId {
                peripheral.setNotifyValue(true, for: characteristic)
            } else if characteristic.uuid == osmoMobileWriteId {
                writeCharacteristic = characteristic
            }
        }
        guard writeCharacteristic != nil else {
            return
        }
        connectTimer.stop()
        gimbalId = peripheral.identifier
        delegate?.osmoMobileConnected(gimbalId: peripheral.identifier)
        setState(state: .connected)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error _: (any Error)?
    ) {
        guard isCurrent(peripheral), let value = characteristic.value else {
            return
        }
        for message in parser.append(value) {
            if let event = decodeOsmoMobileEvent(message) {
                delegate?.osmoMobileEvent(event: event)
            }
        }
    }
}
