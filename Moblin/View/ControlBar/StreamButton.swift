import SwiftUI

private struct StreamButtonLabel: View {
    let title: String
    let detail: String?
    let image: String
    let fill: Color
    let outline: Color?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: image)
                .font(.system(size: 14, weight: .bold))
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let detail {
                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .opacity(0.85)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        .overlay {
            RoundedRectangle(cornerRadius: VirlTheme.corner)
                .strokeBorder(outline ?? .clear, lineWidth: 3)
        }
        .contentShape(Rectangle())
    }
}

private struct StopButtonView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @ObservedObject var bitrate: Bitrate
    @Binding var presentingGoLiveNotificationConfirm: Bool
    @State private var presentingStopConfirm = false

    private func title() -> String {
        switch state.connection {
        case .connected:
            model.isSendingToObs() ? String(localized: "Camera On") : String(localized: "Live")
        case .connecting:
            String(localized: "Connecting…")
        case .disconnected:
            String(localized: "Reconnecting…")
        }
    }

    private func isConnected() -> Bool {
        state.connection == .connected
    }

    private func detail() -> String? {
        guard isConnected(), bitrate.speedMbpsOneDecimal != noValue else {
            return nil
        }
        return "\(bitrate.speedMbpsOneDecimal) Mbps"
    }

    private func outline() -> Color {
        guard isConnected() else {
            return .orange
        }
        return Color(hue: 0.36 * state.signalQuality, saturation: 0.85, brightness: 1)
    }

    var body: some View {
        StreamButtonLabel(title: title(),
                          detail: detail(),
                          image: "video.fill",
                          fill: isConnected() ? VirlTheme.live : VirlTheme.waiting,
                          outline: outline())
            .animation(.easeInOut(duration: 0.8), value: state.signalQuality)
            .animation(.easeInOut(duration: 0.3), value: state.connection)
            .onTapGesture {
                presentingStopConfirm = true
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .confirmationDialog("", isPresented: $presentingGoLiveNotificationConfirm) {
                Button("Send Go live notification") {
                    model.sendGoLiveNotification()
                }
            }
            .confirmationDialog(
                model.isSendingToObs() ? "Stop sending your camera to OBS?" : "End your stream?",
                isPresented: $presentingStopConfirm,
                titleVisibility: .visible
            ) {
                if model.stream.obsAutoStopStream, model.stream.obsAutoStopRecording {
                    Button("End but leave OBS streaming and recording") {
                        _ = model.stopStream(
                            stopObsStreamIfEnabled: false,
                            stopObsRecordingIfEnabled: false
                        )
                    }
                } else if model.stream.obsAutoStopStream {
                    Button("End but leave OBS streaming") {
                        _ = model.stopStream(stopObsStreamIfEnabled: false)
                    }
                } else if model.stream.obsAutoStopRecording {
                    Button("End but leave OBS recording") {
                        _ = model.stopStream(stopObsRecordingIfEnabled: false)
                    }
                }
                if model.stream.twitchLoggedIn {
                    Button("Raid a friend first") {
                        model.showRaidPage()
                    }
                }
                Button(model.isSendingToObs() ? "Stop Camera" : "End") {
                    _ = model.stopStream()
                }
            }
    }
}

private struct StartButtonView: View {
    let model: Model
    @Binding var presentingGoLiveNotificationConfirm: Bool
    @State private var presentingGoLiveConfirm = false

    private func start() {
        guard model.allowGoLive() else {
            return
        }
        model.startStream()
        if model.isGoLiveNotificationConfigured() {
            presentingGoLiveNotificationConfirm = true
        }
    }

    var body: some View {
        StreamButtonLabel(title: model.isSendingToObs() ? String(localized: "Start Camera")
            : String(localized: "Go Live"),
            detail: nil,
            image: "video.fill",
            fill: VirlTheme.stop,
            outline: nil)
            .onTapGesture {
                model.refreshToolkit(force: true)
                if model.isSendingToObs() {
                    start()
                } else {
                    presentingGoLiveConfirm = true
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .confirmationDialog("You are about to go live to '\(model.stream.name)'!",
                                isPresented: $presentingGoLiveConfirm,
                                titleVisibility: .visible)
            {
                Button("Go Live") {
                    start()
                }
            }
    }
}

struct StreamButton: View {
    @EnvironmentObject var model: Model
    @ObservedObject var show: Show
    @State private var presentingGoLiveNotificationConfirm = false

    var body: some View {
        if model.isLive {
            StopButtonView(model: model,
                           state: model.virlState,
                           bitrate: model.bitrate,
                           presentingGoLiveNotificationConfirm: $presentingGoLiveNotificationConfirm)
                .disabled(show.chatPhone)
                .opacity(show.chatPhone ? 0.5 : 1)
        } else if model.isStreamConfigured() {
            StartButtonView(model: model,
                            presentingGoLiveNotificationConfirm: $presentingGoLiveNotificationConfirm)
                .disabled(show.chatPhone)
                .opacity(show.chatPhone ? 0.5 : 1)
        } else {
            StreamButtonLabel(title: String(localized: "Connect to your PC"),
                              detail: nil,
                              image: "qrcode.viewfinder",
                              fill: VirlTheme.accentStrong,
                              outline: nil)
                .onTapGesture {
                    model.selectVirlTab(tab: .toolkit)
                }
        }
    }
}
