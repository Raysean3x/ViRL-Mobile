import SwiftUI

private let pinSeconds = 20 * 60

struct ChatPin: Equatable {
    let messageId: String?
    let name: String
    let text: String
    var endsAt: Date?
    let isForEveryone: Bool

    func hasEnded(now: Date) -> Bool {
        endsAt.map { $0 <= now } ?? false
    }
}

@MainActor
class ChatPins: ObservableObject {
    @Published var everyone: ChatPin?
    @Published var mine: ChatPin?
    @Published var asking: ChatPost?
    var hiddenMessageId: String?
    var changes = 0
}

extension Model {
    private func canUseTwitchPins() -> Bool {
        stream.twitchLoggedIn && !stream.twitchChannelId.isEmpty
    }

    func canPinForEveryone(post: ChatPost) -> Bool {
        post.platform == .twitch && post.messageId != nil && !post.isFromOtherChannel && canUseTwitchPins()
    }

    func askToPin(post: ChatPost) {
        guard !post.text().isEmpty else {
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        chatPins.asking = post
    }

    func pinForMe(post: ChatPost) {
        withAnimation(.virlOpen) {
            chatPins.mine = makePin(post: post, isForEveryone: false)
        }
    }

    func pinForEveryone(post: ChatPost) {
        guard canPinForEveryone(post: post), let messageId = post.messageId else {
            return
        }
        chatPins.changes += 1
        createTwitchApi(stream: stream).pinChatMessage(broadcasterId: stream.twitchChannelId,
                                                       messageId: messageId,
                                                       seconds: pinSeconds)
        { result in
            guard result.isSuccessful() else {
                self.makeErrorToast(title: String(localized: "Couldn't pin that on Twitch"))
                return
            }
            var pin = self.makePin(post: post, isForEveryone: true)
            pin.endsAt = Date().addingTimeInterval(Double(pinSeconds))
            self.chatPins.hiddenMessageId = nil
            self.setPinForEveryone(pin: pin)
        }
    }

    func unpinForEveryone(pin: ChatPin) {
        guard canUseTwitchPins(), let messageId = pin.messageId else {
            return
        }
        chatPins.changes += 1
        createTwitchApi(stream: stream).unpinChatMessage(broadcasterId: stream.twitchChannelId,
                                                         messageId: messageId)
        { result in
            if result.isSuccessful() {
                self.setPinForEveryone(pin: nil)
            } else {
                self.makeErrorToast(title: String(localized: "Couldn't unpin that on Twitch"))
            }
        }
    }

    func hidePin(pin: ChatPin) {
        withAnimation(.virlOpen) {
            if pin.isForEveryone {
                chatPins.hiddenMessageId = pin.messageId
                chatPins.everyone = nil
            } else {
                chatPins.mine = nil
            }
        }
    }

    func updateTwitchPin() {
        guard canUseTwitchPins() else {
            setPinForEveryone(pin: nil)
            return
        }
        if chatPins.everyone?.hasEnded(now: Date()) == true {
            setPinForEveryone(pin: nil)
        }
        guard isAppActive else {
            return
        }
        let channelId = stream.twitchChannelId
        let changes = chatPins.changes
        createTwitchApi(stream: stream).getPinnedChatMessage(broadcasterId: channelId) { result in
            guard case let .success(messages) = result, channelId == self.stream.twitchChannelId,
                  changes == self.chatPins.changes
            else {
                return
            }
            self.setPinForEveryone(pin: messages.first.map {
                ChatPin(messageId: $0.message_id,
                        name: $0.sender_user_name,
                        text: $0.message?.text ?? "",
                        endsAt: self.parseTwitchTimestamp($0.ends_at),
                        isForEveryone: true)
            })
        }
    }

    private func setPinForEveryone(pin: ChatPin?) {
        var pin = pin
        if pin?.messageId == chatPins.hiddenMessageId || pin?.text.isEmpty == true {
            pin = nil
        }
        guard pin != chatPins.everyone else {
            return
        }
        withAnimation(.virlOpen) {
            chatPins.everyone = pin
        }
    }

    private func makePin(post: ChatPost, isForEveryone: Bool) -> ChatPin {
        ChatPin(messageId: post.messageId,
                name: post.displayName ?? post.user ?? "",
                text: post.text(emoteNames: true),
                isForEveryone: isForEveryone)
    }
}
