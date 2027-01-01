import SwiftUI

struct ToolkitDotView: View {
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
            virl.pcName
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
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct HeatView: View {
    @ObservedObject var status: StatusOther
    @State private var presentingThermalState = false

    var body: some View {
        Button {
            presentingThermalState = true
        } label: {
            ThermalStateView(thermalState: status.thermalState)
        }
        .buttonStyle(.plain)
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
            VirlLogoView(height: 18)
            ToolkitStatusView(model: model, virl: model.database.virl, toolkit: model.toolkit)
            HeatView(status: model.statusOther)
            if isPhone() {
                BatteryView(model: model, battery: model.battery)
                BatteryTimeView(state: model.virlState)
            }
        }
    }
}

private struct VirlSourceTextView: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        Text(value)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityLabel(title)
            .accessibilityValue(value)
    }
}

struct VirlMicView: View {
    let model: Model
    @ObservedObject var mic: Mic
    @ObservedObject var audio: AudioProvider
    @ObservedObject var state: VirlState
    @ObservedObject var voice: VoiceTalkState

    private func name() -> String {
        if audio.muted {
            String(localized: "Muted")
        } else if voice.viewersMuted {
            String(localized: "Viewers can't hear you")
        } else {
            mic.statusText(isMixing: model.database.debug.audioMixer)
        }
    }

    private func image() -> String {
        let image = mic.heard.virlImage()
        return image == "iphone" ? "mic.fill" : image
    }

    private func toggleMute() {
        model.toggleMuteByHand()
    }

    var body: some View {
        VirlChipView(isPlain: true) {
            HStack(spacing: 8) {
                Image(systemName: audio.muted ? "mic.slash.fill" : image())
                    .foregroundStyle(audio.muted ? VirlTheme.bad : VirlTheme.accent)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 5) {
                    VirlSourceTextView(title: "Mic", value: name())
                    if !state.powerSaving {
                        VirlMeterView(getLevel: {
                            model.audio.muted ? -.infinity : model.media.getAudioLevel()
                        })
                        .frame(maxWidth: 110)
                        .frame(height: 3)
                    }
                }
            }
        }
        .overlay {
            if audio.muted {
                RoundedRectangle(cornerRadius: VirlTheme.corner)
                    .strokeBorder(VirlTheme.bad, lineWidth: 1.5)
            }
        }
        .onTapGesture(count: 2) {
            toggleMute()
        }
        .onTapGesture {
            model.toggleShowingPanel(type: .mic, panel: .mic)
        }
        .onLongPressGesture(minimumDuration: 0.4) {
            toggleMute()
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
        VirlChipView(isPlain: true) {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .foregroundStyle(VirlTheme.accent)
                    .frame(width: 18)
                VirlSourceTextView(title: "Camera", value: name())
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

struct VirlSourceBarView: View {
    let model: Model

    var body: some View {
        HStack(spacing: 8) {
            VirlMicView(model: model, mic: model.mic, audio: model.audio, state: model.virlState,
                        voice: model.voice)
            VirlCameraView(model: model, status: model.statusTopLeft)
        }
    }
}

private struct VirlButtonsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    let quickButtons: QuickButtons
    @State private var isShowingAll = false

    private func buttons() -> [SettingsQuickButton] {
        virl.buttons.compactMap { type in
            model.isQuickButtonAllowed(type: type) ? model.getQuickButton(type: type) : nil
        }
    }

    private func calmCount() -> Int {
        max(2 * virl.columns - 1, 5)
    }

    private func hasMore() -> Bool {
        buttons().count > calmCount()
    }

    private func shownButtons() -> [SettingsQuickButton] {
        isShowingAll ? buttons() : Array(buttons().prefix(calmCount()))
    }

    private func lastButton(title: LocalizedStringKey,
                            image: String,
                            action: @escaping () -> Void) -> some View
    {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: image)
                    .font(.system(size: virl.buttonSize.height() * 0.36))
                    .frame(height: virl.buttonSize.height() * 0.44)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(VirlTheme.soft)
            .frame(maxWidth: .infinity)
            .frame(height: virl.buttonSize.height())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func columns() -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: virl.columns)
    }

    var body: some View {
        ScrollView(.vertical) {
            LazyVGrid(columns: columns(), spacing: 8) {
                ForEach(shownButtons()) { button in
                    QuickButtonsInnerView(model: model,
                                          quickButtons: quickButtons,
                                          button: button,
                                          size: virl.buttonSize.height())
                }
                if isShowingAll || !hasMore() {
                    lastButton(title: "Edit", image: "slider.horizontal.3") {
                        model.toggleShowingPanel(type: nil, panel: .virlButtons)
                    }
                }
                if hasMore() {
                    lastButton(title: isShowingAll ? "Less" : "More",
                               image: isShowingAll ? "chevron.up" : "ellipsis")
                    {
                        withAnimation(.virlOpen) {
                            isShowingAll.toggle()
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

struct VirlDockView: View {
    let model: Model

    var body: some View {
        VirlButtonsView(model: model, virl: model.database.virl, quickButtons: model.quickButtons)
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
