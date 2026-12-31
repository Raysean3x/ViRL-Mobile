import SwiftUI

private struct SecondCameraView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl

    private func corner(title: String, image: String, corner: SettingsAlignment) -> some View {
        VirlTileButton(title: title, image: image, isOn: virl.pipCorner == corner, height: 54) {
            virl.pipCorner = corner
            model.pipLayoutChanged()
        }
    }

    var body: some View {
        VirlSectionView(title: "Two cameras at once") {
            VirlTileButton(title: String(localized: "Front and back together"),
                           image: "pip",
                           status: virl.pipEnabled ? String(localized: "On") : String(localized: "Off"),
                           isOn: virl.pipEnabled)
            {
                withAnimation(.virlOpen) {
                    model.setPipCamera(on: !virl.pipEnabled)
                }
            }
            if virl.pipEnabled {
                VirlTileGrid(columns: 4) {
                    corner(title: String(localized: "Top left"), image: "arrow.up.left", corner: .topLeft)
                    corner(title: String(localized: "Top right"), image: "arrow.up.right", corner: .topRight)
                    corner(
                        title: String(localized: "Low left"),
                        image: "arrow.down.left",
                        corner: .bottomLeft
                    )
                    corner(title: String(localized: "Low right"),
                           image: "arrow.down.right",
                           corner: .bottomRight)
                }
                HStack {
                    Text("Size")
                        .font(.system(size: 13))
                        .foregroundStyle(VirlTheme.soft)
                    Slider(value: $virl.pipSize, in: 15 ... 50, step: 1, onEditingChanged: { editing in
                        if !editing {
                            model.pipLayoutChanged()
                        }
                    })
                }
            }
        }
    }
}

private struct NightModeView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var night: VirlNightState

    var body: some View {
        VirlSectionView(title: "In the dark") {
            VirlCardView {
                Toggle(isOn: $virl.nightMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Night mode")
                            .font(.system(size: 14))
                        Text(night.on ? "On now" : "Turns on by itself when it's dark")
                            .font(.system(size: 12))
                            .foregroundStyle(night.on ? VirlTheme.good : VirlTheme.soft)
                    }
                }
                .foregroundStyle(.white)
                .onChange(of: virl.nightMode) { on in
                    if !on {
                        model.stopNightMode()
                    }
                }
            }
            Text("Less grain, and street lights keep their shape. Fast movement can look a little softer.")
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
        }
    }
}

private struct SteadyColorsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        VirlSectionView(title: "Changing light") {
            VirlCardView {
                VStack(spacing: 10) {
                    Toggle("Steady colors", isOn: Binding(get: {
                        virl.steadyColors
                    }, set: { on in
                        model.setSteadyColors(on: on)
                    }))
                    Toggle("Steady brightness", isOn: Binding(get: {
                        virl.steadyBrightness
                    }, set: { on in
                        model.setSteadyBrightness(on: on)
                    }))
                }
                .font(.system(size: 14))
                .foregroundStyle(.white)
            }
            Text("""
            Steady colors blends color changes in slowly when you walk between different lights. Steady \
            brightness keeps your face from getting dark when something bright goes by. For the phone's own \
            cameras. Each uses a little more battery.
            """)
            .font(.system(size: 12))
            .foregroundStyle(VirlTheme.soft)
        }
    }
}

struct VirlCameraPanelView: View {
    let model: Model
    @ObservedObject var videoSources: VideoSources
    @ObservedObject var status: StatusTopLeft
    @State private var currentCameraId = ""

    private func updateCurrentCamera() {
        currentCameraId = model.getCameraId(scene: model.getSelectedScene())
    }

    private func select(camera: Camera) {
        model.selectVirlCamera(cameraId: camera.id)
        updateCurrentCamera()
    }

    @ViewBuilder
    private func section(title: LocalizedStringKey, image: String, cameras: [Camera]) -> some View {
        if !cameras.isEmpty {
            VirlSectionView(title: title) {
                VirlTileGrid(columns: 3) {
                    ForEach(cameras, id: \.id) { camera in
                        VirlTileButton(title: camera.name, image: image, isOn: camera.id == currentCameraId) {
                            select(camera: camera)
                        }
                    }
                }
            }
        }
    }

    var body: some View {
        VirlPanelView(title: "Camera") {
            section(title: "Back", image: "camera.fill", cameras: videoSources.back)
            section(title: "Front", image: "person.crop.square", cameras: videoSources.front)
            section(title: "USB", image: "cable.connector", cameras: videoSources.external)
            section(title: "External camera", image: "video.fill", cameras: videoSources.rtmp)
            SecondCameraView(model: model, virl: model.database.virl)
            NightModeView(model: model, virl: model.database.virl, night: model.virlNight)
            SteadyColorsView(model: model, virl: model.database.virl)
            VirlSectionView(title: "Other cameras") {
                VirlTileGrid(columns: 2) {
                    NavigationLink {
                        VirlPeopleView(model: model, toolkit: model.toolkit)
                            .virlPanel()
                    } label: {
                        VirlTileLabel(title: String(localized: "Someone else's"), image: "person.2.fill")
                    }
                    .buttonStyle(.plain)
                    VirlTileButton(title: String(localized: "Set up external"), image: "cable.connector") {
                        model.toolkit.presentingExternalCamera = true
                    }
                }
            }
        }
        .onAppear {
            updateCurrentCamera()
        }
        .onChange(of: status.statusCameraText) { _ in
            updateCurrentCamera()
        }
    }
}
