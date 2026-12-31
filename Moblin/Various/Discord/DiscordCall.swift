import AVFoundation
import Network

private let discordQueue = DispatchQueue(label: "com.raysean3x.virl.discord", qos: .userInitiated)
private let quietLevel: Float = 0.008
private let quietFrames = 25
private let cleanedQuietFrames = 5
private let chimeSeconds = 0.42

private func makeChime(notes: [Double]) -> [Float] {
    let count = Int(discordSampleRate * chimeSeconds)
    return (0 ..< count).map { index in
        let time = Double(index) / discordSampleRate
        var sample = 0.0
        for (number, note) in notes.enumerated() {
            let age = time - 0.11 * Double(number)
            guard age > 0 else {
                continue
            }
            let shape: Double = min(age / 0.008, 1) * exp(-13 * age)
            let turn = 2 * Double.pi * note * age
            sample += (sin(turn) + 0.25 * sin(2 * turn)) * shape
        }
        let end = min(Double(count - index) / (0.03 * discordSampleRate), 1)
        return Float(sample * end * 0.13)
    }
}

private let joinChime = makeChime(notes: [659.25, 987.77])
private let leaveChime = makeChime(notes: [783.99, 523.25])

let discordCall = DiscordCall()

struct DiscordChannel: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let people: Int
}

struct DiscordServer: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let channels: [DiscordChannel]
}

struct DiscordPerson: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let avatar: String?
    let talking: Bool
}

struct DiscordState: Codable, Equatable {
    enum Step: String, Codable {
        case connecting
        case ready
        case joining
        case joined
        case failed
    }

    let step: Step
    let problem: String?
    let name: String?
    let application: String?
    let servers: [DiscordServer]?
    let server: String?
    let channel: String?
    let secure: Bool?
    let people: [DiscordPerson]?

    func channelName() -> String? {
        servers?.first { $0.id == server }?.channels.first { $0.id == channel }?.name
    }
}

protocol DiscordCallDelegate: AnyObject, Sendable {
    func discordCallState(state: DiscordState)
    func discordCallSending(on: Bool)
}

final class DiscordCall: @unchecked Sendable {
    private let lock = NSLock()
    private var headphoneMixer = VoiceMixer(sampleRate: discordSampleRate)
    private var streamMixer = VoiceMixer(sampleRate: discordSampleRate)
    private var streamPosition = 0.0
    private var streamLast: Float = 0
    private var sends = false
    private var shares = false
    private var volume: Float = 1
    private var core: DiscordCore?
    private var sockets: [DiscordSocketKind: URLSessionWebSocketTask] = [:]
    private var udp: NWConnection?
    private var plays = false
    private var engine: AVAudioEngine?
    private var micConverter: AVAudioConverter?
    private var micSamples: [Float] = []
    private var quiet = quietFrames
    private var noise: SettingsVirlDiscordNoise = .strong
    private var cleaner: DiscordCleaner?
    private var isSending = false
    private var chime: ArraySlice<Float> = []
    private var encoder: DiscordOpusEncoder?
    private var decoders: [UInt64: DiscordOpusDecoder] = [:]
    private var pathMonitor: NWPathMonitor?
    private var pathName: String?
    private let timer = SimpleTimer(queue: discordQueue)
    private let startTime = ContinuousClock.now
    weak var delegate: (any DiscordCallDelegate)?

    func start(token: String, plays: Bool) {
        discordQueue.async {
            self.stopInternal()
            self.core = DiscordCore(token: token)
            self.encoder = DiscordOpusEncoder()
            self.plays = plays
            self.updatePlayer()
            self.startPathMonitor()
            self.timer.startPeriodic(interval: 0.02, initial: 0) { [weak self] in
                self?.tick()
            }
        }
    }

    func stop() {
        lock.withLock {
            sends = false
        }
        discordQueue.async {
            self.stopInternal()
        }
    }

    func join(server: UInt64, channel: UInt64) {
        discordQueue.async {
            self.core?.join(server: server, channel: channel)
            self.pump()
        }
    }

