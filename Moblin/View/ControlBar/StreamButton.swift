import SwiftUI

private struct StreamButtonLabel: View {
    let welcome: VirlWelcome
    let goLive: VirlGoLive
    let title: String
    let detail: String?
    let image: String
    let fill: Color
    let outline: Color?
    var slide: EndSlide?
    var isStill = false

    private func isSliding() -> Bool {
        slide?.isActive() == true
    }

    private func background() -> some View {
        ZStack {
            fill
            VirlWelcomeFillView(welcome: welcome)
            GoLiveFillView(goLive: goLive)
            if let slide, slide.isActive() {
                VirlTheme.card
                    .transition(.opacity)
                VirlEndSlideView(
                    slide: slide,
                    start: SlideColor(color: VirlTheme.accentStrong),
                    isStill: isStill
                )
            }
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            if slide == nil {
                Image(systemName: image)
                    .font(.system(size: 14, weight: .bold))
            }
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
        .modifier(VirlWelcomeLabelModifier(welcome: welcome))
        .padding(.leading, slide == nil || isSliding() ? 10 : 30)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
        .overlay(alignment: .leading) {
            if slide != nil, !isSliding() {
                Image(systemName: image)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.leading, 12)
            }
        }
        .background(background())
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        .overlay {
            RoundedRectangle(cornerRadius: VirlTheme.corner)
                .strokeBorder(outline ?? .clear, lineWidth: 3)
                .opacity(isSliding() ? 0.2 : 1)
        }
        .modifier(VirlWelcomeGlowModifier(welcome: welcome))
        .modifier(GoLiveGlowModifier(goLive: goLive))
        .contentShape(Rectangle())
    }
}

private struct StopButtonView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @ObservedObject var bitrate: Bitrate
    @Binding var presentingGoLiveNotificationConfirm: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var presentingStopConfirm = false
    @State private var slide = EndSlide.idle
    @State private var width: CGFloat = 0
    @State private var touches = 0
    @State private var lastStep = 0
    @GestureState private var isTouching = false

    private func slideTitle() -> String? {
        switch slide {
        case .idle:
            nil
        case .blocked:
            String(localized: "Use one finger")
        case let .sliding(progress):
            if progress > 0.7 {
                String(localized: "Almost there")
            } else if model.isSendingToObs() {
                String(localized: "Slide to stop")
            } else {
                String(localized: "Slide to end")
            }
        case .leaving:
            String(localized: "Still live")
        }
    }

    private func slideMoved(value: DragGesture.Value) {
        switch slide {
        case .blocked:
            return
        case .idle, .leaving:
            guard EndSlide.canStart(x: value.startLocation.x, width: width),
                  value.translation.width > abs(value.translation.height)
            else {
                return
            }
            lastStep = 0
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .sliding:
            break
        }
        guard touches <= 1, abs(value.translation.height) < 80 else {
            withAnimation(.virlOpen) {
                slide = .blocked
            }
            return
        }
        let progress = EndSlide.progress(startX: value.startLocation.x, x: value.location.x, width: width)
        if slide.isActive() {
            slide = .sliding(progress: progress)
        } else {
            withAnimation(.easeOut(duration: 0.15)) {
                slide = .sliding(progress: progress)
            }
        }
        buzz(progress: progress)
        if progress >= 1 {
            slide = .blocked
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            _ = model.stopStream()
        }
    }

    private func buzz(progress: Double) {
        let step = Int(progress * 8)
        if step > lastStep {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.25 + 0.65 * progress)
        }
        lastStep = step
    }

    private func slideLetGo() {
        if case let .sliding(progress) = slide {
            slide = .leaving(from: progress, since: Date())
        } else if slide == .blocked {
            withAnimation(.virlOpen) {
                slide = .idle
            }
        }
    }

    private func settle() async {
        guard case .leaving = slide else {
            return
        }
        try? await Task.sleep(nanoseconds: EndSlide.leaveNanoseconds)
        guard !Task.isCancelled, case .leaving = slide else {
            return
        }
        withAnimation(.virlOpen) {
            slide = .idle
        }
    }

    private func measure() -> some View {
        GeometryReader { metrics in
            TouchCountView { count in
                touches = count
            }
            .onAppear {
                width = metrics.size.width
            }
            .onChange(of: metrics.size.width) { value in
                width = value
            }
        }
    }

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

    private func slidingLabel() -> some View {
        StreamButtonLabel(welcome: model.welcome, goLive: model.goLive, title: slideTitle() ?? title(),
                          detail: slide == .idle ? detail() : nil,
                          image: "chevron.right.2",
                          fill: isConnected() ? VirlTheme.live : VirlTheme.waiting,
                          outline: outline(),
                          slide: slide,
                          isStill: reduceMotion || state.powerSaving)
            .background(measure())
            .animation(.easeInOut(duration: 0.8), value: state.signalQuality)
            .animation(.easeInOut(duration: 0.3), value: state.connection)
            .onTapGesture {
                presentingStopConfirm = true
            }
            .gesture(
                DragGesture(minimumDistance: 10)
                    .updating($isTouching) { _, isTouching, _ in
                        isTouching = true
                    }
                    .onChanged { value in
                        slideMoved(value: value)
                    }
            )
            .onChange(of: isTouching) { isTouching in
                if !isTouching {
                    slideLetGo()
                }
            }
            .task(id: slide.isLeaving()) {
                await settle()
            }
    }

    var body: some View {
        slidingLabel()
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
        model.startGoLiveLiquid()
        model.startStream()
        if model.isGoLiveNotificationConfigured() {
            presentingGoLiveNotificationConfirm = true
        }
    }

    var body: some View {
        StreamButtonLabel(
            welcome: model.welcome,
            goLive: model.goLive,
            title: model.isSendingToObs() ? String(localized: "Start Camera")
                : String(localized: "Go Live"),
            detail: nil,
            image: "video.fill",
            fill: VirlTheme.stop,
            outline: nil
        )
        .onAppear {
            model.goLive.cancel()
        }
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

    @ViewBuilder
    private func button() -> some View {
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
            StreamButtonLabel(
                welcome: model.welcome,
                goLive: model.goLive,
                title: String(localized: "Connect to your PC"),
                detail: nil,
                image: "qrcode.viewfinder",
                fill: VirlTheme.accentStrong,
                outline: nil
            )
            .onTapGesture {
                model.selectVirlTab(tab: .toolkit)
            }
        }
    }

    var body: some View {
        button()
            .background(VirlWelcomeButtonFrameView(welcome: model.welcome))
    }
}
