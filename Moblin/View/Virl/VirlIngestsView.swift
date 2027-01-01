import SwiftUI

private struct RemotePictureTask: Equatable {
    let active: Bool
    let playing: Bool
}

struct VirlRemotePictureView: View {
    let model: Model
    let path: String
    let image: String
    var active = true
    var playing = false
    var seconds = 3.0
    @State private var picture: UIImage?

    private func update() async {
        guard active else {
            picture = nil
            return
        }
        while !Task.isCancelled {
            if !playing, picture != nil {
                return
            }
            if model.isAppActive, let picture = await model.toolkitPicture(path: path) {
                self.picture = picture
            }
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
    }

    var body: some View {
        ZStack {
            VirlTheme.tile
            if active, let picture {
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: image)
                    .font(.system(size: 20))
                    .foregroundStyle(VirlTheme.soft)
            }
        }
        .task(id: RemotePictureTask(active: active, playing: playing)) {
            await update()
        }
    }
}

private struct IngestTileView: View {
    let model: Model
    let device: ToolkitDevice
    let isThisPhone: Bool
    let selecting: Bool
    @Binding var playingId: String?

    private func thumbnailPath() -> String {
        let id = device.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return "/people/thumb?id=\(id)"
    }

    private func image() -> String {
        if device.guest == true {
            "person.fill"
        } else if device.kind == "pc" {
            "desktopcomputer"
        } else if device.kind == "gopro" {
            "camera.fill"
        } else {
            "iphone"
        }
    }

    private func status() -> String {
        if selecting {
            String(localized: "Switching…")
        } else if device.active, device.live {
            String(localized: "On your stream")
        } else if device.active {
            String(localized: "Selected, not connected")
        } else if device.live, let mbps = device.mbps {
            String(localized: "Ready, \(String(format: "%.1f", mbps)) Mbps")
        } else if device.live {
            String(localized: "Ready")
        } else {
            String(localized: "Not connected")
        }
    }

    private func border() -> Color {
        if device.active {
            device.live ? VirlTheme.good : .yellow
        } else {
            .clear
        }
    }

    private func isPlaying() -> Bool {
        playingId == device.id
    }

    var body: some View {
        tile()
            .overlay(alignment: .topTrailing) {
                if device.live {
                    playButton()
                }
            }
    }

    private func playButton() -> some View {
        Button {
            playingId = isPlaying() ? nil : device.id
        } label: {
            Image(systemName: isPlaying() ? "pause.fill" : "play.fill")
                .font(.system(size: 9))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(.black.opacity(0.4)))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(4)
        .accessibilityLabel(isPlaying() ? "Pause preview" : "Play preview")
    }

    private func tile() -> some View {
        Button {
            model.selectToolkitDevice(device: device)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                VirlRemotePictureView(model: model,
                                      path: thumbnailPath(),
                                      image: image(),
                                      active: device.live,
                                      playing: isPlaying(),
                                      seconds: 2)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                HStack(spacing: 6) {
                    Circle()
                        .fill(device.live ? VirlTheme.good : VirlTheme.bad)
                        .frame(width: 8, height: 8)
                    Text(isThisPhone ? String(localized: "\(device.name) (this phone)") : device.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Text(status())
                    .font(.system(size: 13))
                    .foregroundStyle(VirlTheme.soft)
                    .lineLimit(1)
            }
            .padding(8)
            .background(VirlTheme.tile.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .overlay {
                RoundedRectangle(cornerRadius: VirlTheme.corner)
                    .strokeBorder(border(), lineWidth: 2)
            }
            .opacity(device.live || device.active ? 1 : 0.6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(device.name), \(status())")
    }
}

struct VirlNotConnectedView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        VirlCardView {
            Text(virl.isPaired()
                ? "Can't reach your PC. Is ViRL Toolkit open?"
                : "Connect this phone to ViRL Toolkit first.")
                .font(.system(size: 13))
                .foregroundStyle(VirlTheme.soft)
        }
        if !virl.isPaired() {
            VirlTileButton(title: String(localized: "Connect"), image: "qrcode.viewfinder", isOn: true) {
                model.selectVirlTab(tab: .toolkit)
            }
        }
    }
}

struct VirlIngestsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var toolkit: ToolkitProvider
    @State private var playingId: String?

    var body: some View {
        VirlPanelView(title: "Ingests") {
            if !virl.isPaired() || (!toolkit.reachable && toolkit.devices.isEmpty) {
                VirlNotConnectedView(model: model, virl: virl)
            } else {
                Text("Tap a device to put it on your stream.")
                    .font(.system(size: 12))
                    .foregroundStyle(VirlTheme.soft)
                VirlTileGrid(columns: 2) {
                    ForEach(toolkit.devices) { device in
                        IngestTileView(model: model,
                                       device: device,
                                       isThisPhone: device.name == virl.deviceName,
                                       selecting: toolkit.selecting == device.id,
                                       playingId: $playingId)
                    }
                }
                .opacity(toolkit.reachable ? 1 : 0.5)
                NavigationLink {
                    VirlPeopleView(model: model, toolkit: toolkit)
                        .virlPanel()
                } label: {
                    VirlTileLabel(title: String(localized: "Shared screen"), image: "rectangle.split.2x1")
                }
                .buttonStyle(.plain)
            }
        }
        .task(id: virl.pcName) {
            guard virl.isPaired() else {
                return
            }
            model.refreshToolkit(force: true)
            while !Task.isCancelled {
                await model.updateToolkitDevices()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }
}
