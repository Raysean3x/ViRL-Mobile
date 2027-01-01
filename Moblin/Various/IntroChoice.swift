import Foundation

private let goldOdds = 50

enum IntroChoice: String, CaseIterable {
    case first = "First"
    case smash = "Smash"
    case explode = "Explode"
    case comet = "Comet"
    case flood = "Flood"
    case orbit = "Orbit"
    case gold = "Gold"

    private static let everyday: [IntroChoice] = [.smash, .explode, .comet, .flood, .orbit]

    static func pick(last: IntroChoice?) -> IntroChoice {
        guard let last else {
            return .first
        }
        if last != .gold, Int.random(in: 0 ..< goldOdds) == 0 {
            return .gold
        }
        return everyday.filter { $0 != last }.randomElement() ?? .smash
    }

    func fileName(isPortrait: Bool) -> String {
        "Intro\(rawValue)\(isPortrait ? "Portrait" : "Landscape")"
    }
}
