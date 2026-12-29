import SwiftUI

struct VirlScreenSettingsView: View {
    let model: Model
    @ObservedObject var database: Database
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    VirlButtonsEditView(model: model, virl: virl)
                } label: {
                    Text("Buttons")
                }
                NavigationLink {
                    StreamButtonsSettingsView(database: database)
                } label: {
                    Text("Go Live button color")
                }
            }
            if !isMac() {
                Section {
                    Toggle("Turn with the phone", isOn: $database.autoRotateToPortrait)
                        .onChange(of: database.autoRotateToPortrait) { _ in
                            model.updateAutoRotateToPortrait()
                        }
                    Toggle("Always upright", isOn: Binding(get: {
                        database.portrait
                    }, set: { _ in
                        model.setDisplayPortrait(portrait: !database.portrait)
                    }))
                } footer: {
                    Text("Only turns the app. Your stream keeps its own shape.")
                }
            }
            Section {
                Toggle("Opening animation", isOn: $virl.openingAnimation)
            }
            Section {
                NavigationLink {
                    DisplaySettingsView(database: database)
                } label: {
                    Text("What shows on the video, and warnings")
                }
            }
        }
        .navigationTitle("Main screen")
    }
}
