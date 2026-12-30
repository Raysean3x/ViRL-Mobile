import Foundation

struct GameMapColor: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: UInt32) {
        red = Double(hex >> 16 & 0xFF)
        green = Double(hex >> 8 & 0xFF)
        blue = Double(hex & 0xFF)
    }
}

enum GameMapShape {
    case wide
    case round
    case square
}

enum GameMapArrow {
    case sharp
    case round
    case block
}

struct GameMapPalette {
    let land: GameMapColor
    let road: GameMapColor
    let water: GameMapColor
    let park: GameMapColor
    let route: GameMapColor
    let routeEdge: GameMapColor
    let arrow: GameMapColor
    let frame: GameMapColor
    let shape: GameMapShape
    let arrowShape: GameMapArrow
    var tilt = 0.0
    var dashes: [Double] = []
    var grid = false
    var rings = false
    var pixels = 0
    var paper = 0.0
}

enum GameMapLook: String, Codable, CaseIterable {
    case neon
    case street
    case quest
    case battle
    case visor
    case retro

    init(from decoder: any Decoder) throws {
        self = try GameMapLook(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .neon
    }

    func palette() -> GameMapPalette {
        switch self {
        case .neon:
            GameMapPalette(land: .init(0x241A3D),
                           road: .init(0x8F7DCB),
                           water: .init(0x0D4A6B),
                           park: .init(0x1F4A4A),
                           route: .init(0xFF4FA0),
                           routeEdge: .init(0x5A0F3A),
                           arrow: .init(0xFFFFFF),
                           frame: .init(0x100A1F),
                           shape: .wide,
                           arrowShape: .sharp,
                           tilt: 0.16)
        case .street:
            GameMapPalette(land: .init(0x2A2D31),
                           road: .init(0xC9CDD2),
                           water: .init(0x3D5A73),
                           park: .init(0x38463A),
                           route: .init(0xF5B53D),
                           routeEdge: .init(0x4A3408),
                           arrow: .init(0xFFFFFF),
                           frame: .init(0x0B0C0E),
                           shape: .wide,
                           arrowShape: .sharp)
        case .quest:
            GameMapPalette(land: .init(0xD9BF8C),
                           road: .init(0x7A5230),
                           water: .init(0x86A9A3),
                           park: .init(0xA9A867),
                           route: .init(0xB3261E),
                           routeEdge: .init(0xD9BF8C),
                           arrow: .init(0x5A1712),
                           frame: .init(0x6B4A1F),
                           shape: .round,
                           arrowShape: .round,
                           dashes: [3, 2],
                           paper: 0.10)
        case .battle:
            GameMapPalette(land: .init(0x5E6B4A),
                           road: .init(0xC8C2A4),
                           water: .init(0x35606E),
                           park: .init(0x46593A),
                           route: .init(0xFFFFFF),
                           routeEdge: .init(0x20261A),
                           arrow: .init(0xFFD21F),
                           frame: .init(0x171B12),
                           shape: .square,
                           arrowShape: .sharp,
                           grid: true)
        case .visor:
            GameMapPalette(land: .init(0x04202B),
                           road: .init(0x1C8FA3),
                           water: .init(0x063C57),
                           park: .init(0x07383A),
                           route: .init(0xFF8A2B),
                           routeEdge: .init(0x4A2200),
                           arrow: .init(0xE8FCFF),
                           frame: .init(0x2BC4D9),
                           shape: .round,
                           arrowShape: .sharp,
                           rings: true)
        case .retro:
            GameMapPalette(land: .init(0x5B8C3A),
                           road: .init(0xE3D9A0),
                           water: .init(0x3A66B8),
                           park: .init(0x3D6B2A),
                           route: .init(0xE03A2F),
                           routeEdge: .init(0x5A120E),
                           arrow: .init(0xFFFFFF),
                           frame: .init(0x1C1C1C),
                           shape: .square,
                           arrowShape: .block,
                           pixels: 96)
        }
    }
}

private struct MapTone {
    var luminance = 0.0
    var blueness = 0.0
    var greenness = 0.0

