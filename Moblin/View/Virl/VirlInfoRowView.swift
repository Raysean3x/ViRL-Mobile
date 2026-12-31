import SwiftUI

private struct ViewerCountView: View {
    let platform: Platform
    let status: PlatformStatus

    private func count() -> String? {
        if case let .live(viewerCount) = status {
            countFormatter.format(viewerCount)
        } else {
            nil
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(platform.imageName())
                .resizable()
                .scaledToFit()
                .frame(width: 15, height: 15)
            Text(count() ?? "–")
        }
        .opacity(count() == nil ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(platform.name())
        .accessibilityValue(count()
            .map { String(localized: "\($0) viewers") } ?? String(localized: "Not live"))
    }
}

struct VirlInfoRowView<Center: View>: View {
    @ObservedObject var state: VirlState
    @ObservedObject var night: VirlNightState
    @ObservedObject var status: StatusTopLeft
    @ObservedObject var uptime: StreamUptimeProvider
    @ObservedObject var recording: RecordingProvider
    @ViewBuilder let center: () -> Center

    private func platformStatus(platform: Platform) -> PlatformStatus {
        status.streamingPlatformStatuses.first { $0.platform == platform }?.status ?? .unknown
    }

    private func isEmpty() -> Bool {
        state.accounts.isEmpty && uptime.uptime == noValue && recording.length == noValue
            && state.signal == .good && !state.voiceFirst && !night.on
    }

    var body: some View {
        if !isEmpty() {
            HStack(spacing: 12) {
                ForEach(state.accounts) { account in
                    ViewerCountView(platform: account.platform,
                                    status: platformStatus(platform: account.platform))
                }
                Spacer(minLength: 0)
                center()
                Spacer(minLength: 0)
                if night.on {
                    Image(systemName: "moon.fill")
                        .foregroundStyle(VirlTheme.accent)
                        .accessibilityLabel("Night mode is on")
                }
                if state.voiceFirst {
                    Label("Voice only", systemImage: "waveform")
                        .foregroundStyle(VirlTheme.bad)
                } else if state.signal != .good {
                    Image(systemName: "wifi.exclamationmark")
                        .foregroundStyle(state.signal == .poor ? VirlTheme.bad : .yellow)
                        .accessibilityLabel(state.signal == .poor ? "Very weak signal" : "Weak signal")
                }
                if recording.length != noValue {
                    Label(recording.length, systemImage: "record.circle")
                }
                if uptime.uptime != noValue {
                    Label(uptime.uptime, systemImage: "clock")
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 4)
        } else {
            center()
        }
    }
}

extension VirlInfoRowView where Center == EmptyView {
    init(state: VirlState,
         night: VirlNightState,
         status: StatusTopLeft,
         uptime: StreamUptimeProvider,
         recording: RecordingProvider)
    {
        self.init(state: state, night: night, status: status, uptime: uptime, recording: recording) {
            EmptyView()
        }
    }
}
