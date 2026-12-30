import SwiftUI

struct LocalOverlaysZoomAndSceneControlsSettingsView: View {
    @ObservedObject var database: Database
    @ObservedObject var show: SettingsShow

    var body: some View {
        Form {
            Section {
                Toggle("Big buttons", isOn: $database.bigButtons)
            } header: {
                Text("General")
            } footer: {
                Text("Tap the zoom or scene on the video to see the other choices.")
            }
            Section {
                Toggle("Buttons", isOn: $show.zoomPresets)
                Toggle("Slider", isOn: $show.zoomSlider)
            } header: {
                Text("Zoom")
            }
        }
        .navigationTitle("Zoom and scene controls")
    }
}
