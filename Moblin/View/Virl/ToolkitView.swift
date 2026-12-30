import SwiftUI

private struct ToolkitScannerView: View {
    let model: Model
    @Binding var presenting: Bool

    private func handleCode(code: String) {
        presenting = false
        guard let url = URL(string: code) else {
            model.makeErrorToast(title: String(localized: "This code isn't from ViRL Toolkit"))
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if url.scheme == "moblin" {
                model.importScannedSettings(url: url)
            } else {
                model.openToolkitUrl(url: url)
            }
        }
    }

    var body: some View {
        ZStack {
            QrScannerView(onCode: handleCode)
                .ignoresSafeArea()
            VStack {
                Spacer()
                Text("Point at the code in ViRL Toolkit")
                    .font(.headline)
                    .padding()
                    .background(.black.opacity(0.6))
                    .clipShape(Capsule())
                    .padding()
            }
            CloseButtonTopRightView {
                presenting = false
            }
        }
        .foregroundStyle(.white)
        .onDisappear {
            model.attachCamera()
        }
    }
}

struct ToolkitInviteView: View {
    let model: Model
    @ObservedObject var toolkit: ToolkitProvider
    let invite: ToolkitInvite

    private func connect() {
        Task { @MainActor in
            if await model.connectToolkit(invite: invite) {
                toolkit.invite = nil
            }
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 44))
                .foregroundStyle(VirlTheme.accent)
            Text("Connect to \(invite.pcName)?")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("ViRL Mobile sets up the stream, and you can control OBS from here.")
                .font(.subheadline)
                .foregroundStyle(VirlTheme.soft)
                .multilineTextAlignment(.center)
            if let errorMessage = toolkit.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(VirlTheme.bad)
                    .multilineTextAlignment(.center)
            }
            Button {
                connect()
            } label: {
                Group {
                    if toolkit.connecting {
                        ProgressView()
                    } else {
                        Text("Connect")
                            .bold()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(VirlTheme.accentStrong)
                .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            }
            .disabled(toolkit.connecting)
            Button("Cancel") {
                toolkit.invite = nil
            }
            .foregroundStyle(VirlTheme.soft)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: 420, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background(VirlTheme.background)
        .presentationDetents([.medium, .large])
    }
}

private struct ToolkitConnectView: View {
    let model: Model
    @ObservedObject var toolkit: ToolkitProvider
    @State private var presentingScanner = false
    @State private var code = ""
    @State private var selected = ""

    private func connect() {
        guard let pc = toolkit.found.first(where: { $0.name == selected }) ?? toolkit.found.first else {
            return
        }
        Task { @MainActor in
            let invite = ToolkitInvite(code: code, pages: [pc.url], pcName: pc.name)
            _ = await model.connectToolkit(invite: invite)
        }
    }

    var body: some View {
        Section {
            Button {
                presentingScanner = true
            } label: {
                Label("Scan the code", systemImage: "qrcode.viewfinder")
                    .font(.headline)
            }
            .disabled(model.isLive || model.isRecording)
            .fullScreenCover(isPresented: $presentingScanner) {
                ToolkitScannerView(model: model, presenting: $presentingScanner)
            }
        } footer: {
            Text("On your PC: ViRL Toolkit, Devices, Connect ViRL Mobile.")
        }
        Section {
            if toolkit.found.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Looking for your PC on this Wi-Fi")
                        .foregroundStyle(.secondary)
                }
            } else {
                if toolkit.found.count > 1 {
                    Picker("PC", selection: $selected) {
                        ForEach(toolkit.found) { pc in
                            Text(pc.name)
                                .tag(pc.name)
                        }
                    }
                } else {
                    Label(toolkit.found[0].name, systemImage: "desktopcomputer")
                }
                TextField("6-digit code", text: $code)
                    .keyboardType(.numberPad)
                    .onChange(of: code) { value in
                        let digits = String(value.filter(\.isNumber).prefix(6))
                        if digits != value {
                            code = digits
                        }
                    }
                TextButtonView("Connect") {
                    connect()
                }
                .disabled(code.count != 6 || toolkit.connecting || model.isLive)
            }
        } header: {
            Text("Or type the code")
        }
        .onChange(of: toolkit.found) { found in
            if !found.contains(where: { $0.name == selected }) {
                selected = found.first?.name ?? ""
            }
        }
        .onAppear {
            model.startFindingToolkits()
        }
        .onDisappear {
            model.stopFindingToolkits()
        }
    }
}

