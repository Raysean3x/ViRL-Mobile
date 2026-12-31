import AVFoundation
import SwiftUI

let controlBarPages = 5

private struct QuickButtonImage: View {
    let model: Model
    @ObservedObject var button: SettingsQuickButton
    let buttonSize: CGFloat
    var onHold: (() -> Void)?
    let onTapGesture: () -> Void

    private func backgroundColor() -> Color {
        if button.isOn {
            VirlTheme.accentStrong
        } else if button.backgroundColor == defaultQuickButtonColor {
            VirlTheme.tile
        } else {
            button.color
        }
    }

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: button.isOn ? button.imageOn : button.imageOff)
                .font(.system(size: buttonSize * 0.32))
                .frame(height: buttonSize * 0.4)
            Text(button.name)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity)
        .frame(height: buttonSize)
        .background(backgroundColor())
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        .contentShape(Rectangle())
        .onTapGesture {
            onTapGesture()
        }
        .onLongPressGesture(minimumDuration: onHold == nil ? 0.5 : 0.4) {
            if let onHold {
                onHold()
            } else {
                model.toggleShowingPanel(type: nil, panel: .virlButtons)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(button.name)
        .accessibilityAddTraits(button.isOn ? [.isButton, .isSelected] : .isButton)
    }
}

private struct InstantReplayView: View {
    let model: Model
    @ObservedObject var replay: ReplayProvider
    @ObservedObject var button: SettingsQuickButton
    let size: CGFloat
    let onTapped: () -> Void

    private func timeLeft() -> some View {
        Text(String(replay.timeLeft))
            .font(.system(size: 25))
            .frame(maxWidth: .infinity)
            .frame(height: size)
            .foregroundStyle(.white)
            .contentShape(Rectangle())
    }

    var body: some View {
        if replay.isPlaying {
            timeLeft()
                .onTapGesture {
                    if model.stream.replay.enabled {
                        model.instantReplay()
                    } else {
                        model.makeReplayIsNotEnabledToast()
                    }
                }
                .onLongPressGesture {
                    model.showQuickButtonSettings(type: .instantReplay)
                }
        } else {
            QuickButtonImage(model: model,
                             button: button,
                             buttonSize: size)
            {
                if model.stream.replay.enabled {
                    model.instantReplay()
                } else {
                    model.makeReplayIsNotEnabledToast()
                }
                onTapped()
            }
        }
    }
}

struct QuickButtonPlaceholderImage: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "pawprint")
            .frame(width: size, height: size)
            .foregroundStyle(.black)
            .opacity(0.0)
            .padding(0)
    }
}

struct QuickButtonsInnerView: View {
    let model: Model
    @ObservedObject var quickButtons: QuickButtons
    @ObservedObject var button: SettingsQuickButton
    let size: CGFloat
    @State private var presentingRecordConfirm = false
    @State private var presentingPreviewStreamConfirm = false
    @State private var presentingStartWorkoutTypePicker = false
    @State private var presentingStopWorkoutConfirm = false

    private func torchAction() {
        button.isOn.toggle()
        model.toggleTorch()
    }

    private func muteAction() {
        button.isOn.toggle()
        model.toggleMute()
    }

    private func stealthModeAction() {
        model.toggleStealthMode()
    }

    private func lockScreenAction() {
        model.toggleLockScreen()
    }

    private func imageAction() {
        model.streamOverlay.showingCamera.toggle()
        model.updateImageButtonState()
    }

    private func recordAction() {
        if !model.isRecording {
            model.startRecording()
        } else {
            model.stopRecording()
        }
    }

    private func movieAction() {
        model.toggleFilterQuickButton(type: .movie)
    }

    private func whirlpoolAction() {
        model.toggleWhirlpoolQuickButton()
    }

    private func pinchAction() {
        model.togglePinchQuickButton()
    }

    private func fourThreeAction() {
        model.toggleFilterQuickButton(type: .fourThree)
    }

    private func crtAction() {
        model.toggleFilterQuickButton(type: .crt)
    }