    init(red: Double, green: Double, blue: Double) {
        luminance = red * 0.3 + green * 0.59 + blue * 0.11
        blueness = blue - red
        greenness = green - (red + blue) / 2
    }
}

private func findLand(pixels: UnsafeMutableBufferPointer<UInt8>) -> (land: MapTone, road: Double) {
    var counts = [Int](repeating: 0, count: 4096)
    var total = 0
    for index in stride(from: 0, to: pixels.count - 3, by: 28) {
        let key = Int(pixels[index] >> 4) << 8 | Int(pixels[index + 1] >> 4) << 4 |
            Int(pixels[index + 2] >> 4)
        counts[key] += 1
        total += 1
    }
    var land = 0
    var landCount = -1
    for (key, count) in counts.enumerated() {
        let tone = MapTone(red: Double(key >> 8 & 15), green: Double(key >> 4 & 15), blue: Double(key & 15))
        if count > landCount, tone.blueness < 4, tone.greenness < 2.5 {
            land = key
            landCount = count
        }
    }
    var red = 0.0
    var green = 0.0
    var blue = 0.0
    var count = 0.0
    var brighter = [Int](repeating: 0, count: 256)
    for index in stride(from: 0, to: pixels.count - 3, by: 28) {
        let key = Int(pixels[index] >> 4) << 8 | Int(pixels[index + 1] >> 4) << 4 |
            Int(pixels[index + 2] >> 4)
        if key == land {
            red += Double(pixels[index])
            green += Double(pixels[index + 1])
            blue += Double(pixels[index + 2])
            count += 1
        }
    }
    let tone = MapTone(red: red / max(count, 1), green: green / max(count, 1), blue: blue / max(count, 1))
    var brighterCount = 0
    for index in stride(from: 0, to: pixels.count - 3, by: 28) {
        let pixel = MapTone(red: Double(pixels[index]),
                            green: Double(pixels[index + 1]),
                            blue: Double(pixels[index + 2]))
        if pixel.luminance > tone.luminance + 10 {
            brighter[min(Int(pixel.luminance), 255)] += 1
            brighterCount += 1
        }
    }
    var road = tone.luminance + 40
    var sum = 0
    for (luminance, count) in brighter.enumerated() where brighterCount > 0 {
        sum += count
        if sum * 2 >= brighterCount {
            road = Double(luminance)
            break
        }
    }
    return (tone, max(road, tone.luminance + 14))
}

private func rise(_ value: Double, _ from: Double, _ to: Double) -> Double {
    min(max((value - from) / (to - from), 0), 1)
}

func paintGameMap(pixels: UnsafeMutableBufferPointer<UInt8>, width: Int, look: GameMapLook) {
    let palette = look.palette()
    let (land, road) = findLand(pixels: pixels)
    let roadSpan = road - land.luminance
    var table: [UInt32: UInt32] = [:]
    table.reserveCapacity(4096)
    for index in stride(from: 0, to: pixels.count - 3, by: 4) {
        let key = UInt32(pixels[index] >> 1) << 14 | UInt32(pixels[index + 1] >> 1) << 7
            | UInt32(pixels[index + 2] >> 1)
        let color: UInt32
        if let known = table[key] {
            color = known
        } else {
            let tone = MapTone(red: Double(pixels[index]),
                               green: Double(pixels[index + 1]),
                               blue: Double(pixels[index + 2]))
            color = paint(tone: tone, land: land, roadSpan: roadSpan, palette: palette)
            table[key] = color
        }
        pixels[index] = UInt8(color >> 16 & 0xFF)
        pixels[index + 1] = UInt8(color >> 8 & 0xFF)
        pixels[index + 2] = UInt8(color & 0xFF)
        pixels[index + 3] = 255
    }
    if palette.paper > 0 {
        addPaper(pixels: pixels, width: width, strength: palette.paper)
    }
}

private func paint(tone: MapTone, land: MapTone, roadSpan: Double, palette: GameMapPalette) -> UInt32 {
    let above = tone.luminance - land.luminance
    let water = rise(tone.blueness - land.blueness, 12, 28) * (1 - rise(above, roadSpan * 1.2, roadSpan * 2))
    let park = rise(tone.greenness - land.greenness, 5, 14) * (1 - water)
    let road = rise(above, roadSpan * 0.3, roadSpan * 0.85) * (1 - water) * (1 - park)
    func mix(_ value: (GameMapColor) -> Double) -> UInt32 {
        var result = value(palette.land)
        result += (value(palette.park) - result) * park
        result += (value(palette.water) - result) * water
        result += (value(palette.road) - result) * road
        return UInt32(min(max(result, 0), 255))
    }
    return mix { $0.red } << 16 | mix { $0.green } << 8 | mix { $0.blue }
}

private func addPaper(pixels: UnsafeMutableBufferPointer<UInt8>, width: Int, strength: Double) {
    let cell = 24
    func corner(_ x: Int, _ y: Int) -> Double {
        var value = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
        value = (value ^ (value >> 13)) &* 1_274_126_177
        return Double((value ^ (value >> 16)) & 0xFF) / 255
    }
    for y in 0 ..< pixels.count / 4 / width {
        let row = y / cell
        let partY = Double(y % cell) / Double(cell)
        for x in 0 ..< width {
            let column = x / cell
            let partX = Double(x % cell) / Double(cell)
            let top = corner(column, row) * (1 - partX) + corner(column + 1, row) * partX
            let bottom = corner(column, row + 1) * (1 - partX) + corner(column + 1, row + 1) * partX
            let factor = 1 - strength * (top * (1 - partY) + bottom * partY)
            let index = (y * width + x) * 4
            for offset in 0 ..< 3 {
                pixels[index + offset] = UInt8(Double(pixels[index + offset]) * factor)
            }
        }
    }
}
