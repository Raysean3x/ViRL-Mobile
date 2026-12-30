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
