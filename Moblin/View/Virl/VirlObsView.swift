import SwiftUI

private struct ObsControlsView: View {
    let model: Model
    let control: ToolkitControl
    @State private var presentingStream = false
    @State private var playing = false

    private var isAway: Bool {
        model.toolkit.state == .away
    }

    private func isOnScene(_ scene: String) -> Bool {
        scene == control.scene
    }

    private func preview() -> some View {
        Button {
            playing.toggle()
        } label: {
            VirlRemotePictureView(model: model,
                                  path: isAway ? "/program?w=320" : "/program?w=480",
                                  image: "tv",
                                  playing: playing,
                                  seconds: isAway ? 3 : 1)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    if !playing {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(.black.opacity(0.45)))
                            .padding(8)
                    }
                }
                .frame(maxWidth: 420)
                .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "Pause preview" : "Play preview")
    }

    var body: some View {
        preview()
        VirlTileGrid(columns: 2) {
            VirlTileButton(title: control.streaming ? String(localized: "End stream")
                : String(localized: "Start stream"),
                image: control.streaming ? "stop.fill" : "dot.radiowaves.left.and.right",
                status: control
                    .streaming ? String(localized: "Viewers see you") : String(localized: "Offline"),
                fill: control.streaming ? VirlTheme.live : nil)
            {
                presentingStream = true
            }
            .confirmationDialog(control.streaming ? "End your stream for viewers?"
                : "Go live to your viewers from OBS?",
                isPresented: $presentingStream,
                titleVisibility: .visible)
            {
                if control.streaming, model.stream.twitchLoggedIn {
                    Button("Raid a friend first") {
                        model.showRaidPage()
                    }
                }
                Button(control.streaming ? "End stream" : "Start stream",
                       role: control.streaming ? .destructive : nil)
                {
                    model.sendToolkitOrder(["do": "stream", "on": control.streaming ? "no" : "yes"])
                }
            }
            VirlTileButton(title: String(localized: "Record"),
                           image: "record.circle",
                           status: control
                               .recording ? String(localized: "Recording") : String(localized: "Off"),
                           fill: control.recording ? VirlTheme.stop : nil)
            {
                model.sendToolkitOrder(["do": "record", "on": control.recording ? "no" : "yes"])
            }
        }
        if let scenes = control.scenes, !scenes.isEmpty {
            VirlSectionView(title: "Scenes") {
                VirlTileGrid(columns: 2) {
                    ForEach(scenes, id: \.self) { scene in
                        VirlTileButton(title: scene,
                                       image: isOnScene(scene) ? "checkmark.rectangle.fill" : "rectangle",
                                       isOn: isOnScene(scene),
                                       height: 54)
                        {
                            model.sendToolkitOrder(["do": "scene", "scene": scene])
                        }
                    }
                }
            }
        }
        if let audio = control.audio, !audio.isEmpty {
            VirlSectionView(title: "Sound") {
                VirlTileGrid(columns: 2) {
                    ForEach(audio) { input in
                        VirlTileButton(title: input.name,
                                       image: input.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                       status: input.muted ? String(localized: "Muted")
                                           : String(localized: "On"),
                                       isOn: !input.muted)
                        {
                            model.sendToolkitOrder([
                                "do": "mute",
                                "name": input.name,
                                "on": input.muted ? "no" : "yes",
                            ])
                        }
                    }
                }
            }
        }
    }
}

struct VirlObsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var toolkit: ToolkitProvider

    var body: some View {
        VirlPanelView(title: "OBS") {
            if let control = toolkit.control {
                if control.isObsConnected() {
                    ObsControlsView(model: model, control: control)
                } else {
                    VirlCardView {
                        Text("OBS isn't open on your PC, or isn't connected to ViRL Desktop yet.")
                            .font(.system(size: 13))
                            .foregroundStyle(VirlTheme.soft)
                    }
                }
            } else if virl.isPaired(), toolkit.state != .offline {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(30)
            } else {
                VirlNotConnectedView(model: model, virl: virl)
            }
        }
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
