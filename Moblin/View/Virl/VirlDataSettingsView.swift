import SwiftUI

private struct DataUseRowView: View {
    let title: String
    let detail: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(VirlTheme.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct VirlDataSettingsView: View {
    let model: Model
    @ObservedObject var stream: SettingsStream

    private func detail(bitrate: UInt32) -> String {
        let audioBitrate = UInt32(stream.audioBitrate)
        let gigabytes = VirlDataUse.gigabytesPerHour(videoBitrate: bitrate, audioBitrate: audioBitrate)
        let megabits = formatOneDecimal(Float(bitrate) / 1_000_000)
        return String(localized: "\(megabits) Mbps, up to \(formatOneDecimal(Float(gigabytes))) GB an hour")
    }

    private func isCustom() -> Bool {
        !VirlDataUse.allCases.contains { $0.bitrate() == stream.bitrate }
    }

    var body: some View {
        Form {
            Section {
                ForEach(VirlDataUse.allCases, id: \.self) { use in
                    DataUseRowView(title: use.toString(),
                                   detail: detail(bitrate: use.bitrate()),
                                   selected: stream.bitrate == use.bitrate())
                    {
                        model.setDataUse(bitrate: use.bitrate())
                    }
                }
                if isCustom() {
                    DataUseRowView(title: String(localized: "Your own"),
                                   detail: detail(bitrate: stream.bitrate),
                                   selected: true) {}
                }
            } footer: {
                Text("You can change this while you're live. A weak signal lowers it by itself.")
            }
            Section {
                Toggle("Newer video format", isOn: Binding(get: {
                    stream.codec == .h265hevc
                }, set: { on in
                    model.setSmallVideo(on: on)
                }))
                .disabled(model.isLive)
            } footer: {
                VirlHelpView {
                    Text("""
                    HEVC looks better with the same data. Turn it off if the picture stutters or stays black \
                    in OBS.
                    """)
                }
            }
        }
        .navigationTitle("Quality and data")
    }
}
