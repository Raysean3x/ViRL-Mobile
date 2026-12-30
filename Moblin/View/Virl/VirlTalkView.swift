import SwiftUI

private struct TalkButton: View {
    let title: LocalizedStringKey
    var fill = VirlTheme.tile
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(fill)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private func talkText(voice: VoiceTalkState) -> String {
    if voice.viewersMuted {
        return voice.on ? String(localized: "Just us. Viewers can't hear you.")
            : String(localized: "The talk ended. Viewers can't hear you.")
    }
    guard let room = voice.room else {
        return String(localized: "Connecting")
    }
    let names = room.others().map(\.name)
    guard !names.isEmpty else {
        return String(localized: "Waiting for someone to join")
    }
    let list = names.formatted(.list(type: .and))
    return voice.headphones ? String(localized: "Talking with \(list)")
        : String(localized: "Connect headphones to hear \(list)")
}

struct VirlTalkBarView: View {
    let model: Model
    @ObservedObject var voice: VoiceTalkState

    private func bar(image: String, text: String,
                     @ViewBuilder buttons: @escaping () -> some View) -> some View
    {
        VirlChipView {
            HStack(spacing: 8) {
                Image(systemName: image)
                    .foregroundStyle(voice.viewersMuted ? VirlTheme.bad : VirlTheme.accent)
                    .frame(width: 18)
                Text(text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                buttons()
            }
        }
        .overlay {
            if voice.viewersMuted {
                RoundedRectangle(cornerRadius: VirlTheme.corner)
                    .strokeBorder(VirlTheme.bad, lineWidth: 1.5)
            }
        }
    }

    var body: some View {
        if voice.on || voice.viewersMuted {
            bar(image: voice.viewersMuted ? "lock.fill" : "headphones", text: talkText(voice: voice)) {
                if voice.viewersMuted {
                    TalkButton(title: "Back to viewers", fill: VirlTheme.stop) {
                        model.toggleVoicePrivate()
                    }
                } else if let room = voice.room, !room.others().isEmpty {
                    TalkButton(title: "Just us") {
                        model.toggleVoicePrivate()
                    }
                }
            }
        } else if let invite = voice.invite {
            bar(image: "headphones", text: String(localized: "\(invite.from) wants to talk")) {
                TalkButton(title: "Join", fill: VirlTheme.stop) {
                    model.joinVoiceTalk(invite: invite)
                }
            }
        }
    }
}

struct VirlTalkCardView: View {
    let model: Model
    @ObservedObject var voice: VoiceTalkState

    var body: some View {
        VirlSectionView(title: "Hear each other") {
            VirlCardView {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Talk with them", isOn: Binding(get: {
                        voice.on
                    }, set: { _ in
                        model.toggleVoiceTalk()
                    }))
                    .font(.system(size: 14))
                    if voice.on {
                        Text(talkText(voice: voice))
                            .font(.system(size: 12))
                            .foregroundStyle(voice.viewersMuted ? VirlTheme.bad : VirlTheme.soft)
                    }
                }
                .foregroundStyle(.white)
            }
            Text("""
            You hear each other in your headphones right away, and viewers still hear you both. Tap Just us \
            above your mic to talk without viewers.
            """)
            .font(.system(size: 12))
            .foregroundStyle(VirlTheme.soft)
        }
    }
}