    func leave() {
        discordQueue.async {
            self.core?.leave()
            self.pump()
        }
    }

    func setQuiet(muted: Bool, deafened: Bool) {
        discordQueue.async {
            self.core?.setQuiet(muted: muted, deafened: deafened)
            self.pump()
        }
    }

    func setSends(on: Bool) {
        lock.withLock {
            sends = on
        }
        if !on {
            discordQueue.async {
                self.endSentence()
                self.pump()
            }
        }
    }

    func setShares(on: Bool) {
        lock.withLock {
            shares = on
            streamMixer = VoiceMixer(sampleRate: discordSampleRate)
        }
    }

    func setVolume(volume: Float) {
        lock.withLock {
            self.volume = volume
        }
    }

    func setNoise(noise: SettingsVirlDiscordNoise) {
        discordQueue.async {
            self.noise = noise
            self.cleaner = nil
        }
    }

    func playChime(isJoining: Bool) {
        discordQueue.async {
            guard self.engine != nil else {
                return
            }
            self.lock.withLock {
                self.chime = (isJoining ? joinChime : leaveChime)[...]
            }
        }
    }

    func setPlays(on: Bool) {
        discordQueue.async {
            self.plays = on
            self.stopPlayer()
            self.updatePlayer()
        }
    }

    func append(sampleBuffer: CMSampleBuffer) {
        guard lock.withLock({ sends }), let input = makePcmBuffer(from: sampleBuffer) else {
            return
        }
        nonisolated(unsafe) let copy = input
        discordQueue.async {
            self.appendInternal(input: copy)
        }
    }

    func mix(into sampleBuffer: CMSampleBuffer) {
        guard lock.withLock({ shares }),
              let description = sampleBuffer.formatDescription?.audioStreamBasicDescription,
              description.mSampleRate > 0, description.mChannelsPerFrame > 0
        else {
            return
        }
        let frames = sampleBuffer.numSamples
        let channels = Int(description.mChannelsPerFrame)
        let isPlanar = description.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let voices = renderForStream(frames: frames, sampleRate: description.mSampleRate)
        func voice(_ index: Int) -> Float {
            let frame = isPlanar ? index % frames : index / channels
            return voices[frame]
        }
        _ = sampleBuffer.foreachAudioSample { samples, count in
            for index in 0 ..< min(count, frames * channels) {
                samples[index] = min(max(samples[index] + voice(index), -1), 1)
            }
        } int16: { samples, count in
            for index in 0 ..< min(count, frames * channels) {
                samples[index] = Int16(clamping: Int32(samples[index]) + Int32(voice(index) * 32767))
            }
        }
    }

    private func renderForStream(frames: Int, sampleRate: Double) -> [Float] {
        lock.withLock {
            let step = discordSampleRate / sampleRate
            let end = streamPosition + step * Double(frames)
            let needed = Int(end)
            var source = [Float](repeating: 0, count: needed + 1)
            source[0] = streamLast
            source.withUnsafeMutableBufferPointer { buffer in
                streamMixer.render(into: UnsafeMutableBufferPointer(rebasing: buffer[1...]))
            }
            let output = (0 ..< frames).map { frame in
                let position = streamPosition + step * Double(frame)
                let index = min(Int(position), needed)
                let next = min(index + 1, needed)
                let part = Float(position - Double(index))
                return (source[index] * (1 - part) + source[next] * part) * volume
            }
            streamLast = source[needed]
            streamPosition = end - Double(needed)
            return output
        }
    }

    private func now() -> UInt64 {
        UInt64(startTime.duration(to: .now).milliseconds) + 1000
    }

    private func tick() {
        core?.tick(now: now())
        pump()
    }

    private func pump() {
        while let action = core?.next() {
            handle(action: action)
        }
    }

