import SwiftUI

private let latestPostId = "latest"

private struct LatestPostView: View {
    let onLatestAppear: () -> Void
    let onLatestDisappear: () -> Void
    let onShown: () -> Void

    var body: some View {
        Color.clear
            .onAppear {
                onShown()
                DispatchQueue.main.async {
                    onLatestAppear()
                }
            }
            .onDisappear {
                onLatestDisappear()
            }
            .frame(height: 1)
            .id(latestPostId)
    }
}

struct ChatScrollView<Row: View>: View {
    @ObservedObject var chat: ChatProvider
    let newMessagesAtTop: Bool
    let mirrored: Bool
    var onLatestAppear: () -> Void = {}
    var onLatestDisappear: () -> Void = {}
    @ViewBuilder let row: (ChatPost) -> Row

    var body: some View {
        let scaleY: CGFloat = newMessagesAtTop ? 1 : -1
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    LatestPostView(onLatestAppear: {
                        guard chat.numberOfLatestShowing > 0 else {
                            return
                        }
                        onLatestAppear()
                    }, onLatestDisappear: {
                        chat.numberOfLatestShowing -= 1
                        guard chat.numberOfLatestShowing == 0 else {
                            return
                        }
                        onLatestDisappear()
                    }, onShown: {
                        chat.numberOfLatestShowing += 1
                    })
                    ForEach(chat.posts.reversed()) { post in
                        row(post)
                            .scaleEffect(y: scaleY)
                    }
                }
            }
            .scaleEffect(x: mirrored ? -1 : 1, y: scaleY)
            .chatScrollEdgeEffectHidden()
            .onChange(of: chat.interactiveChat) { _ in
                proxy.scrollTo(latestPostId, anchor: .top)
            }
            .onChange(of: chat.triggerScrollToBottom) { _ in
                proxy.scrollTo(latestPostId, anchor: .top)
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func chatScrollEdgeEffectHidden() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden()
        } else {
            self
        }
    }
}
