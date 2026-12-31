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
            let bluetooth = Set(bluetoothInputUids())
            for headset in database.mics.mics
                where headset.isHeadset() && headset.connected && !bluetooth.contains(headset.inputUid)
                && !virl.skippedMics.contains(headset.id)
            {
                virl.skippedMics.append(headset.id)
            }
            if !bluetooth.isEmpty, mic.isBuiltin() {
                setBluetoothMic(on: false)
            }
        }
    }

    private func bluetoothInputUids() -> [String] {
        (AVAudioSession.sharedInstance().availableInputs ?? [])
            .filter { $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE }
            .map(\.uid)
    }

    private func setBluetoothMic(on: Bool) {
        guard database.debug.bluetoothOutputOnly == on else {
            return
        }
        database.debug.bluetoothOutputOnly = !on
        setupAudioSession()
    }

    func useOtherHeadset() {
        mic.wantsHeadset = true
        setBluetoothMic(on: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            guard self.mic.wantsHeadset else {
                return
            }
            self.mic.wantsHeadset = false
            self.setBluetoothMic(on: false)
            self.makeWarningToast(title: String(localized: "Couldn't use that mic"),
                                  subTitle: String(
                                      localized: "It may only play sound. Using the iPhone's mic."
                                  ))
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
        if mic.wantsHeadset, let headset = database.mics.mics.first(where: { new.contains($0.id) }) {
            mic.wantsHeadset = false
            manualSelectMicById(id: headset.id)
            return
        }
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
            let route = AVAudioSession.sharedInstance().currentRoute
            let uid = route.inputs.first?.uid
            let headset = route.outputs.first { $0.portType == .bluetoothA2DP }?.portName
            DispatchQueue.main.async {
                self.setHeardMic(inputUid: uid)
                let otherHeadset = self.database.debug.bluetoothOutputOnly ? headset : nil
                if self.mic.otherHeadset != otherHeadset {
                    self.mic.otherHeadset = otherHeadset
                }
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
