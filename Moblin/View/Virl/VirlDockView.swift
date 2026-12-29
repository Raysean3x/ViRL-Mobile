import SwiftUI

private struct ToolkitDotView: View {
    let state: ToolkitState

    private func color() -> Color {
        switch state {
        case .home, .away:
            VirlTheme.good
        case .checking:
            .yellow
        case .offline:
            VirlTheme.bad
        case .none:
            VirlTheme.soft
        }
    }

    var body: some View {
        Circle()
            .fill(color())
            .frame(width: 8, height: 8)
    }
}

private struct ToolkitStatusView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var toolkit: ToolkitProvider

    private func text() -> String {
        guard virl.isPaired() else {
            return String(localized: "Connect ViRL Toolkit")
        }
        return switch toolkit.state {
        case .home:
            String(localized: "\(virl.pcName), at home")
        case .away:
            String(localized: "\(virl.pcName), away")
        case .offline:
            String(localized: "\(virl.pcName) isn't reachable")
        case .none, .checking:
            virl.pcName
        }
    }

    var body: some View {
        Button {
            model.toggleShowingPanel(type: .toolkit, panel: .toolkit)
        } label: {
            HStack(spacing: 6) {
                ToolkitDotView(state: toolkit.state)
                Text(text())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct ClockView: View {
    @ObservedObject var status: StatusOther
    @State private var presentingThermalState = false

    var body: some View {
        HStack(spacing: 4) {
            Button {
                presentingThermalState = true
            } label: {
                ThermalStateView(thermalState: status.thermalState)
            }
            .buttonStyle(.plain)
            Text(status.digitalClock)
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
                .monospacedDigit()
                .fixedSize()
        }
        .sheet(isPresented: $presentingThermalState) {
            ThermalStateSheetView(presenting: $presentingThermalState)
        }
    }
}

struct VirlHeaderView: View {
    let model: Model

    var body: some View {
        HStack(spacing: 8) {
            ToolkitStatusView(model: model, virl: model.database.virl, toolkit: model.toolkit)
            ClockView(status: model.statusOther)
            if isPhone() {
                BatteryView(model: model, battery: model.battery)
            }
            Button {
                model.toggleShowingPanel(type: nil, panel: .settings)
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(VirlTheme.soft)
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }
}

private struct MicMeterView: View {
    @ObservedObject var level: AudioLevel

    private func amount() -> CGFloat {
        guard level.level.isFinite else {
            return 0
        }
        return CGFloat((level.level + 60) / 60).clamped(to: 0 ... 1)
    }

    var body: some View {
        Capsule()
            .fill(VirlTheme.line)
            .frame(height: 3)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(level.level > -8 ? VirlTheme.bad : VirlTheme.good)
                    .scaleEffect(x: amount(), y: 1, anchor: .leading)
            }
    }
}

struct VirlMicView: View {
    let model: Model
    @ObservedObject var mic: Mic
    @ObservedObject var audio: AudioProvider

    private func name() -> String {
        audio.muted ? String(localized: "Muted") : mic
            .statusText(isMixing: model.database.debug.audioMixer)
    }

    var body: some View {
        Button {
            model.toggleShowingPanel(type: .mic, panel: .mic)
        } label: {
            VirlChipView {
                HStack(spacing: 8) {
                    Image(systemName: audio.muted ? "mic.slash.fill" : "mic.fill")
                        .foregroundStyle(audio.muted ? VirlTheme.bad : VirlTheme.accent)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 3) {
                        VirlChipTextView(title: "Mic", value: name())
                        MicMeterView(level: audio.level)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct VirlCameraView: View {
    let model: Model
    @ObservedObject var videoSources: VideoSources
    @ObservedObject var status: StatusTopLeft

    private func name() -> String {
        status.statusCameraText == noValue ? String(localized: "Camera") : status.statusCameraText
    }

    private func cameraButtons(cameras: [Camera]) -> some View {
        ForEach(cameras, id: \.id) { camera in
            Button(camera.name) {
                model.selectVirlCamera(cameraId: camera.id)
            }
        }
    }

    var body: some View {
        Menu {
            Section("Back") {
                cameraButtons(cameras: videoSources.back)
            }
            Section("Front") {
                cameraButtons(cameras: videoSources.front)
            }
            if !videoSources.external.isEmpty {
                Section("USB") {
                    cameraButtons(cameras: videoSources.external)
                }
            }
            if !videoSources.rtmp.isEmpty {
                Section("External camera") {
                    cameraButtons(cameras: videoSources.rtmp)
                }
            }
            Button {
                model.toolkit.presentingExternalCamera = true
            } label: {
                Label("Set up an external camera", systemImage: "cable.connector")
            }
        } label: {
            VirlChipView {
                HStack(spacing: 8) {
                    Image(systemName: "camera.fill")
                        .foregroundStyle(VirlTheme.accent)
                        .frame(width: 18)
                    VirlChipTextView(title: "Camera", value: name())
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct LiveInfoView: View {
    @ObservedObject var uptime: StreamUptimeProvider
    @ObservedObject var bitrate: Bitrate
    @ObservedObject var recording: RecordingProvider

    var body: some View {
        HStack(spacing: 10) {
            if uptime.uptime != noValue {
                Label(uptime.uptime, systemImage: "dot.radiowaves.left.and.right")
                Label("\(bitrate.speedMbpsOneDecimal) Mbps", systemImage: "speedometer")
                    .foregroundStyle(bitrate.statusColor)
            }
            if recording.length != noValue {
                Label(recording.length, systemImage: "record.circle")
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .monospacedDigit()
        .lineLimit(1)
    }
}

struct VirlSourceBarView: View {
    let model: Model

    var body: some View {
        HStack(spacing: 8) {
            VirlMicView(model: model, mic: model.mic, audio: model.audio)
            VirlCameraView(model: model, videoSources: model.videoSources, status: model.statusTopLeft)
        }
    }
}

private struct VirlButtonsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    let quickButtons: QuickButtons

    private func buttons() -> [SettingsQuickButton] {
        virl.buttons.compactMap { type in
            model.isQuickButtonAllowed(type: type) ? model.getQuickButton(type: type) : nil
        }
    }

    private func columns() -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: virl.columns)
    }

    var body: some View {
        ScrollView(.vertical) {
            LazyVGrid(columns: columns(), spacing: 8) {
                ForEach(buttons()) { button in
                    QuickButtonsInnerView(model: model,
                                          quickButtons: quickButtons,
                                          button: button,
                                          size: virl.buttonSize.height())
                }
                Button {
                    model.toggleShowingPanel(type: nil, panel: .virlButtons)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 16))
                        Text("Edit")
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(VirlTheme.soft)
                    .frame(maxWidth: .infinity)
                    .frame(height: virl.buttonSize.height())
                    .overlay {
                        RoundedRectangle(cornerRadius: VirlTheme.corner)
                            .strokeBorder(VirlTheme.line)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit buttons")
            }
        }
        .scrollIndicators(.hidden)
    }
}

struct VirlDockView: View {
    let model: Model

    var body: some View {
        VStack(spacing: 8) {
            LiveInfoView(uptime: model.streamUptime, bitrate: model.bitrate, recording: model.recording)
            VirlButtonsView(model: model, virl: model.database.virl, quickButtons: model.quickButtons)
        }
    }
}

struct VirlButtonsEditView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl

    private func unused() -> [SettingsQuickButton] {
        model.database.quickButtons.filter { button in
            button.type != .unknown && !virl.buttons.contains(button.type)
                && model.isQuickButtonAllowed(type: button.type)
        }
        .sorted { $0.name < $1.name }
    }

    var body: some View {
        Form {
            Section {
                Picker("Size", selection: $virl.buttonSize) {
                    ForEach(SettingsVirlButtonSize.allCases, id: \.self) {
                        Text($0.toString())
                    }
                }
                Stepper("Columns: \(virl.columns)", value: $virl.columns, in: 2 ... 5)
            }
            Section {
                ForEach(virl.buttons, id: \.self) { type in
                    if let button = model.getQuickButton(type: type) {
                        VirlButtonRowView(button: button)
                    }
                }
                .onMove { froms, to in
                    virl.buttons.move(fromOffsets: froms, toOffset: to)
                }
                .onDelete { offsets in
                    virl.buttons.remove(atOffsets: offsets)
                }
            } header: {
                Text("On your screen")
            } footer: {
                Text("Drag to change the order. Tap the color to change it.")
            }
            Section {
                ForEach(unused()) { button in
                    Button {
                        virl.buttons.append(button.type)
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(.green)
                            Label(button.name, systemImage: button.imageOff)
                                .foregroundStyle(Color.primary)
                        }
                    }
                }
            } header: {
                Text("Add a button")
            }
            Section {
                TextButtonView("Reset buttons") {
                    virl.resetButtons()
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Buttons")
    }
}

private struct VirlButtonRowView: View {
    @ObservedObject var button: SettingsQuickButton

    var body: some View {
        HStack {
            Label(button.name, systemImage: button.imageOff)
            Spacer()
            ColorPicker("Color", selection: $button.color, supportsOpacity: false)
                .labelsHidden()
                .onChange(of: button.color) { color in
                    if let color = color.toRgb() {
                        button.backgroundColor = color
                    }
                }
        }
    }
}
