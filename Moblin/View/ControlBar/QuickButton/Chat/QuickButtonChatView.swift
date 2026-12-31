import Foundation
import SwiftUI

private func makeChatLineStyle(chat: SettingsChat) -> ChatLineStyle {
    ChatLineStyle(
        fontSize: CGFloat(chat.fontSize),
        timestampColor: chat.timestampColorEnabled ? UIColor(Color.gray) : nil,
        boldUsername: true,
        badges: chat.badges,
        sharedChatIcons: chat.sharedChatIcons,
        animatedEmotes: chat.animatedEmotes,
        bigGifScale: chat.bigGifScale,
        linkify: true,
        nicknames: chat.nicknames,
        displayStyle: chat.displayStyle,
        font: chat.font
    )
}

private struct HighlightMessageView: View {
    let deleted: Bool
    let style: ChatLineStyle
    let highlight: ChatHighlight
    @Binding var linkUrl: URL?

    private func content(titleSegments: [ChatPostSegment]) -> ChatLineContent {
        style.makeHighlightContent(highlight: highlight, titleSegments: titleSegments, deleted: deleted)
    }

    var body: some View {
        if let titleSegments = highlight.titleSegments {
            ChatLineView(content: content(titleSegments: titleSegments)) { url in
                linkUrl = url
            }
        }
    }
}

private struct HighlightImageView: View {
    let style: ChatLineStyle
    let highlight: ChatHighlight

    var body: some View {
        ChatLineView(content: style.makeHighlightImageContent(highlight: highlight))
    }
}

private struct LineView: View {
    let deleted: Bool
    let post: ChatPost
    let style: ChatLineStyle
    let platform: Bool
    @Binding var selectedPost: ChatPost?
    @Binding var linkUrl: URL?
    var onHold: (() -> Void)?

    var body: some View {
        ChatLineView(content: style.makeContent(post: post, platform: platform, deleted: deleted),
                     onTap: { url in
                         if let url {
                             linkUrl = url
                         } else {
                             selectedPost = post
                         }
                     },
                     onHold: onHold)
    }
}

private struct PostView: View {
    let chatSettings: SettingsChat
    let style: ChatLineStyle
    let moreThanOneStreamingPlatform: Bool
    @Binding var selectedPost: ChatPost?
    @Binding var linkUrl: URL?
    let post: ChatPost
    let onHold: () -> Void
    @ObservedObject var state: ChatPostState

    var body: some View {
        if !state.deleted || chatSettings.showDeletedMessages {
            if let highlight = post.highlight {
                HStack(spacing: 0) {
                    Rectangle()
                        .frame(width: 3)
                        .foregroundStyle(highlight.barColor)
                    if chatSettings.compactEvents, highlight.titleSegments != nil {
                        HighlightImageView(style: style, highlight: highlight)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        if highlight.kind == .firstMessage {
                            VirlNewChatterTagView()
                                .padding(.leading, 5)
                        } else if !chatSettings.compactEvents {
                            HighlightMessageView(
                                deleted: state.deleted,
                                style: style.highlightTitleStyle(),
                                highlight: highlight,
                                linkUrl: $linkUrl
                            )
                        }
                        LineView(
                            deleted: state.deleted,
                            post: post,
                            style: style,
                            platform: moreThanOneStreamingPlatform,
                            selectedPost: $selectedPost,
                            linkUrl: $linkUrl,
                            onHold: onHold
                        )
                    }
                }
            } else {
                LineView(
                    deleted: state.deleted,
                    post: post,
                    style: style,
                    platform: moreThanOneStreamingPlatform,
                    selectedPost: $selectedPost,
                    linkUrl: $linkUrl,
                    onHold: onHold
                )
                .padding(.leading, 3)
            }
        }
    }
}

private struct MessagesView: View {
    let model: Model
    @ObservedObject var chatSettings: SettingsChat
    @ObservedObject var chat: ChatProvider
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var state: VirlState
    @Binding var selectedPost: ChatPost?
    @Binding var linkUrl: URL?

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

