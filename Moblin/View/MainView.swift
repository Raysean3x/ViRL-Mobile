import AVFoundation
import SwiftUI
import WebKit

struct CloseButtonView: View {
    let onClose: () -> Void

    var body: some View {
        Button {
            onClose()
        } label: {
            if #available(iOS 26, *) {
                Image(systemName: "xmark")
                    .foregroundStyle(.foreground)
                    .frame(width: 12, height: 12)
                    .padding()
                    .glassEffect()
                    .padding(2)
            } else {
                Image(systemName: "xmark")
                    .frame(width: 30, height: 30)
                    .overlay(
                        Circle()
                            .stroke(.gray)
                    )
                    .foregroundStyle(.gray)
                    .padding(7)
            }
        }
    }
}

struct CloseButtonTopRightView: View {
    let onClose: () -> Void

    var body: some View {
        HStack {
            Spacer()
            VStack {
                CloseButtonView(onClose: onClose)
                    .padding()
                Spacer()
            }
        }
    }
}

private struct PanelButtonsInPanelView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var panelState: PanelState

    private func close() {
        model.toggleShowingPanel(type: nil, panel: .none)
        model.updateLutsButtonState()
        model.updateAutoSceneSwitcherButtonState()
    }

    var body: some View {
        if !panelState.searching, ![.none, .chat, .toolkit, .settings].contains(model.showingPanel) {
            CloseButtonTopRightView(onClose: close)
                .padding(-8)
        }
    }
}

private struct MenuView: View {
    @EnvironmentObject var model: Model
    let panel: ShowingPanel

    var body: some View {
        switch panel {
        case .settings:
            NavigationStack {
                SettingsView(database: model.database)
                    .virlPanel()
            }
        case .bitrate:
            NavigationStack {
                QuickButtonBitrateView(model: model, database: model.database, stream: model.stream)
                    .virlPanel()
            }
        case .mic:
            NavigationStack {
                VirlMicPanelView(model: model, mics: model.database.mics, modelMic: model.mic)
                    .virlPanel()
            }
        case .streamSwitcher:
            NavigationStack {
                QuickButtonStreamSwitcherView(database: model.database)
                    .virlPanel()
            }
        case .luts:
            NavigationStack {
                QuickButtonLutsView(model: model, color: model.database.color)
                    .virlPanel()
            }
        case .obs:
            NavigationStack {
                if model.database.virl.isPaired() {
                    VirlObsView(model: model, virl: model.database.virl, toolkit: model.toolkit)
                        .virlPanel()
                } else {
                    QuickButtonObsView(stream: model.stream, obsQuickButton: model.obsQuickButton)
                        .virlPanel()
                }
            }
        case .sceneWidgets:
            NavigationStack {
                QuickButtonSceneWidgetsView(sceneSelector: model.sceneSelector)
                    .virlPanel()
            }
        case .widgetControls:
            NavigationStack {
                QuickButtonWidgetControlsView(sceneSelector: model.sceneSelector)
                    .virlPanel()
            }
        case .toolkit:
            NavigationStack {
                ToolkitView(model: model, virl: model.database.virl, toolkit: model.toolkit)
                    .virlPanel()
            }
        case .virlCamera:
            NavigationStack {
                VirlCameraPanelView(model: model,
                                    videoSources: model.videoSources,
                                    status: model.statusTopLeft)
                    .virlPanel()
            }
        case .virlIngests:
            NavigationStack {
                VirlIngestsView(model: model, virl: model.database.virl, toolkit: model.toolkit)
                    .virlPanel()
            }
        case .raid:
            NavigationStack {
                VirlRaidView(model: model, state: model.virlRaid, raid: model.raid)
                    .virlPanel()
            }
        case .discord:
            NavigationStack {
                VirlDiscordView(model: model, virl: model.database.virl, discord: model.discord)
                    .virlPanel()
            }
        case .virlButtons:
            NavigationStack {
                VirlButtonsEditView(model: model, virl: model.database.virl)
                    .virlPanel()
            }
        case .chat:
            NavigationStack {
                QuickButtonChatView(model: model,
                                    orientation: model.orientation,
                                    quickButtonChat: model.quickButtonChatState)
                    .virlPanel()
            }
        case .djiDevices:
            NavigationStack {
                QuickButtonDjiDevicesView(model: model, djiDevices: model.database.djiDevices)
                    .virlPanel()
            }
        case .sceneSettings:
            NavigationStack {
                SceneSettingsView(database: model.database, scene: model.sceneSettingsPanelScene)
                    .virlPanel()
            }
            .id(model.sceneSettingsPanelSceneId)
        case .goPro:
            NavigationStack {
                QuickButtonGoProView(goProState: model.goPro, goPro: model.database.goPro)
                    .virlPanel()
            }
        case .connectionPriorities:
            NavigationStack {
                StreamSrtConnectionPriorityView(stream: model.stream)
                    .virlPanel()
            }
        case .autoSceneSwitcher:
            NavigationStack {
                QuickButtonAutoSceneSwitcherView(
                    autoSceneSwitcher: model.autoSceneSwitcher,
                    autoSceneSwitchers: model.database.autoSceneSwitchers
                )
                .virlPanel()
            }
        case .quickButtonSettings:
            NavigationStack {
                if let button = model.quickButtonSettingsButton {
                    QuickButtonsButtonSettingsView(model: model,
                                                   orientation: model.orientation,
                                                   quickButtonsSettings: model.database.quickButtonsGeneral,
                                                   button: button,
                                                   showAll: true)
                        .virlPanel()
                        .id(button.id)
                }
            }
        case .streamingButtonSettings:
            NavigationStack {
                StreamButtonsSettingsView(database: model.database)
                    .virlPanel()
            }
        case .live:
            NavigationStack {
                QuickButtonLiveView(model: model, database: model.database, stream: model.stream)
                    .virlPanel()
            }
        case .macros:
            NavigationStack {
                QuickButtonMacrosView(model: model, macros: model.database.macros)
                    .virlPanel()
            }
        case .soundBoard:
            NavigationStack {
                QuickButtonSoundBoardView(model: model, gallery: model.database.alertsMediaGallery)
                    .virlPanel()
            }
        case .reactions:
            NavigationStack {
                QuickButtonReactionsView(model: model)
                    .virlPanel()
            }
        case .none:
            EmptyView()
        }
    }
}

