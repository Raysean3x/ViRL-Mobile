import Foundation

struct SrtlaLink: Equatable {
    let url: URL
    let token: String
    let install: String
}

struct SrtlaHome: Equatable {
    let host: String?
    let port: Int
    let link: SrtlaLink?
}

struct SrtlaLinkRoute {
    private var downSince: ContinuousClock.Instant?
    private var upSince: ContinuousClock.Instant?

    mutating func shouldHaveLink(isDirectAlive: Bool,
                                 hasLink: Bool,
                                 isRunning: Bool,
                                 now: ContinuousClock.Instant) -> Bool
    {
        if isDirectAlive {
            downSince = nil
            let upSince = upSince ?? now
            self.upSince = upSince
            return hasLink && upSince.duration(to: now) < .seconds(10)
        }
        upSince = nil
        let downSince = downSince ?? now
        self.downSince = downSince
        return hasLink || downSince.duration(to: now) >= (isRunning ? .seconds(1.5) : .seconds(0.8))
    }
}

enum SrtlaLinkFrames {
    static func pack(packets: [Data]) -> Data {
        var message = Data(capacity: packets.reduce(0) { $0 + $1.count + 2 })
        for packet in packets where !packet.isEmpty && packet.count <= Int(UInt16.max) {
            message.append(UInt8(packet.count >> 8))
            message.append(UInt8(packet.count & 0xFF))
            message.append(packet)
        }
        return message
    }

    static func unpack(message: Data, onPacket: (Data) -> Void) {
        var offset = message.startIndex
        while message.endIndex - offset > 2 {
            let size = Int(message[offset]) << 8 | Int(message[offset + 1])
            let start = offset + 2
            guard size > 0, message.endIndex - start >= size else {
                return
            }
            onPacket(Data(message[start ..< start + size]))
            offset = start + size
        }
    }
}

struct SrtlaHomeRoute {
    private var steadySince: ContinuousClock.Instant?
    private var wasUnsteady = false

    mutating func reset() {
        self = SrtlaHomeRoute()
    }

    mutating func shouldUseOnlyHome(isRegistered: Bool, isSteady: Bool,
                                    now: ContinuousClock.Instant) -> Bool
    {
        guard isRegistered else {
            reset()
            return false
        }
        guard isSteady else {
            steadySince = nil
            wasUnsteady = true
            return false
        }
        guard wasUnsteady else {
            return true
        }
        let steadySince = steadySince ?? now
        self.steadySince = steadySince
        if steadySince.duration(to: now) >= .seconds(3) {
            reset()
            return true
        }
        return false
    }
}
