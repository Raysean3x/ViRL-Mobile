import SwiftUI

struct ToolkitScannerView: View {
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
            VirlLogoView(height: 44)
            Text("Connect to \(invite.pcName)?")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("Sets up home Wi-Fi and mobile data in one go, and switches by itself when you leave.")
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

    private func isSelected(_ pc: ToolkitFound) -> Bool {
        pc.name == selected || (selected.isEmpty && pc == toolkit.found.first)
    }

    var body: some View {
        VirlTileButton(title: String(localized: "Scan the code"),
                       image: "qrcode.viewfinder",
                       status: String(localized: "On your PC: Add a camera, My iPhone"),
                       isOn: true,
                       height: 92)
        {
            presentingScanner = true
        }
        .disabled(model.isLive || model.isRecording)
        .fullScreenCover(isPresented: $presentingScanner) {
            ToolkitScannerView(model: model, presenting: $presentingScanner)
        }
        VirlSectionView(title: "Or type the code") {
            if toolkit.found.isEmpty {
                VirlCardView {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Looking for your PC on this Wi-Fi")
                            .font(.system(size: 13))
                            .foregroundStyle(VirlTheme.soft)
                    }
                }
            } else {
                VirlTileGrid(columns: 2) {
                    ForEach(toolkit.found) { pc in
                        VirlTileButton(title: pc.name, image: "desktopcomputer", isOn: isSelected(pc)) {
                            selected = pc.name
                        }
                    }
                }
                HStack(spacing: 8) {
                    TextField("6-digit code", text: $code)
                        .keyboardType(.numberPad)
                        .font(.system(size: 18, weight: .semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .background(VirlTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
                        .onChange(of: code) { value in
                            let digits = String(value.filter(\.isNumber).prefix(6))
                            if digits != value {
                                code = digits
                            }
                        }
                    Button {
                        connect()
                    } label: {
                        Text("Connect")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 100, height: 48)
                            .background(VirlTheme.accentStrong)
                            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
                    }
                    .buttonStyle(.plain)
                    .disabled(code.count != 6 || toolkit.connecting || model.isLive)
                    .opacity(code.count == 6 ? 1 : 0.5)
                }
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

private struct ToolkitHeaderView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var toolkit: ToolkitProvider

    private func stateText() -> String {
        switch toolkit.state {
        case .home:
            String(localized: "Connected at home")
        case .away:
            String(localized: "Connected from away")
        case .offline:
            String(localized: "Can't reach your PC. Is ViRL Toolkit open?")
        case .none, .checking:
            String(localized: "Checking")
        }
    }

    private func mobileDataText(result: MobileDataResult) -> String {
        switch result {
        case .ready:
            String(localized: "Mobile data is ready. It switches by itself when you leave.")
        case .blocked where model.hasToolkitLink():
            String(localized: "Mobile data is ready through your secure link.")
        case .blocked:
            String(localized: "Mobile data can't get in yet. On your PC, open Add a camera, My iPhone.")
        case .noMobileData:
            String(localized: "Mobile data is off on this phone.")
        }
    }

    private func isMobileDataReady(result: MobileDataResult) -> Bool {
        result == .ready || (result == .blocked && model.hasToolkitLink())
    }

    private func mobileDataView(result: MobileDataResult) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
                .fill(isMobileDataReady(result: result) ? VirlTheme.good : .yellow)
                .frame(width: 8, height: 8)
            Text(mobileDataText(result: result))
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
        }
    }

    private func color() -> Color {
        switch toolkit.state {
        case .home, .away:
            VirlTheme.good
        case .offline:
            VirlTheme.bad
        case .none, .checking:
            .yellow
        }
    }

    var body: some View {
        VirlCardView {
            HStack(spacing: 12) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 24))
                    .foregroundStyle(VirlTheme.accent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(virl.pcName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(color())
                            .frame(width: 8, height: 8)
                        Text(stateText())
                            .font(.system(size: 12))
                            .foregroundStyle(VirlTheme.soft)
                    }
                    Text("This phone is \(virl.deviceName)")
                        .font(.system(size: 12))
                        .foregroundStyle(VirlTheme.soft)
                    if let mobileData = toolkit.mobileData {
                        mobileDataView(result: mobileData)
                    }
                }
            }
        }
        .onAppear {
            model.checkMobileData()
        }
    }
}