    private func handle(action: DiscordAction) {
        switch action {
        case let .open(kind, url):
            openSocket(kind: kind, url: url)
        case let .close(kind):
            sockets.removeValue(forKey: kind)?.cancel(with: .normalClosure, reason: nil)
        case let .text(kind, text):
            sockets[kind]?.send(.string(text)) { _ in }
        case let .binary(data):
            sockets[.voice]?.send(.data(data)) { _ in }
        case let .openUdp(host, port):
            openUdp(host: host, port: port)
        case .closeUdp:
            closeUdp()
        case let .udp(data):
            udp?.send(content: data, completion: .idempotent)
        case let .audio(user, lost, data):
            handleAudio(user: user, lost: lost, data: data)
        case let .state(data):
            handleState(data: data)
        case .nothing:
            break
        }
    }

    private func openSocket(kind: DiscordSocketKind, url: URL) {
        sockets.removeValue(forKey: kind)?.cancel(with: .normalClosure, reason: nil)
        let socket = URLSession.shared.webSocketTask(with: url)
        socket.maximumMessageSize = 32 * 1024 * 1024
        sockets[kind] = socket
        socket.resume()
        receive(kind: kind, socket: socket)
        core?.opened(socket: kind)
    }

    private func receive(kind: DiscordSocketKind, socket: URLSessionWebSocketTask) {
        socket.receive { result in
            discordQueue.async {
                self.handle(result: result, kind: kind, socket: socket)
            }
        }
    }

    private func handle(result: Result<URLSessionWebSocketTask.Message, any Error>,
                        kind: DiscordSocketKind,
                        socket: URLSessionWebSocketTask)
    {
        guard sockets[kind] === socket else {
            return
        }
        switch result {
        case let .success(.string(text)):
            core?.text(socket: kind, text: text)
        case let .success(.data(data)):
            if kind == .voice {
                core?.binary(data: data)
            }
        case .success:
            break
        case .failure:
            let code = socket.closeCode.rawValue
            logger.info("discord: Socket \(kind) closed with code \(code)")
            sockets[kind] = nil
            core?.closed(socket: kind, code: code)
            pump()
            return
        }
        pump()
        receive(kind: kind, socket: socket)
    }