struct BrowserWidgetView: UIViewRepresentable {
    let browser: Browser

    func makeUIView(context _: Context) -> WKWebView {
        browser.browserEffect.webView
    }

    func updateUIView(_: WKWebView, context _: Context) {
        browser.browserEffect.reload()
    }
}

private struct InstantReplayCountdownView: View {
    @ObservedObject var replay: ReplayProvider

    var body: some View {
        if replay.instantReplayCountdown != 0 {
            VStack {
                Text("Playing instant replay in")
                Text(String(replay.instantReplayCountdown))
                    .font(.title)
            }
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 200, alignment: .center)
            .padding(10)
            .background(.black.opacity(0.75))
            .cornerRadius(10)
        }
    }
}

private struct PhotoShootFlashButtonView: View {
    @ObservedObject var database: Database

    var body: some View {
        Button {
            database.photoShootFlash.toggle()
        } label: {
            Image(systemName: database.photoShootFlash ? "bolt.fill" : "bolt.slash.fill")
                .font(.system(size: 30))
                .foregroundStyle(database.photoShootFlash ? .yellow : .white)
                .frame(width: 60, height: 60)
                .background(.black.opacity(0.75))
                .clipShape(Circle())
        }
    }
}

private struct PhotoShootIntervalPickerView: View {
    let model: Model
    @ObservedObject var database: Database

    var body: some View {
        Menu {
            Picker("", selection: Binding(get: {
                database.photoShootInterval
            }, set: { interval in
                model.setPhotoShootInterval(interval: interval)
            })) {
                ForEach([1, 2, 3, 10, 60], id: \.self) { interval in
                    Text(formatShortDuration(seconds: interval))
                }
            }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "timer")
                    .font(.system(size: 24))
                Text(verbatim: "\(database.photoShootInterval)s")
                    .font(.system(size: 14))
            }
            .foregroundStyle(.white)
            .frame(width: 60, height: 60)
            .background(.black.opacity(0.75))
            .clipShape(Circle())
        }
    }
}