private struct ToolkitPcRowView: View {
    let title: String
    let status: String
    let state: ToolkitState?
    let image: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: image)
                    .font(.system(size: 17))
                    .foregroundStyle(selected ? VirlTheme.accent : VirlTheme.soft)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let state {
                            ToolkitDotView(state: state)
                        }
                        Text(status)
                            .font(.system(size: 12))
                            .foregroundStyle(VirlTheme.soft)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19))
                    .foregroundStyle(selected ? VirlTheme.accent : VirlTheme.soft)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct ToolkitPcsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var toolkit: ToolkitProvider

    private func state(pc: SettingsVirlPc) -> ToolkitState {
        pc.key == virl.pcKey ? toolkit.state : toolkit.pcStates[pc.key] ?? .checking
    }

    private func status(pc: SettingsVirlPc) -> String {
        switch state(pc: pc) {
        case .home:
            String(localized: "On, at home")
        case .away:
            String(localized: "On")
        case .offline:
            String(localized: "Off")
        case .none, .checking:
            String(localized: "Checking")
        }
    }

    var body: some View {
        VirlCardView {
            VStack(alignment: .leading, spacing: 4) {
                Text("Send my camera to")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(VirlTheme.soft)
                ToolkitPcRowView(title: String(localized: "Automatic"),
                                 status: String(localized: "Whichever PC is on. Now \(virl.pcName)"),
                                 state: nil,
                                 image: "wand.and.stars",
                                 selected: !virl.fixedPc)
                {
                    model.chooseAutomaticPc()
                }
                ForEach(virl.allPcs()) { pc in
                    ToolkitPcRowView(title: pc.name,
                                     status: status(pc: pc),
                                     state: state(pc: pc),
                                     image: "desktopcomputer",
                                     selected: virl.fixedPc && pc.key == virl.pcKey)
                    {
                        model.choosePc(key: pc.key)
                    }
                }
            }
        }
        .disabled(model.isLive)
        .opacity(model.isLive ? 0.5 : 1)
        .task {
            while !Task.isCancelled {
                await model.updatePcStates()
                try? await Task.sleep(nanoseconds: 8_000_000_000)
            }
        }
    }
}

struct ToolkitView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var toolkit: ToolkitProvider
    @State private var presentingForget = false

    private func ingestsStatus() -> String {
        let connected = toolkit.devices.count(where: { $0.live })
        return String(localized: "\(connected) connected")
    }

    private func peopleTile() -> some View {
        NavigationLink {
            VirlPeopleView(model: model, toolkit: toolkit)
                .virlPanel()
        } label: {
            VirlTileLabel(title: String(localized: "Shared screen"),
                          image: "person.2.fill",
                          status: String(localized: "Guest cameras"),
                          height: 74)
        }
        .buttonStyle(.plain)
    }

    private func goProTile() -> some View {
        NavigationLink {
            VirlGoProView(model: model,
                          goPro: model.database.goPro,
                          goPros: model.goPros,
                          toolkit: toolkit)
                .virlPanel()
        } label: {
            VirlTileLabel(title: String(localized: "GoPros"),
                          image: "camera.fill",
                          status: String(localized: "Send to this PC"),
                          height: 74)
        }
        .buttonStyle(.plain)
    }

    private func tiles() -> some View {
        VirlTileGrid(columns: 2) {
            VirlTileButton(title: String(localized: "Cameras"),
                           image: "square.stack.3d.up.fill",
                           status: ingestsStatus(),
                           height: 74)
            {
                model.toggleShowingPanel(type: .ingests, panel: .virlIngests)
            }
            VirlTileButton(title: String(localized: "OBS"),
                           image: "slider.horizontal.below.rectangle",
                           status: String(localized: "Scenes and sound"),
                           height: 74)
            {
                model.toggleShowingPanel(type: .obs, panel: .obs)
            }
            peopleTile()
            goProTile()
            VirlTileButton(title: String(localized: "This phone"),
                           image: "iphone",
                           status: model.phoneTitle(),
                           height: 74)
            {
                model.changePhoneName()
            }
            VirlTileButton(title: String(localized: "Check again"),
                           image: "arrow.clockwise",
                           status: String(localized: "Connection"),
                           height: 74)
            {
                model.refreshToolkit(force: true)
            }
            if model.stream.id != virl.streamId {
                VirlTileButton(title: String(localized: "Send here"),
                               image: "video.fill",
                               status: String(localized: "Use this PC"),
                               isOn: true,
                               height: 74)
                {
                    model.useToolkitStream()
                }
                .disabled(model.isLive)
            }
            VirlTileButton(title: String(localized: "Disconnect"),
                           image: "xmark.circle",
                           status: virl.otherPcs.isEmpty
                               ? String(localized: "Forget this PC")
                               : String(localized: "Forget your PCs"),
                           height: 74)
            {
                presentingForget = true
            }
            .disabled(model.isLive)
            .opacity(model.isLive ? 0.5 : 1)
            .confirmationDialog("", isPresented: $presentingForget) {
                Button("Disconnect", role: .destructive) {
                    model.forgetToolkit()
                }
            }
        }
    }

    var body: some View {
        VirlPanelView(title: "ViRL Toolkit") {
            if let errorMessage = toolkit.errorMessage {
                VirlCardView {
                    Text(errorMessage)
                        .font(.system(size: 13))
                        .foregroundStyle(VirlTheme.bad)
                }
            }
            if virl.isPaired() {
                ToolkitHeaderView(model: model, virl: virl, toolkit: toolkit)
                if !virl.otherPcs.isEmpty {
                    ToolkitPcsView(model: model, virl: virl, toolkit: toolkit)
                }
                tiles()
            } else {
                ToolkitConnectView(model: model, toolkit: toolkit)
            }
        }
        .task(id: virl.pcName) {
            guard virl.isPaired() else {
                return
            }
            model.refreshToolkit(force: true)
            while !Task.isCancelled {
                await model.updateToolkitDevices()
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
    }
}
