import Foundation

enum GameMapTarget: Equatable {
    case point(GameMapPoint)
    case search(String)
}

private func isMapHost(host: String) -> Bool {
    let host = host.lowercased()
    let names = ["goo.gl", "maps.apple.com", "maps.apple"]
    if names.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
        return true
    }
    let parts = host.split(separator: ".")
    guard let index = parts.lastIndex(of: "google") else {
        return false
    }
    let ending = parts.suffix(from: index + 1)
    return ending == ["com"]
        || (ending.count == 1 && ending.allSatisfy { $0.count == 2 })
        || (ending.count == 2 && ["com", "co"].contains(ending.first) && ending.last?.count == 2)
}

func findMapLink(text: String) -> URL? {
    for word in text.split(whereSeparator: { $0.isWhitespace }) {
        guard let start = word.range(of: "https://", options: .caseInsensitive),
              let url = URL(string: String(word[start.lowerBound...])),
              let host = url.host, isMapHost(host: host)
        else {
            continue
        }
        return url
    }
    return nil
}

private func parsePoint(text: String) -> GameMapPoint? {
    let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    guard parts.count == 2, let latitude = Double(parts[0]), let longitude = Double(parts[1]) else {
        return nil
    }
    return makePoint(latitude: latitude, longitude: longitude)
}

private func makePoint(latitude: Double, longitude: Double) -> GameMapPoint? {
    guard abs(latitude) <= 90, abs(longitude) <= 180, latitude != 0 || longitude != 0 else {
        return nil
    }
    return GameMapPoint(latitude: latitude, longitude: longitude)
}

private func lastNumbers(text: String, first: String, second: String) -> (Double, Double)? {
    var result: (Double, Double)?
    for part in text.components(separatedBy: first).dropFirst() {
        guard let range = part.range(of: second), let one = Double(part[..<range.lowerBound]) else {
            continue
        }
        let rest = part[range.upperBound...].prefix { $0.isNumber || $0 == "." || $0 == "-" }
        if let two = Double(rest) {
            result = (one, two)
        }
    }
    return result
}

private func parseTarget(text: String) -> GameMapTarget? {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
        return nil
    }
    if let point = parsePoint(text: text) {
        return .point(point)
    }
    return .search(text)
}

func parseMapLink(url: URL) -> GameMapTarget? {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
        return nil
    }
    let items = components.queryItems ?? []
    func value(_ name: String) -> String? {
        guard let value = items.first(where: { $0.name == name })?.value, !value.isEmpty else {
            return nil
        }
        return value.replacingOccurrences(of: "+", with: " ")
    }
    if let next = value("continue") ?? value("link"), let url = URL(string: next), url != url.absoluteURL
        || url.host != components.host || url.path != components.path
    {
        return parseMapLink(url: url)
    }
    let path = components.path
    if let (longitude, latitude) = lastNumbers(text: path, first: "!1d", second: "!2d"),
       path.contains("/dir/"),
       let point = makePoint(latitude: latitude, longitude: longitude)
    {
        return .point(point)
    }
    if let (latitude, longitude) = lastNumbers(text: path, first: "!3d", second: "!4d"),
       let point = makePoint(latitude: latitude, longitude: longitude)
    {
        return .point(point)
    }
    for name in ["destination", "daddr", "coordinate", "ll", "query", "q", "address"] {
        if let value = value(name), let target = parseTarget(text: value) {
            return target
        }
    }
    let parts = path.split(separator: "/").map { String($0).replacingOccurrences(of: "+", with: " ") }
    if let index = parts.firstIndex(where: { ["dir", "place", "search"].contains($0) }) {
        let names = parts[(index + 1)...].prefix { !$0.hasPrefix("@") && !$0.hasPrefix("data=") }
        if let name = parts[index] == "dir" ? names.last : names.first,
           parts[index] != "dir" || names.count > 1 || path.contains("/dir//"),
           let target = parseTarget(text: name)
        {
            return target
        }
    }
    if let view = parts.first(where: { $0.hasPrefix("@") }) {
        let numbers = view.dropFirst().split(separator: ",").prefix(2).joined(separator: ",")
        return parsePoint(text: numbers).map { .point($0) }
    }
    return nil
}
