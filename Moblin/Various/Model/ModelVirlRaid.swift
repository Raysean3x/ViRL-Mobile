import SwiftUI

private let lateRaidSeconds = 115.0
private let endAfterRaidNanoseconds: UInt64 = 4_000_000_000

struct VirlRaidChannel: Identifiable, Equatable {
    let id: String
    let name: String
    let login: String
    let game: String
    let title: String
    let viewers: Int
    var image: String?
    var isFavorite: Bool
    let hasRaidedYou: Bool
}

@MainActor
class VirlRaidState: ObservableObject {
    @Published var channels: [VirlRaidChannel] = []
    @Published var isLoading = false
    @Published var problem: String?
    @Published var endsStream = false
    @Published var isStarting = false
    let lateTimer = MainTimer()
}

func sortRaidChannels(_ channels: [VirlRaidChannel]) -> [VirlRaidChannel] {
    func rank(_ channel: VirlRaidChannel) -> Int {
        channel.isFavorite ? 0 : channel.hasRaidedYou ? 1 : 2
    }
    return channels.sorted {
        (rank($0), $0.viewers, $0.name) < (rank($1), $1.viewers, $1.name)
    }
}

extension Model {
    func showRaidPage() {
        if showingPanel != .raid {
            toggleShowingPanel(type: nil, panel: .raid)
        }
    }

    func loadRaidChannels() {
        guard stream.twitchLoggedIn, !virlRaid.isLoading else {
            return
        }
        virlRaid.isLoading = true
        virlRaid.problem = nil
        getTwitchFollowedStreams(stream: stream) { result in
            self.virlRaid.isLoading = false
            switch result {
            case let .success(streams):
                self.setRaidChannels(streams: streams)
            case .authError:
                self.virlRaid.problem = String(localized: "Sign in to Twitch again under Accounts.")
            case .error:
                self.virlRaid.problem = String(localized: "Couldn't get the list from Twitch.")
            }
        }
    }

    func toggleRaidFavorite(channel: VirlRaidChannel) {
        if channel.isFavorite {
            database.virl.raidFriends.removeAll { $0 == channel.id }
        } else {
            database.virl.raidFriends.append(channel.id)
        }
        let channels = virlRaid.channels.map { other in
            var other = other
            other.isFavorite = database.virl.raidFriends.contains(other.id)
            return other
        }
        withAnimation(.virlOpen) {
            virlRaid.channels = sortRaidChannels(channels)
        }
    }

    func raidFriend(channel: VirlRaidChannel, endsStream: Bool) {
        guard !virlRaid.isStarting else {
            return
        }
        virlRaid.isStarting = true
        startRaidTwitchChannel(channelId: channel.id) { result in
            self.virlRaid.isStarting = false
            guard result.isSuccessful() else {
                self.makeErrorToast(title: String(localized: "Couldn't raid \(channel.name)"),
                                    subTitle: String(localized: "They may not be taking raids right now."))
                return
            }
            if self.raid.state != .ongoing {
                self.twitchRaidStarted(channelLogin: channel.login, channelName: channel.name)
            }
            self.virlRaid.endsStream = endsStream
            self.virlRaid.lateTimer.startSingleShot(timeout: lateRaidSeconds) { [weak self] in
                self?.raidIsLate()
            }
        }
    }

    func cancelRaid() {
        virlRaid.endsStream = false
        cancelRaidTwitchChannel { result in
            if result.isSuccessful() {
                self.twitchRaidCancelled()
            } else {
                self.makeErrorToast(title: String(localized: "Couldn't cancel the raid"))
            }
        }
    }

    func raidFinished(isCompleted: Bool) {
        virlRaid.lateTimer.stop()
        let endsStream = virlRaid.endsStream && isCompleted
        virlRaid.endsStream = false
        guard endsStream else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: endAfterRaidNanoseconds)
            endStreamEverywhere()
        }
    }

    private func raidIsLate() {
        guard raid.state == .ongoing else {
            return
        }
        raid.state = .idle
        guard virlRaid.endsStream else {
            return
        }
        virlRaid.endsStream = false
        makeWarningToast(title: String(localized: "Check if your raid went through"),
                         subTitle: String(localized: "Your stream is still live. End it when you're ready."),
                         vibrate: true)
    }

    private func endStreamEverywhere() {
        if isSendingToObs() {
            sendToolkitOrder(["do": "stream", "on": "no"])
        }
        _ = stopStream()
    }

    private func setRaidChannels(streams: [TwitchApiStreamData]) {
        let raidedYou = Set(stream.twitchRaidsReceived.map(\.channelId))
        let images = Dictionary(virlRaid.channels.map { ($0.id, $0.image) }, uniquingKeysWith: { $1 })
        let channels = streams.map {
            VirlRaidChannel(id: $0.user_id,
                            name: $0.user_name,
                            login: $0.user_login ?? $0.user_name.lowercased(),
                            game: $0.game_name,
                            title: $0.title,
                            viewers: $0.viewer_count,
                            image: images[$0.user_id] ?? nil,
                            isFavorite: database.virl.raidFriends.contains($0.user_id),
                            hasRaidedYou: raidedYou.contains($0.user_id))
        }
        withAnimation(.virlOpen) {
            virlRaid.channels = sortRaidChannels(channels)
        }
        getTwitchUsers(stream: stream, userIds: channels.map(\.id)) { users in
            for user in users ?? [] {
                if let index = self.virlRaid.channels.firstIndex(where: { $0.id == user.id }) {
                    self.virlRaid.channels[index].image = user.profile_image_url
                }
            }
        }
    }
}
