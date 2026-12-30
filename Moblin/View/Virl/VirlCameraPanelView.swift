import SwiftUI

private struct CameraRowView: View {
    let name: String
    let selected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button {
            onSelect()
        } label: {
            HStack {
                Text(name)
                    .foregroundStyle(Color.primary)
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(VirlTheme.accent)
                }
            }
            .contentShape(Rectangle())
        }
    }
}

private struct SecondCameraView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        Section {
            Toggle("Show the other camera too", isOn: Binding(get: {
                virl.pipEnabled
            }, set: { on in
                model.setPipCamera(on: on)
            }))
            if virl.pipEnabled {
                Picker("Corner", selection: $virl.pipCorner) {
                    Text("Top left").tag(SettingsAlignment.topLeft)
                    Text("Top right").tag(SettingsAlignment.topRight)
                    Text("Bottom left").tag(SettingsAlignment.bottomLeft)
                    Text("Bottom right").tag(SettingsAlignment.bottomRight)
                }
                .onChange(of: virl.pipCorner) { _ in
                    model.pipLayoutChanged()
                }
                HStack {
                    Text("Size")
                    Slider(value: $virl.pipSize, in: 15 ... 50, step: 1, onEditingChanged: { editing in
                        if !editing {
                            model.pipLayoutChanged()
                        }
                    })
                }
            }
        } header: {
            Text("Picture in picture")
        } footer: {
            Text("""
            Puts the front camera in a corner of the back camera, or the other way around. \
            Your viewers see both. Two cameras use more battery.
            """)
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
    private func section(title: LocalizedStringKey, cameras: [Camera]) -> some View {
        if !cameras.isEmpty {
            Section {
                ForEach(cameras, id: \.id) { camera in
                    CameraRowView(name: camera.name, selected: camera.id == currentCameraId) {
                        select(camera: camera)
                    }
                }
            } header: {
                Text(title)
            }
        }
    }

    var body: some View {
        Form {
            section(title: "Back", cameras: videoSources.back)
            section(title: "Front", cameras: videoSources.front)
            section(title: "USB", cameras: videoSources.external)
            section(title: "External camera", cameras: videoSources.rtmp)
            SecondCameraView(model: model, virl: model.database.virl)
            Section {
                NavigationLink {
                    VirlPeopleView(model: model, toolkit: model.toolkit)
                } label: {
                    Label("Someone else's camera", systemImage: "person.2.fill")
                }
            }
            Section {
                Button {
                    model.toolkit.presentingExternalCamera = true
                } label: {
                    Label("Set up an external camera", systemImage: "cable.connector")
                }
            }
        }
        .onAppear {
            updateCurrentCamera()
        }
        .onChange(of: status.statusCameraText) { _ in
            updateCurrentCamera()
        }
        .navigationTitle("Camera")
    }
}
