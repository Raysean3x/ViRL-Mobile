import SwiftUI

private struct ExternalDisplayContentView: View {
    let model: Model
    @ObservedObject var database: Database

    var body: some View {
        Picker("External monitor content", selection: $database.externalDisplayContent) {
            ForEach(SettingsExternalDisplayContent.allCases, id: \.self) {
                Text($0.toString())
            }
        }
        .onChange(of: database.externalDisplayContent) { _ in
            model.setExternalDisplayContent()
        }
    }
}

struct DisplaySettingsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    LocalOverlaysStatusSettingsView(database: database, show: database.show)
                } label: {
                    Text("Status")
                }
                NavigationLink {
                    LocalOverlaysZoomAndSceneControlsSettingsView(database: database, show: database.show)
                } label: {
                    Text("Zoom and scene controls")
                }
            } header: {
                Text("Local overlays")
            } footer: {
                Text("Local overlays do not appear on stream.")
            }
            Section {
                ExternalDisplayContentView(model: model, database: database)
                NavigationLink {
                    LocalOverlaysNetworkInterfaceNamesSettingsView(model: model, database: database)
                } label: {
                    Text("Connection names")
                }
                Toggle("Low bitrate warning", isOn: $database.lowBitrateWarning)
                Toggle("Recording confirmations", isOn: $database.startStopRecordingConfirmations)
            } header: {
                Text("General")
            }
            Section {
                Toggle("Vibrate", isOn: $database.vibrate)
                    .onChange(of: database.vibrate) { _ in
                        model.setAllowHapticsAndSystemSoundsDuringRecording()
                    }
            } footer: {
                VirlHelpView {
                    VStack(alignment: .leading) {
                        Text("Enable to vibrate the device when the following toasts appear:")
                        Text("")
                        Text("• \(fffffMessage)")
                        Text("• \(failedToConnectMessage("Main"))")
                        Text("• \(formatWarning(weakSignalMessage))")
                        Text("• \(formatWarning(lowBatteryMessage))")
                        Text("• \(formatWarning(flameRedMessage))")
                        Text("")
                        Text("Make sure silent mode is off for vibrations to work.")
                    }
                }
            }
        }
        .navigationTitle("On the video, and warnings")
    }
}