    private func grayScaleAction() {
        model.toggleFilterQuickButton(type: .grayScale)
    }

    private func sepiaAction() {
        model.toggleFilterQuickButton(type: .sepia)
    }

    private func tripleAction() {
        model.toggleFilterQuickButton(type: .triple)
    }

    private func cameraManAction() {
        model.toggleCameraManQuickButton()
    }

    private func twinAction() {
        model.toggleFilterQuickButton(type: .twin)
    }

    private func pixellateAction() {
        model.togglePixellateQuickButton()
    }

    private func pollAction() {
        model.togglePollQuickButton()
    }

    private func streamAction() {
        model.toggleShowingPanel(type: .stream, panel: .streamSwitcher)
    }

    private func gridAction() {
        button.isOn.toggle()
        model.showingGrid.toggle()
        model.sceneUpdated(updateRemoteScene: false)
    }

    private func levelAction() {
        button.isOn.toggle()
        model.showingCameraLevel.toggle()
        model.reloadCameraLevel()
        model.sceneUpdated(updateRemoteScene: false)
    }

    private func obsAction() {
        model.toggleShowingPanel(type: .obs, panel: .obs)
    }

    private func remoteAction() {
        model.showingRemoteControl.toggle()
        model.setQuickButton(type: .remote, isOn: model.showingRemoteControl)
    }

    private func drawAction() {
        model.toggleDrawOnStream()
    }

    private func localOverlaysAction() {
        model.toggleQuickButton(type: .localOverlays)
        model.toggleLocalOverlays()
    }

    private func browserAction() {
        model.toggleQuickButton(type: .browser)
        model.toggleBrowser()
    }

    private func navigationAction() {
        model.toggleQuickButton(type: .navigation)
        model.toggleNavigation()
    }

    private func cameraPreviewAction() {
        button.isOn.toggle()
        if button.isOn {
            model.makeToast(
                title: String(localized: "Widgets will not be visible on screen when Camera preview is on"),
                subTitle: String(localized: "They will be visible on stream and in recordings")
            )
        }
        model.toggleCameraPreview()
    }

    private func snapshotAction() {
        model.takeSnapshot(age: 0.0, isChatBot: false, message: nil)
    }

    private func widgetsAction() {
        model.toggleShowingPanel(type: .widgets, panel: .sceneWidgets)
    }

    private func widgetControlsAction() {
        model.toggleShowingPanel(type: .widgetControls, panel: .widgetControls)
    }

    private func lutsAction() {
        model.toggleShowingPanel(type: .luts, panel: .luts)
        model.updateLutsButtonState()
    }

    private func chatAction() {
        model.toggleShowingPanel(type: .chat, panel: .chat)
    }

    private func interactiveChatAction() {
        model.toggleQuickButton(type: .interactiveChat)
        model.chat.interactiveChat = button.isOn
        model.chatActivityFeed.interactiveChat = button.isOn
        if !button.isOn {
            model.disableInteractiveChat()
        }
    }

