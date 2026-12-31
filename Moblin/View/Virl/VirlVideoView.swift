import SwiftUI

struct VirlPausedView: View {
    let model: Model
    @ObservedObject var state: VirlState

    var body: some View {
        ZStack {
            if state.previewPaused {
                ZStack {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                    LinearGradient(colors: [
                        VirlTheme.accentStrong.opacity(0.45),
                        VirlTheme.background.opacity(0.75),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                    VStack(spacing: 8) {
                        VirlLogoView(height: 28)
                            .padding(.bottom, 4)
                        Image(systemName: "pause.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(.white)
                            .frame(width: 64, height: 64)
                            .background(Circle().fill(.black.opacity(0.35)))
                        Text(model.isLive ? "Preview paused. You're still live." : "Preview paused")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    model.flipVirlCamera()
                }
                .onTapGesture {
                    model.setPreviewPaused(on: false)
                }
                .onLongPressGesture(minimumDuration: 0.4) {
                    model.holdPreview()
                }
                .accessibilityAddTraits(.isButton)
                .transition(.opacity)
            }
        }
        .animation(.virlOpen, value: state.previewPaused)
    }
}

private struct VideoNoticeView: View {
    let text: Text
    let image: String

    var body: some View {
        Label {
            text
        } icon: {
            Image(systemName: image)
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
        .padding(10)
        .background(Capsule().fill(.black.opacity(0.6)))
        .transition(.virlBar())
    }
}

struct VirlPrivacyView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @ObservedObject var calls: VirlCalls

    var body: some View {
        VStack(spacing: 6) {
            if state.hidden {
                Button {
                    model.setHideAll(on: false)
                } label: {
                    VideoNoticeView(text: Text("Hidden and muted. Tap to show again"),
                                    image: "eye.slash.fill")
                }
                .buttonStyle(.plain)
            }
            if let notice = calls.notice {
                VideoNoticeView(text: Text(notice), image: "phone.fill")
                    .allowsHitTesting(false)
            }
            if calls.isBlurring, !state.hidden {
                Button {
                    model.setCallBlur(on: false)
                } label: {
                    VideoNoticeView(text: Text("Blurred during your call. Tap to show"),
                                    image: "eye.slash.fill")
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .animation(.virlOpen, value: state.hidden)
        .animation(.virlOpen, value: calls.notice)
        .animation(.virlOpen, value: calls.isBlurring)
    }
}

struct VirlTabBarView: View {
    let model: Model
    let selected: VirlTab?
    var onSelect: ((VirlTab) -> Void)?

    private func select(tab: VirlTab) {
        if let onSelect {
            onSelect(tab)
        } else {
            model.selectVirlTab(tab: tab)
        }
    }

    private func title(tab: VirlTab) -> LocalizedStringKey {
        switch tab {
        case .controls:
            "Controls"
        case .chat:
            "Chat"
        case .toolkit:
            "Toolkit"
        case .settings:
            "Settings"
        }
    }

    private func image(tab: VirlTab) -> String {
        switch tab {
        case .controls:
            "square.grid.2x2.fill"
        case .chat:
            "bubble.left.fill"
        case .toolkit:
            "desktopcomputer"
        case .settings:
            "gearshape.fill"
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(VirlTab.allCases, id: \.self) { tab in
                Button {
                    select(tab: tab)
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: image(tab: tab))
                            .font(.system(size: 17))
                            .frame(height: 20)
                        Text(title(tab: tab))
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(tab == selected ? VirlTheme.accent : VirlTheme.soft)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.easeOut(duration: 0.2), value: selected)
    }
}
