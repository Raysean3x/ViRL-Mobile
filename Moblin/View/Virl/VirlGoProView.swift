import SwiftUI

private struct GoProWifiView: View {
    let model: Model
    let device: SettingsGoProDevice
    let networks: [GoProNetwork]
    @State private var selected = ""
    @State private var password = ""

    private func network() -> GoProNetwork? {
        networks.first { $0.name == selected } ?? networks.first
    }

    private func isReady() -> Bool {
        guard let network = network() else {
            return false
        }
        return network.isConfigured || !network.isLocked || password.count >= 8
    }

    private func fillPassword() {
        password = model.database.getSavedWiFiNetwork(ssid: selected)?.password ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pick your home Wi-Fi, the one from the same router as your PC.")
                .font(.system(size: 13))
                .foregroundStyle(VirlTheme.soft)
            Picker("Wi-Fi", selection: $selected) {
                ForEach(networks) { network in
                    Text(network.name)
                        .tag(network.name)
                }
            }
            .pickerStyle(.menu)
            .tint(VirlTheme.accent)
            .onChange(of: selected) { _ in
                fillPassword()
            }
            if network()?.isLocked == true {
                SecureField(network()?.isConfigured == true ? "Wi-Fi password (already saved)"
                    : "Wi-Fi password",
                    text: $password)
                    .textContentType(.password)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .background(VirlTheme.tile)
                    .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            }
            VirlTileButton(title: String(localized: "Join"), image: "wifi", isOn: true, height: 48) {
                if let network = network() {
                    model.chooseGoProWifi(device: device, network: network, password: password)
                }
            }
            .disabled(!isReady())
            .opacity(isReady() ? 1 : 0.5)
        }
        .onAppear {
            let saved = networks.first { model.database.getSavedWiFiNetwork(ssid: $0.name) != nil }
            selected = (saved ?? networks.first)?.name ?? ""
            fillPassword()
        }
    }
}

private struct GoProCardView: View {
    let model: Model
    @ObservedObject var device: SettingsGoProDevice
    @ObservedObject var goPros: VirlGoPros
    @ObservedObject var toolkit: ToolkitProvider
    @State private var presentingRemove = false

    private func isLive() -> Bool {
        model.toolkitDevice(goPro: device)?.live == true
    }

    private func status() -> String {
        if isLive() {
            return String(localized: "Sending to your PC")
        }
        guard device.isStarted else {
            return String(localized: "Off")
        }
        return switch device.state {
        case .settingUpWifi:
            String(localized: "Joining your Wi-Fi")
        case .choosingWifi:
            String(localized: "Waiting for your Wi-Fi")
        case .configuring, .startingStream:
            String(localized: "Getting ready. This can take half a minute")
        case .streaming:
            String(localized: "Waiting for its picture")
        case .stoppingStream:
            String(localized: "Stopping")
        default:
            String(localized: "Looking for it over Bluetooth")
        }
    }

