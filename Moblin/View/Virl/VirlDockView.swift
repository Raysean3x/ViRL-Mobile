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
            model.selectVirlTab(tab: .toolkit)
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

private struct BatteryTimeView: View {
    @ObservedObject var state: VirlState

    var body: some View {
        if let batteryTimeLeft = state.batteryTimeLeft {
            Text(batteryTimeLeft)
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
                .monospacedDigit()
                .fixedSize()
                .accessibilityLabel("Battery left: \(batteryTimeLeft)")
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
                BatteryTimeView(state: model.virlState)
            }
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
    @ObservedObject var state: VirlState

    private func name() -> String {
        audio.muted ? String(localized: "Muted") : mic
            .statusText(isMixing: model.database.debug.audioMixer)
    }

    private func toggleMute() {
        model.toggleMute()
        model.setQuickButton(type: .mute, isOn: model.audio.muted)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    var body: some View {
        VirlChipView {
            HStack(spacing: 8) {
                Image(systemName: audio.muted ? "mic.slash.fill" : "mic.fill")
                    .foregroundStyle(audio.muted ? VirlTheme.bad : VirlTheme.accent)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 3) {
                    VirlChipTextView(title: "Mic", value: name())
                    if !state.powerSaving {
                        MicMeterView(level: audio.level)
                    }
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: VirlTheme.corner)
                .strokeBorder(VirlTheme.bad, lineWidth: audio.muted ? 1.5 : 0)
        }
        .onTapGesture(count: 2) {
            toggleMute()
        }
        .onTapGesture {
            model.toggleShowingPanel(type: .mic, panel: .mic)
        }
        .gesture(
            DragGesture(minimumDistance: 25)
                .onEnded { value in
                    if abs(value.translation.width) > 40 {
                        toggleMute()
                    }
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text(audio.muted ? "Unmute" : "Mute")) {
            toggleMute()
        }
    }
}

struct VirlCameraView: View {
    let model: Model
    @ObservedObject var status: StatusTopLeft

    private func name() -> String {
        status.statusCameraText == noValue ? String(localized: "Camera") : status.statusCameraText
    }

    private func flip() {
        model.flipVirlCamera()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    var body: some View {
        VirlChipView {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .foregroundStyle(VirlTheme.accent)
                    .frame(width: 18)
                VirlChipTextView(title: "Camera", value: name())
            }
        }
        .onTapGesture(count: 2) {
            flip()
        }
        .onTapGesture {
            model.toggleShowingPanel(type: nil, panel: .virlCamera)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Flip camera")) {
            flip()
        }
    }
}

private struct LiveInfoView: View {
    @ObservedObject var uptime: StreamUptimeProvider
    @ObservedObject var bitrate: Bitrate
    @ObservedObject var recording: RecordingProvider
    @ObservedObject var state: VirlState

    private func signalText() -> LocalizedStringKey {
        state.signal == .poor ? "Very weak signal" : "Weak signal"
    }

    var body: some View {
        HStack(spacing: 10) {
            if uptime.uptime != noValue {
                Label(uptime.uptime, systemImage: "dot.radiowaves.left.and.right")
                Label("\(bitrate.speedMbpsOneDecimal) Mbps", systemImage: "speedometer")
                    .foregroundStyle(bitrate.statusColor)
            }
            if state.signal != .good {
                Label(signalText(), systemImage: "wifi.exclamationmark")
                    .foregroundStyle(state.signal == .poor ? VirlTheme.bad : .yellow)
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
            VirlMicView(model: model, mic: model.mic, audio: model.audio, state: model.virlState)
            VirlCameraView(model: model, status: model.statusTopLeft)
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
            LiveInfoView(uptime: model.streamUptime,
                         bitrate: model.bitrate,
                         recording: model.recording,
                         state: model.virlState)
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
