import SwiftUI

private let pulseSeconds = 0.8

private extension SettingsVirlActivity {
    func image() -> String {
        switch self {
        case .follow:
            "heart.fill"
        case .subscription:
            "star.fill"
        case .gift:
            "gift.fill"
        case .bits:
            "diamond.fill"
        case .raid:
            "person.2.fill"
        case .reward:
            "ticket.fill"
        case .other:
            "bell.fill"
        }
    }

    func color() -> Color {
        switch self {
        case .follow:
            Color(red: 1, green: 0.35, blue: 0.4)
        case .subscription:
            Color(red: 0.66, green: 0.44, blue: 1)
        case .gift:
            Color(red: 1, green: 0.44, blue: 0.68)
        case .bits:
            Color(red: 0.22, green: 0.78, blue: 0.75)
        case .raid:
            Color(red: 1, green: 0.7, blue: 0.25)
        case .reward:
            Color(red: 0.36, green: 0.62, blue: 1)
        case .other:
            Color(red: 0.6, green: 0.6, blue: 0.68)
        }
    }
}

private func ago(date: Date, now: Date) -> String {
    let minutes = Int(now.timeIntervalSince(date) / 60)
    return if minutes < 1 {
        String(localized: "now")
    } else if minutes < 60 {
        String(localized: "\(minutes)m")
    } else {
        String(localized: "\(minutes / 60)h")
    }
}

private struct ItemIconView: View {
    let kind: SettingsVirlActivity

    var body: some View {
        Image(systemName: kind.image())
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 26, height: 26)
            .background(Circle().fill(kind.color()))
    }
}

private struct ItemTextView: View {
    let item: VirlActivityItem

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if !item.user.isEmpty {
                Text(item.user)
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
            }
            Text(item.text)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 1, y: 1)
    }
}

private struct ItemRowView: View {
    let item: VirlActivityItem
    let now: Date

    var body: some View {
        HStack(spacing: 9) {
            ItemIconView(kind: item.kind)
            ItemTextView(item: item)
            Spacer(minLength: 0)
            Text(ago(date: item.date, now: now))
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.vertical, 5)
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [.clear, item.kind.color().opacity(0.26)],
                                     startPoint: .leading,
                                     endPoint: .trailing))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ItemsView: View {
    @ObservedObject var activity: VirlActivityState

    private func list() -> some View {
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                TimelineView(.periodic(from: .now, by: 20)) { context in
                    LazyVStack(spacing: 4) {
                        ForEach(activity.items) { item in
                            ItemRowView(item: item, now: context.date)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                }
                .padding(.top, 26)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                reader.scrollTo(activity.items.last?.id, anchor: .bottom)
            }
            .onChange(of: activity.items.last?.id) { id in
                withAnimation(.virlOpen) {
                    reader.scrollTo(id, anchor: .bottom)
                }
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if activity.items.isEmpty {
                Text("Follows, subs and raids show up here")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.trailing)
                    .padding(.trailing, 4)
            } else {
                list()
            }
        }
        .padding(.leading, 22)
        .padding(.trailing, 6)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .background {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.55), location: 0.4),
                .init(color: .black.opacity(0.7), location: 1),
            ], startPoint: .leading, endPoint: .trailing)
        }
        .mask {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.16),
                .init(color: .black, location: 0.96),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
    }
}

private struct PulsingBellView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let missed: Int
    let isStill: Bool
    @State private var isHigh = false

    var body: some View {
        if missed > 0, !isStill, !reduceMotion {
            VirlTabBadgeView(image: "bell.fill", count: missed)
                .scaleEffect(isHigh ? 1.18 : 0.96)
                .shadow(color: VirlTheme.accent, radius: isHigh ? 9 : 0)
                .background {
                    Circle()
                        .fill(VirlTheme.accent.opacity(isHigh ? 0.55 : 0.1))
                        .frame(width: 44, height: 44)
                        .blur(radius: 8)
                }
                .animation(.easeInOut(duration: pulseSeconds).repeatForever(autoreverses: true),
                           value: isHigh)
                .onAppear {
                    isHigh = true
                }
                .onDisappear {
                    isHigh = false
                }
        } else {
            VirlTabBadgeView(image: missed > 0 ? "bell.fill" : "bell", count: missed)
        }
    }
}

private struct PopupView: View {
    let item: VirlActivityItem
    @State private var isGlowing = true

    var body: some View {
        HStack(spacing: 9) {
            ItemIconView(kind: item.kind)
            ItemTextView(item: item)
        }
        .padding(.vertical, 7)
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .background {
            Capsule()
                .fill(.black.opacity(0.72))
                .background(Capsule().fill(item.kind.color().opacity(0.35)))
        }
        .overlay {
            Capsule()
                .strokeBorder(item.kind.color().opacity(isGlowing ? 1 : 0.45), lineWidth: 1.5)
        }
        .shadow(color: item.kind.color().opacity(isGlowing ? 0.9 : 0), radius: isGlowing ? 16 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: 1.4).delay(0.25)) {
                isGlowing = false
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct VirlFullscreenActivityView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var activity: VirlActivityState
    @ObservedObject var state: VirlState
    let panels: FullscreenPanels

    private func setOpen(on: Bool) {
        model.setFullscreenActivity(on: on, isAlone: !panels.areSideBySide)
    }

    private func transition() -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.2, anchor: .trailing)
            .combined(with: .offset(x: 30))
            .combined(with: .opacity)
    }

    private func popup() -> some View {
        ZStack(alignment: .trailing) {
            if let item = activity.popup, !virl.fullscreenActivity {
                PopupView(item: item)
                    .frame(maxWidth: 260, alignment: .trailing)
                    .id(item.id)
                    .onTapGesture {
                        withAnimation(.virlOpen) {
                            setOpen(on: true)
                        }
                    }
                    .transition(transition())
            }
        }
        .padding(.trailing, 36)
        .frame(height: panels.height)
        .padding(.bottom, panels.bottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    var body: some View {
        ZStack {
            VirlSlideOverView(edge: .trailing,
                              panels: panels,
                              isOpen: Binding(get: {
                                  virl.fullscreenActivity
                              }, set: { on in
                                  setOpen(on: on)
                              }),
                              label: "Stream activity")
            {
                ItemsView(activity: activity)
            } tab: {
                PulsingBellView(missed: activity.missed, isStill: state.powerSaving)
            }
            popup()
        }
        .onAppear {
            if virl.fullscreenActivity {
                model.seeActivity()
            }
        }
    }
}
