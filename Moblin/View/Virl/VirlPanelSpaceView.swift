import SwiftUI

private let pushNanoseconds: UInt64 = 500_000_000

struct VirlWidePage: Identifiable {
    let id: UUID
    let goBack: (() -> Void)?
}

struct VirlPanelSpace {
    var pages: [VirlWidePage] = []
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
        withAnimation(.virlOpen) {
            virlPanelSpace.isTyping = isTyping
        }
    }

    func openWidePage(page: VirlWidePage) {
        withAnimation(.virlOpen) {
            if virlPanelSpace.pages.isEmpty {
                virlPanelSpace.showsVideo = false
            }
            virlPanelSpace.pages.removeAll { $0.id == page.id }
            virlPanelSpace.pages.append(page)
        }
    }

    func closeWidePage(id: UUID) {
        withAnimation(.virlOpen) {
            virlPanelSpace.pages.removeAll { $0.id == id }
        }
    }

    func setPanelShowsVideo(on: Bool) {
        if on {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                            to: nil,
                                            from: nil,
                                            for: nil)
        }
        withAnimation(.virlOpen) {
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

struct VirlPanelBackButtonView: View {
    let goBack: () -> Void

    var body: some View {
        Button(action: goBack) {
            Label("Back", systemImage: "chevron.left")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(VirlTheme.tile)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .transition(.virlBar())
    }
}

private struct WidePageModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented
    let model: Model
    @State private var id = UUID()
    @State private var isOpen = false

    private func open() async {
        try? await Task.sleep(nanoseconds: pushNanoseconds)
        guard !Task.isCancelled else {
            return
        }
        let goBack: (() -> Void)? = isPresented ? { dismiss() } : nil
        model.openWidePage(page: VirlWidePage(id: id, goBack: goBack))
        isOpen = goBack != nil
    }

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(isOpen)
            .task {
                await open()
            }
            .onDisappear {
                isOpen = false
                model.closeWidePage(id: id)
            }
    }
}

extension View {
    func virlWidePage(model: Model) -> some View {
        modifier(WidePageModifier(model: model))
    }
}
