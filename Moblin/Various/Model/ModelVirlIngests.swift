import SwiftUI

struct ToolkitDevice: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let kind: String?
    let live: Bool
    let active: Bool
    let mbps: Double?
    let guest: Bool?
}

private struct ToolkitSelect: Encodable {
    let id: String
}

extension Model {
    func updateToolkitDevices() async {
        do {
            let data = try await toolkitCall(path: "/devices", timeout: 6)
            let devices = try JSONDecoder().decode([ToolkitDevice].self, from: data)
            if toolkit.devices != devices {
                toolkit.devices = devices
            }
            toolkit.reachable = true
        } catch {
            toolkit.reachable = false
            refreshToolkit()
        }
    }

    func selectToolkitDevice(device: ToolkitDevice) {
        guard !device.active, toolkit.selecting == nil,
              let body = try? JSONEncoder().encode(ToolkitSelect(id: device.id))
        else {
            return
        }
        guard device.live else {
            makeWarningToast(title: String(localized: "\(device.name) isn't connected"))
            return
        }
        guard device.name == database.virl.deviceName || allowPlus(reason: .devices) else {
            return
        }
        toolkit.selecting = device.id
        Task { @MainActor in
            do {
                _ = try await toolkitCall(path: "/select", timeout: 20, body: body)
                await updateToolkitDevices()
                makeToast(title: String(localized: "\(device.name) is on"))
            } catch {
                makeErrorToast(title: String(localized: "That didn't work"),
                               subTitle: error.localizedDescription)
            }
            toolkit.selecting = nil
        }
    }

    func toolkitPicture(path: String) async -> UIImage? {
        guard let data = try? await toolkitCall(path: path, timeout: 6), !data.isEmpty else {
            return nil
        }
        return UIImage(data: data)
    }
}
