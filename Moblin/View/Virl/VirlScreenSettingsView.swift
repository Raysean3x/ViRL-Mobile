import SwiftUI

private struct SupportSoundsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        Section {
            Toggle("Quiet sounds for support", isOn: $virl.supportSounds.animation(.virlOpen))
            if virl.supportSounds {
                HStack {
                    Image(systemName: "speaker.fill")
                    Slider(value: $virl.supportSoundVolume, in: 0.1 ... 1)
                    Image(systemName: "speaker.wave.3.fill")
                }
                HStack {
                    ForEach(SettingsVirlActivity.allCases.filter { $0.notes() != nil },
                            id: \.self)
                    { activity in
                        Button {
                            model.startSupportSound(activity: activity)
                        } label: {
                            Image(systemName: activity.image())
                                .foregroundStyle(activity.color())
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(activity.toString())
                    }
                }
            }
        } footer: {
            VirlHelpView {
                Text("""
                A soft sound for subs, gifts, bits and raids. Only plays when AirPods or other Bluetooth \
                headphones are connected, so your stream doesn't hear it. Tap an icon to listen.
                """)
            }
        }
    }
}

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
            }
            if !isMac() {
                Section {
                    Toggle("Always upright", isOn: Binding(get: {
                        database.portrait
                    }, set: { _ in
                        model.setDisplayPortrait(portrait: !database.portrait)
                    }))
                } footer: {
                    VirlHelpView {
                        Text("""
                        The app stays sideways and flips so the volume buttons can be on the top or the \
                        bottom. Vertical streams are always upright. If you turn this on with a wide \
                        stream, viewers see a closer picture while you hold the phone upright.
                        """)
                    }
                }
            }
            Section {
                Toggle("Pop out new activity in full screen", isOn: $virl.activityPopups)
            } footer: {
                VirlHelpView {
                    Text(
                        "Shows each new follow, sub, gift or raid for a few seconds while the list is closed."
                    )
                }
            }
            Section {
                Toggle("Glow for support", isOn: $virl.edgeGlow)
                if virl.edgeGlow {
                    Button("Show me") {
                        model.showGlow(kind: .gift, amount: 20)
                    }
                }
            } footer: {
                VirlHelpView {
                    Text("""
                    The edge of your screen glows for subs, gifts, bits and raids. Only you see it. \
                    It isn't on your stream.
                    """)
                }
            }
            SupportSoundsView(model: model, virl: virl)
            Section {
                Toggle("Small window when I leave the app", isOn: $virl.miniWindow)
                    .onChange(of: virl.miniWindow) { _ in
                        model.updatePictureInPicture()
                    }
            } footer: {
                VirlHelpView {
                    Text("""
                    Shows your video in a small window while you use other apps. \
                    When you're live, the stream always keeps running.
                    """)
                }
            }
            Section {
                Toggle("Power saving at 20% battery", isOn: $virl.powerSavingAuto)
            } footer: {
                VirlHelpView {
                    Text("""
                    Power saving pauses the video on your screen and dims it. Your stream keeps running. \
                    You can also turn it on with its button.
                    """)
                }
            }
            Section {
                Toggle("Cool down when hot", isOn: $virl.heatProtection)
            } footer: {
                VirlHelpView {
                    Text("""
                    When the phone gets hot, the screen dims and pauses by itself until it cools down. Your \
                    stream keeps running.
                    """)
                }
            }
            Section {
                Toggle("Blur my video during calls", isOn: $virl.blurOnCalls)
            } footer: {
                Text("For phone and FaceTime calls. Your video clears up when you hang up.")
            }
            Section {
                Toggle("Show battery time left", isOn: $virl.batteryTime)
                    .onChange(of: virl.batteryTime) { _ in
                        model.updateBatteryTimeLeft()
                    }
            } footer: {
                Text("Takes 10 to 20 minutes of use before it can show a time.")
            }
            Section {
                Toggle("Opening animation", isOn: $virl.openingAnimation)
                TextButtonView("Change this phone's name") {
                    model.changePhoneName()
                }
                TextButtonView("Show the welcome again") {
                    model.showWelcomeAgain()
                }
            }
            Section {
                Toggle("Status icons on the video", isOn: $virl.videoStatus)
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

struct VirlSignalSettingsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var stream: SettingsStream

    var body: some View {
        Form {
            Section {
                Toggle("Lower the quality automatically", isOn: Binding(get: {
                    virl.smartQuality
                }, set: { on in
                    model.setSmartQuality(on: on)
                }))
            } footer: {
                VirlHelpView {
                    Text("""
                    When your signal gets weak, the stream drops to what your connection can carry. \
                    It climbs back up when the signal is good again.
                    """)
                }
            }
            Section {
                Toggle("Voice first", isOn: $virl.voiceFirst)
                    .onChange(of: virl.voiceFirst) { on in
                        model.media.setVoiceFirst(on: on)
                    }
                    .disabled(!virl.smartQuality)
            } footer: {
                VirlHelpView {
                    Text("""
                    When the signal is too weak for video, viewers see your last picture with a small \
                    note, and still hear you. The video comes back by itself.
                    """)
                }
            }
            Section {
                Toggle("Also make the picture smaller", isOn: Binding(get: {
                    stream.adaptiveEncoderResolution
                }, set: { on in
                    stream.adaptiveEncoderResolution = on
                    stream.adaptiveEncoderResolutionThreashold = on ? 2 : 1
                    model.reloadStreamIfEnabled(stream: stream)
                }))
                .disabled(!virl.smartQuality)
            } footer: {
                VirlHelpView {
                    Text("""
                    Looks less blocky on a very weak signal. In OBS, turn on "Use hardware decoding when \
                    available" for your phone's source first. Without it OBS can crash when the size changes.
                    """)
                }
            }
            Section {
                NavigationLink {
                    StreamSrtConnectionPriorityView(stream: stream)
                } label: {
                    Text("Wi-Fi and cellular together")
                }
            } footer: {
                VirlHelpView {
                    Text("""
                    Away from home, the stream uses Wi-Fi and cellular at the same time. \
                    If one drops, the other carries on.
                    """)
                }
            }
        }
        .disabled(model.isLive)
        .navigationTitle("Weak signal")
    }
}
