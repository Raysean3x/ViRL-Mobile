import SwiftUI

private let maximumShown = 6

private struct OverlayPersonView: View {
    let name: String
    let avatar: String?
    let isTalking: Bool
    let isMuted: Bool

    private func shortName() -> String {
        name.count > 16 ? "\(name.prefix(15))…" : name
    }

    private func picture() -> some View {
        ZStack {
            Circle()
                .fill(VirlTheme.tile)
            Text(String(name.prefix(1)).uppercased())
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
            if let avatar, let url = URL(string: avatar) {
                CacheAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    Color.clear
                }
            }
        }
        .frame(width: 24, height: 24)
        .clipShape(Circle())
        .overlay {
            Circle()
                .strokeBorder(isTalking ? VirlTheme.good : .clear, lineWidth: 2)
                .padding(-2)
        }
        .overlay(alignment: .bottomTrailing) {
            if isMuted {
                Image(systemName: "mic.slash.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(.white)
                    .padding(2)
                    .background(Circle().fill(VirlTheme.stop))
                    .offset(x: 3, y: 3)
            }
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            picture()
            if isTalking {
                Text(shortName())
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .transition(.opacity)
            }
        }
        .padding(3)
        .padding(.trailing, isTalking ? 6 : 0)
        .background(Capsule().fill(.black.opacity(isTalking ? 0.55 : 0)))
        .opacity(isTalking ? 1 : 0.6)
        .animation(.virlOpen, value: isTalking)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(isTalking ? "Talking" : "")
    }
}

struct VirlDiscordOverlayView: View {
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var discord: VirlDiscordState

    private func isShown(isTalking: Bool) -> Bool {
        virl.discord.overlay == .everyone || isTalking
    }

    private func people() -> [DiscordPerson] {
        discord.people().filter { isShown(isTalking: $0.talking) }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if virl.discord.overlay != .off, discord.on, discord.state?.step == .joined {
                VStack(alignment: .leading, spacing: 3) {
                    if isShown(isTalking: discord.isSending) {
                        OverlayPersonView(name: String(localized: "You"),
                                          avatar: nil,
                                          isTalking: discord.isSending,
                                          isMuted: discord.isMuted())
                            .transition(.virlBar())
                    }
                    ForEach(people().prefix(maximumShown)) { person in
                        OverlayPersonView(name: person.name,
                                          avatar: person.avatar,
                                          isTalking: person.talking,
                                          isMuted: false)
                            .transition(.virlBar())
                    }
                    if people().count > maximumShown {
                        Text(String("+\(people().count - maximumShown)"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(.leading, 8)
                    }
                }
                .padding(.leading, 8)
                .padding(.top, 44)
                .animation(.virlOpen, value: people().map(\.id))
                .animation(.virlOpen, value: discord.isSending)
                .transition(.opacity)
            }
        }
        .animation(.virlOpen, value: discord.state?.step)
        .allowsHitTesting(false)
    }
}