    private func micHoldAction() {
        model.toggleMute()
        model.setQuickButton(type: .mute, isOn: model.audio.muted)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func micAction() {
        model.toggleShowingPanel(type: .mic, panel: .mic)
    }

    private func bitrateAction() {
        model.toggleShowingPanel(type: .bitrate, panel: .bitrate)
    }

    private func skipCurrentTtsAction() {
        model.chatTextToSpeech.skipCurrentMessage()
    }

    private func pauseTtsAction() {
        model.toggleTextToSpeechPaused()
    }

    private func streamMarkerAction() {
        model.createStreamMarker()
    }

    private func reloadBrowserWidgetsAction() {
        model.reloadBrowserWidgets()
    }

    private func djiDevicesAction() {
        model.toggleShowingPanel(type: .djiDevices, panel: .djiDevices)
    }

    private func portraitAction() {
        model.setDisplayPortrait(portrait: !model.database.portrait)
        model.attachCamera()
    }

    private func goProAction() {
        model.toggleShowingPanel(type: .goPro, panel: .goPro)
    }

    private func replayAction() {
        model.streamOverlay.showingReplay.toggle()
        model.toggleQuickButton(type: .replay)
    }

    private func liveAction() {
        model.toggleShowingPanel(type: .live, panel: .live)
    }

    private func connectionPrioritiesAction() {
        model.toggleShowingPanel(type: .connectionPriorities, panel: .connectionPriorities)
    }

    private func autoSceneSwitcherAction() {
        model.toggleShowingPanel(type: .autoSceneSwitcher, panel: .autoSceneSwitcher)
        model.updateAutoSceneSwitcherButtonState()
    }

    private func blurFacesAction() {
        model.toggleBlurFaces()
    }

    private func blurTextAction() {
        model.toggleBlurText()
    }

    private func privacyAction() {
        model.togglePrivacy()
    }

    private func moblinInMouthAction() {
        model.toggleMoblinInMouth()
    }

    private func reactionsAction() {
        model.toggleShowingPanel(type: .reactions, panel: .reactions)
    }

    private func beautyAction() {
        model.toggleBeautyQuickButton()
    }

    private func videoPreviewAction() {
        model.toggleVideoPreview()
        model.toggleQuickButton(type: .videoPreview)
    }

    private func interactiveBrowserWidgetsAction() {
        model.setInteractiveBrowserWidgets(on: !button.isOn)
    }

    private func macrosAction() {
        model.toggleShowingPanel(type: .macros, panel: .macros)
    }

    private func soundBoardAction() {
        model.toggleShowingPanel(type: .soundBoard, panel: .soundBoard)
    }

    private func gimbalTrackingAction() {
        model.toggleGimbalTracking()
    }

    private func previewStreamAction() {
        model.togglePreviewStream()
    }

    private func photoShootAction() {
        model.togglePhotoShoot()
    }

    private func ingestsAction() {
        model.toggleShowingPanel(type: .ingests, panel: .virlIngests)
    }

    private func hideAllAction() {
        model.setHideAll(on: !model.virlState.hidden)
    }

    private func raidAction() {
        model.toggleShowingPanel(type: nil, panel: .raid)
    }

    private func discordAction() {
        model.toggleShowingPanel(type: nil, panel: .discord)
    }

    private func gameMapAction() {
        model.toggleGameMap()
    }

    private func followMeAction() {
        model.toggleFollowMe()
    }

    private func powerSavingAction() {
        model.setPowerSaving(on: !model.virlState.powerSaving)
    }

    private func toolkitAction() {
        model.toggleShowingPanel(type: .toolkit, panel: .toolkit)
    }

    private func sceneEditorAction() {
        model.presentingSceneEditor = true
    }

    private func isPresentingDialog() -> Bool {
        presentingRecordConfirm
            || presentingPreviewStreamConfirm
            || presentingStartWorkoutTypePicker
            || presentingStopWorkoutConfirm
    }

    private func stopFilteringUnlessPresentingDialog() {
        if isPresentingDialog() {
            model.quickButtonsFilterPresentingDialog()
        } else {
            model.stopFilteringQuickButtons(showButton: button)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                let buttonView = Group {
                    switch button.type {
                    case .unknown:
                        QuickButtonPlaceholderImage(size: size)
                    case .torch:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            torchAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .mute:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            muteAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .bitrate:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            bitrateAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .mic:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size,
                                         onHold: micHoldAction)
                        {
                            micAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .chat:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            chatAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .interactiveChat:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            interactiveChatAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .blackScreen:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            stealthModeAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .lockScreen:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            lockScreenAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .record:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            if model.database.startStopRecordingConfirmations {
                                presentingRecordConfirm = true
                            } else {
                                recordAction()
                            }
                            stopFilteringUnlessPresentingDialog()
                        }
                        .confirmationDialog("", isPresented: $presentingRecordConfirm) {
                            Button(button.isOn ? "Stop recording" : "Start recording") {
                                recordAction()
                            }
                        }
                    case .image:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            imageAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .movie:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            movieAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .fourThree:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            fourThreeAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .crt:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            crtAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .grayScale:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            grayScaleAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .sepia:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            sepiaAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .triple:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            tripleAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .twin:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            twinAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .cameraMan:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            cameraManAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .pixellate:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            pixellateAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .stream:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            streamAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .grid:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            gridAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .cameraLevel:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            levelAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .obs:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            obsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .remote:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            remoteAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .draw:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            drawAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .localOverlays:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            localOverlaysAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .browser:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            browserAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .cameraPreview:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            cameraPreviewAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .poll:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            pollAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .snapshot:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            snapshotAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .widgets:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            widgetsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .widgetControls:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            widgetControlsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .luts:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            lutsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .workout:
                        if button.isOn {
                            QuickButtonImage(model: model,
                                             button: button,
                                             buttonSize: size)
                            {
                                presentingStopWorkoutConfirm = true
                                stopFilteringUnlessPresentingDialog()
                            }
                            .confirmationDialog("", isPresented: $presentingStopWorkoutConfirm) {
                                Button("End workout") {
                                    model.stopWorkout()
                                }
                            }
                        } else {
                            QuickButtonImage(model: model,
                                             button: button,
                                             buttonSize: size)
                            {
                                presentingStartWorkoutTypePicker = true
                                stopFilteringUnlessPresentingDialog()
                            }
                            .confirmationDialog("", isPresented: $presentingStartWorkoutTypePicker) {
                                Button("Start walking workout") {
                                    model.startWorkout(type: .walking)
                                }
                                Button("Start running workout") {
                                    model.startWorkout(type: .running)
                                }
                                Button("Start cycling workout") {
                                    model.startWorkout(type: .cycling)
                                }
                            }
                        }
                    case .moderation:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            model.presentingModeration = true
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .predefinedMessages:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            model.presentingPredefinedMessages = true
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .soundBoard:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            soundBoardAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .reactions:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            reactionsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .skipCurrentTts:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            skipCurrentTtsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .streamMarker:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            streamMarkerAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .reloadBrowserWidgets:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            reloadBrowserWidgetsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .djiDevices:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            djiDevicesAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .portrait:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            portraitAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .goPro:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            goProAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .replay:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            replayAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .instantReplay:
                        InstantReplayView(
                            model: model,
                            replay: model.replay,
                            button: button,
                            size: size,
                            onTapped: stopFilteringUnlessPresentingDialog
                        )
                    case .connectionPriorities:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            connectionPrioritiesAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .whirlpool:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            whirlpoolAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .pinch:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            pinchAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .autoSceneSwitcher:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            autoSceneSwitcherAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .pauseTts:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            pauseTtsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .live:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            liveAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .navigation:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            navigationAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .blurFaces:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            blurFacesAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .blurText:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            blurTextAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .moblinInMouth:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            moblinInMouthAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .ingests:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            ingestsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .followMe:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            followMeAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .gameMap:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            gameMapAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .discord:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            discordAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .raid:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            raidAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .hideAll:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            hideAllAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .beauty:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            beautyAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .videoPreview:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            videoPreviewAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .interactiveBrowserWidgets:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            interactiveBrowserWidgetsAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .macros:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            macrosAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .gimbalTracking:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            gimbalTrackingAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .previewStream:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            presentingPreviewStreamConfirm = true
                            stopFilteringUnlessPresentingDialog()
                        }
                        .confirmationDialog("", isPresented: $presentingPreviewStreamConfirm) {
                            Button(button.isOn ? "Stop preview stream" : "Start preview stream") {
                                previewStreamAction()
                            }
                        }
                    case .photoShoot:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            photoShootAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .privacy:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            privacyAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .powerSaving:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            powerSavingAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .toolkit:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            toolkitAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    case .sceneEditor:
                        QuickButtonImage(model: model,
                                         button: button,
                                         buttonSize: size)
                        {
                            sceneEditorAction()
                            stopFilteringUnlessPresentingDialog()
                        }
                    }
                }
                buttonView
            }
        }
        .onChange(of: isPresentingDialog()) { presenting in
            if !presenting {
                model.stopFilteringQuickButtons(showButton: button)
            }
        }
        .id(button.id)
    }
}
