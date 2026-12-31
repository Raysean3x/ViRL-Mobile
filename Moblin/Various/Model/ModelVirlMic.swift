import AVFAudio
import UIKit

extension SettingsMicsMic {
    func isHeadset() -> Bool {
        isAudioSession() && !isBuiltin()
    }

    func virlName() -> String {
        isBuiltin() ? String(localized: "iPhone mic") : name
    }

    func virlImage() -> String {
        if isBuiltin() {
            "iphone"
        } else if name.localizedCaseInsensitiveContains("airpods") {
            "airpods"
        } else {
            "mic.fill"
        }
    }
}

extension Model {
    func toggleMuteByHand() {
        toggleMute()
        setQuickButton(type: .mute, isOn: audio.muted)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func holdPreview() {
        guard !virlState.hidden else {
            return
        }
        toggleMuteByHand()
    }

    func connectedHeadsetIds() -> Set<String> {
        Set(database.mics.mics.filter { $0.isHeadset() && $0.connected }.map(\.id))
    }

    func rememberMicChoice(mic: SettingsMicsMic) {
        let virl = database.virl
        if mic.isHeadset() {
            virl.skippedMics.removeAll { $0 == mic.id }
        } else {
            for id in connectedHeadsetIds() where !virl.skippedMics.contains(id) {
                virl.skippedMics.append(id)
            }
        }
    }

    func findHeadset(among ids: Set<String>, betterThan other: SettingsMicsMic) -> SettingsMicsMic? {
        guard database.mics.autoSwitch, !database.debug.audioMixer, !isMac(), !isChatPhone(),
              other == noMic || other.isAudioSession()
        else {
            return nil
        }
        let skipped = database.virl.skippedMics
        return database.mics.mics.first {
            ids.contains($0.id) && $0.isHeadset() && $0.connected && !skipped.contains($0.id)
                && getMicPriority(mic: $0) > getMicPriority(mic: other)
        }
    }

    func useNewHeadset(before: Set<String>) {
        let new = connectedHeadsetIds().subtracting(before)
        guard !new.isEmpty, let headset = findHeadset(among: new, betterThan: mic.current) else {
            return
        }
        defaultMic = headset
        guard getSelectedScene()?.overrideMic != true else {
            return
        }
        selectMic(mic: headset)
    }

    func updateHeardMic() {
        processorControlQueue.async {
            let uid = AVAudioSession.sharedInstance().currentRoute.inputs.first?.uid
            DispatchQueue.main.async {
                self.setHeardMic(inputUid: uid)
            }
        }
    }

    private func setHeardMic(inputUid: String?) {
        let current = mic.current
        var heard = current
        if current.isAudioSession(), let inputUid, inputUid != current.inputUid,
           let other = database.mics.mics.first(where: { $0.isAudioSession() && $0.inputUid == inputUid })
        {
            heard = other
        }
        if mic.heard != heard {
            mic.heard = heard
        }
    }
}