private struct PhotoShootCountdownView: View {
    @ObservedObject var photoShoot: PhotoShootProvider
    @ObservedObject var database: Database

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { _ in
            let interval = Double(database.photoShootInterval)
            let remaining = if let nextPhotoTime = photoShoot.nextPhotoTime {
                max((nextPhotoTime - .now).seconds, 0)
            } else {
                interval
            }
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.3), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: remaining / interval)
                    .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: "\(max(Int(remaining.rounded(.up)), 1))")
                    .font(.system(size: 28, weight: .bold))
                    .monospacedDigit()
            }
            .frame(width: 70, height: 70)
        }
    }
}

private struct PhotoShootInfoView: View {
    @ObservedObject var photoShoot: PhotoShootProvider
    let database: Database

    var body: some View {
        VStack {
            Text("Photo shoot")
                .font(.system(size: 30))
            PhotoShootCountdownView(photoShoot: photoShoot, database: database)
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(photoShoot.photoTaken ? .white.opacity(0.75) : .black.opacity(0.75))
        .cornerRadius(10)
        .animation(photoShoot.photoTaken ? nil : .easeOut(duration: 0.2), value: photoShoot.photoTaken)
        .allowsHitTesting(false)
    }
}

private struct PhotoShootView: View {
    let model: Model
    let photoShoot: PhotoShootProvider
    let enabled: Bool

    var body: some View {
        if enabled {
            VStack(spacing: 15) {
                PhotoShootInfoView(photoShoot: photoShoot, database: model.database)
                HStack(spacing: 15) {
                    PhotoShootIntervalPickerView(model: model, database: model.database)
                    if model.cameraDevice?.hasFlash == true {
                        PhotoShootFlashButtonView(database: model.database)
                    }
                }
            }
        }
    }
}

private struct WebBrowserAlertsView: UIViewControllerRepresentable {
    let model: Model

    func makeUIViewController(context _: Context) -> WebBrowserController {
        model.webBrowserController
    }

    func updateUIViewController(_: WebBrowserController, context _: Context) {}
}

private struct StreamOverlayTapGridView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var camera: CameraState
    let size: CGSize

    private func drawFocus(context: GraphicsContext, size: CGSize, focusPoint: CGPoint) {
        let sideLength = 70.0
        let x = size.width * focusPoint.x - sideLength / 2
        let y = size.height * focusPoint.y - sideLength / 2
        let origin = CGPoint(x: x, y: y)
        let size = CGSize(width: sideLength, height: sideLength)
        context.stroke(
            Path(roundedRect: CGRect(origin: origin, size: size), cornerRadius: 2.0),
            with: .color(.yellow),
            lineWidth: 1
        )
    }

    private func tapToFocusIndicator(size: CGSize, focusPoint: CGPoint) -> some View {
        Canvas { context, _ in
            drawFocus(context: context, size: size, focusPoint: focusPoint)
        }
        .allowsHitTesting(false)
    }

    var body: some View {
        if model.database.tapToFocus, let focusPoint = camera.manualFocusPoint {
            tapToFocusIndicator(size: size, focusPoint: focusPoint)
        }
        if model.showingGrid {
            StreamGridView()
        }
        if model.showingCameraLevel {
            CameraLevelView(cameraLevel: model.cameraLevel)
        }
    }
}

private struct BrowserWidgetMinimizeButtonView: View {
    let browserEffect: BrowserEffect
    @ObservedObject var minimized: BrowserEffectMinimized

    var body: some View {
        Button {
            browserEffect.toggleMinimized()
        } label: {
            Image(systemName: minimized.value ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(.white, .black.opacity(0.6))
        }
    }
}

private struct InteractiveBrowserView: View {
    let browser: Browser
    @ObservedObject var browserEffect: BrowserEffect
    let streamSize: CGSize

