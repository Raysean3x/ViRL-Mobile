import Foundation

struct SettingsVirlDiscord: Codable, Equatable {
    var server: String = ""
    var channel: String = ""
    var viewersHear: Bool = false
    var volume: Float = 1

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        server = container.decode(.server, String.self, "")
        channel = container.decode(.channel, String.self, "")
        viewersHear = container.decode(.viewersHear, Bool.self, false)
        volume = container.decode(.volume, Float.self, 1)
    }
}
