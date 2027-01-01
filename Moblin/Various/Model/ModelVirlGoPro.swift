import Foundation

@MainActor
class VirlGoPros: ObservableObject {
    @Published var isAdding = false
    @Published var networks: [UUID: [GoProNetwork]] = [:]
    @Published var problems: [UUID: String] = [:]
}

private struct ToolkitGoProRequest: Encodable {
    let id: String
    let name: String
}

private struct ToolkitGoProAddress: Decodable {
    let id: String
    let name: String
    let url: String
}

extension SettingsGoProDevice {
    func isForToolkit() -> Bool {
        !toolkitId.isEmpty
    }
}

extension Model {
    func toolkitDevice(goPro device: SettingsGoProDevice) -> ToolkitDevice? {
        toolkit.devices.first { $0.id == device.toolkitId }
    }

    func addToolkitGoPro(discovered: GoProDiscoveredDevice) {
        let peripheralId = discovered.peripheral.identifier
        if let device = database.goPro.devices.first(where: {
            $0.isForToolkit() && $0.bluetoothPeripheralId == peripheralId
        }) {
            startToolkitGoPro(device: device)
            return
        }
        guard !goPros.isAdding else {
            return
        }
        goPros.isAdding = true
        Task { @MainActor in
            defer {
                goPros.isAdding = false
            }
            do {
                let address = try await askForGoProAddress(id: findUnusedToolkitGoPro() ?? "", name: "GoPro")
                let device = SettingsGoProDevice()
                device.name = address.name
                device.toolkitId = address.id
                device.rtmpUrlType = .custom
                device.bluetoothPeripheralId = peripheralId
                device.bluetoothPeripheralName = discovered.name
                if let other = database.goPro.devices.first(where: {
                    $0.isForToolkit() && !$0.wifiSsid.isEmpty
                }) {
                    device.wifiSsid = other.wifiSsid
                    device.wifiPassword = other.wifiPassword
                }
                database.goPro.devices.append(device)
                startToolkitGoPro(device: device)
            } catch {
                showGoProAddressError(error: error)
            }
        }
    }

    func startToolkitGoPro(device: SettingsGoProDevice) {
        guard !device.isStarted else {
            return
        }
        device.isStarted = true
        goPros.problems[device.id] = nil
        Task { @MainActor in
            do {
                let address = try await askForGoProAddress(id: device.toolkitId, name: device.name)
                device.toolkitId = address.id
                device.name = address.name
                device.customRtmpUrl = address.url
                guard device.isStarted else {
                    return
                }
                startGoProDeviceNow(device: device)
                device.autoRestartStreamTimer.stop()
            } catch {
                device.isStarted = false
                showGoProAddressError(error: error)
            }
        }
    }

    func stopToolkitGoPro(device: SettingsGoProDevice) {
        goPros.networks[device.id] = nil
        guard device.isStarted else {
            makeWarningToast(title: String(localized: "Press the round button on the GoPro to stop it"))
            return
        }
        stopGoProDeviceLiveStream(device: device)
    }

    func removeToolkitGoPro(device: SettingsGoProDevice) {
        guard let index = database.goPro.devices.firstIndex(where: { $0.id == device.id }) else {
            return
        }
        goPros.networks[device.id] = nil
        goPros.problems[device.id] = nil
        removeGoProDevices(offsets: IndexSet(integer: index))
    }

    func chooseGoProWifi(device: SettingsGoProDevice, network: GoProNetwork, password: String) {
        device.wifiSsid = network.name
        device.wifiPassword = password
        goPros.networks[device.id] = nil
        goProDevices[device.id]?.chooseWifi(ssid: network.name, password: password)
    }

    func toolkitGoProChanged(
        device: SettingsGoProDevice,
        before: GoProDeviceState?,
        state: GoProDeviceState
    ) {
        if state != .choosingWifi {
            goPros.networks[device.id] = nil
        }
        switch state {
        case .streaming:
            rememberGoProWifi(device: device)
            makeToast(title: String(localized: "\(device.name) is sending to your PC"))
        case .wifiSetupFailed:
            device.isStarted = false
            device.wifiSsid = ""
            goPros.problems[device.id] = String(
                localized: "It couldn't join your Wi-Fi. Tap Start, pick the Wi-Fi and check the password."
            )
        case .failed:
            device.isStarted = false
            if before == .streaming {
                device.state = nil
            } else {
                goPros.problems[device.id] = goProProblem(before: before)
            }
        case .idle:
            device.isStarted = false
        default:
            break
        }
    }

    private func goProProblem(before: GoProDeviceState?) -> String {
        switch before {
        case .configuring, .startingStream:
            String(localized: """
            It couldn't reach your PC. Use the Wi-Fi from the same router as your PC, then tap Start again.
            """)
        default:
            String(localized: """
            It didn't answer. Turn it on, tap Pair Device on it, close the GoPro app, then tap Start again.
            """)
        }
    }

    private func rememberGoProWifi(device: SettingsGoProDevice) {
        guard !device.wifiSsid.isEmpty, !device.wifiPassword.isEmpty else {
            return
        }
        if let network = database.getSavedWiFiNetwork(ssid: device.wifiSsid) {
            network.password = device.wifiPassword
        } else {
            let network = SettingsWiFi()
            network.ssid = device.wifiSsid
            network.password = device.wifiPassword
            database.savedWifiNetworks.append(network)
        }
    }

    private func findUnusedToolkitGoPro() -> String? {
        toolkit.devices.first { other in
            other.kind == "gopro" && !other.live
                && !database.goPro.devices.contains { $0.toolkitId == other.id }
        }?.id
    }

    private func askForGoProAddress(id: String, name: String) async throws -> ToolkitGoProAddress {
        let body = try JSONEncoder().encode(ToolkitGoProRequest(id: id, name: name))
        let data = try await toolkitCall(path: "/gopro", timeout: 10, body: body)
        return try JSONDecoder().decode(ToolkitGoProAddress.self, from: data)
    }

    private func showGoProAddressError(error: any Error) {
        if let error = error as? ToolkitError, error.status == 404 || error.status == 405 {
            makeErrorToast(title: String(localized: "Update ViRL Desktop on your PC"),
                           subTitle: String(localized: "GoPros need version 45 or newer."))
        } else {
            makeErrorToast(title: String(localized: "Your PC didn't answer"),
                           subTitle: error.localizedDescription)
        }
    }
}
