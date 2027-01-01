import Foundation

private let soundGapSeconds = 2.0
private let speechDelaySeconds = 0.7

@MainActor
class VirlSupportSounds {
    var players: [SettingsVirlActivity: AudioPlayer] = [:]
    var next: SettingsVirlActivity?
    var isResting = false
    let timer = MainTimer()
}

extension SettingsVirlActivity {
    func notes() -> [Double]? {
        switch self {
        case .subscription:
            [880, 1108.73]
        case .gift:
            [523.25, 659.25, 783.99, 1046.5]
        case .bits:
            [1318.5, 1760]
        case .raid:
            [392, 392, 587.33]
        case .follow, .reward, .other:
            nil
        }
    }
}

extension Model {
    func playSupportSound(activity: SettingsVirlActivity) -> Bool {
        guard database.virl.supportSounds, isBluetoothAudioOutput, activity.notes() != nil else {
            return false
        }
        guard !supportSounds.isResting else {
            supportSounds.next = activity
            return false
        }
        startSupportSound(activity: activity)
        supportSounds.isResting = true
        supportSounds.timer.startSingleShot(timeout: soundGapSeconds) { [weak self] in
            self?.supportSoundRested()
        }
        return true
    }

    func startSupportSound(activity: SettingsVirlActivity) {
        guard let notes = activity.notes() else {
            return
        }
        let player = supportSounds
            .players[activity] ?? (try? AudioPlayer(data: makeSupportChime(notes: notes)))
        supportSounds.players[activity] = player
        player?.setVolume(volume: database.virl.supportSoundVolume)
        player?.play()
    }

    func sayAfterSound(isPlaying: Bool, user: String, message: String) {
        guard isPlaying else {
            chatTextToSpeech.sayActivity(user: user, message: message)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + speechDelaySeconds) {
            self.chatTextToSpeech.sayActivity(user: user, message: message)
        }
    }

    private func supportSoundRested() {
        supportSounds.isResting = false
        if let next = supportSounds.next {
            supportSounds.next = nil
            _ = playSupportSound(activity: next)
        }
    }
}
