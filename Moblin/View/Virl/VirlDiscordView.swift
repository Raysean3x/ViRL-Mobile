import SwiftUI

private let botPermissions = 3_146_752

@MainActor
private func peopleText(discord: VirlDiscordState) -> String {
    guard discord.state?.step == .joined else {
        return String(localized: "Joining")
    }
    let names = discord.people().map(\.name)
    guard !names.isEmpty else {
        return String(localized: "Nobody else is here yet")
    }
    return names.formatted(.list(type: .and))
}

struct VirlDiscordBarView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var discord: VirlDiscordState

    private func title() -> String {
        discord.state?.channelName() ?? String(localized: "Discord")
    }

    private func hearButton() -> some View {
        Button {
            model.setDiscordViewersHear(on: !virl.discord.viewersHear)
        } label: {
            Text(virl.discord.viewersHear ? "On stream" : "Only you")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(virl.discord.viewersHear ? VirlTheme.live : VirlTheme.tile)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Viewers hear Discord")
        .accessibilityValue(virl.discord.viewersHear ? "On" : "Off")
    }

    var body: some View {
        if discord.on, discord.isInChannel() {
            VirlChipView {
                HStack(spacing: 8) {
                    Image(systemName: "headphones")
                        .foregroundStyle(VirlTheme.accent)
                        .frame(width: 18)
                    VirlChipTextView(title: "\(title())", value: peopleText(discord: discord))
                    Spacer(minLength: 0)
                    hearButton()
                    Button {
                        model.leaveDiscord()
                    } label: {
                        Image(systemName: "phone.down.fill")
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 32)
                            .background(VirlTheme.stop)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Leave Discord channel")
                }
            }
        }
    }
}

private struct SetupView: View {
    let model: Model
    @State private var token = ""

    var body: some View {
        Section {
            ExternalUrlButtonView(url: "https://discord.com/developers/applications") {
                Text("Open Discord's bot page")
            }
            Text(
                "1. Press New Application and give it a name, like your own name. Friends see it in the call."
            )
            Text("2. Open Bot, press Reset Token and copy the token.")
            Text("3. Paste it here.")
            SecureField("Bot token", text: $token)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button {
                model.setDiscordToken(token: token)
                token = ""
            } label: {
                Text("Connect")
            }
            .disabled(token.trim().isEmpty)
        } header: {
            Text("Make your bot")
        } footer: {
            Text("""
            You join as your own bot, because Discord doesn't let other apps join as you. The token works \
            like a password. It stays on this phone. Never show it on stream.
            """)
        }
    }
}

private struct ChannelsView: View {
    let model: Model
    let state: DiscordState

    private func inviteUrl(application: String) -> String {
        """
        https://discord.com/oauth2/authorize?client_id=\(application)&scope=bot\
        &permissions=\(botPermissions)
        """
    }

    var body: some View {
        ForEach(state.servers ?? []) { server in
            Section {
                ForEach(server.channels) { channel in
                    Button {
                        model.joinDiscord(server: server.id, channel: channel.id)
                    } label: {
                        HStack {
                            Text(channel.name)
                                .foregroundStyle(.white)
                            Spacer()
                            if channel.people > 0 {
                                Label("\(channel.people)", systemImage: "person.fill")
                                    .foregroundStyle(VirlTheme.soft)
                            }
                            if channel.id == state.channel {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(VirlTheme.accent)
                            }
                        }
                    }
                }
            } header: {
                Text(server.name)
            }
        }
        if let application = state.application {
            Section {
                ExternalUrlButtonView(url: inviteUrl(application: application)) {
                    Text("Add your bot to a server")
                }
            } footer: {
                Text("""
                You need Manage Server on that server. Its voice channels show up here a moment later. The \
                bot can't join private calls.
                """)
            }
        }
    }
}

struct VirlDiscordView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var discord: VirlDiscordState

    private func call() -> some View {
        Section {
            ForEach(discord.people()) { person in
                HStack {
                    Text(person.name)
                    Spacer()
                    if person.talking {
                        Image(systemName: "waveform")
                            .foregroundStyle(VirlTheme.good)
                            .accessibilityLabel("Talking")
                    }
                }
            }
            if discord.people().isEmpty {
                Text(peopleText(discord: discord))
                    .foregroundStyle(VirlTheme.soft)
            }
            Button {
                model.leaveDiscord()
            } label: {
                Text("Leave")
                    .foregroundStyle(VirlTheme.bad)
            }
        } header: {
            Text(discord.state?.channelName() ?? "")
        } footer: {
            if !discord.headphones {
                Text("Connect Bluetooth headphones to hear them.")
            }
        }
    }

    private func sound() -> some View {
        Section {
            Toggle("Viewers hear Discord", isOn: Binding(get: {
                virl.discord.viewersHear
            }, set: { on in
                model.setDiscordViewersHear(on: on)
            }))
            HStack {
                Text("Volume")
                Slider(value: Binding(get: {
                    virl.discord.volume
                }, set: { volume in
                    model.setDiscordVolume(volume: volume)
                }), in: 0 ... 2)
            }
        } footer: {
            Text("""
            Tell your friends before you turn this on. Viewers hear them live, and they are in your \
            recordings too. Your own mic always goes to both, unless it's muted.
            """)
        }
    }

    var body: some View {
        Form {
            if discord.hasToken {
                Section {
                    Toggle("Discord", isOn: Binding(get: {
                        discord.on
                    }, set: { on in
                        if on {
                            model.startDiscord()
                        } else {
                            model.stopDiscord()
                        }
                    }))
                    if discord.on {
                        if let problem = discord.problem {
                            Text(problem)
                                .foregroundStyle(VirlTheme.bad)
                        } else if discord.state == nil || discord.state?.step == .connecting {
                            Text("Connecting")
                                .foregroundStyle(VirlTheme.soft)
                        }
                    }
                } footer: {
                    Text("Talk with friends in a Discord voice channel. This is a test version.")
                }
                if discord.on, let state = discord.state, state.step != .failed {
                    if discord.isInChannel() {
                        call()
                    }
                    sound()
                    ChannelsView(model: model, state: state)
                }
                Section {
                    Button {
                        model.removeDiscordToken()
                    } label: {
                        Text("Remove your bot from this phone")
                            .foregroundStyle(VirlTheme.bad)
                    }
                }
            } else {
                SetupView(model: model)
            }
        }
        .navigationTitle("Discord")
        .onAppear {
            model.loadDiscord()
        }
    }
}