    var body: some View {
        let style = makeChatLineStyle(chat: chatSettings)
        let names = state.accounts.map(\.name)
        ChatScrollView(chat: chat,
                       newMessagesAtTop: chatSettings.newMessagesAtTop,
                       mirrored: chatSettings.mirrored,
                       onLatestAppear: model.endOfQuickButtonChatReachedWhenPaused,
                       onLatestDisappear: model.pauseQuickButtonChat)
        { post in
            PostView(chatSettings: chatSettings,
                     style: style,
                     moreThanOneStreamingPlatform: chat.moreThanOneStreamingPlatform,
                     selectedPost: $selectedPost,
                     linkUrl: $linkUrl,
                     post: post,
                     onHold: {
                         model.askToPin(post: post)
                     },
                     state: post.state)
                .modifier(VirlChatRowModifier(
                    attention: attention(post: post, names: names),
                    chatterColor: virlChatterColor(slots: post.state.chatterSlots,
                                                   platform: post.platform,
                                                   colors: virl.chatColors)
                ))
        }
    }
}

private struct ChatView: View {
    let model: Model
    @ObservedObject var chat: ChatProvider
    @Binding var selectedPost: ChatPost?
    @Binding var linkUrl: URL?

    var body: some View {
        ZStack {
            MessagesView(model: model,
                         chatSettings: model.database.chat,
                         chat: chat,
                         virl: model.database.virl,
                         state: model.virlState,
                         selectedPost: $selectedPost,
                         linkUrl: $linkUrl)
            if chat.paused {
                ChatInfo(message: String(localized: "Chat paused: \(chat.pausedPostsCount) new messages"))
                    .padding(2)
            }
            BannersView(model: model, banners: model.banners)
        }
    }
}

private struct AlertsPostView: View {
    let chatSettings: SettingsChat
    let style: ChatLineStyle
    let moreThanOneStreamingPlatform: Bool
    let showFirstTimeChatterMessage: Bool
    let showNewFollowerMessage: Bool
    @Binding var selectedPost: ChatPost?
    @Binding var linkUrl: URL?
    let post: ChatPost
    @ObservedObject var state: ChatPostState

    private func shouldShowMessage(highlight: ChatHighlight) -> Bool {
        if highlight.kind == .firstMessage, !showFirstTimeChatterMessage {
            return false
        }
        if highlight.kind == .newFollower, !showNewFollowerMessage {
            return false
        }
        return true
    }

    var body: some View {
        if !state.deleted || chatSettings.showDeletedMessages {
            if let highlight = post.highlight {
                if shouldShowMessage(highlight: highlight) {
                    HStack(spacing: 0) {
                        Rectangle()
                            .frame(width: 3)
                            .foregroundStyle(highlight.barColor)
                        if chatSettings.compactEvents, highlight.titleSegments != nil {
                            HighlightImageView(style: style, highlight: highlight)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            if !chatSettings.compactEvents {
                                HighlightMessageView(
                                    deleted: state.deleted,
                                    style: style,
                                    highlight: highlight,
                                    linkUrl: $linkUrl
                                )
                            }
                            LineView(
                                deleted: state.deleted,
                                post: post,
                                style: style,
                                platform: moreThanOneStreamingPlatform,
                                selectedPost: $selectedPost,
                                linkUrl: $linkUrl
                            )
                        }
                    }
                }
            } else {
                LineView(
                    deleted: state.deleted,
                    post: post,
                    style: style,
                    platform: moreThanOneStreamingPlatform,
                    selectedPost: $selectedPost,
                    linkUrl: $linkUrl
                )
                .padding(.leading, 3)
            }
        }
    }
}

private struct AlertsMessagesView: View {
    let model: Model
    @ObservedObject var chatSettings: SettingsChat
    @ObservedObject var chat: ChatProvider
    @ObservedObject var quickButtonChat: QuickButtonChat
    @Binding var selectedPost: ChatPost?
    @Binding var linkUrl: URL?

