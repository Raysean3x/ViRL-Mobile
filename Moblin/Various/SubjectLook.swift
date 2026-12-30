import CoreGraphics
import Foundation

private let columns = 14
private let rows = 16
private let zones = 2
private let chromaBins = 6
private let brightnessBins = 5
private let zoneBins = chromaBins * chromaBins + brightnessBins

struct SubjectLook: Equatable {
    private(set) var values: [Float]

    func similarity(to other: SubjectLook) -> Double {
        guard values.count == other.values.count, !values.isEmpty else {
            return 0
        }
        var parts = [Float](repeating: 0, count: zones * 2)
        for index in values.indices {
            let part = index / zoneBins * 2 + (index % zoneBins < chromaBins * chromaBins ? 0 : 1)
            parts[part] += (values[index] * other.values[index]).squareRoot()
        }
        let average = parts.reduce(0, +) / Float(parts.count)
        return Double((average + (parts.min() ?? 0)) / 2)
    }

    mutating func learn(from other: SubjectLook, part: Float) {
        guard values.count == other.values.count else {
            return
        }
        for index in values.indices {
            values[index] += (other.values[index] - values[index]) * part
        }
    }
}

struct SubjectPicture {
    let brightness: UnsafePointer<UInt8>
    let brightnessStride: Int
    let chroma: UnsafePointer<UInt8>
    let chromaStride: Int
    let width: Int
    let height: Int

    func averageBrightness() -> Double {
        var sum = 0
        var count = 0
        for y in stride(from: height / 32, to: height, by: max(height / 16, 1)) {
            for x in stride(from: width / 32, to: width, by: max(width / 16, 1)) {
                sum += Int(brightness[y * brightnessStride + x])
                count += 1
            }
        }
        return max(Double(sum) / Double(max(count, 1)), 8)
    }

    func look(box: CGRect, average: Double) -> SubjectLook? {
        let left = (box.minX + box.width * 0.22) * Double(width)
        let top = (box.minY + box.height * 0.32) * Double(height)
        let boxWidth = box.width * 0.56 * Double(width)
        let boxHeight = box.height * 0.6 * Double(height)
        guard boxWidth >= 8, boxHeight >= 8 else {
            return nil
        }
        var values = [Float](repeating: 0, count: zones * zoneBins)
        var counts = [Float](repeating: 0, count: zones)
        for row in 0 ..< rows {
            let y = Int(top + (Double(row) + 0.5) / Double(rows) * boxHeight)
            guard y >= 0, y < height else {
                continue
            }
            let zone = row * zones / rows
            for column in 0 ..< columns {
                let x = Int(left + (Double(column) + 0.5) / Double(columns) * boxWidth)
                guard x >= 0, x < width else {
                    continue
                }
                let chromaIndex = y / 2 * chromaStride + x / 2 * 2
                addChroma(blue: Double(chroma[chromaIndex]) - 128,
                          red: Double(chroma[chromaIndex + 1]) - 128,
                          offset: zone * zoneBins,
                          values: &values)
                addBrightness(Double(brightness[y * brightnessStride + x]) / average,
                              offset: zone * zoneBins + chromaBins * chromaBins,
                              values: &values)
                counts[zone] += 1
            }
        }
        guard counts.allSatisfy({ $0 > Float(rows * columns / zones / 3) }) else {
            return nil
        }
        for index in values.indices {
            values[index] /= counts[index / zoneBins]
        }
        return SubjectLook(values: values)
    }

    private func addChroma(blue: Double, red: Double, offset: Int, values: inout [Float]) {
        let (blueBin, bluePart) = split(chromaPosition(blue), bins: chromaBins)
        let (redBin, redPart) = split(chromaPosition(red), bins: chromaBins)
        for (first, firstPart) in [(blueBin, 1 - bluePart), (blueBin + 1, bluePart)] where firstPart > 0 {
            for (second, secondPart) in [(redBin, 1 - redPart), (redBin + 1, redPart)] where secondPart > 0 {
                values[offset + first * chromaBins + second] += Float(firstPart * secondPart)
            }
        }
    }

    private func addBrightness(_ value: Double, offset: Int, values: inout [Float]) {
        let position = (log2(max(value, 0.05)) + 2.5) / 4 * Double(brightnessBins - 1)
        let (bin, part) = split(position, bins: brightnessBins)
        values[offset + bin] += Float(1 - part)
        if part > 0 {
            values[offset + bin + 1] += Float(part)
        }
    }

    private func chromaPosition(_ value: Double) -> Double {
        let bent = log1p(abs(value) / 8) / log1p(10) * (value < 0 ? -1 : 1)
        return (bent + 1) / 2 * Double(chromaBins - 1)
    }

    private func split(_ position: Double, bins: Int) -> (bin: Int, part: Double) {
        let position = min(max(position, 0), Double(bins - 1))
        let bin = min(Int(position), bins - 2)
        return (bin, position - Double(bin))
    }
}
