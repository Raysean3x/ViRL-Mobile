import SwiftUI

let virlAccountPlatforms: [Platform] = [.twitch, .youTube, .kick]

struct VirlAccount: Equatable, Identifiable {
    let platform: Platform
    let name: String

    var id: Platform {
        platform
    }
}

extension Model {
    private func isReadyForLogin() -> Bool {
        guard isStreamConfigured() else {
            makeWarningToast(title: String(localized: "Connect ViRL Toolkit first"))
            return false
        }
        return true
    }

    private func loggedIn(platform: Platform) {
        updateVirlAccounts()
        storeSettings()
        makeToast(title: String(localized: "Logged in to \(platform.name())"))
    }

    func logInToTwitch() {
        guard isReadyForLogin() else {
            return
        }
        twitchLogin(stream: stream, onComplete: {
            self.loggedIn(platform: .twitch)
        }, showWebBrowser: {
            self.showTwitchAuth = true
        })
    }

    func logInToYouTube() {
        guard isReadyForLogin() else {
            return
        }
        youTubeSignIn(stream: stream)
    }

    func prepareKickLogin() -> Bool {
        guard isReadyForLogin() else {
            return false
        }
        kickLogin(stream: stream) {
            self.loggedIn(platform: .kick)
        }
        return true
    }

    func youTubeSignedIn(stream: SettingsStream) {
        getYouTubeApi(stream: stream) { youTubeApi in
            youTubeApi?.listChannels {
                guard case let .success(response) = $0,
                      let handle = response.items.first?.snippet.customUrl
                else {
                    return
                }
                stream.youTubeHandle = handle
                self.updateVirlAccounts()
                self.storeSettings()
            }
        }
        guard stream.enabled else {
            return
        }
        loggedIn(platform: .youTube)
        youTubeVideoIdSearchTime = nil
        reloadViewers()
        tryToFetchYouTubeVideoId()
    }

    func logOutOfAccount(platform: Platform) {
        switch platform {
        case .twitch:
            twitchLogout(stream: stream)
        case .youTube:
            youTubeSignOut(stream: stream)
            stream.youTubeVideoIds = ""
            stream.youTubeHandle = ""
            youTubeVideoIdUpdated()
        case .kick:
            kickLogout(stream: stream)
        default:
            return
        }
        updateVirlAccounts()
        storeSettings()
    }

    func updateVirlAccounts() {
        var accounts: [VirlAccount] = []
        if stream.twitchLoggedIn {
            accounts.append(VirlAccount(platform: .twitch, name: stream.twitchChannelName))
        }
        if stream.isYouTubeAuthorized() {
            accounts.append(VirlAccount(platform: .youTube, name: stream.youTubeHandle))
        }
        if stream.kickLoggedIn {
            accounts.append(VirlAccount(platform: .kick, name: stream.kickChannelName))
        }
        if virlState.accounts != accounts {
            virlState.accounts = accounts
        }
    }
}