    var body: some View {
        let style = makeChatLineStyle(chat: chatSettings)
        ChatScrollView(chat: chat,
                       newMessagesAtTop: chatSettings.newMessagesAtTop,
                       mirrored: chatSettings.mirrored,
                       onLatestAppear: model.endOfQuickButtonChatAlertsReachedWhenPaused,
                       onLatestDisappear: model.pauseQuickButtonChatAlerts)
        { post in
            AlertsPostView(chatSettings: chatSettings,
                           style: style,
                           moreThanOneStreamingPlatform: chat.moreThanOneStreamingPlatform,
                           showFirstTimeChatterMessage: quickButtonChat.showFirstTimeChatterMessage,
                           showNewFollowerMessage: quickButtonChat.showNewFollowerMessage,
                           selectedPost: $selectedPost,
                           linkUrl: $linkUrl,
                           post: post,
                           state: post.state)
        }
    }
}

private struct ChatAlertsView: View {
    let model: Model
    @ObservedObject var chat: ChatProvider
    let quickButtonChat: QuickButtonChat
    @Binding var selectedPost: ChatPost?
    @Binding var linkUrl: URL?

    var body: some View {
        ZStack {
            AlertsMessagesView(model: model,
                               chatSettings: model.database.chat,
                               chat: chat,
                               quickButtonChat: quickButtonChat,
                               selectedPost: $selectedPost,
                               linkUrl: $linkUrl)
            if chat.paused {
                ChatInfo(message: String(localized: "Chat paused: \(chat.pausedPostsCount) new alerts"))
                    .padding(2)
            }
            BannersView(model: model, banners: model.banners)
        }
    }
}

private struct TagButtonView: View {
    let tag: String
    @Binding var enabled: Bool

    var body: some View {
        if enabled {
            Button {
                enabled.toggle()
            } label: {
                Text(tag)
            }
            .buttonStyle(.borderedProminent)
        } else {
            Button {
                enabled.toggle()
            } label: {
                Text(tag)
            }
            .buttonStyle(.bordered)
        }
    }
}

private struct PredefinedMessageView: View {
    let model: Model
    @ObservedObject var filter: SettingsChatPredefinedMessagesFilter
    @ObservedObject var predefinedMessage: SettingsChatPredefinedMessage
    @Binding var showingPredefinedMessages: Bool

    var body: some View {
        NavigationLink {
            Form {
                Section {
                    TextEditNavigationView(title: String(localized: "Text"),
                                           value: predefinedMessage.text,
                                           onSubmit: {
                                               predefinedMessage.text = $0
                                           },
                                           placeholder: String(localized: "Hello chat!"))
                }
                Section {
                    HStack {
                        Spacer()
                        TagButtonView(
                            tag: SettingsChatPredefinedMessage.tagBlue,
                            enabled: $predefinedMessage.blueTag
                        )
                        TagButtonView(
                            tag: SettingsChatPredefinedMessage.tagGreen,
                            enabled: $predefinedMessage.greenTag
                        )
                        TagButtonView(
                            tag: SettingsChatPredefinedMessage.tagYellow,
                            enabled: $predefinedMessage.yellowTag
                        )
                        TagButtonView(
                            tag: SettingsChatPredefinedMessage.tagOrange,
                            enabled: $predefinedMessage.orangeTag
                        )
                        TagButtonView(
                            tag: SettingsChatPredefinedMessage.tagRed,
                            enabled: $predefinedMessage.redTag
                        )
                    }
                } header: {
                    Text("Tags")
                }
            }
            .navigationTitle("Predefined message")
        } label: {
            HStack {
                if filter.isEnabled() {
                    DraggableItemPrefixView()
                        .foregroundStyle(.gray)
                } else {
                    DraggableItemPrefixView()
                }
                Text(predefinedMessage.tagsString())
                Text(predefinedMessage.text)
                Spacer()
                BorderlessButtonView(text: "Send") {
                    model.sendChatMessageShowToast(message: predefinedMessage.text)
                    showingPredefinedMessages = false
                }
                .disabled(predefinedMessage.text.isEmpty)
            }
        }
    }
}

struct PredefinedMessagesView: View {
    let model: Model
    @ObservedObject var chat: SettingsChat
    @ObservedObject var filter: SettingsChatPredefinedMessagesFilter
    @Binding var presentingPredefinedMessages: Bool

