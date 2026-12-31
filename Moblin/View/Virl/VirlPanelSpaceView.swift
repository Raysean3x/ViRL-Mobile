import SwiftUI

struct VirlPanelSpace: Equatable {
    var pages: Set<UUID> = []
    var isTyping = false
    var showsVideo = false

    func isWide() -> Bool {
        isTyping || (!pages.isEmpty && !showsVideo)
    }
}

extension Model {
    func isPanelWide() -> Bool {
        showingPanel != .none && virlPanelSpace.isWide()
    }

    func setPanelTyping(on: Bool) {
        let isTyping = on && ![.none, .chat].contains(showingPanel)
        guard virlPanelSpace.isTyping != isTyping else {
            return
        }
        withAnimation(.easeOut(duration: 0.2)) {
            virlPanelSpace.isTyping = isTyping
        }
    }

    func openWidePage(id: UUID) {
        withAnimation(.easeOut(duration: 0.2)) {
            if virlPanelSpace.pages.isEmpty {
                virlPanelSpace.showsVideo = false
            }
            virlPanelSpace.pages.insert(id)
        }
    }

    func closeWidePage(id: UUID) {
        withAnimation(.easeOut(duration: 0.2)) {
            _ = virlPanelSpace.pages.remove(id)
        }
    }

    func setPanelShowsVideo(on: Bool) {
        if on {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                            to: nil,
                                            from: nil,
                                            for: nil)
        }
        withAnimation(.easeOut(duration: 0.2)) {
            virlPanelSpace.showsVideo = on
            virlPanelSpace.isTyping = false
        }
    }
}

struct VirlPanelSpaceButtonView: View {
    let model: Model
    let isWide: Bool

    var body: some View {
        Button {
            model.setPanelShowsVideo(on: isWide)
        } label: {
            Label(isWide ? "Show video" : "More room",
                  systemImage: isWide ? "video.fill" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(VirlTheme.tile)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct WidePageModifier: ViewModifier {
    let model: Model
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear {
                model.openWidePage(id: id)
            }
            .onDisappear {
                model.closeWidePage(id: id)
            }
    }
}

extension View {
    func virlWidePage(model: Model) -> some View {
        modifier(WidePageModifier(model: model))
    }
}
