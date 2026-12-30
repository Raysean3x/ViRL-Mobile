import SwiftUI

private struct MicTileView: View {
    let model: Model
    @ObservedObject var mic: SettingsMicsMic
    @ObservedObject var modelMic: Mic

    private func image() -> String {
        mic.isBuiltin() ? "iphone" : "mic.fill"
    }

    var body: some View {
        VirlTileButton(title: mic.name,
                       image: image(),
                       status: mic == modelMic.current ? String(localized: "In use") : nil,
                       isOn: mic == modelMic.current)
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
                VirlTileGrid(columns: 2) {
                    ForEach(connectedMics()) { mic in
                        MicTileView(model: model, mic: mic, modelMic: modelMic)
                    }
                }
                Text("If a mic is unplugged, the iPhone's own mic takes over.")
                    .font(.system(size: 12))
                    .foregroundStyle(VirlTheme.soft)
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
