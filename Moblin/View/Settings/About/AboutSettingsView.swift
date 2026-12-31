import SwiftUI

private let virlMobileDocsUrl = "https://github.com/Raysean3x/ViRL-Mobile/blob/main/docs"

private struct MacUpdateView: View {
    let model: Model
    @ObservedObject var macUpdate: MacUpdate

    var body: some View {
        Section {
            if let release = macUpdate.release {
                TextItemLocalizedView(name: "Available version", value: release.version)
                TextButtonView("Install") {
                    model.installMacUpdate()
                }
                .disabled(macUpdate.state != .idle)
                ExternalUrlButtonView(url: release.pageUrl.absoluteString) {
                    Text("Release notes")
                }
            }
            TextButtonView("Check for updates") {
                model.checkForMacUpdate(manual: true)
            }
            .disabled(macUpdate.state != .idle)
        } footer: {
            if macUpdate.state == .downloading {
                Text("Downloading the update. The installer opens when it is ready.")
            }
        }
    }
}

struct AboutSettingsView: View {
    let model: Model

    var body: some View {
        Form {
            Section {
                VirlLogoNameView()
                    .listRowBackground(Color.clear)
            }
            Section {
                Text("""
                Connect: in ViRL Toolkit on your PC, press Add a device and pick ViRL Mobile, then \
                scan the code here in Settings, ViRL Toolkit.
                """)
                Text("""
                Change your buttons: hold any button on the main screen, or tap Edit after the last one.
                """)
                Text("Change the camera or mic: tap its name on the main screen.")
                Text("Mute: hold the video, or hold the mic button. Do it again to unmute.")
            } header: {
                Text("Quick help")
            }
            Section {
                TextItemLocalizedView(name: "Version", value: appVersionAndBuild())
                NavigationLink {
                    AboutAttributionsSettingsView()
                } label: {
                    Text("Attributions")
                }
            }
            Section {
                ExternalUrlButtonView(url: "\(virlMobileDocsUrl)/privacy-policy.md") {
                    Text("Privacy policy")
                }
                ExternalUrlButtonView(url: "\(virlMobileDocsUrl)/support.md") {
                    Text("Help and support")
                }
            }
            if isMac() {
                MacUpdateView(model: model, macUpdate: model.macUpdate)
            }
            Section {
                NavigationLink {
                    MoblinLicenseView()
                } label: {
                    Text("Open source license")
                }
            } footer: {
                Text("ViRL Mobile is based on Moblin by Erik Moqvist, used under the MIT License.")
            }
        }
        .navigationTitle("Help and about")
    }
}

private struct MoblinLicenseView: View {
    var body: some View {
        ScrollView {
            Text(verbatim: """
            MIT License

            Copyright (c) 2023 Erik Moqvist

            Permission is hereby granted, free of charge, to any person obtaining a copy
            of this software and associated documentation files (the "Software"), to deal
            in the Software without restriction, including without limitation the rights
            to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
            copies of the Software, and to permit persons to whom the Software is
            furnished to do so, subject to the following conditions:

            The above copyright notice and this permission notice shall be included in all
            copies or substantial portions of the Software.

            THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
            IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
            FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
            AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
            LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
            OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
            SOFTWARE.
            """)
            .font(.footnote)
            .padding()
        }
        .navigationTitle("License")
    }
}
