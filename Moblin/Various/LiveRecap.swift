import Foundation

private let shortestStream = 60.0
private let freshSeconds = 60.0
private let platformEndSeconds = 90.0
private let unknownEndSeconds = 1800.0
private let sameStreamSeconds = 120.0
private let maximumChatters = 5000

struct LiveRecapRough: Codable, Equatable {
    let at: Int
    let seconds: Int
    let why: String
    let worst: String
}

struct LiveRecapReport: Codable, Equatable {
    let smooth: Int
    let line: String
    let rough: [LiveRecapRough]

    func mainReason() -> String? {
        var seconds: [String: Int] = [:]
        for moment in rough {
            seconds[moment.why, default: 0] += moment.seconds
        }
        return seconds.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    func runs() -> [(kind: Character, count: Int)] {
        var runs: [(kind: Character, count: Int)] = []
        for kind in line {
            if runs.last?.kind == kind {
                runs[runs.count - 1].count += 1
            } else {
                runs.append((kind, 1))
            }
        }
        return runs
    }
}

struct LiveRecap: Codable, Identifiable, Equatable {
    var id = UUID()
    var start: Date
    var end: Date
    var peakViewers = 0
    var viewerSum = 0
    var viewerSamples = 0
    var activities: [String: Int] = [:]
    var messages = 0
    var chatters = 0
    var moments: [Int] = []
    var drops: Int?
    var breakSeconds: Int?
    var voiceSeconds: Int?
    var newChatters: Int?
    var report: LiveRecapReport?

    func seconds() -> Int {
        max(Int(end.timeIntervalSince(start)), 0)
    }

    func averageViewers() -> Int {
        viewerSamples == 0 ? 0 : Int((Double(viewerSum) / Double(viewerSamples)).rounded())
    }
}

struct LiveRecapObs {
    let streaming: Bool
    let seconds: Int
}

struct LiveRecapTracker: Codable {
    private(set) var current: LiveRecap?
    private var chatters: Set<String> = []
    private var startFromObs = false
    private var voiceFirstStart: Date?

    func isLive() -> Bool {
        current != nil
    }

    mutating func update(
        now: Date,
        obs: LiveRecapObs?,
        platformsLive: Bool?,
        platformStart: Date?,
        viewers: Int?
    ) -> LiveRecap? {
        var finished: LiveRecap?
        if let obs {
            finished = updateFromObs(now: now, obs: obs)
        } else if platformsLive == true {
            if current == nil {
                begin(start: min(platformStart ?? now, now), fromObs: false)
            }
            current?.end = now
        } else if let current {
            let limit = platformsLive == false ? platformEndSeconds : unknownEndSeconds
            if now.timeIntervalSince(current.end) > limit {
                finished = finish(end: current.end)
            }
        }
        if let viewers, current != nil {
            let peakViewers = max(current?.peakViewers ?? 0, viewers)
            current?.peakViewers = peakViewers
            current?.viewerSum += viewers
            current?.viewerSamples += 1
        }
        return finished
    }

    private mutating func updateFromObs(now: Date, obs: LiveRecapObs) -> LiveRecap? {
        guard obs.streaming else {
            guard let current else {
                return nil
            }
            return finish(end: now.timeIntervalSince(current.end) < freshSeconds ? now : current.end)
        }
        let start = now.addingTimeInterval(-Double(obs.seconds))
        var finished: LiveRecap?
        if let current {
            if startFromObs, abs(current.start.timeIntervalSince(start)) > sameStreamSeconds {
                finished = finish(end: current.end)
                begin(start: start, fromObs: true)
            } else if !startFromObs {
                self.current?.start = start
                startFromObs = true
            }
        } else {
            begin(start: start, fromObs: true)
        }
        current?.end = now
        return finished
    }

    mutating func addActivity(name: String) {
        current?.activities[name, default: 0] += 1
    }

    mutating func addMessage(chatter: String) {
        guard current != nil else {
            return
        }
        current?.messages += 1
        if chatters.count < maximumChatters {
            chatters.insert(chatter)
        }
    }

    mutating func addNewChatter() {
        guard let current else {
            return
        }
        self.current?.newChatters = (current.newChatters ?? 0) + 1
    }

    mutating func setVoiceFirst(on: Bool, now: Date) {
        if on {
            voiceFirstStart = voiceFirstStart ?? now
        } else if let voiceFirstStart {
            self.voiceFirstStart = nil
            guard let current else {
                return
            }
            let seconds = now.timeIntervalSince(max(voiceFirstStart, current.start))
            self.current?.voiceSeconds = (current.voiceSeconds ?? 0) + max(Int(seconds), 0)
        }
    }

    mutating func addMoment(now: Date) -> Int? {
        guard let start = current?.start else {
            return nil
        }
        let seconds = max(Int(now.timeIntervalSince(start)), 0)
        current?.moments.append(seconds)
        return seconds
    }

    private mutating func begin(start: Date, fromObs: Bool) {
        current = LiveRecap(start: start, end: start)
        chatters = []
        startFromObs = fromObs
    }

    private mutating func finish(end: Date) -> LiveRecap? {
        defer {
            current = nil
            chatters = []
            startFromObs = false
        }
        let isVoiceFirst = voiceFirstStart != nil
        setVoiceFirst(on: false, now: end)
        if isVoiceFirst {
            voiceFirstStart = end
        }
        guard var recap = current else {
            return nil
        }
        recap.end = max(end, recap.start)
        recap.chatters = chatters.count
        return recap.end.timeIntervalSince(recap.start) >= shortestStream ? recap : nil
    }
}

func formatRecapTime(seconds: Int) -> String {
    String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
}
