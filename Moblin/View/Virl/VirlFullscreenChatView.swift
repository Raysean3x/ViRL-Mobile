import SwiftUI

private let largestFontSize: CGFloat = 15

private func makeStyle(chat: SettingsChat) -> ChatLineStyle {
    ChatLineStyle(
        fontSize: min(CGFloat(chat.fontSize), largestFontSize),
        borderColor: UIColor.black.withAlphaComponent(0.55),
        borderWidth: 1,
        leadingPadding: 0,
        boldUsername: true,
        badges: chat.badges,
        animatedEmotes: chat.animatedEmotes,
        bigGifScale: chat.bigGifScale,
        nicknames: chat.nicknames,
        displayStyle: chat.displayStyle,
        font: chat.font
    )
}

private struct RowView: View {
    let post: ChatPost
    @ObservedObject var state: ChatPostState
    let style: ChatLineStyle
    let platform: Bool
    let showDeleted: Bool
    let attention: ChatAttention?
    let tint: Color?
    let onHold: () -> Void

    private func color() -> Color? {
        switch attention {
        case .mention:
            .yellow
        case .question:
            VirlTheme.accent
        case nil:
            post.highlight?.barColor ?? tint
        }
    }

    private func strength() -> Double {
        attention != nil || post.highlight != nil ? 0.3 : 0.14
    }

    var body: some View {
        if !state.deleted || showDeleted {
            let color = color()
            HStack(spacing: 7) {
                Capsule()
                    .fill(color ?? .clear)
                    .frame(width: 2.5)
                VStack(alignment: .leading, spacing: 1) {
                    if post.highlight?.kind == .firstMessage {
                        VirlNewChatterTagView()
                    } else if let highlight = post.highlight,
                              let titleSegments = highlight.titleSegments
                    {
                        ChatLineView(content: style.highlightTitleStyle()
                            .makeHighlightContent(highlight: highlight,
                                                  titleSegments: titleSegments,
                                                  deleted: state.deleted))
                    }
                    ChatLineView(content: style.makeContent(post: post,
                                                            platform: platform,
                                                            deleted: state.deleted),
                                 onHold: onHold)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
            .background {
                if let color {
                    LinearGradient(colors: [color.opacity(strength()), .clear],
                                   startPoint: .leading,
                                   endPoint: .trailing)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct MessagesView: View {
    let model: Model
    @ObservedObject var chat: ChatProvider
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var state: VirlState

    private func attention(post: ChatPost, names: [String]) -> ChatAttention? {
        guard virl.chatMentions || virl.chatQuestions, post.highlight?.kind != .other else {
            return nil
        }
        return findChatAttention(text: post.text(),
                                 user: post.user,
                                 names: names,
                                 mentions: virl.chatMentions,
                                 questions: virl.chatQuestions)
    }

    private func newMessagesButton() -> some View {
        Button {
            chat.triggerScrollToBottom.toggle()
        } label: {
            Label("\(chat.pausedPostsCount) new", systemImage: "arrow.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(VirlTheme.accentStrong))
                .frame(height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        let settings = model.database.chat
        let style = makeStyle(chat: settings)
        let names = state.accounts.map(\.name)
        ZStack(alignment: .bottomLeading) {
            if chat.posts.isEmpty {
                Text("Chat shows up here")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.bottom, 8)
            }
            ChatScrollView(chat: chat,
                           newMessagesAtTop: false,
                           mirrored: false,
                           onLatestAppear: model.endOfQuickButtonChatReachedWhenPaused,
                           onLatestDisappear: model.pauseQuickButtonChat)
            { post in
                RowView(post: post,
                        state: post.state,
                        style: style,
                        platform: chat.moreThanOneStreamingPlatform,
                        showDeleted: settings.showDeletedMessages,
                        attention: attention(post: post, names: names),
                        tint: virlChatterTint(slots: post.state.chatterSlots,
                                              platform: post.platform,
                                              colors: virl.chatColors),
                        onHold: {
                            model.askToPin(post: post)
                        })
            }
            .scrollIndicators(.hidden)
            if chat.paused, chat.pausedPostsCount > 0 {
                newMessagesButton()
            }
        }
    }
}

private struct MissedChatsView: View {
    @ObservedObject var missed: VirlMissedChats

    var body: some View {
        VirlTabBadgeView(image: "bubble.left.fill", count: missed.count)
            .animation(.virlOpen, value: missed.count)
    }
}

struct VirlFullscreenChatView: View {
    let model: Model
    let chat: ChatProvider
    @ObservedObject var virl: SettingsVirl
    let panels: FullscreenPanels

    private func messages() -> some View {
        MessagesView(model: model, chat: chat, virl: virl, state: model.virlState)
            .padding(.leading, 10)
            .padding(.trailing, 22)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .background {
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.7), location: 0),
                    .init(color: .black.opacity(0.55), location: 0.6),
                    .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing)
            }
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.24),
                    .init(color: .black, location: 0.96),
                    .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
    }

    private func panel() -> some View {
        VStack(spacing: 4) {
            VStack(spacing: 4) {
                VirlPollCardView(model: model, poll: model.twitchPoll, message: model.twitchPoll.message)
                VirlPinsView(model: model, pins: model.chatPins, isOnVideo: true)
            }
            .padding(.leading, 6)
            .padding(.trailing, 18)
            messages()
                .frame(minHeight: 60)
        }
        .virlChatPins(model: model)
    }

    var body: some View {
        VirlSlideOverView(edge: .leading,
                          panels: panels,
                          isOpen: Binding(get: {
                              virl.fullscreenChat
                          }, set: { on in
                              model.setFullscreenChat(on: on, isAlone: !panels.areSideBySide)
                          }),
                          label: "Chat")
        {
            panel()
        } tab: {
            MissedChatsView(missed: model.missedChats)
        }
        .onAppear {
            if !virl.fullscreenChat {
                model.pauseQuickButtonChat()
            }
        }
    }
}
