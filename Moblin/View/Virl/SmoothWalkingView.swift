import SwiftUI

private let strengths = videoStabilizationModes.filter { $0 != .off }

struct SmoothWalkingView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var state: SmoothWalkingState
    @State var mode: SettingsVideoStabilizationMode

    private func note() -> LocalizedStringKey {
        if state.gimbalConnected {
            "Resting now, because your gimbal is keeping the picture steady."
        } else {
            """
            Takes out the bounce when you walk. The picture is cropped a little. Stronger choices crop \
            more and add a little delay. It rests while ViRL Mobile is connected to your gimbal.
            """
        }
    }

    var body: some View {
        Section {
            Toggle("Smooth walking", isOn: Binding(get: {
                virl.smoothWalking
            }, set: { on in
                withAnimation(.virlOpen) {
                    model.setSmoothWalking(on: on)
                }
            }))
            if virl.smoothWalking {
                Picker("Strength", selection: $mode) {
                    ForEach(strengths, id: \.self) {
                        Text($0.toString())
                            .tag($0)
                    }
                }
                .onChange(of: mode) {
                    model.setSmoothWalkingStrength(mode: $0)
                }
            }
        } footer: {
            Text(note())
        }
    }
}
