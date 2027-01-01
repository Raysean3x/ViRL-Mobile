import Foundation

private let sampleRate = 44100.0
private let noteGap = 0.12

func makeSupportChime(notes: [Double]) -> Data {
    let seconds = noteGap * Double(notes.count) + 0.55
    let count = Int(seconds * sampleRate)
    var samples = Data(capacity: 2 * count)
    for index in 0 ..< count {
        let time = Double(index) / sampleRate
        var sample = 0.0
        for (number, note) in notes.enumerated() {
            let age = time - noteGap * Double(number)
            guard age > 0 else {
                continue
            }
            let shape: Double = min(age / 0.01, 1) * exp(-10 * age)
            let turn = 2 * Double.pi * note * age
            sample += (sin(turn) + 0.25 * sin(2 * turn)) * shape
        }
        let end = min((seconds - time) / 0.03, 1)
        append(UInt16(bitPattern: Int16(min(max(sample * end * 0.4, -1), 1) * 32000)), to: &samples)
    }
    return makeWave(samples: samples)
}

private func append(_ value: some FixedWidthInteger, to data: inout Data) {
    withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
}

private func makeWave(samples: Data) -> Data {
    let rate = UInt32(sampleRate)
    var wave = Data("RIFF".utf8)
    append(UInt32(36 + samples.count), to: &wave)
    wave.append(Data("WAVEfmt ".utf8))
    append(UInt32(16), to: &wave)
    append(UInt16(1), to: &wave)
    append(UInt16(1), to: &wave)
    append(rate, to: &wave)
    append(2 * rate, to: &wave)
    append(UInt16(2), to: &wave)
    append(UInt16(16), to: &wave)
    wave.append(Data("data".utf8))
    append(UInt32(samples.count), to: &wave)
    wave.append(samples)
    return wave
}