    var body: some View {
        if let layout = browserEffect.layout {
            let browserSize = CGSize(width: browserEffect.width, height: browserEffect.height)
            let scale = layoutScale(layout, browserSize, streamSize)
            let displaySize = CGSize(
                width: scale * browserSize.width,
                height: scale * browserSize.height
            )
            BrowserWidgetView(browser: browser)
                .frame(width: browserSize.width, height: browserSize.height)
                .scaleEffect(scale)
                .frame(width: displaySize.width, height: displaySize.height)
                .overlay(alignment: .bottomTrailing) {
                    if browserEffect.localOnly {
                        BrowserWidgetMinimizeButtonView(browserEffect: browserEffect,
                                                        minimized: browserEffect.minimized)
                            .padding(4)
                    }
                }
                .position(layoutCenter(layout, displaySize, streamSize))
        }
    }
}

private let dockWidth = 250.0

struct MainView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var webBrowserController: WebBrowserController
    let streamView: StreamView
    @ObservedObject var createStreamWizard: CreateStreamWizard
    let toast: Toast
    @ObservedObject var orientation: Orientation
    @ObservedObject var quickButtons: SettingsQuickButtons
    @ObservedObject var toolkit: ToolkitProvider
    @State private var pinchStartAmount: CGFloat?

    init(webBrowserController: WebBrowserController,
         streamView: StreamView,
         createStreamWizard: CreateStreamWizard,
         toast: Toast,
         orientation: Orientation,
         quickButtons: SettingsQuickButtons,
         toolkit: ToolkitProvider)
    {
        self.webBrowserController = webBrowserController
        self.streamView = streamView
        self.createStreamWizard = createStreamWizard
        self.toast = toast
        self.orientation = orientation
        self.quickButtons = quickButtons
        self.toolkit = toolkit
        UITextField.appearance().clearButtonMode = .always
        UITextField.appearance(whenContainedInInstancesOf: [UIDatePicker.self]).clearButtonMode = .never
    }

    private func handleVideoTap(size: CGSize, location: CGPoint) {
        let x = (location.x / size.width).clamped(to: 0 ... 1)
        let y = (location.y / size.height).clamped(to: 0 ... 1)
        if model.virlFollow.on {
            model.selectFollowSubject(x: x, y: y)
            return
        }
        guard model.database.tapToFocus else {
            model.setPreviewPaused(on: true)
            return
        }
        model.setFocusPointOfInterest(focusPoint: CGPoint(x: x, y: y))
    }

    private func handleVideoHold() {
        if model.database.tapToFocus, model.camera.manualFocusPoint != nil {
            model.setAutoFocus()
        } else {
            model.holdPreview()
        }
    }

    private func browserWidgets(streamSize: CGSize) -> some View {
        ZStack {
            ForEach(model.browsers) { browser in
                InteractiveBrowserView(browser: browser,
                                       browserEffect: browser.browserEffect,
                                       streamSize: streamSize)
            }
        }
        .frame(width: streamSize.width, height: streamSize.height)
        .opacity(model.interactiveBrowsers ? 1 : 0)
        .allowsHitTesting(model.interactiveBrowsers)
    }

    private func streamViewWithWidgets() -> some View {
        GeometryReader { metrics in
            let layout = StreamViewLayout(containerSize: metrics.size,
                                          aspectRatio: model.stream.dimensions().aspectRatio())
            ZStack {
                streamView
                    .onTapGesture(count: 2) {
                        model.flipVirlCamera()
                    }
                    .onTapGesture(count: 1) {
                        handleVideoTap(size: layout.size, location: $0)
                    }
                    .onLongPressGesture(minimumDuration: 0.4) {
                        handleVideoHold()
                    }
                StreamOverlayTapGridView(camera: model.camera, size: layout.size)
                browserWidgets(streamSize: layout.size)
                TallyView(tally: model.tally)
                VirlFollowOverlayView(model: model,
                                      state: model.virlState,
                                      follow: model.virlFollow,
                                      virl: model.database.virl,
                                      size: layout.size)
                VirlDiscordOverlayView(virl: model.database.virl, discord: model.discord)
                VirlPausedView(model: model, state: model.virlState)
                VirlPrivacyView(model: model, state: model.virlState, calls: model.calls)
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .offset(layout.offset)
        }
    }

    private func streamArea() -> some View {
        ZStack {
            streamViewWithWidgets()
            GeometryReader { metrics in
                StreamOverlayView(streamOverlay: model.streamOverlay,
                                  chatSettings: model.database.chat,
                                  orientation: orientation,
                                  width: metrics.size.width)
                    .padding(.bottom, orientation.isPortrait ? 5 : 0)
                    .opacity(model.showLocalOverlays ? 1 : 0)
            }
            if model.showDrawOnStream, model.stream.portrait || !orientation.isPortrait {
                DrawOnStreamView(model: model)
            }
            VirlMutedSymbolView(audio: model.audio, state: model.virlState)
            PhotoShootView(model: model, photoShoot: model.photoShoot, enabled: model.photoShootEnabled)
            if model.showBrowser {
                WebBrowserView(model: model,
                               database: model.database,
                               orientation: orientation,
                               webBrowserState: model.webBrowserState)
            }
            if model.showNavigation {
                if #available(iOS 26, *) {
                    StreamOverlayNavigationView(model: model,
                                                database: model.database,
                                                navigation: model.navigation())
                }
            }
            if model.showingRemoteControl {
                ControlBarRemoteControlAssistantView(model: model,
                                                     remoteControlSettings: model.database.remoteControl)
            }
        }
        .gesture(
            MagnificationGesture()
                .onChanged { amount in
                    if pinchStartAmount == nil {
                        pinchStartAmount = amount
                    }
                    model.changeZoomX(amount: Float(amount / (pinchStartAmount ?? amount)))
                }
                .onEnded { amount in
                    model.commitZoomX(amount: Float(amount / (pinchStartAmount ?? amount)))
                    pinchStartAmount = nil
                }
        )
    }

