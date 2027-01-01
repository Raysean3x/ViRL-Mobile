import SwiftUI

private let siteShades: [(hue: Double, opacity: Double)] = [
    (-0.03, 0.18),
    (0.03, 0.42),
    (-0.05, 0.32),
    (0.05, 0.22),
    (0, 0.52),
    (0.02, 0.12),
]

private func siteHue(platform: Platform?) -> Double? {
    switch platform {
    case .twitch:
        0.74
    case .kick:
        0.33
    case .youTube:
        0.98
    default:
        nil
    }
}

@MainActor
private func chatterColor(slots: ChatterSlots?,
                          platform: Platform?,
                          colors: SettingsVirlChatColors) -> (color: Color, opacity: Double)?
{
    guard let slots, colors != .off else {
        return nil
    }
    if colors == .site, let hue = siteHue(platform: platform) {
        let shade = siteShades[slots.site % siteShades.count]
        let shadeHue = (hue + shade.hue + 1).truncatingRemainder(dividingBy: 1)
        return (Color(hue: shadeHue, saturation: 0.75, brightness: 0.9), shade.opacity)
    }
    let hue = Double(slots.different) / Double(ChatterColors.numberOfDifferentSlots)
    return (Color(hue: hue, saturation: 0.75, brightness: 0.9), 0.24)
}

@MainActor
func virlChatterColor(slots: ChatterSlots?, platform: Platform?, colors: SettingsVirlChatColors) -> Color? {
    chatterColor(slots: slots, platform: platform, colors: colors).map { $0.color.opacity($0.opacity) }
}

@MainActor
func virlChatterTint(slots: ChatterSlots?, platform: Platform?, colors: SettingsVirlChatColors) -> Color? {
    chatterColor(slots: slots, platform: platform, colors: colors)?.color
}

struct VirlChatRowModifier: ViewModifier {
    let attention: ChatAttention?
    let chatterColor: Color?

    private func attentionColor() -> Color {
        attention == .mention ? .yellow : VirlTheme.accent
    }

    private func background() -> Color {
        chatterColor ?? attentionColor().opacity(0.1)
    }

    func body(content: Content) -> some View {
        if attention != nil || chatterColor != nil {
            HStack(spacing: 4) {
                content
                Spacer(minLength: 0)
                if let attention {
                    Image(systemName: attention == .mention ? "at" : "questionmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(attentionColor())
                        .padding(.trailing, 6)
                        .accessibilityLabel(attention == .mention ? "Mentions you" : "Question")
                }
            }
            .padding(.vertical, 3)
            .background(background())
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                if attention != nil {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(attentionColor().opacity(0.8), lineWidth: 1.5)
                }
            }
            .padding(.vertical, 1)
        } else {
            content
        }
    }
}

struct VirlChatAttentionSettingsView: View {
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        Section {
            Picker("Color each chatter", selection: $virl.chatColors) {
                ForEach(SettingsVirlChatColors.allCases, id: \.self) {
                    Text($0.toString())
                }
            }
        } footer: {
            VirlHelpView {
                Text("""
                Each person's messages get the same background color. Shades by site uses purple for Twitch, \
                green for Kick and red for YouTube.
                """)
            }
        }
        Section {
            Toggle("Messages that mention me", isOn: $virl.chatMentions)
            Toggle("Questions", isOn: $virl.chatQuestions)
        } header: {
            Text("Make these stand out")
        } footer: {
            Text("Mentions get a yellow outline and questions a purple one.")
        }
    }
}