    private func header() -> some View {
        HStack(spacing: 12) {
            Image(systemName: "camera.fill")
                .font(.system(size: 18))
                .foregroundStyle(VirlTheme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                HStack(spacing: 6) {
                    Circle()
                        .fill(isLive() ? VirlTheme.good : device.isStarted ? .yellow : VirlTheme.bad)
                        .frame(width: 8, height: 8)
                    Text(status())
                        .font(.system(size: 12))
                        .foregroundStyle(VirlTheme.soft)
                }
            }
            Spacer(minLength: 0)
            Button {
                presentingRemove = true
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(VirlTheme.soft)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(device.name)")
            .confirmationDialog("Remove \(device.name) from this phone?",
                                isPresented: $presentingRemove,
                                titleVisibility: .visible)
            {
                Button("Remove", role: .destructive) {
                    model.removeToolkitGoPro(device: device)
                }
            }
        }
    }

    var body: some View {
        VirlCardView {
            VStack(alignment: .leading, spacing: 12) {
                header()
                if let problem = goPros.problems[device.id] {
                    Text(problem)
                        .font(.system(size: 13))
                        .foregroundStyle(VirlTheme.bad)
                }
                if let networks = goPros.networks[device.id] {
                    GoProWifiView(model: model, device: device, networks: networks)
                }
                if device.isStarted || isLive() {
                    VirlTileButton(title: String(localized: "Stop"), image: "stop.fill", height: 48) {
                        model.stopToolkitGoPro(device: device)
                    }
                } else {
                    VirlTileButton(title: String(localized: "Start"),
                                   image: "play.fill",
                                   isOn: true,
                                   height: 48)
                    {
                        model.startToolkitGoPro(device: device)
                    }
                }
            }
        }
        .animation(.virlOpen, value: goPros.networks[device.id])
        .animation(.virlOpen, value: goPros.problems[device.id])
    }
}

private struct FindGoProView: View {
    let model: Model
    @ObservedObject var goPros: VirlGoPros
    @ObservedObject private var scanner: GoProDeviceScanner = .shared
    let onDone: () -> Void

    var body: some View {
        VirlCardView {
            VStack(alignment: .leading, spacing: 10) {
                Text("On the GoPro, swipe down, swipe left and tap Pair Device.")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Close the GoPro app first. The camera only talks to one app at a time.")
                    .font(.system(size: 12))
                    .foregroundStyle(VirlTheme.soft)
                if !model.bluetoothAllowed {
                    Text(bluetoothNotAllowedMessage)
                        .font(.system(size: 13))
                        .foregroundStyle(VirlTheme.bad)
                } else if scanner.discoveredDevices.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Looking for your GoPro")
                            .font(.system(size: 13))
                            .foregroundStyle(VirlTheme.soft)
                    }
                }
                ForEach(scanner.discoveredDevices, id: \.peripheral.identifier) { discovered in
                    VirlTileButton(title: discovered.name, image: "camera.fill", isOn: true, height: 48) {
                        model.addToolkitGoPro(discovered: discovered)
                        onDone()
                    }
                }
                VirlTileButton(title: String(localized: "Cancel"), image: "xmark", height: 48) {
                    onDone()
                }
            }
        }
        .onAppear {
            scanner.startScanningForDevices()
        }
        .onDisappear {
            scanner.stopScanningForDevices()
        }
        .transition(.virlBar())
    }
}

struct VirlGoProView: View {
    let model: Model
    @ObservedObject var goPro: SettingsGoPro
    @ObservedObject var goPros: VirlGoPros
    @ObservedObject var toolkit: ToolkitProvider
    @State private var isFinding = false

    private func devices() -> [SettingsGoProDevice] {
        goPro.devices.filter { $0.isForToolkit() }
    }

    var body: some View {
        VirlPanelView(title: "GoPros") {
            Text("""
            Your phone sets the GoPro up over Bluetooth. Its video goes straight to your PC over your home \
            Wi-Fi, so it uses no mobile data.
            """)
            .font(.system(size: 13))
            .foregroundStyle(VirlTheme.soft)
            ForEach(devices()) { device in
                GoProCardView(model: model, device: device, goPros: goPros, toolkit: toolkit)
            }
            if isFinding {
                FindGoProView(model: model, goPros: goPros) {
                    withAnimation(.virlOpen) {
                        isFinding = false
                    }
                }
            } else {
                VirlTileButton(title: String(localized: "Add a GoPro"),
                               image: "plus",
                               isOn: devices().isEmpty)
                {
                    withAnimation(.virlOpen) {
                        isFinding = true
                    }
                }
                .disabled(goPros.isAdding)
            }
            Text("""
            New or reset GoPros have to be connected to the GoPro Quik app once before they can live stream.
            """)
            .font(.system(size: 12))
            .foregroundStyle(VirlTheme.soft)
        }
        .task {
            while !Task.isCancelled {
                await model.updateToolkitDevices()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }
}
