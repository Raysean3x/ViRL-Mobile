import Foundation
#if VIRL_DISCORD
import CVirlDiscord
#endif

enum DiscordSocketKind: Int32 {
    case gateway = 0
    case voice = 1
}

enum DiscordAction {
    case open(DiscordSocketKind, URL)
    case close(DiscordSocketKind)
    case text(DiscordSocketKind, String)
    case binary(Data)
    case openUdp(host: String, port: UInt16)
    case closeUdp
    case udp(Data)
    case audio(user: UInt64, lost: Int, data: Data)
    case state(Data)
    case nothing
}

#if VIRL_DISCORD
let isDiscordAvailable = true

final class DiscordCleaner {
    let isStrong: Bool
    private let cleaner: OpaquePointer

    init(isStrong: Bool) {
        self.isStrong = isStrong
        cleaner = virl_discord_clean_new(isStrong)
    }

    deinit {
        virl_discord_clean_free(cleaner)
    }

    func clean(samples: inout [Float]) -> Bool {
        samples.withUnsafeMutableBufferPointer { buffer in
            virl_discord_clean(cleaner, buffer.baseAddress, buffer.count)
        }
    }
}

final class DiscordCore {
    private let client: OpaquePointer

    init(token: String) {
        client = Self.withBytes(Data(token.utf8)) { virl_discord_new($0, $1) }
    }

    deinit {
        virl_discord_free(client)
    }

    func tick(now: UInt64) {
        virl_discord_tick(client, now)
    }

    func join(server: UInt64, channel: UInt64) {
        virl_discord_join(client, server, channel)
    }

    func leave() {
        virl_discord_leave(client)
    }

    func setQuiet(muted: Bool, deafened: Bool) {
        virl_discord_set_quiet(client, muted, deafened)
    }

    func networkChanged() {
        virl_discord_network_changed(client)
    }

    func opened(socket: DiscordSocketKind) {
        virl_discord_opened(client, socket.rawValue)
    }

    func closed(socket: DiscordSocketKind, code: Int) {
        virl_discord_closed(client, socket.rawValue, Int32(clamping: code))
    }

    func text(socket: DiscordSocketKind, text: String) {
        Self.withBytes(Data(text.utf8)) { virl_discord_text(client, socket.rawValue, $0, $1) }
    }

    func binary(data: Data) {
        Self.withBytes(data) { virl_discord_binary(client, $0, $1) }
    }

    func udp(data: Data) {
        Self.withBytes(data) { virl_discord_udp(client, $0, $1) }
    }

    func send(opus: Data) {
        Self.withBytes(opus) { virl_discord_send(client, $0, $1) }
    }

    func next() -> DiscordAction? {
        var action = VirlDiscordAction()
        guard virl_discord_next(client, &action) else {
            return nil
        }
        let data = action.length > 0 ? Data(bytes: action.data, count: action.length) : Data()
        let text = String(data: data, encoding: .utf8) ?? ""
        let socket: DiscordSocketKind = action.socket == 0 ? .gateway : .voice
        switch action.kind {
        case 0:
            guard let url = URL(string: text) else {
                return .nothing
            }
            return .open(socket, url)
        case 1:
            return .close(socket)
        case 2:
            return .text(socket, text)
        case 3:
            return .binary(data)
        case 4:
            guard let colon = text.lastIndex(of: ":"),
                  let port = UInt16(text[text.index(after: colon)...])
            else {
                return .nothing
            }
            return .openUdp(host: String(text[..<colon]), port: port)
        case 5:
            return .closeUdp
        case 6:
            return .udp(data)
        case 7:
            return .audio(user: action.user, lost: Int(action.lost), data: data)
        case 8:
            return .state(data)
        default:
            return .nothing
        }
    }

    private static func withBytes<Result>(_ data: Data,
                                          _ body: (UnsafePointer<UInt8>?, Int) -> Result) -> Result
    {
        data.withUnsafeBytes { bytes in
            body(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count)
        }
    }
}
#else
let isDiscordAvailable = false

final class DiscordCleaner {
    let isStrong: Bool

    init(isStrong: Bool) {
        self.isStrong = isStrong
    }

    func clean(samples _: inout [Float]) -> Bool {
        true
    }
}

final class DiscordCore {
    init(token _: String) {}
    func tick(now _: UInt64) {}
    func join(server _: UInt64, channel _: UInt64) {}
    func leave() {}
    func setQuiet(muted _: Bool, deafened _: Bool) {}
    func networkChanged() {}
    func opened(socket _: DiscordSocketKind) {}
    func closed(socket _: DiscordSocketKind, code _: Int) {}
    func text(socket _: DiscordSocketKind, text _: String) {}
    func binary(data _: Data) {}
    func udp(data _: Data) {}
    func send(opus _: Data) {}

    func next() -> DiscordAction? {
        nil
    }
}
#endif
