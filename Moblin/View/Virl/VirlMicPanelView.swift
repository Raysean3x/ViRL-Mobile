import SwiftUI

private struct MicTileView: View {
    let model: Model
    @ObservedObject var mic: SettingsMicsMic
    @ObservedObject var modelMic: Mic

    private func title() -> String {
        mic.isBuiltin() ? String(localized: "iPhone, \(mic.name)") : mic.name
    }

    private func status() -> String? {
        if mic == modelMic.heard {
            String(localized: "In use")
        } else if mic == modelMic.current {
            String(localized: "Connecting")
        } else {
            nil
        }
    }

    var body: some View {
        VirlTileButton(title: title(),
                       image: mic.virlImage(),
                       status: status(),
                       isOn: mic == modelMic.heard)
        {
            model.manualSelectMicById(id: mic.id)
        }
    }
}

private struct LoudPlaceView: View {
    @ObservedObject var virl: SettingsVirl
    @State private var amount: Float = 0

    private func status() -> LocalizedStringKey {
        if !virl.loudPlaceHelper {
            "Off"
        } else if amount > 0.3 {
            "Cleaning up your sound now"
        } else {
            "On. It's quiet enough here."
        }
    }

    var body: some View {
        VirlCardView {
            Toggle(isOn: $virl.loudPlaceHelper) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Loud place helper")
                        .font(.system(size: 14))
                    Text(status())
                        .font(.system(size: 12))
                        .foregroundStyle(amount > 0.3 ? VirlTheme.good : VirlTheme.soft)
                }
            }
            .foregroundStyle(.white)
            .onChange(of: virl.loudPlaceHelper) { on in
                loudPlaceHelper.setEnabled(on: on)
                amount = 0
            }
        }
        .task {
            while !Task.isCancelled {
                amount = loudPlaceHelper.amount()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        Text("""
        Turns down traffic, wind, hum and crowds when it gets loud, and leaves your mic alone when it's \
        quiet. It can't take out music or one person talking next to you.
        """)
        .font(.system(size: 12))
        .foregroundStyle(VirlTheme.soft)
    }
}

private struct EvenVoiceView: View {
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        VirlCardView {
            Toggle(isOn: $virl.evenVoice) {
                Text("Even voice volume")
                    .font(.system(size: 14))
            }
            .foregroundStyle(.white)
            .onChange(of: virl.evenVoice) { on in
                evenVoice.setEnabled(on: on)
            }
        }
        Text("""
        Brings you up when you talk quietly and eases you down when you yell. Turn it off if you \
        stream music.
        """)
        .font(.system(size: 12))
        .foregroundStyle(VirlTheme.soft)
    }
}

struct VirlMicPanelView: View {
    let model: Model
    @ObservedObject var mics: SettingsMics
    @ObservedObject var modelMic: Mic

    private func connectedMics() -> [SettingsMicsMic] {
        mics.mics.filter(\.connected)
    }

    var body: some View {
        if model.database.debug.audioMixer {
            QuickButtonMicView(model: model, mics: mics, modelMic: modelMic)
        } else {
            VirlPanelView(title: "Mic") {
                HStack(spacing: 8) {
                    Image(systemName: modelMic.heard.virlImage())
                        .foregroundStyle(VirlTheme.accent)
                    Text("Viewers hear \(modelMic.statusText(isMixing: false))")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                VirlTileGrid(columns: 2) {
                    ForEach(connectedMics()) { mic in
                        MicTileView(model: model, mic: mic, modelMic: modelMic)
                    }
                    if let otherHeadset = modelMic.otherHeadset {
                        VirlTileButton(title: otherHeadset,
                                       image: "airpods",
                                       status: String(localized: "Listening only"))
                        {
                            model.useOtherHeadset()
                        }
                    }
                }
                Text("""
                AirPods and other mics are used as soon as they connect. The iPhone's own mic sounds \
                fuller. Pick it to keep listening on your AirPods without their mic.
                """)
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
                EvenVoiceView(virl: model.database.virl)
                LoudPlaceView(virl: model.database.virl)
                NavigationLink {
                    QuickButtonMicView(model: model, mics: mics, modelMic: modelMic)
                        .virlPanel()
                } label: {
                    VirlTileLabel(title: String(localized: "Order and automatic switching"),
                                  image: "arrow.up.arrow.down")
                }
                .buttonStyle(.plain)
            }
        }
    }
}
