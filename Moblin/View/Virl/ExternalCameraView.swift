import SwiftUI

struct ExternalCameraView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var rtmpServer: SettingsRtmpServer
    @ObservedObject var status: StatusOther
    @ObservedObject var videoSources: VideoSources
    @Binding var presenting: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("""
                    Use a camera like a Sony A7S III instead of the phone's camera. iPhones don't take \
                    video from a capture card or USB camera, so the picture comes in over the network.
                    """)
                }
                Section {
                    Toggle("Receive an external camera", isOn: Binding(get: {
                        rtmpServer.enabled
                    }, set: {
                        model.setExternalCamera(on: $0)
                    }))
                    .disabled(model.isLive)
                    Toggle("Switch to it by itself", isOn: $virl.externalCameraAutoSwitch)
                } footer: {
                    Text("When it drops, your phone's camera takes over so the stream keeps going.")
                }
                if rtmpServer.enabled, let stream = model.externalCameraStream() {
                    UrlsIpv4View(status: status) { address in
                        rtmpServerStreamUrl(address: address,
                                            port: rtmpServer.port,
                                            streamKey: stream.streamKey)
                    }
                    Section {
                        Text("1. Connect the camera's HDMI to a small HDMI encoder that can send RTMP.")
                        Text("""
                        2. Put the encoder on this phone's hotspot or on the same Wi-Fi. A USB-C Ethernet \
                        adapter works too.
                        """)
                        Text("3. Type the address above that fits into the encoder as its RTMP address.")
                        Text("4. Start the encoder. The camera shows up here by itself.")
                    } header: {
                        Text("How to connect it")
                    }
                }
                if !videoSources.external.isEmpty {
                    Section {
                        ForEach(videoSources.external, id: \.id) { camera in
                            Button(camera.name) {
                                model.selectVirlCamera(cameraId: camera.id)
                                presenting = false
                            }
                        }
                    } header: {
                        Text("USB cameras")
                    }
                }
            }
            .navigationTitle("External camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                CloseToolbar(presenting: $presenting)
            }
        }
    }
}
