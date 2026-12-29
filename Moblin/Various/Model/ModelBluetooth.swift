import CoreBluetooth

let bluetoothNotAllowedMessage = "⚠️ ViRL Mobile is not allowed to use Bluetooth"

extension Model: @MainActor CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_: CBCentralManager) {
        bluetoothAllowed = CBCentralManager.authorization == .allowedAlways
    }
}
