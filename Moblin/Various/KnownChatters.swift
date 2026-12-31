import Foundation

private let learningSeconds = 12.0 * 3600
private let learningChatters = 5
private let maximumNames = 20000
private let bots: Set<String> = [
    "nightbot", "streamelements", "streamlabs", "moobot", "fossabot", "botrix", "botrixoficial",
    "kickbot", "wizebot", "soundalerts", "sery_bot", "pokemoncommunitygame",
]

struct KnownChatters: Codable {
    private var names: [String] = []
    private var start: Date?
    private var lookup: Set<String> = []

    enum CodingKeys: CodingKey {
        case names
        case start
    }

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        names = try container.decode([String].self, forKey: .names)
        start = try container.decodeIfPresent(Date.self, forKey: .start)
        lookup = Set(names)
    }

    mutating func isNew(site: String, user: String, now: Date) -> Bool {
        let user = user.lowercased()
        guard !bots.contains(user) else {
            return false
        }
        let isLearned = start.map { now.timeIntervalSince($0) > learningSeconds } ?? false
            && names.count >= learningChatters
        start = start ?? now
        let name = "\(site)/\(user)"
        guard lookup.insert(name).inserted else {
            return false
        }
        names.append(name)
        if names.count > maximumNames {
            lookup.remove(names.removeFirst())
        }
        return isLearned
    }
}
