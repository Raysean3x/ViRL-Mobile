import SwiftUI

private struct VoiceChatFiltersView: View {
    let model: Model
    @ObservedObject var chat: SettingsChat

    var body: some View {
        Section {
            Toggle("Say who wrote it", isOn: $chat.textToSpeechSayUsername)
                .onChange(of: chat.textToSpeechSayUsername) {
                    model.chatTextToSpeech.setSayUsername(value: $0)
                }
            Toggle("Subscribers only", isOn: $chat.textToSpeechSubscribersOnly)
            Toggle("Skip links, commands and spam", isOn: $chat.textToSpeechFilter)
                .onChange(of: chat.textToSpeechFilter) {
                    model.chatTextToSpeech.setFilter(value: $0)
                }
            Toggle("Skip messages to other people", isOn: $chat.textToSpeechFilterMentions)
                .onChange(of: chat.textToSpeechFilterMentions) {
                    model.chatTextToSpeech.setFilterMentions(value: $0)
                }
            ChatFiltersSettingsView(chat: chat)
        } header: {
            Text("Which chat messages")
        }
    }
}

private struct VoiceActivityFiltersView: View {
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        Section {
            ForEach(SettingsVirlActivity.allCases, id: \.self) { activity in
                Toggle(isOn: Binding(get: {
                    !virl.mutedActivities.contains(activity)
                }, set: { on in
                    virl.mutedActivities.removeAll { $0 == activity }
                    if !on {
                        virl.mutedActivities.append(activity)
                    }
                })) {
                    Label(activity.toString(), systemImage: activity.image())
                }
            }
        } header: {
            Text("Which activity")
        }
    }
}

struct VirlVoiceView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var chat: SettingsChat

    private func outputFooter() -> LocalizedStringKey {
        switch virl.speechOutput {
        case .automatic:
            "Plays in your AirPods or headphones if they're connected, otherwise on the iPhone's speaker."
        case .headphones:
            "Stays silent unless AirPods or headphones are connected, so your stream never hears it."
        case .speaker:
            """
            Plays on the iPhone's speaker, so your microphone can hear it. This works while the iPhone's \
            own microphone is in use.
            """
        }
    }

    var body: some View {
        Form {
            Section {
                Toggle("Read chat messages", isOn: Binding(get: {
                    virl.readChat
                }, set: { on in
                    model.setReadChat(on: on)
                }))
                Toggle("Read Twitch activity", isOn: $virl.readActivity.animation(.virlOpen))
            } footer: {
                Text("The voice is only for you. It's never sent to your stream directly.")
            }
            Section {
                Picker("Play on", selection: $virl.speechOutput) {
                    ForEach(SettingsVirlSpeechOutput.allCases, id: \.self) {
                        Text($0.toString())
                    }
                }
                .onChange(of: virl.speechOutput) { _ in
                    model.speechOutputChanged()
                }
                HStack {
                    Image(systemName: "speaker.fill")
                    Slider(value: $chat.textToSpeechSayVolume, in: 0.3 ... 1.0, step: 0.01) { editing in
                        if !editing {
                            model.chatTextToSpeech.setVolume(volume: chat.textToSpeechSayVolume)
                        }
                    }
                    Image(systemName: "speaker.wave.3.fill")
                }
                TextButtonView("Try it") {
                    model.previewTextToSpeech(username: String(localized: "A viewer"),
                                              message: String(localized: "This is how chat sounds."))
                }
            } footer: {
                Text(outputFooter())
            }
            if virl.readChat {
                VoiceChatFiltersView(model: model, chat: chat)
            }
            if virl.readActivity {
                VoiceActivityFiltersView(virl: virl)
            }
            Section {
                NavigationLink {
                    ChatTextToSpeechSettingsView(model: model,
                                                 chat: chat,
                                                 ttsMonster: chat.ttsMonster,
                                                 elevenLabs: chat.elevenLabs)
                } label: {
                    Text("Voice, speed and more")
                }
            }
        }
        .navigationTitle("Read aloud")
        .navigationBarTitleDisplayMode(.inline)
    }
}
