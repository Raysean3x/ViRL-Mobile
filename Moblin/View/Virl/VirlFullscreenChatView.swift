import SwiftUI

private let slide = Animation.spring(response: 0.36, dampingFraction: 0.84)
private let slideNanoseconds: UInt64 = 450_000_000
private let handleHeight: CGFloat = 56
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

private struct HandleView: View {
    @ObservedObject var chat: ChatProvider
    let progress: Double

    private func count() -> String? {
        guard chat.paused, chat.pausedPostsCount > 0 else {
            return nil
        }
        return chat.pausedPostsCount > 99 ? "99+" : String(chat.pausedPostsCount)
    }

    private func closedHandle() -> some View {
        VStack(spacing: 4) {
            Image(systemName: "bubble.left.fill")
                .font(.system(size: 13))
            if let count = count() {
                Text(count)
                    .font(.system(size: 10, weight: .bold))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.white)
        .frame(width: 28, height: handleHeight)
        .background {
            UnevenRoundedRectangle(bottomTrailingRadius: 14, topTrailingRadius: 14)
                .fill(LinearGradient(colors: [.black.opacity(0.6), .black.opacity(0.3)],
                                     startPoint: .leading,
                                     endPoint: .trailing))
        }
    }

    private func openHandle() -> some View {
        Capsule()
            .fill(.white.opacity(0.55))
            .frame(width: 4, height: 36)
            .padding(.leading, 4)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            closedHandle()
                .opacity(1 - progress)
            openHandle()
                .opacity(progress)
        }
        .frame(width: 44, height: 72, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct VirlFullscreenChatView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: Model
    let chat: ChatProvider
    @ObservedObject var virl: SettingsVirl
    let size: CGSize
    let barHeight: CGFloat
    @GestureState(resetTransaction: Transaction(animation: slide)) private var drag: CGFloat = 0
    @State private var isShowing = false

    private func isTall() -> Bool {
        size.height > size.width
    }

    private func panelWidth() -> CGFloat {
        min(size.width * (isTall() ? 0.72 : 0.36), 300)
    }

    private func bottomPadding() -> CGFloat {
        barHeight + (isTall() ? 52 : 8)
    }

    private func panelHeight() -> CGFloat {
        let wanted = min(size.height * (isTall() ? 0.32 : 0.6), 300)
        return max(min(wanted, size.height - bottomPadding() - 44), 90)
    }

    private func progress() -> Double {
        let start: CGFloat = virl.fullscreenChat ? 1 : 0
        return Double(min(max(start + drag / panelWidth(), 0), 1))
    }

    private func setOpen(on: Bool) {
        if on != virl.fullscreenChat {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : slide) {
            virl.fullscreenChat = on
        }
    }

    private func swipe() -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($drag) { value, drag, _ in
                if drag != 0 || abs(value.translation.width) > abs(value.translation.height) {
                    drag = value.translation.width
                }
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else {
                    return
                }
                let start: CGFloat = virl.fullscreenChat ? 1 : 0
                let end = start + value.predictedEndTranslation.width / panelWidth()
                setOpen(on: end > 0.5)
            }
    }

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

    private func panel(progress: Double) -> some View {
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
        .frame(width: panelWidth(), height: panelHeight(), alignment: .bottomLeading)
        .virlChatPins(model: model)
        .contentShape(Rectangle())
        .simultaneousGesture(swipe())
        .opacity(progress)
        .scaleEffect(reduceMotion ? 1 : 0.94 + 0.06 * progress, anchor: .leading)
        .offset(x: reduceMotion ? 0 : (progress - 1) * panelWidth() * 0.6)
        .allowsHitTesting(progress > 0.5)
    }

    private func hideLater() async {
        if virl.fullscreenChat || drag != 0 {
            isShowing = true
            return
        }
        try? await Task.sleep(nanoseconds: slideNanoseconds)
        if !Task.isCancelled {
            isShowing = false
        }
    }

    var body: some View {
        let progress = progress()
        ZStack(alignment: .leading) {
            if isShowing || progress > 0 {
                panel(progress: progress)
            }
            HandleView(chat: chat, progress: progress)
                .offset(x: progress * (panelWidth() - 14))
                .gesture(swipe())
                .onTapGesture {
                    setOpen(on: !virl.fullscreenChat)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(virl.fullscreenChat ? "Hide chat" : "Show chat")
                .accessibilityAction {
                    setOpen(on: !virl.fullscreenChat)
                }
        }
        .frame(height: panelHeight())
        .padding(.bottom, bottomPadding())
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .task(id: virl.fullscreenChat || drag != 0) {
            await hideLater()
        }
        .onAppear {
            if !virl.fullscreenChat {
                model.pauseQuickButtonChat()
            }
        }
    }
}