private struct ToolkitControlsView: View {
    let model: Model
    let control: ToolkitControl
    @State private var presentingStream = false

    var body: some View {
        if control.isObsConnected() {
            Section {
                Button {
                    presentingStream = true
                } label: {
                    Label(control.streaming ? "End the OBS stream" : "Start the OBS stream",
                          systemImage: control.streaming ? "stop.circle.fill" : "play.circle.fill")
                        .foregroundStyle(control.streaming ? .red : Color.accentColor)
                }
                .confirmationDialog("", isPresented: $presentingStream) {
                    Button(control.streaming ? "End the OBS stream" : "Start the OBS stream") {
                        model.sendToolkitOrder(["do": "stream", "on": control.streaming ? "no" : "yes"])
                    }
                }
                Toggle("Record in OBS", isOn: Binding(get: {
                    control.recording
                }, set: {
                    model.sendToolkitOrder(["do": "record", "on": $0 ? "yes" : "no"])
                }))
            } header: {
                Text("OBS")
            }
            Section {
                ForEach(control.scenes ?? [], id: \.self) { scene in
                    Button {
                        model.sendToolkitOrder(["do": "scene", "scene": scene])
                    } label: {
                        HStack {
                            Text(scene)
                                .foregroundStyle(Color.primary)
                            Spacer()
                            if scene == control.scene {
                                Image(systemName: "checkmark")
                                    .bold()
                            }
                        }
                    }
                }
            } header: {
                Text("Scenes")
            }
            if let audio = control.audio, !audio.isEmpty {
                Section {
                    ForEach(audio) { input in
                        Toggle(input.name, isOn: Binding(get: {
                            !input.muted
                        }, set: {
                            model.sendToolkitOrder([
                                "do": "mute",
                                "name": input.name,
                                "on": $0 ? "no" : "yes",
                            ])
                        }))
                    }
                } header: {
                    Text("Sound")
                }
            }
        } else {
            Section {
                Text("OBS isn't open on your PC, or isn't connected to ViRL Toolkit yet.")
            }
        }
    }
}

struct ToolkitView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var toolkit: ToolkitProvider
    @State private var presentingForget = false

    private func stateText() -> String {
        switch toolkit.state {
        case .home:
            String(localized: "Connected at home")
        case .away:
            String(localized: "Connected from away")
        case .offline:
            String(localized: "Can't reach your PC")
        case .none, .checking:
            String(localized: "Checking")
        }
    }

    var body: some View {
        Form {
            if let errorMessage = toolkit.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
            if virl.isPaired() {
                Section {
                    TextItemLocalizedView(name: "PC", value: virl.pcName)
                    TextItemLocalizedView(name: "Status", value: stateText())
                    TextItemLocalizedView(name: "This phone is", value: virl.deviceName)
                } footer: {
                    if toolkit.state == .offline {
                        Text("""
                        Is ViRL Toolkit open? To see your PC and control OBS away from home, turn on Use it \
                        away from home in ViRL Toolkit.
                        """)
                    }
                }
                if model.stream.id != virl.streamId {
                    Section {
                        TextButtonView("Stream to this PC") {
                            model.useToolkitStream()
                        }
                        .disabled(model.isLive)
                    }
                }
                Section {
                    NavigationLink {
                        VirlPeopleView(model: model, toolkit: toolkit)
                    } label: {
                        Label("People on your stream", systemImage: "person.2.fill")
                    }
                }
                if let control = toolkit.control {
                    ToolkitControlsView(model: model, control: control)
                }
                Section {
                    TextButtonView("Disconnect") {
                        presentingForget = true
                    }
                    .tint(.red)
                    .disabled(model.isLive)
                    .confirmationDialog("", isPresented: $presentingForget) {
                        Button("Disconnect", role: .destructive) {
                            model.forgetToolkit()
                        }
                    }
                }
            } else {
                ToolkitConnectView(model: model, toolkit: toolkit)
            }
        }
        .navigationTitle("ViRL Toolkit")
        .task(id: virl.pcName) {
            guard virl.isPaired() else {
                return
            }
            model.refreshToolkit(force: true)
            while !Task.isCancelled {
                await model.updateToolkitControl()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }
}