    private func panel() -> some View {
        ZStack {
            MenuView(panel: model.showingPanel)
                .id(model.showingPanel)
                .transition(.virlPanel())
            PanelButtonsInPanelView(panelState: model.panelState)
        }
        .background(VirlTheme.background)
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
    }

    private func video() -> some View {
        streamArea()
            .aspectRatio(model.stream.dimensions().aspectRatio(), contentMode: .fit)
            .background(.black)
            .overlay(alignment: .topLeading) {
                VirlToastView(toast: toast)
            }
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .overlay {
                VirlVideoBorderView(streamUptime: model.streamUptime,
                                    audio: model.audio,
                                    state: model.virlState)
            }
    }

    private func infoRow() -> some View {
        VirlInfoRowView(state: model.virlState,
                        night: model.virlNight,
                        status: model.statusTopLeft,
                        uptime: model.streamUptime,
                        recording: model.recording)
    }

    @ViewBuilder
    private func panelBackButton() -> some View {
        if let goBack = model.virlPanelSpace.pages.last?.goBack {
            VirlPanelBackButtonView(goBack: goBack)
        }
    }

    private func panelSpaceRow() -> some View {
        HStack(spacing: 8) {
            panelBackButton()
            infoRow()
            Spacer(minLength: 0)
            if !model.virlPanelSpace.pages.isEmpty || model.virlPanelSpace.isTyping {
                VirlPanelSpaceButtonView(model: model, isWide: model.isPanelWide())
            }
        }
    }

    private func portrait() -> some View {
        VStack(spacing: 8) {
            if !model.isPanelWide() {
                VirlHeaderView(model: model)
                    .id(model.virlTheme)
                video()
                    .frame(maxWidth: .infinity)
                    .layoutPriority(1)
            }
            ZStack(alignment: .top) {
                if model.showingPanel != .none {
                    VStack(spacing: 8) {
                        panelSpaceRow()
                            .id(model.virlTheme)
                        panel()
                            .frame(minHeight: 300, maxHeight: .infinity)
                    }
                    .transition(.virlPanel())
                } else {
                    VStack(spacing: 8) {
                        infoRow()
                        VirlTalkBarView(model: model, voice: model.voice)
                        VirlDiscordBarView(model: model, virl: model.database.virl, discord: model.discord)
                        VirlSourceBarView(model: model)
                        VirlDockView(model: model)
                            .frame(minHeight: 120, maxHeight: .infinity)
                        StreamButton(show: model.show)
                    }
                    .transition(.virlPanel())
                }
            }
            .animation(.virlOpen, value: model.showingPanel)
            if !model.virlPanelSpace.isTyping {
                VirlTabBarView(model: model, selected: model.currentVirlTab())
                    .id(model.virlTheme)
            }
        }
        .padding(.horizontal, 10)
    }