    private func filteredMessages() -> [SettingsChatPredefinedMessage] {
        guard filter.blueTag || filter.greenTag || filter.yellowTag || filter.orangeTag || filter.redTag
        else {
            return chat.predefinedMessages
        }
        var messages: [SettingsChatPredefinedMessage] = []
        for message in chat.predefinedMessages {
            var shouldAdd = true
            if filter.blueTag, !message.blueTag {
                shouldAdd = false
            }
            if filter.greenTag, !message.greenTag {
                shouldAdd = false
            }
            if filter.yellowTag, !message.yellowTag {
                shouldAdd = false
            }
            if filter.orangeTag, !message.orangeTag {
                shouldAdd = false
            }
            if filter.redTag, !message.redTag {
                shouldAdd = false
            }
            if shouldAdd {
                messages.append(message)
            }
        }
        return messages
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Filter")
                        Spacer()
                        TagButtonView(tag: SettingsChatPredefinedMessage.tagBlue, enabled: $filter.blueTag)
                        TagButtonView(tag: SettingsChatPredefinedMessage.tagGreen, enabled: $filter.greenTag)
                        TagButtonView(
                            tag: SettingsChatPredefinedMessage.tagYellow,
                            enabled: $filter.yellowTag
                        )
                        TagButtonView(
                            tag: SettingsChatPredefinedMessage.tagOrange,
                            enabled: $filter.orangeTag
                        )
                        TagButtonView(tag: SettingsChatPredefinedMessage.tagRed, enabled: $filter.redTag)
                    }
                }
                Section {
                    List {
                        let items = ForEach(filteredMessages()) { predefinedMessage in
                            PredefinedMessageView(model: model,
                                                  filter: filter,
                                                  predefinedMessage: predefinedMessage,
                                                  showingPredefinedMessages: $presentingPredefinedMessages)
                                .contextMenuDeleteButton(disabled: filter.isEnabled()) {
                                    chat.predefinedMessages.removeAll { $0.id == predefinedMessage.id }
                                }
                        }
                        if filter.isEnabled() {
                            items
                        } else {
                            items
                                .onDelete {
                                    chat.predefinedMessages.remove(atOffsets: $0)
                                }
                                .onMove { froms, to in
                                    chat.predefinedMessages.move(fromOffsets: froms, toOffset: to)
                                }
                        }
                    }
                    Section {
                        TextButtonView("Create") {
                            chat.predefinedMessages.append(SettingsChatPredefinedMessage())
                        }
                    }
                } footer: {
                    if filter.isEnabled() {
                        Text("Cannot move or delete predefined messages when filtering.")
                    } else {
                        SwipeLeftToDeleteHelpView(kind: String(localized: "a predefined message"))
                    }
                }
            }
            .navigationTitle("Predefined messages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                CloseToolbar(presenting: $presentingPredefinedMessages)
            }
        }
    }
}

private struct ControlMenuButtonView: View {
    let model: Model
    @ObservedObject var quickButtonChat: QuickButtonChat

    var body: some View {
        Menu {
            Button {
                model.presentingModeration = true
            } label: {
                Label("Moderation", systemImage: "shield")
            }
            Button {
                model.presentingPredefinedMessages = true
            } label: {
                Label("Predefined messages", systemImage: "list.bullet")
            }
            Section("Activity") {
                Toggle("Show new followers", isOn: Binding(get: {
                    quickButtonChat.showNewFollowerMessage
                }, set: { on in
                    quickButtonChat.showNewFollowerMessage = on
                    model.database.chat.showNewFollowerMessage = on
                }))
                Toggle("Show first-time chatters", isOn: Binding(get: {
                    quickButtonChat.showFirstTimeChatterMessage
                }, set: { on in
                    quickButtonChat.showFirstTimeChatterMessage = on
                    model.database.chat.showFirstTimeChatterMessage = on
                }))
            }
        } label: {
            ChatBarIconView(image: "ellipsis")
        }
        .accessibilityLabel("More")
    }
}

private struct ChatBarIconView: View {
    let image: String
    var isOn = false

    var body: some View {
        Image(systemName: image)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 40, height: 36)
            .background(isOn ? VirlTheme.accentStrong : VirlTheme.tile)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
    }
}

