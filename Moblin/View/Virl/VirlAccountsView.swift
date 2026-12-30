import SwiftUI

private struct PlatformLogoView: View {
    let platform: Platform
    let size: CGFloat

    var body: some View {
        Image(platform.imageName())
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

private struct KickLoginSheetModifier: ViewModifier {
    let model: Model
    @Binding var presenting: Bool

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $presenting) {
                KickLoginView(presenting: $presenting) { accessToken in
                    model.kickAuthOnComplete?(accessToken)
                }
            }
    }
}

private struct AccountLoginButton: View {
    let model: Model
    let platform: Platform
    let short: Bool
    @Binding var presentingKick: Bool

    private func logIn() {
        switch platform {
        case .twitch:
            model.logInToTwitch()
        case .youTube:
            model.logInToYouTube()
        case .kick:
            presentingKick = model.prepareKickLogin()
        default:
            break
        }
    }

    var body: some View {
        Button {
            logIn()
        } label: {
            HStack(spacing: 8) {
                PlatformLogoView(platform: platform, size: 18)
                Text(short ? platform.name() : String(localized: "Log in to \(platform.name())"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(VirlTheme.tile)
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log in to \(platform.name())")
    }
}

struct VirlAccountsBannerView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @State private var presentingKick = false

    var body: some View {
        if state.accounts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Log in to see chat and activity from all of them in one place.")
                    .font(.system(size: 12))
                    .foregroundStyle(VirlTheme.soft)
                HStack(spacing: 8) {
                    ForEach(virlAccountPlatforms, id: \.self) { platform in
                        AccountLoginButton(model: model,
                                           platform: platform,
                                           short: true,
                                           presentingKick: $presentingKick)
                    }
                }
            }
            .padding(10)
            .background(VirlTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .padding(.horizontal, 8)
            .modifier(KickLoginSheetModifier(model: model, presenting: $presentingKick))
        }
    }
}

private struct AccountSectionView: View {
    let model: Model
    let platform: Platform
    @ObservedObject var state: VirlState
    @Binding var presentingKick: Bool
    @State private var presentingLogout = false

    @ViewBuilder
    private func settings() -> some View {
        switch platform {
        case .twitch:
            StreamTwitchSettingsView(stream: model.stream, loggedIn: true)
        case .youTube:
            StreamYouTubeSettingsView(debug: model.database.debug, stream: model.stream)
        default:
            StreamKickSettingsView(model: model, stream: model.stream)
        }
    }

    var body: some View {
        Section {
            if let account = state.account(platform: platform) {
                HStack(spacing: 10) {
                    PlatformLogoView(platform: platform, size: 20)
                    Text(platform.name())
                    Spacer()
                    Text(account.name)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                NavigationLink {
                    settings()
                } label: {
                    Text("Stream details and alerts")
                }
                TextButtonView("Log out") {
                    presentingLogout = true
                }
                .tint(.red)
                .confirmationDialog("", isPresented: $presentingLogout) {
                    Button("Log out", role: .destructive) {
                        model.logOutOfAccount(platform: platform)
                    }
                }
            } else {
                AccountLoginButton(model: model,
                                   platform: platform,
                                   short: false,
                                   presentingKick: $presentingKick)
                    .listRowInsets(EdgeInsets())
                    .disabled(!model.isStreamConfigured())
            }
        }
    }
}

struct VirlAccountsView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @State private var presentingKick = false

    var body: some View {
        Form {
            Section {
                if model.isStreamConfigured() {
                    Text("""
                    Chat and activity from every account you log in to show up together, each with its own \
                    logo. Viewer counts show under your video.
                    """)
                } else {
                    Text("Connect ViRL Toolkit first.")
                }
            }
            ForEach(virlAccountPlatforms, id: \.self) { platform in
                AccountSectionView(model: model,
                                   platform: platform,
                                   state: state,
                                   presentingKick: $presentingKick)
            }
            Section {
                Text("""
                The login page may show the name Moblin, the app that ViRL Mobile is built on. YouTube chat \
                shows up within a few minutes of going live on YouTube. Messages you send go to Twitch and Kick.
                """)
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Accounts")
        .modifier(KickLoginSheetModifier(model: model, presenting: $presentingKick))
        .onAppear {
            model.updateVirlAccounts()
        }
    }
}
