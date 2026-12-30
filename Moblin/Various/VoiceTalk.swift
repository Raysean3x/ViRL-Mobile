import AVFoundation

private let voiceQueue = DispatchQueue(label: "com.eerimoq.voice-talk", qos: .userInitiated)
private let toneSpeaker = -1
private let mostSending = 8
private let retrySeconds = 2.0

let voiceTalk = VoiceTalk()

struct VoiceTalkPerson: Codable, Equatable, Identifiable {
    let id: Int
    let name: String
}

struct VoiceTalkRoom: Codable, Equatable {
    let me: Int
    let people: [VoiceTalkPerson]
    let `private`: Int
    let by: String

    func others() -> [VoiceTalkPerson] {
        people.filter { $0.id != me }
    }
}

private struct VoiceTalkStop: Codable {
    let stop: String
}

private struct VoiceTalkPrivate: Codable {
    let `private`: Bool
}

protocol VoiceTalkDelegate: AnyObject, Sendable {
    func voiceTalkRoom(room: VoiceTalkRoom?)
    func voiceTalkEnded(message: String)
}

final class VoiceTalk: @unchecked Sendable {
    private let lock = NSLock()
    private var mixer = VoiceMixer()
    private var sends = false
    private var request: URLRequest?
    private var socket: URLSessionWebSocketTask?
    private var packer = VoicePacker()
    private var converter: AVAudioConverter?
    private var engine: AVAudioEngine?
    private var plays = false
    private var sending = 0
    private let retryTimer = SimpleTimer(queue: voiceQueue)
    weak var delegate: (any VoiceTalkDelegate)?

    func start(request: URLRequest, plays: Bool) {
        voiceQueue.async {
            self.stopInternal()
            self.request = request
            self.plays = plays
            self.connect()
            self.updatePlayer()
        }
    }

    func stop() {
        setSends(on: false)
        voiceQueue.async {
            self.stopInternal()
        }
    }

    func setSends(on: Bool) {
        lock.withLock {
            sends = on
        }
    }

    func setPlays(on: Bool) {
        voiceQueue.async {
            self.plays = on
            self.stopPlayer()
            self.updatePlayer()
        }
    }

    func setPrivate(on: Bool) {
        voiceQueue.async {
            guard let data = try? JSONEncoder().encode(VoiceTalkPrivate(private: on)),
                  let text = String(data: data, encoding: .utf8)
            else {
                return
            }
            self.socket?.send(.string(text)) { _ in }
        }
    }

    func playTone(up: Bool) {
        lock.withLock {
            mixer.append(speaker: toneSpeaker, samples: makeVoiceTone(up: up))
        }
    }

    func append(sampleBuffer: CMSampleBuffer) {
        guard lock.withLock({ sends }), let input = makePcmBuffer(from: sampleBuffer) else {
            return
        }
        nonisolated(unsafe) let copy = input
        voiceQueue.async {
            self.appendInternal(input: copy)
        }
    }

    private func connect() {
        guard let request else {
            return
        }
        let socket = URLSession.shared.webSocketTask(with: request)
        self.socket = socket
        sending = 0
        packer.reset()
        socket.resume()
        receive(socket: socket)
    }

    private func stopInternal() {
        request = nil
        retryTimer.stop()
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        converter = nil
        stopPlayer()
        lock.withLock {
            mixer = VoiceMixer()
        }
    }

    private func receive(socket: URLSessionWebSocketTask) {
        socket.receive { result in
            voiceQueue.async {
                self.handle(result: result, socket: socket)
            }
        }
    }

    private func handle(result: Result<URLSessionWebSocketTask.Message, any Error>,
                        socket: URLSessionWebSocketTask)
    {
        guard socket === self.socket else {
            return
        }
        switch result {
        case let .success(.data(data)):
            if let (speaker, samples) = unpackVoice(data: data) {
                lock.withLock {
                    mixer.append(speaker: speaker, samples: samples)
                }
            }
        case let .success(.string(text)):
            guard handle(text: Data(text.utf8)) else {
                return
            }
        case .success:
            break
        case .failure:
            handleDisconnected(socket: socket)
            return
        }
        receive(socket: socket)
    }

    private func handle(text: Data) -> Bool {
        if let room = try? JSONDecoder().decode(VoiceTalkRoom.self, from: text) {
            let speakers = Set(room.people.map(\.id) + [toneSpeaker])
            lock.withLock {
                mixer.keep(speakers: speakers)
            }
            delegate?.voiceTalkRoom(room: room)
        } else if let stop = try? JSONDecoder().decode(VoiceTalkStop.self, from: text) {
            stopInternal()
            delegate?.voiceTalkEnded(message: stop.stop)
            return false
        }
        return true
    }

    private func handleDisconnected(socket: URLSessionWebSocketTask) {
        let status = (socket.response as? HTTPURLResponse)?.statusCode ?? 0
        self.socket = nil
        guard status < 400 else {
            stopInternal()
            delegate?.voiceTalkEnded(message: status == 404 || status == 409
                ? String(localized: "The talk ended.")
                : String(localized: "Your PC didn't let this phone in."))
            return
        }
        delegate?.voiceTalkRoom(room: nil)
        retryTimer.startSingleShot(timeout: retrySeconds) { [weak self] in
            self?.connect()
        }
    }

    private func appendInternal(input: AVAudioPCMBuffer) {
        guard let socket, let samples = convert(input: input) else {
            return
        }
        for piece in packer.append(samples: samples) where sending < mostSending {
            sending += 1
            socket.send(.data(piece)) { _ in
                voiceQueue.async {
                    guard socket === self.socket else {
                        return
                    }
                    self.sending -= 1
                }
            }
        }
    }

    private func convert(input: AVAudioPCMBuffer) -> [Int16]? {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                         sampleRate: voiceSampleRate,
                                         channels: 1,
                                         interleaved: true)
        else {
            return nil
        }
        if converter?.inputFormat != input.format {
            converter = AVAudioConverter(from: input.format, to: format)
        }
        let capacity = Double(input.frameLength) * voiceSampleRate / input.format.sampleRate + 32
        guard let converter,
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(capacity))
        else {
            return nil
        }
        nonisolated(unsafe) var isTaken = false
        nonisolated(unsafe) let source = input
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            guard !isTaken else {
                status.pointee = .noDataNow
                return nil
            }
            isTaken = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, output.frameLength > 0, let samples = output.int16ChannelData?[0] else {
            return nil
        }
        return Array(UnsafeBufferPointer(start: samples, count: Int(output.frameLength)))
    }

    private func updatePlayer() {
        guard plays, request != nil, engine == nil,
              let format = AVAudioFormat(standardFormatWithSampleRate: voiceSampleRate, channels: 1)
        else {
            return
        }
        let engine = AVAudioEngine()
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, _, buffers in
            self?.render(buffers: buffers)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
            self.engine = engine
        } catch {
            logger.info("voice-talk: Failed to play with error \(error)")
        }
    }

    private func stopPlayer() {
        engine?.stop()
        engine = nil
    }

    private func render(buffers: UnsafeMutablePointer<AudioBufferList>) {
        for buffer in UnsafeMutableAudioBufferListPointer(buffers) {
            let output = UnsafeMutableBufferPointer<Float>(buffer)
            lock.withLock {
                mixer.render(into: output)
            }
        }
    }
}