    private func openUdp(host: String, port: UInt16) {
        closeUdp()
        guard let port = NWEndpoint.Port(rawValue: port) else {
            return
        }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: port, using: .udp)
        udp = connection
        connection.start(queue: discordQueue)
        receiveUdp(connection: connection)
    }

    private func closeUdp() {
        udp?.forceCancel()
        udp = nil
        decoders = [:]
        lock.withLock {
            headphoneMixer = VoiceMixer(sampleRate: discordSampleRate)
            streamMixer = VoiceMixer(sampleRate: discordSampleRate)
        }
    }

    private func receiveUdp(connection: NWConnection) {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self, udp === connection else {
                return
            }
            if let data, !data.isEmpty {
                core?.udp(data: data)
                pump()
            }
            guard error == nil else {
                return
            }
            receiveUdp(connection: connection)
        }
    }

    private func handleAudio(user: UInt64, lost: Int, data: Data) {
        let decoder = decoders[user] ?? DiscordOpusDecoder()
        decoders[user] = decoder
        guard var samples = decoder.decode(packet: data) else {
            return
        }
        if lost > 0 {
            samples = [Float](repeating: 0, count: lost * discordFrameSamples) + samples
        }
        let speaker = Int(truncatingIfNeeded: user)
        lock.withLock {
            if plays {
                headphoneMixer.append(speaker: speaker, samples: samples)
            }
            if shares {
                streamMixer.append(speaker: speaker, samples: samples)
            }
        }
    }

    private func handleState(data: Data) {
        guard let state = try? JSONDecoder().decode(DiscordState.self, from: data) else {
            return
        }
        delegate?.discordCallState(state: state)
    }

    private func startPathMonitor() {
        let monitor = NWPathMonitor()
        pathMonitor = monitor
        pathName = nil
        monitor.pathUpdateHandler = { [weak self] path in
            self?.handlePath(path: path)
        }
        monitor.start(queue: discordQueue)
    }

    private func handlePath(path: NWPath) {
        guard path.status == .satisfied, let name = path.availableInterfaces.first?.name else {
            return
        }
        if let pathName, pathName != name {
            core?.networkChanged()
            pump()
        }
        pathName = name
    }

    private func stopInternal() {
        core?.leave()
        pump()
        core = nil
        timer.stop()
        pathMonitor?.cancel()
        pathMonitor = nil
        for socket in sockets.values {
            socket.cancel(with: .normalClosure, reason: nil)
        }
        sockets = [:]
        closeUdp()
        stopPlayer()
        micConverter = nil
        micSamples = []
        quiet = quietFrames
        cleaner = nil
        setSending(on: false)
        encoder = nil
    }

    private func appendInternal(input: AVAudioPCMBuffer) {
        guard core != nil, let encoder, let samples = convert(input: input) else {
            return
        }
        micSamples += samples
        while micSamples.count >= discordFrameSamples {
            var frame = Array(micSamples[0 ..< discordFrameSamples])
            let isHeard = clean(frame: &frame)
            let limit = noise == .off ? quietFrames : cleanedQuietFrames
            quiet = isHeard ? 0 : min(quiet + 1, quietFrames + 1)
            if quiet < limit {
                if let packet = encoder.encode(samples: frame[...]) {
                    core?.send(opus: packet)
                }
            } else if isSending {
                core?.send(opus: Data())
            }
            setSending(on: quiet < limit)
            micSamples.removeFirst(discordFrameSamples)
        }
        pump()
    }

    private func clean(frame: inout [Float]) -> Bool {
        guard noise != .off else {
            return frame.contains { abs($0) > quietLevel }
        }
        let cleaner = cleaner ?? DiscordCleaner(isStrong: noise == .strong)
        self.cleaner = cleaner
        return cleaner.clean(samples: &frame)
    }

    private func setSending(on: Bool) {
        guard on != isSending else {
            return
        }
        isSending = on
        delegate?.discordCallSending(on: on)
    }

    private func endSentence() {
        micSamples = []
        quiet = quietFrames + 1
        cleaner = nil
        setSending(on: false)
        core?.send(opus: Data())
    }

    private func convert(input: AVAudioPCMBuffer) -> [Float]? {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: discordSampleRate, channels: 1) else {
            return nil
        }
        if micConverter?.inputFormat != input.format {
            micConverter = AVAudioConverter(from: input.format, to: format)
        }
        let capacity = Double(input.frameLength) * discordSampleRate / input.format.sampleRate + 32
        guard let micConverter,
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(capacity))
        else {
            return nil
        }
        nonisolated(unsafe) var isTaken = false
        nonisolated(unsafe) let source = input
        var error: NSError?
        micConverter.convert(to: output, error: &error) { _, status in
            guard !isTaken else {
                status.pointee = .noDataNow
                return nil
            }
            isTaken = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, output.frameLength > 0, let samples = output.floatChannelData?[0] else {
            return nil
        }
        return Array(UnsafeBufferPointer(start: samples, count: Int(output.frameLength)))
    }

    private func updatePlayer() {
        guard plays, core != nil, engine == nil,
              let format = AVAudioFormat(standardFormatWithSampleRate: discordSampleRate, channels: 1)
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
            logger.info("discord: Failed to play with error \(error)")
        }
    }

    private func stopPlayer() {
        engine?.stop()
        engine = nil
        lock.withLock {
            headphoneMixer = VoiceMixer(sampleRate: discordSampleRate)
        }
    }

    private func render(buffers: UnsafeMutablePointer<AudioBufferList>) {
        for buffer in UnsafeMutableAudioBufferListPointer(buffers) {
            let output = UnsafeMutableBufferPointer<Float>(buffer)
            lock.withLock {
                headphoneMixer.render(into: output)
                for (index, sample) in chime.prefix(output.count).enumerated() {
                    output[index] += sample
                }
                chime = chime.dropFirst(output.count)
                for index in 0 ..< output.count {
                    output[index] = min(max(output[index] * volume, -1), 1)
                }
            }
        }
    }
}
