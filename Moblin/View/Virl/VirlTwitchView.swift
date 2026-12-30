import SwiftUI

struct VirlTwitchLoginButton: View {
    let model: Model

    var body: some View {
        Button {
            model.logInToTwitch()
        } label: {
            Label("Log in to Twitch", systemImage: "person.crop.circle.badge.checkmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(VirlTheme.twitch)
                .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        }
        .buttonStyle(.plain)
    }
}

struct VirlTwitchBannerView: View {
    let model: Model
    @ObservedObject var state: VirlState

    var body: some View {
        if !state.twitchLoggedIn {
            VStack(alignment: .leading, spacing: 8) {
                Text("Log in to see your activity and send messages as yourself.")
                    .font(.system(size: 12))
                    .foregroundStyle(VirlTheme.soft)
                VirlTwitchLoginButton(model: model)
            }
            .padding(10)
            .background(VirlTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .padding(.horizontal, 8)
        }
    }
}

struct VirlTwitchView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @State private var presentingLogout = false

    var body: some View {
        Form {
            Section {
                if state.twitchLoggedIn {
                    HStack {
                        Text("Logged in as")
                        Spacer()
                        Text(state.twitchName)
                            .foregroundStyle(.secondary)
                    }
                    TextButtonView("Log out") {
                        presentingLogout = true
                    }
                    .tint(.red)
                    .confirmationDialog("", isPresented: $presentingLogout) {
                        Button("Log out", role: .destructive) {
                            model.twitchLogout(stream: model.stream)
                            model.updateVirlTwitch()
                        }
                    }
                } else {
                    VirlTwitchLoginButton(model: model)
                        .listRowInsets(EdgeInsets())
                        .disabled(!model.isStreamConfigured())
                }
            } footer: {
                if model.isStreamConfigured() {
                    Text("""
                    For chat, follows, subscriptions and the rest of your activity. Twitch may show the name \
                    Moblin, the app that ViRL Mobile is built on. You can log out at any time.
                    """)
                } else {
                    Text("Connect ViRL Toolkit first.")
                }
            }
            if state.twitchLoggedIn {
                Section {
                    NavigationLink {
                        StreamTwitchSettingsView(stream: model.stream, loggedIn: true)
                    } label: {
                        Text("Title, category and alerts")
                    }
                }
            }
        }
        .navigationTitle("Twitch")
        .onAppear {
            model.updateVirlTwitch()
        }
    }
}
