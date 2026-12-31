import SwiftUI

private let publicAgainSeconds = 1.0

struct VoiceTalkInvite: Codable, Equatable {
    let from: String
    let page: String
    let ticket: String
}

private struct VoiceTalkStatus: Codable {
    let open: Bool
    let invite: VoiceTalkInvite?
}

@MainActor
class VoiceTalkState: ObservableObject {
    @Published var on = false
    @Published var room: VoiceTalkRoom?
    @Published var invite: VoiceTalkInvite?
    @Published var viewersMuted = false
    @Published var headphones = false
    var wantsPrivate = false
    var isOwnRoom = false
    let publicTimer = MainTimer()
    var checking = false
    var checkTime: ContinuousClock.Instant?

    func isRoomPrivate() -> Bool {
        room.map { $0.private != 0 } ?? false
    }
}

extension Model {
    func toggleVoiceTalk() {
        if voice.on {
            stopVoiceTalk()
        } else {
            startVoiceTalk()
        }
    }

    func startVoiceTalk() {
        guard let request = makeVoiceTalkRequest() else {
            makeErrorToast(title: String(localized: "ViRL Toolkit isn't connected"))
            return
        }
        startVoiceTalk(request: request)
        voice.isOwnRoom = true
    }

    func moveVoiceTalk() {
        guard voice.on, voice.isOwnRoom, let request = makeVoiceTalkRequest() else {
            return
        }
        voice.room = nil
        voiceTalk.start(request: request, plays: voice.headphones)
        updateVoiceMute()
    }

    func joinVoiceTalk(invite: VoiceTalkInvite) {
        guard let request = makeVoiceTalkRequest(page: invite.page) else {
            return
        }
        var ticketRequest = request
        ticketRequest.setValue(invite.ticket, forHTTPHeaderField: "X-Voice")
        startVoiceTalk(request: ticketRequest)
    }

    func stopVoiceTalk() {
        voiceTalk.stop()
        withAnimation(.virlOpen) {
            voice.on = false
        }
        voice.room = nil
        voice.wantsPrivate = false
        unmuteViewersSoon()
    }

    func toggleVoicePrivate() {
        if voice.viewersMuted {
            voice.wantsPrivate = false
            voiceTalk.setPrivate(on: false)
            unmuteViewersSoon()
        } else if voice.room != nil {
            voice.wantsPrivate = true
            muteViewers()
            voiceTalk.setPrivate(on: true)
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func updateVoiceMute() {
        voiceTalk.setSends(on: voice.on && !audio.muted)
        updateDiscordSound()
    }

    func updateVoiceHeadphones() {
        updateIsBluetoothAudioOutput()
        voice.headphones = isBluetoothAudioOutput
        if voice.on {
            voiceTalk.setPlays(on: voice.headphones)
        }
        updateDiscordHeadphones()
    }

    func checkVoiceInvite() {
        guard database.virl.isPaired(), isAppActive, isLive, !voice.on, !voice.checking else {
            if voice.invite != nil {
                voice.invite = nil
            }
            return
        }
        if let checkTime = voice.checkTime, checkTime.duration(to: .now) < .seconds(4) {
            return
        }
        voice.checkTime = .now
        voice.checking = true
        Task { @MainActor in
            let data = try? await toolkitCall(path: "/voice/state", timeout: 6)
            voice.checking = false
            let status = data.flatMap { try? JSONDecoder().decode(VoiceTalkStatus.self, from: $0) }
            setVoiceInvite(invite: voice.on ? nil : status?.invite)
        }
    }

    private func setVoiceInvite(invite: VoiceTalkInvite?) {
        guard voice.invite != invite else {
            return
        }
        if let invite, voice.invite?.ticket != invite.ticket {
            makeToast(title: String(localized: "\(invite.from) wants to talk"),
                      subTitle: String(localized: "Tap Join above your mic."),
                      vibrate: true)
        }
        voice.invite = invite
    }

    private func startVoiceTalk(request: URLRequest) {
        updateVoiceHeadphones()
        voiceTalk.delegate = self
        withAnimation(.virlOpen) {
            voice.on = true
        }
        voice.isOwnRoom = false
        voice.invite = nil
        voiceTalk.start(request: request, plays: voice.headphones)
        updateVoiceMute()
        if !voice.headphones {
            makeWarningToast(title: String(localized: "Connect headphones to hear them"),
                             subTitle: String(localized: "On the speaker, viewers would hear an echo."))
        }
    }

    private func setVoiceRoom(room: VoiceTalkRoom?) {
        let old = voice.room
        voice.room = room
        guard let room else {
            return
        }
        let wasPrivate = (old?.private ?? 0) != 0
        if room.private != 0 {
            muteViewers()
            if !wasPrivate {
                voiceTalk.playTone(up: true)
            }
        } else if voice.wantsPrivate, !wasPrivate {
            if old == nil {
                voiceTalk.setPrivate(on: true)
            }
        } else {
            voice.wantsPrivate = false
            unmuteViewersSoon()
            if wasPrivate {
                voiceTalk.playTone(up: false)
            }
        }
    }

    private func muteViewers() {
        voice.publicTimer.stop()
        guard !voice.viewersMuted else {
            return
        }
        withAnimation(.virlOpen) {
            voice.viewersMuted = true
        }
        updateMute()
    }

    private func unmuteViewersSoon() {
        guard voice.viewersMuted else {
            return
        }
        voice.publicTimer.startSingleShot(timeout: publicAgainSeconds) { [weak self] in
            guard let self, !voice.isRoomPrivate(), !voice.wantsPrivate else {
                return
            }
            withAnimation(.virlOpen) {
                voice.viewersMuted = false
            }
            updateMute()
        }
    }
}

extension Model: VoiceTalkDelegate {
    nonisolated func voiceTalkRoom(room: VoiceTalkRoom?) {
        DispatchQueue.main.async {
            guard self.voice.on else {
                return
            }
            self.setVoiceRoom(room: room)
        }
    }

    nonisolated func voiceTalkEnded(message: String) {
        DispatchQueue.main.async {
            guard self.voice.on else {
                return
            }
            withAnimation(.virlOpen) {
                self.voice.on = false
            }
            self.voice.room = nil
            self.voice.wantsPrivate = false
            self.makeToast(title: message)
        }
    }
}
