import Foundation

private let weakBitrate = 300_000.0
private let smallestTargetBitrate = 1_000_000.0
private let weakSeconds = 3.0
private let settleSeconds = 8.0
private let shortestCalmSeconds = 4.0
private let longestCalmSeconds = 20.0
private let againSeconds = 20.0
private let calmPacketsInFlight = 25.0

struct VoiceFirst {
    private(set) var isOn = false
    private var startTime: Double?
    private var weakSince: Double?
    private var calmSince: Double?
    private var calmSeconds = shortestCalmSeconds
    private var endTime = -Double.infinity
    private var lowestRtt = Double.infinity
    private var dropped: Int?

    mutating func reset() {
        self = VoiceFirst()
    }

    mutating func update(time: Double,
                         bitrate: Double,
                         targetBitrate: Double,
                         rtt: Double,
                         packetsInFlight: Double,
                         droppedPackets: Int) -> Bool
    {
        let startTime = startTime ?? time
        self.startTime = startTime
        if rtt > 0 {
            lowestRtt = min(lowestRtt * 1.0005, rtt)
        }
        let isDropping = droppedPackets > (dropped ?? droppedPackets)
        dropped = droppedPackets
        if isOn {
            updateOn(time: time, rtt: rtt, packetsInFlight: packetsInFlight, isDropping: isDropping)
        } else if time - startTime > settleSeconds {
            updateOff(time: time, bitrate: bitrate, targetBitrate: targetBitrate)
        }
        return isOn
    }

    private mutating func updateOff(time: Double, bitrate: Double, targetBitrate: Double) {
        guard targetBitrate >= smallestTargetBitrate, bitrate <= weakBitrate else {
            weakSince = nil
            return
        }
        let weakSince = weakSince ?? time
        self.weakSince = weakSince
        guard time - weakSince >= weakSeconds else {
            return
        }
        isOn = true
        calmSince = nil
        calmSeconds = time - endTime < againSeconds
            ? min(calmSeconds * 2, longestCalmSeconds)
            : shortestCalmSeconds
    }

    private mutating func updateOn(time: Double, rtt: Double, packetsInFlight: Double, isDropping: Bool) {
        let isCalm = !isDropping && packetsInFlight < calmPacketsInFlight && rtt > 0
            && rtt < max(lowestRtt * 2, lowestRtt + 120)
        guard isCalm else {
            calmSince = nil
            return
        }
        let calmSince = calmSince ?? time
        self.calmSince = calmSince
        guard time - calmSince >= calmSeconds else {
            return
        }
        isOn = false
        weakSince = nil
        endTime = time
    }
}