private struct ChatTopBarView: View {
    let model: Model
    @ObservedObject var quickButtonChat: QuickButtonChat
    @ObservedObject var virl: SettingsVirl

    private func segment(title: LocalizedStringKey, isSelected: Bool,
                         action: @escaping () -> Void) -> some View
    {
        Button {
            action()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isSelected ? .white : VirlTheme.soft)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(isSelected ? VirlTheme.accentStrong : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                segment(title: "Chat", isSelected: quickButtonChat.showAllChatMessages) {
                    quickButtonChat.showAllChatMessages = true
                }
                segment(title: "Activity", isSelected: !quickButtonChat.showAllChatMessages) {
                    quickButtonChat.showAllChatMessages = false
                }
            }
            .padding(3)
            .background(VirlTheme.tile)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            NavigationLink {
                VirlVoiceView(model: model, virl: virl, chat: model.database.chat)
                    .virlPanel()
            } label: {
                ChatBarIconView(image: "headphones", isOn: virl.readChat || virl.readActivity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Read aloud")
            NavigationLink {
                VirlAccountsView(model: model, state: model.virlState)
                    .virlPanel()
            } label: {
                ChatBarIconView(image: "person.crop.circle")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Accounts")
            ControlMenuButtonView(model: model, quickButtonChat: quickButtonChat)
        }
        .padding(.horizontal, 8)
    }
}

private struct ChatMessageFieldView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @Binding var message: String

    private func canSend() -> Bool {
        state.account(platform: .twitch) != nil || state.account(platform: .kick) != nil
    }

    private func placeholder() -> String {
        switch (state.account(platform: .twitch), state.account(platform: .kick)) {
        case (.some, .some):
            String(localized: "Message Twitch and Kick")
        case let (.some(account), nil), let (nil, .some(account)):
            String(localized: "Message as \(account.name)")
        default:
            ""
        }
    }

    private func send() {
        let text = message.trim()
        guard !text.isEmpty else {
            return
        }
        model.sendChatMessageShowToast(message: text)
        message = ""
    }

    var body: some View {
        if canSend() {
            HStack(spacing: 8) {
                TextField(text: $message) {
                    Text(placeholder())
                        .foregroundStyle(VirlTheme.soft)
                }
                .submitLabel(.send)
                .onSubmit {
                    send()
                }
                .font(.system(size: 15))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(VirlTheme.tile)
                .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(message.trim().isEmpty ? VirlTheme.tile : VirlTheme.accentStrong)
                        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
                }
                .buttonStyle(.plain)
                .disabled(message.trim().isEmpty)
                .accessibilityLabel("Send")
            }
            .padding(.horizontal, 8)
        } else {
            VirlAccountsBannerView(model: model, state: state)
        }
    }
}

struct QuickButtonChatView: View {
    let model: Model
    @ObservedObject var orientation: Orientation
    @ObservedObject var quickButtonChat: QuickButtonChat
    @State var message: String = ""
    @State var selectedPost: ChatPost?
    @State var linkUrl: URL?

    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                ChatTopBarView(model: model, quickButtonChat: quickButtonChat, virl: model.database.virl)
                VirlPinsView(model: model, pins: model.chatPins, isOnVideo: false)
                    .padding(.horizontal, 8)
                if quickButtonChat.showAllChatMessages {
                    ChatView(model: model,
                             chat: model.quickButtonChat,
                             selectedPost: $selectedPost,
                             linkUrl: $linkUrl)
                } else {
                    ChatAlertsView(
                        model: model,
                        chat: model.quickButtonChatAlerts,
                        quickButtonChat: quickButtonChat,
                        selectedPost: $selectedPost,
                        linkUrl: $linkUrl
                    )
                }
                ChatMessageFieldView(model: model, state: model.virlState, message: $message)
            }
            .padding(.vertical, 8)
            ChatActionButtonsView(model: model,
                                  style: makeChatLineStyle(chat: model.database.chat),
                                  selectedPost: $selectedPost,
                                  linkUrl: $linkUrl)
        }
        .background(VirlTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .quickButtonChatLinkConfirmation(url: $linkUrl)
        .virlChatPins(model: model)
    }
}
