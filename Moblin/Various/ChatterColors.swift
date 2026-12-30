import Foundation

struct ChatterSlots: Equatable {
    var different: Int
    var site: Int
}

private struct SlotOwner {
    let name: String
    var latestUse: Int
}

private struct SlotTable {
    private var owners: [SlotOwner?]
    private var uses = 0

    init(count: Int) {
        owners = Array(repeating: nil, count: count)
    }

    mutating func slot(name: String) -> Int {
        uses += 1
        let slot = findSlot(name: name)
        owners[slot] = SlotOwner(name: name, latestUse: uses)
        return slot
    }

    private func findSlot(name: String) -> Int {
        if let slot = owners.firstIndex(where: { $0?.name == name }) {
            return slot
        }
        let preferred = stableHash(name) % owners.count
        for offset in owners.indices {
            let slot = (preferred + offset) % owners.count
            if owners[slot] == nil {
                return slot
            }
        }
        return owners.indices.min { latestUse($0) < latestUse($1) } ?? preferred
    }

    private func latestUse(_ slot: Int) -> Int {
        owners[slot]?.latestUse ?? 0
    }

    private func stableHash(_ name: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in name.utf8 {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        return Int(hash % 65521)
    }
}

struct ChatterColors {
    static let numberOfDifferentSlots = 12
    static let numberOfSiteSlots = 6
    private var different = SlotTable(count: numberOfDifferentSlots)
    private var sites: [String: SlotTable] = [:]

    mutating func slots(site: String, user: String) -> ChatterSlots {
        let user = user.lowercased()
        return ChatterSlots(
            different: different.slot(name: "\(site)/\(user)"),
            site: sites[site, default: SlotTable(count: Self.numberOfSiteSlots)].slot(name: user)
        )
    }
}
