import Foundation
import Network

enum MobileDataResult {
    case ready
    case blocked
    case noMobileData
}

private let mobileDataCheckQueue = DispatchQueue(label: "com.raysean3x.virl.mobile-data-check")

final class MobileDataCheck: @unchecked Sendable {
    private let connection: NWConnection
    private var continuation: CheckedContinuation<MobileDataResult, Never>?
    private var hasMobileData = false

    init?(host: String, port: Int) {
        guard let port = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else {
            return nil
        }
        let params = NWParameters(dtls: nil)
        params.requiredInterfaceType = .cellular
        connection = NWConnection(host: NWEndpoint.Host(host), port: port, using: params)
    }

    func run() async -> MobileDataResult {
        await withCheckedContinuation { continuation in
            mobileDataCheckQueue.async {
                self.start(continuation: continuation)
            }
        }
    }

    private func start(continuation: CheckedContinuation<MobileDataResult, Never>) {
        self.continuation = continuation
        connection.stateUpdateHandler = { state in
            if state == .ready {
                self.hasMobileData = true
                self.receive()
                self.ask(triesLeft: 4)
            }
        }
        connection.start(queue: mobileDataCheckQueue)
        mobileDataCheckQueue.asyncAfter(deadline: .now() + 5) {
            self.finish(result: self.hasMobileData ? .blocked : .noMobileData)
        }
    }

    private func ask(triesLeft: Int) {
        guard continuation != nil, triesLeft > 0 else {
            return
        }
        var packet = createSrtlaPacket(type: .reg2, length: srtControlTypeSize + 256)
        packet[srtControlTypeSize...] = Data.random(length: 256)
        connection.send(content: packet, completion: .idempotent)
        mobileDataCheckQueue.asyncAfter(deadline: .now() + 0.8) {
            self.ask(triesLeft: triesLeft - 1)
        }
    }

    private func receive() {
        connection.receiveMessage { packet, _, _, error in
            if let packet, packet.count >= srtControlTypeSize,
               getSrtControlPacketType(packet: packet) == SrtlaPacketType.regNgp.rawValue
            {
                self.finish(result: .ready)
            } else if error == nil {
                self.receive()
            }
        }
    }

    private func finish(result: MobileDataResult) {
        guard let continuation else {
            return
        }
        self.continuation = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        continuation.resume(returning: result)
    }
}
