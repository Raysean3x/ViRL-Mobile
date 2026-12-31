import Foundation

private let knownChattersStorage = SimpleStringStorage(key: "virlKnownChatters")
private let storeSeconds = 30.0

@MainActor
class VirlNewChatters {
    var known = KnownChatters()
    var hasChanges = false
    let storeTimer = MainTimer()
}

extension Model {
    func loadKnownChatters() {
        let data = Data(knownChattersStorage.get().utf8)
        if let known = try? JSONDecoder().decode(KnownChatters.self, from: data) {
            newChatters.known = known
        }
    }

    func isNewChatter(platform: Platform?, user: String) -> Bool {
        guard let platform, platform != .twitch,
              !virlState.accounts.contains(where: { $0.name.lowercased() == user.lowercased() })
        else {
            return false
        }
        let isNew = newChatters.known.isNew(site: platform.imageName(), user: user, now: Date())
        if !newChatters.hasChanges {
            newChatters.hasChanges = true
            newChatters.storeTimer.startSingleShot(timeout: storeSeconds) { [weak self] in
                self?.storeKnownChatters()
            }
        }
        return isNew
    }

    func storeKnownChatters() {
        guard newChatters.hasChanges else {
            return
        }
        newChatters.hasChanges = false
        if let data = try? JSONEncoder().encode(newChatters.known) {
            knownChattersStorage.set(String.fromUtf8(data: data))
        }
    }

    func canWelcome(post: ChatPost) -> Bool {
        guard !post.isFromOtherChannel, post.displayName ?? post.user != nil else {
            return false
        }
        return switch post.platform {
        case .twitch:
            stream.twitchLoggedIn
        case .kick:
            stream.kickLoggedIn
        default:
            false
        }
    }

    func welcomeChatter(post: ChatPost) {
        guard canWelcome(post: post), let name = post.displayName ?? post.user else {
            return
        }
        let message = String(localized: "Welcome in, @\(name)! Glad you're here.")
        if post.platform == .twitch {
            sendTwitchChatMessage(message: message) {
                if !$0.isSuccessful() {
                    self.makeErrorToast(title: String(localized: "Couldn't send your welcome"))
                }
            }
        } else {
            sendKickChatMessage(message: message)
        }
    }
}
