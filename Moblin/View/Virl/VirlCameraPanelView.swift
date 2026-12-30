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
                model.setPipCamera(on: !virl.pipEnabled)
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
