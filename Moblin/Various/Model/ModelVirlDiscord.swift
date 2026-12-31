import SwiftUI

private func discordKeychain() -> Keychain {
    Keychain(streamId: "bot", server: "Discord", logPrefix: "discord")
}

@MainActor
class VirlDiscordState: ObservableObject {
    @Published var on = false
    @Published var hasToken = false
    @Published var state: DiscordState?
    @Published var problem: String?
    @Published var headphones = false
    @Published var muted = false
    @Published var deafened = false
    @Published var isSending = false

    func isMuted() -> Bool {
        muted || deafened
    }

    func isInChannel() -> Bool {
        state?.step == .joining || state?.step == .joined
    }

    func people() -> [DiscordPerson] {
        state?.people ?? []
    }
}

private func discordProblemText(problem: String) -> String {
    switch problem {
    case "token":
        String(
            localized: "Discord didn't accept that token. Reset it on Discord's site and paste the new one."
        )
    case "refused":
        String(localized: "Discord refused the connection. Try again later.")
    case "removed":
        String(localized: "Your bot was taken out of the channel.")
    case "join":
        String(localized: "Couldn't join. Check that your bot may see, join and speak in that channel.")
    case "encryption":
        String(localized: "Discord changed how calls are protected. ViRL Mobile needs an update.")
    case "network":
        String(localized: "Can't reach Discord. Still trying.")
    default:
        String(localized: "Discord stopped working. Turn it off and on again.")
    }
}

extension Model {
    func loadDiscord() {
        discord.hasToken = discordKeychain().load() != nil
    }

    func setDiscordToken(token: String) {
        let token = token.trim()
        guard !token.isEmpty else {
            return
        }
        discordKeychain().store(value: token)
        discord.hasToken = true
        startDiscord()
    }

    func removeDiscordToken() {
        stopDiscord()
        discordKeychain().remove()
        discord.hasToken = false
        database.virl.discord = .init()
        storeSettings()
    }

    func startDiscord() {
        guard isDiscordAvailable, let token = discordKeychain().load() else {
            return
        }
        withAnimation(.virlOpen) {
            discord.on = true
            discord.state = nil
        }
        discord.problem = nil
        discord.muted = false
        discord.deafened = false
        discordCall.delegate = self
        updateIsBluetoothAudioOutput()
        discord.headphones = isBluetoothAudioOutput
        discordCall.start(token: token, plays: discord.headphones)
        discordCall.setVolume(volume: database.virl.discord.volume)
        discordCall.setNoise(noise: database.virl.discord.noise)
        updateDiscordSound()
    }

    func stopDiscord() {
        discordCall.stop()
        withAnimation(.virlOpen) {
            discord.on = false
            discord.state = nil
            discord.isSending = false
        }
        updateDiscordSound()
    }

    func joinDiscord(server: String, channel: String) {
        guard let serverId = UInt64(server), let channelId = UInt64(channel) else {
            return
        }
        database.virl.discord.server = server
        database.virl.discord.channel = channel
        storeSettings()
        discord.problem = nil
        discordCall.join(server: serverId, channel: channelId)
        if !discord.headphones {
            makeWarningToast(title: String(localized: "Connect headphones to hear them"),
                             subTitle: String(localized: "On the speaker, viewers would hear an echo."))
        }
    }

    func leaveDiscord() {
        discordCall.leave()
    }

    func setDiscordViewersHear(on: Bool) {
        database.virl.discord.viewersHear = on
        storeSettings()
        updateDiscordSound()
    }

    func setDiscordVolume(volume: Float) {
        database.virl.discord.volume = volume
        discordCall.setVolume(volume: volume)
    }

    func setDiscordNoise(noise: SettingsVirlDiscordNoise) {
        database.virl.discord.noise = noise
        storeSettings()
        discordCall.setNoise(noise: noise)
    }

    func setDiscordOverlay(overlay: SettingsVirlDiscordOverlay) {
        database.virl.discord.overlay = overlay
        storeSettings()
    }

    func setDiscordJoinSounds(on: Bool) {
        database.virl.discord.joinSounds = on
        storeSettings()
        if on {
            discordCall.playChime(isJoining: true)
        }
    }

    private func playDiscordChime(before: DiscordState?, after: DiscordState) {
        guard database.virl.discord.joinSounds, before?.step == .joined, after.step == .joined,
              before?.channel == after.channel
        else {
            return
        }
        let old = Set((before?.people ?? []).map(\.id))
        let new = Set((after.people ?? []).map(\.id))
        if !new.subtracting(old).isEmpty {
            discordCall.playChime(isJoining: true)
        } else if !old.subtracting(new).isEmpty {
            discordCall.playChime(isJoining: false)
        }
    }

    func toggleDiscordMuted() {
        if discord.deafened {
            setDiscordQuiet(muted: false, deafened: false)
        } else {
            setDiscordQuiet(muted: !discord.muted, deafened: false)
        }
    }

    func toggleDiscordDeafened() {
        setDiscordQuiet(muted: discord.muted, deafened: !discord.deafened)
    }

    private func setDiscordQuiet(muted: Bool, deafened: Bool) {
        let wasDeafened = discord.deafened
        discord.muted = muted
        discord.deafened = deafened
        discordCall.setQuiet(muted: discord.isMuted(), deafened: deafened)
        if wasDeafened != deafened {
            discordCall.setPlays(on: discord.headphones && !deafened)
        }
        updateDiscordSound()
    }

    func updateDiscordSound() {
        let isInChannel = discord.on && discord.isInChannel()
        if let button = getQuickButton(type: .discord), button.isOn != isInChannel {
            setQuickButton(type: .discord, isOn: isInChannel)
        }
        let isSharing = database.virl.discord.viewersHear && !voice.viewersMuted && !discord.deafened
        discordCall.setSends(on: isInChannel && !audio.muted && !discord.isMuted())
        discordCall.setShares(on: isInChannel && isSharing)
    }

    func updateDiscordHeadphones() {
        discord.headphones = isBluetoothAudioOutput
        if discord.on {
            discordCall.setPlays(on: discord.headphones && !discord.deafened)
        }
    }

    private func setDiscordState(state: DiscordState) {
        let wasInChannel = discord.isInChannel()
        let hadProblem = discord.state?.problem
        let isOpening = discord.state?.step != state.step
        playDiscordChime(before: discord.state, after: state)
        withAnimation(isOpening ? .virlOpen : nil) {
            discord.state = state
        }
        if wasInChannel != discord.isInChannel() {
            updateDiscordSound()
        }
        guard state.problem != hadProblem else {
            return
        }
        discord.problem = state.problem.map { discordProblemText(problem: $0) }
        if let problem = discord.problem, wasInChannel {
            makeErrorToast(title: String(localized: "Discord"), subTitle: problem)
        }
    }
}

extension Model: DiscordCallDelegate {
    nonisolated func discordCallSending(on: Bool) {
        DispatchQueue.main.async {
            self.discord.isSending = on && self.discord.on
        }
    }

    nonisolated func discordCallState(state: DiscordState) {
        DispatchQueue.main.async {
            guard self.discord.on else {
                return
            }
            self.setDiscordState(state: state)
        }
    }
}
