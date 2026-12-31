import SwiftUI

private let pinCheckNanoseconds: UInt64 = 30_000_000_000
private let pollFoldNanoseconds: UInt64 = 9_000_000_000
private let pollEndNanoseconds: UInt64 = 12_000_000_000

private struct CardModifier: ViewModifier {
    let isOnVideo: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isOnVideo ? Color.black.opacity(0.6) : VirlTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            .transition(.virlBar())
    }
}

private struct CloseView: View {
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -7)
        .padding(.trailing, -8)
        .accessibilityLabel(label)
    }
}

private struct PinCardView: View {
    let model: Model
    let pin: ChatPin
    let isOnVideo: Bool
    @State private var isExpanded = false
    @State private var presentingUnpin = false

    private func close() {
        if pin.isForEveryone {
            presentingUnpin = true
        } else {
            model.hidePin(pin: pin)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "pin.fill")
                .font(.system(size: 11))
                .foregroundStyle(pin.isForEveryone ? VirlTheme.accent : VirlTheme.soft)
                .padding(.top, 2)
                .accessibilityLabel(pin.isForEveryone ? "Pinned for everyone" : "Pinned for you")
            Text("\(Text(pin.name).bold()) \(pin.text)")
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .lineLimit(isExpanded ? 8 : (isOnVideo ? 1 : 2))
            Spacer(minLength: 0)
            CloseView(label: "Unpin", action: close)
        }
        .modifier(CardModifier(isOnVideo: isOnVideo))
        .onTapGesture {
            withAnimation(.virlOpen) {
                isExpanded.toggle()
            }
        }
        .confirmationDialog("Pinned message", isPresented: $presentingUnpin) {
            Button("Unpin for everyone", role: .destructive) {
                model.unpinForEveryone(pin: pin)
            }
            Button("Hide it for me") {
                model.hidePin(pin: pin)
            }
        }
    }
}

struct VirlPinsView: View {
    let model: Model
    @ObservedObject var pins: ChatPins
    let isOnVideo: Bool

    var body: some View {
        if let pin = pins.everyone {
            PinCardView(model: model, pin: pin, isOnVideo: isOnVideo)
        }
        if let pin = pins.mine {
            PinCardView(model: model, pin: pin, isOnVideo: isOnVideo)
        }
    }
}

struct VirlPollCardView: View {
    let model: Model
    @ObservedObject var poll: TwitchPoll
    @ObservedObject var message: BannerMessage
    @State private var isFolded = false

    private func fraction(choice: TwitchPollChoice) -> Double {
        poll.totalVotes > 0 ? Double(choice.votes) / Double(poll.totalVotes) : 0
    }

    private func leader() -> TwitchPollChoice? {
        poll.totalVotes > 0 ? poll.choices.max { $0.votes < $1.votes } : nil
    }

    private func choiceRow(choice: TwitchPollChoice) -> some View {
        let fraction = fraction(choice: choice)
        let isLeading = leader()?.votes == choice.votes
        return HStack(spacing: 6) {
            Text(choice.title)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(formatPercentage(fraction))
                .monospacedDigit()
        }
        .font(.system(size: 11, weight: isLeading ? .semibold : .regular))
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .frame(height: 20)
        .background {
            GeometryReader { metrics in
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.1)
                    Rectangle()
                        .fill(isLeading ? VirlTheme.accentStrong : Color.white.opacity(0.16))
                        .frame(width: metrics.size.width * fraction)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .animation(.virlOpen, value: choice.votes)
    }

    private func card() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(VirlTheme.accent)
                Text(poll.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(isFolded ? 1 : 2)
                Spacer(minLength: 0)
                CloseView(label: "Hide poll") {
                    withAnimation(.virlOpen) {
                        model.removeTwitchPoll()
                    }
                }
            }
            if !isFolded {
                ForEach(poll.choices) { choice in
                    choiceRow(choice: choice)
                }
            }
            HStack(spacing: 6) {
                if isFolded, let leader = leader() {
                    Text("\(leader.title) \(formatPercentage(fraction(choice: leader)))")
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(message.text)
                    .foregroundStyle(VirlTheme.soft)
                    .monospacedDigit()
            }
            .font(.system(size: 11))
        }
        .foregroundStyle(.white)
        .modifier(CardModifier(isOnVideo: true))
        .onTapGesture {
            withAnimation(.virlOpen) {
                isFolded.toggle()
            }
        }
        .task(id: poll.state) {
            await settle()
        }
    }

    private func settle() async {
        if poll.state == .completed {
            withAnimation(.virlOpen) {
                isFolded = false
            }
            try? await Task.sleep(nanoseconds: pollEndNanoseconds)
            if !Task.isCancelled {
                withAnimation(.virlOpen) {
                    model.removeTwitchPoll()
                }
            }
        } else {
            try? await Task.sleep(nanoseconds: pollFoldNanoseconds)
            if !Task.isCancelled {
                withAnimation(.virlOpen) {
                    isFolded = true
                }
            }
        }
    }

    var body: some View {
        if poll.state != .idle {
            card()
        }
    }
}

private struct PinDialogModifier: ViewModifier {
    let model: Model
    @ObservedObject var pins: ChatPins

    func body(content: Content) -> some View {
        content
            .confirmationDialog(pins.asking?.displayName ?? "", isPresented: Binding(get: {
                pins.asking != nil
            }, set: { on in
                if !on {
                    pins.asking = nil
                }
            }), titleVisibility: .visible, presenting: pins.asking) { post in
                if model.canWelcome(post: post) {
                    Button("Say welcome in chat") {
                        model.welcomeChatter(post: post)
                    }
                }
                if model.canPinForEveryone(post: post) {
                    Button("Pin for everyone on Twitch") {
                        model.pinForEveryone(post: post)
                    }
                }
                Button("Pin just for me") {
                    model.pinForMe(post: post)
                }
            } message: { post in
                Text(post.text())
            }
            .task {
                while !Task.isCancelled {
                    model.updateTwitchPin()
                    try? await Task.sleep(nanoseconds: pinCheckNanoseconds)
                }
            }
    }
}

extension View {
    func virlChatPins(model: Model) -> some View {
        modifier(PinDialogModifier(model: model, pins: model.chatPins))
    }
}
