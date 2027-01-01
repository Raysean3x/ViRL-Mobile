import AVFoundation
import SwiftUI

extension Model {
    func isSendingToObs() -> Bool {
        stream.id == database.virl.streamId
    }

    func setReadChat(on: Bool) {
        database.virl.readChat = on
        database.chat.textToSpeechEnabled = on
        if !on {
            chatTextToSpeech.reset(running: true)
        }
        applySpeechOutput()
    }

    func speechOutputChanged() {
        database.chat.textToSpeechBluetoothSpeakerOnly = database.virl.speechOutput == .headphones
        stopTextToSpeechIfOutputNotAllowed()
        applySpeechOutput()
    }

    func sayActivity(_ activity: SettingsVirlActivity, user: String, text: String, amount: Int = 1) {
        recordRecapActivity(activity)
        addActivity(kind: activity, user: user, text: text, amount: amount)
        let isPlaying = playSupportSound(activity: activity)
        guard database.virl.readActivity, !database.virl.mutedActivities.contains(activity),
              isTextToSpeechOutputAllowed()
        else {
            return
        }
        sayAfterSound(isPlaying: isPlaying, user: user, message: text)
    }

    func applySpeechOutput() {
        let wantsSpeaker = database.virl.speechOutput == .speaker
            && (database.virl.readChat || database.virl.readActivity)
            && mic.current.isBuiltin() && !isChatPhone() && !isMac()
        guard wantsSpeaker || virlState.speakerForced else {
            return
        }
        virlState.speakerForced = wantsSpeaker
        processorControlQueue.async {
            let session = AVAudioSession.sharedInstance()
            let isOnSpeaker = session.currentRoute.outputs.contains { $0.portType == .builtInSpeaker }
            guard wantsSpeaker != isOnSpeaker || !wantsSpeaker else {
                return
            }
            do {
                try session.overrideOutputAudioPort(wantsSpeaker ? .speaker : .none)
            } catch {
                logger.info("audio: Failed to change speaker with error \(error)")
            }
        }
    }

    func revertToBuiltInMicIfDisconnected() {
        let current = mic.current
        guard !isMac(), !isChatPhone(), !database.debug.audioMixer, current != noMic, !current.isBuiltin(),
              getMicById(id: current.id)?.connected != true
        else {
            return
        }
        let builtInMics = database.mics.mics.filter { $0.isBuiltin() && $0.connected }
        guard let builtInMic = builtInMics.first(where: { $0.builtInOrientation == database.mic })
            ?? builtInMics.first
        else {
            return
        }
        selectMic(mic: builtInMic)
        defaultMic = builtInMic
    }
}
