import Foundation

private let startByte: UInt8 = 0x55
private let version: UInt8 = 0x04
private let overhead = 13
private let appAddress: UInt8 = 0x02
private let gimbalAddress: UInt8 = 0x04
private let gimbalCommandSet: UInt8 = 0x04
private let speedCommand: UInt8 = 0x0C
private let controlsCommand: UInt8 = 0x57
private let batteryCommandSet: UInt8 = 0x05
private let batteryCommand: UInt8 = 0x06
private let speedMode: UInt8 = 0x80
private let speedDuration: UInt8 = 2
private let maximumSpeed = 120.0
private let stickFullDeflection = 660.0
private let modeMask: UInt8 = 0x02
private let triggerMask: UInt8 = 0x10

struct OsmoMobileMessage: Equatable {
    let commandSet: UInt8
    let command: UInt8
    let payload: [UInt8]
}

enum OsmoMobileEvent: Equatable {
    case controls(stickX: Double, stickY: Double, trigger: Bool, mode: Bool)
    case battery(percent: Int)
}

func osmoMobileCrc8(_ data: some Sequence<UInt8>) -> UInt8 {
    var crc: UInt8 = 0x77
    for byte in data {
        crc ^= byte
        for _ in 0 ..< 8 {
            crc = crc & 1 != 0 ? (crc >> 1) ^ 0x8C : crc >> 1
        }
    }
    return crc
}

func osmoMobileCrc16(_ data: some Sequence<UInt8>) -> UInt16 {
    var crc: UInt16 = 0x3692
    for byte in data {
        crc ^= UInt16(byte)
        for _ in 0 ..< 8 {
            crc = crc & 1 != 0 ? (crc >> 1) ^ 0x8408 : crc >> 1
        }
    }
    return crc
}

func packOsmoMobileMessage(_ message: OsmoMobileMessage, sequenceNumber: UInt16) -> [UInt8] {
    let length = overhead + message.payload.count
    var data: [UInt8] = [startByte, UInt8(length & 0xFF), UInt8((length >> 8) & 0x03) | version]
    data.append(osmoMobileCrc8(data))
    data += [
        appAddress,
        gimbalAddress,
        UInt8(sequenceNumber & 0xFF),
        UInt8(sequenceNumber >> 8),
        0,
        message.commandSet,
        message.command,
    ]
    data += message.payload
    let crc = osmoMobileCrc16(data)
    data += [UInt8(crc & 0xFF), UInt8(crc >> 8)]
    return data
}

func makeOsmoMobileSpeedMessage(yaw: Double, pitch: Double) -> OsmoMobileMessage {
    let yaw = packSpeed(yaw)
    let pitch = packSpeed(pitch)
    return OsmoMobileMessage(commandSet: gimbalCommandSet,
                             command: speedCommand,
                             payload: yaw + [0, 0] + pitch + [speedMode, speedDuration])
}

private func packSpeed(_ degreesPerSecond: Double) -> [UInt8] {
    let limited = min(max(degreesPerSecond, -maximumSpeed), maximumSpeed)
    let value = UInt16(bitPattern: Int16((limited * 10).rounded()))
    return [UInt8(value & 0xFF), UInt8(value >> 8)]
}

func decodeOsmoMobileEvent(_ message: OsmoMobileMessage) -> OsmoMobileEvent? {
    let payload = message.payload
    switch (message.commandSet, message.command) {
    case (gimbalCommandSet, controlsCommand):
        guard payload.count >= 5 else {
            return nil
        }
        return .controls(stickX: unpackStick(payload[0], payload[1]),
                         stickY: unpackStick(payload[2], payload[3]),
                         trigger: payload[4] & triggerMask != 0,
                         mode: payload[4] & modeMask != 0)
    case (batteryCommandSet, batteryCommand):
        guard let percent = payload.first, percent <= 100 else {
            return nil
        }
        return .battery(percent: Int(percent))
    default:
        return nil
    }
}

private func unpackStick(_ low: UInt8, _ high: UInt8) -> Double {
    Double(Int16(bitPattern: UInt16(low) | UInt16(high) << 8)) / stickFullDeflection
}

struct OsmoMobileParser {
    private var buffer: [UInt8] = []

    mutating func append(_ data: some Sequence<UInt8>) -> [OsmoMobileMessage] {
        buffer += data
        var messages: [OsmoMobileMessage] = []
        while let start = buffer.firstIndex(of: startByte) {
            buffer.removeFirst(start)
            guard buffer.count >= 4 else {
                return messages
            }
            let length = Int(buffer[1]) | Int(buffer[2] & 0x03) << 8
            guard length >= overhead, osmoMobileCrc8(buffer[0 ..< 3]) == buffer[3] else {
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= length else {
                return messages
            }
            let crc = UInt16(buffer[length - 2]) | UInt16(buffer[length - 1]) << 8
            guard osmoMobileCrc16(buffer[0 ..< length - 2]) == crc else {
                buffer.removeFirst()
                continue
            }
            messages.append(OsmoMobileMessage(commandSet: buffer[9],
                                              command: buffer[10],
                                              payload: Array(buffer[11 ..< length - 2])))
            buffer.removeFirst(length)
        }
        buffer.removeAll()
        return messages
    }
}
