import SwiftUI

private struct OngoingRaidView: View {
    let model: Model
    @ObservedObject var raid: Raid
    @ObservedObject var state: VirlRaidState

    var body: some View {
        if raid.state == .ongoing || raid.state == .cancelling {
            VirlCardView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        ChannelImageView(image: raid.channelImage.isEmpty ? nil : raid.channelImage)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(raid.message)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(state.endsStream
                                ? "Say bye! Your stream ends after the raid."
                                : "Your viewers go over when the bar is full.")
                                .font(.system(size: 12))
                                .foregroundStyle(VirlTheme.soft)
                        }
                        Spacer(minLength: 0)
                    }
                    ProgressView(value: min(raid.progress.progress, raid.progress.goal),
                                 total: max(raid.progress.goal, 1))
                        .tint(VirlTheme.accent)
                    VirlTileButton(title: String(localized: "Cancel raid"), image: "xmark", height: 48) {
                        model.cancelRaid()
                    }
                }
            }
            .transition(.virlBar())
        }
    }
}

private struct ChannelRowView: View {
    let model: Model
    let channel: VirlRaidChannel
    let isEnabled: Bool
    @State private var presentingRaid = false

    private func detail() -> String {
        channel.hasRaidedYou ? String(localized: "Raided you before") : channel.game
    }

    private func raidButton() -> some View {
        Button {
            presentingRaid = true
        } label: {
            Text("Raid")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(VirlTheme.accentStrong)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .confirmationDialog("Send your viewers to \(channel.name)?",
                            isPresented: $presentingRaid,
                            titleVisibility: .visible)
        {
            Button("Raid and end my stream") {
                model.raidFriend(channel: channel, endsStream: true)
            }
            Button("Raid and stay live") {
                model.raidFriend(channel: channel, endsStream: false)
            }
        } message: {
            Text("They go over in about 90 seconds. You can cancel until then.")
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            ChannelImageView(image: channel.image)
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail())
                    .font(.system(size: 13))
                    .foregroundStyle(channel.hasRaidedYou ? VirlTheme.accent : VirlTheme.soft)
                Label(countFormatter.format(channel.viewers), systemImage: "eye")
                    .font(.system(size: 13))
                    .foregroundStyle(VirlTheme.soft)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Button {
                model.toggleRaidFavorite(channel: channel)
            } label: {
                Image(systemName: channel.isFavorite ? "star.fill" : "star")
                    .foregroundStyle(channel.isFavorite ? .yellow : VirlTheme.soft)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(channel.isFavorite ? "Remove from friends" : "Add to friends")
            raidButton()
        }
        .padding(10)
        .background(VirlTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
    }
}

struct VirlRaidView: View {
    let model: Model
    @ObservedObject var state: VirlRaidState
    @ObservedObject var raid: Raid

    private func note() -> LocalizedStringKey? {
        if !model.stream.twitchLoggedIn {
            "Sign in to Twitch under Settings, Accounts to raid."
        } else if let problem = state.problem {
            "\(problem)"
        } else if state.channels.isEmpty, !state.isLoading {
            "Nobody you follow is live right now. Follow your friends on Twitch and they show up here."
        } else {
            nil
        }
    }

    var body: some View {
        VirlPanelView(title: "Raid a friend") {
            OngoingRaidView(model: model, raid: raid, state: state)
            if let note = note() {
                Text(note)
                    .font(.system(size: 13))
                    .foregroundStyle(VirlTheme.soft)
            }
            if state.isLoading, state.channels.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
            VStack(spacing: 8) {
                ForEach(state.channels) { channel in
                    ChannelRowView(model: model,
                                   channel: channel,
                                   isEnabled: raid.state != .ongoing && !state.isStarting && model.isLive)
                }
            }
            if !state.channels.isEmpty {
                Text(model.isLive
                    ? "Tap the star to keep your friends at the top."
                    : "You can raid while you're live. Tap the star to keep your friends at the top.")
                    .font(.system(size: 12))
                    .foregroundStyle(VirlTheme.soft)
            }
        }
        .task {
            while !Task.isCancelled {
                model.loadRaidChannels()
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
    }
}
