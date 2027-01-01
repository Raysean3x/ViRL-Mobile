import SwiftUI

private struct ChatSettingsGeneralView: View {
    let model: Model
    @ObservedObject var chat: SettingsChat

    private func submitMaximumAge(value: String) {
        guard let maximumAge = Int(value), maximumAge > 0 else {
            return
        }
        chat.maximumAge = maximumAge
    }

    var body: some View {
        NavigationLink {
            ChatBotSettingsView()
        } label: {
            Toggle(isOn: Binding(get: {
                chat.botEnabled
            }, set: { value in
                chat.botEnabled = value
                model.chatBotCustomCommandsTextChanged()
            })) {
                Text("Chat bot")
            }
        }
        ChatFiltersSettingsView(chat: chat)
        ChatNicknamesSettingsView(model: model, nicknames: chat.nicknames)
        NavigationLink {
            TextEditView(
                title: String(localized: "Hide messages after"),
                value: String(chat.maximumAge),
                footers: [String(localized: "Maximum message age in seconds.")]
            ) {
                submitMaximumAge(value: $0)
            }
        } label: {
            Toggle(isOn: $chat.maximumAgeEnabled) {
                TextItemLocalizedView(name: "Hide messages after", value: String(chat.maximumAge))
            }
        }
        Toggle("Show deleted messages", isOn: $chat.showDeletedMessages)
            .onChange(of: chat.showDeletedMessages) { _ in
                model.reloadChatMessages()
            }
    }
}

struct ChatSettingsView: View {
    let model: Model
    @ObservedObject var database: Database
    @ObservedObject var chat: SettingsChat
    @ObservedObject var stream: SettingsStream

    var body: some View {
        Form {
            Section {
                Toggle("Enabled", isOn: $chat.enabled)
                    .onChange(of: chat.enabled) { _ in
                        model.reloadChats()
                    }
            }
            Section {
                NavigationLink {
                    VirlVoiceView(model: model, virl: database.virl, chat: chat)
                } label: {
                    Label("Read aloud", systemImage: "headphones")
                }
                NavigationLink {
                    VirlAccountsView(model: model, state: model.virlState)
                } label: {
                    Label("Accounts", systemImage: "person.crop.circle")
                }
            }
            VirlChatAttentionSettingsView(virl: database.virl)
            Section {
                Toggle("Activity feed", isOn: $chat.activityFeed)
                ChatSettingsAppearanceView(model: model, chat: chat)
                ChatSettingsLayoutView(model: model, database: database, chat: chat)
                ChatSettingsGeneralView(model: model, chat: chat)
            }
            Section {
                Toggle("Background chat", isOn: $chat.background)
            } footer: {
                VirlHelpView {
                    Text("""
                    Enable to keep chat alive when the app is in background mode, even if not \
                    streaming.
                    """)
                }
            }
            if chat.enabled {
                Section {
                    TextButtonView("Reload emotes") {
                        model.reloadEmotes()
                    }
                } footer: {
                    VirlHelpView {
                        Text(
                            "Fetch BTTV, FFZ and 7TV emotes again, for example after the channel added new ones."
                        )
                    }
                }
            }
            if stream !== fallbackStream {
                ShortcutSectionView {
                    StreamingPlatformsShortcutView(model: model, stream: stream)
                    NavigationLink {
                        StreamEmotesSettingsView(stream: stream)
                    } label: {
                        Label("Emotes", systemImage: "dot.radiowaves.left.and.right")
                    }
                }
            }
        }
        .navigationTitle("Chat")
    }
}