    private func landscapeVideo() -> some View {
        VStack(spacing: 8) {
            video()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 8) {
                infoRow()
                VirlTalkBarView(model: model, voice: model.voice)
                VirlDiscordBarView(model: model, virl: model.database.virl, discord: model.discord)
                HStack(spacing: 8) {
                    VirlSourceBarView(model: model)
                    StreamButton(show: model.show)
                        .frame(width: 190)
                }
            }
            .id(model.virlTheme)
        }
    }

    private func landscapeSideWidth() -> CGFloat? {
        if model.isPanelWide() {
            nil
        } else if model.showingPanel != .none {
            settingsHalfWidth
        } else {
            dockWidth
        }
    }

    private func landscape() -> some View {
        HStack(spacing: 10) {
            if !model.isPanelWide() {
                landscapeVideo()
            }
            VStack(spacing: 6) {
                if model.isPanelWide() {
                    panelSpaceRow()
                } else if model.showingPanel != .none, !model.virlPanelSpace.pages.isEmpty {
                    HStack(spacing: 8) {
                        panelBackButton()
                        Spacer(minLength: 0)
                        VirlPanelSpaceButtonView(model: model, isWide: false)
                    }
                    .id(model.virlTheme)
                }
                ZStack(alignment: .top) {
                    if model.showingPanel != .none {
                        panel()
                            .transition(.virlPanel())
                    } else {
                        VStack(spacing: 6) {
                            VirlHeaderView(model: model)
                                .id(model.virlTheme)
                            VirlDockView(model: model)
                        }
                        .transition(.virlPanel())
                    }
                }
                .animation(.virlOpen, value: model.showingPanel)
                if !model.virlPanelSpace.isTyping {
                    VirlTabBarView(model: model, selected: model.currentVirlTab())
                        .id(model.virlTheme)
                }
            }
            .frame(width: landscapeSideWidth())
            .frame(maxWidth: model.isPanelWide() ? .infinity : nil)
        }
        .padding(.vertical, 8)
        .padding(.trailing, 6)
    }

    private func fullscreen() -> some View {
        VStack(spacing: 6) {
            GeometryReader { metrics in
                let layout = StreamViewLayout(containerSize: metrics.size,
                                              aspectRatio: model.stream.dimensions().aspectRatio())
                let panels = FullscreenPanels(area: metrics.size,
                                              video: layout.size,
                                              isPortrait: orientation.isPortrait)
                ZStack {
                    video()
                        .frame(height: orientation.isPortrait ? layout.size.height : nil)
                        .frame(maxWidth: .infinity,
                               maxHeight: .infinity,
                               alignment: orientation.isPortrait ? .top : .center)
                    VirlFullscreenChatView(model: model,
                                           chat: model.quickButtonChat,
                                           virl: model.database.virl,
                                           panels: panels)
                        .virlAppear(distance: 0)
                    VirlFullscreenActivityView(model: model,
                                               virl: model.database.virl,
                                               activity: model.activity,
                                               state: model.virlState,
                                               panels: panels)
                        .virlAppear(distance: 0)
                }
            }
            VirlFullscreenBarView(model: model, isPortrait: orientation.isPortrait)
                .virlAppear()
        }
        .background {
            Color.black
                .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private func main() -> some View {
        if model.isVirlFullscreenShowing() {
            fullscreen()
        } else if orientation.isPortrait {
            portrait()
        } else {
            landscape()
        }
    }

    private func edgesToIgnore() -> Edge.Set {
        isPhone() && !orientation.isPortrait ? [.top, .bottom] : []
    }

    private func safeAreaRegionsToIgnore() -> SafeAreaRegions {
        orientation.isPortrait && model.showingPanel != .none && !model.isPanelWide() ? .keyboard : []
    }

    var body: some View {
        VStack(spacing: 0) {
            let all = ZStack {
                main()
                WebBrowserAlertsView(model: model)
                    .opacity(webBrowserController.showAlert ? 1 : 0)
                if model.showStealthMode {
                    StealthModeView(
                        model: model,
                        quickButtons: quickButtons,
                        chat: model.chat,
                        chatAlerts: model.chatActivityFeed,
                        stealthMode: model.stealthMode,
                        orientation: orientation
                    )
                }
                ZStack {
                    if model.lockScreen {
                        LockScreenView(model: model)
                            .transition(.opacity)
                    }
                }
                .animation(.virlOpen, value: model.lockScreen)
                SnapshotCountdownView(snapshot: model.snapshot)
                InstantReplayCountdownView(replay: model.replay)
            }
            .onAppear {
                model.setup()
            }
            .background {
                GeometryReader { metrics in
                    Color.clear
                        .onAppear {
                            model.handleWindowSize(size: metrics.size)
                        }
                        .onChange(of: metrics.size) { size in
                            model.handleWindowSize(size: size)
                        }
                }
                .ignoresSafeArea()
            }
            .modifier(VirlRecapSheetModifier(model: model, state: model.virlRecap))
            .modifier(VirlClipsSheetModifier(model: model, clips: model.virlClips))
            .modifier(VirlPlusSheetModifier(model: model, plus: model.virlPlus))
            .sheet(item: $toolkit.invite) { invite in
                ToolkitInviteView(model: model, toolkit: toolkit, invite: invite)
            }
            .sheet(isPresented: $toolkit.presentingExternalCamera) {
                ExternalCameraView(model: model,
                                   virl: model.database.virl,
                                   rtmpServer: model.database.rtmpServer,
                                   status: model.statusOther,
                                   videoSources: model.videoSources,
                                   presenting: $toolkit.presentingExternalCamera)
            }
            .sheet(isPresented: $model.showTwitchAuth) {
                TwitchLoginView(model: model, presenting: $model.showTwitchAuth)
            }
            .sheet(isPresented: $model.presentingModeration) {
                QuickButtonChatModerationView(model: model, presentingModeration: $model.presentingModeration)
            }
            .sheet(isPresented: $model.presentingPredefinedMessages) {
                PredefinedMessagesView(model: model,
                                       chat: model.database.chat,
                                       filter: model.database.chat.predefinedMessagesFilter,
                                       presentingPredefinedMessages: $model.presentingPredefinedMessages)
            }
            .fullScreenCover(isPresented: $model.presentingSceneEditor, onDismiss: {
                model.sceneEditorPresentationChanged()
            }, content: {
                SceneEditorView(model: model,
                                database: model.database,
                                sceneSelector: model.sceneSelector,
                                streamOverlay: model.streamOverlay,
                                sceneEditor: model.sceneEditor,
                                orientation: model.orientation)
            })
            .confirmationDialog(
                "Are you sure you want to import settings? This will replace your current settings.",
                isPresented: $model.presentingSettingsImportConfirmation,
                titleVisibility: .visible
            ) {
                Button("Import settings", role: .destructive) {
                    model.pendingSettingsImportAction?()
                    model.pendingSettingsImportAction = nil
                }
            }
            .confirmationDialog(
                model.pendingStreamImportCollisionTitle,
                isPresented: $model.presentingStreamImportCollisionConfirmation,
                titleVisibility: .visible
            ) {
                Button("Create new") {
                    model.pendingStreamImportCollisionAction?(false)
                    model.pendingStreamImportCollisionAction = nil
                }
                Button("Merge", role: .destructive) {
                    model.pendingStreamImportCollisionAction?(true)
                    model.pendingStreamImportCollisionAction = nil
                }
            }
            .persistentSystemOverlays(.hidden)
            #if targetEnvironment(macCatalyst)
            all
            #else
            if #available(iOS 18.0, *) {
                all
                    .background {
                        Color.black
                            .onCameraCaptureEvent(isEnabled: model.cameraControlEnabled) { event in
                                if event.phase == .ended {
                                    // model.takeSnapshot()
                                }
                            }
                    }
            } else {
                all
            }
            #endif
            Rectangle()
                .foregroundStyle(.clear)
                .frame(height: isMac() ? 10 : 0)
        }
        .background {
            KeyPressView(model: model)
                .frame(width: 0, height: 0)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            model.setPanelTyping(on: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            model.setPanelTyping(on: false)
        }
        .onChange(of: model.showingPanel) { panel in
            if panel == .none {
                model.virlPanelSpace = VirlPanelSpace()
            }
        }
        .ignoresSafeArea(.container, edges: edgesToIgnore())
        .ignoresSafeArea(safeAreaRegionsToIgnore(), edges: .bottom)
        .background(VirlTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .tint(VirlTheme.accent)
        .environment(\.virlTheme, model.virlTheme)
    }
}
