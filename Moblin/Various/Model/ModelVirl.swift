import Foundation

let externalCameraName = String(localized: "External camera")

extension Model {
    func selectVirlCamera(cameraId: CameraId) {
        guard let scene = getSelectedScene() else {
            return
        }
        toolkit.cameraBeforeExternal = nil
        rememberVirlCamera(cameraId: cameraId)
        updatePipCamera(mainCameraId: cameraId)
        sceneSetCamera(scene: scene, settingsCameraId: cameraIdToSettingsCameraId(cameraId: cameraId))
    }

    private func isVirlFrontCamera(cameraId: CameraId) -> Bool {
        videoSources.front.contains { $0.id == cameraId }
    }

    private func isVirlBackCamera(cameraId: CameraId) -> Bool {
        videoSources.back.contains { $0.id == cameraId }
    }

    private func rememberVirlCamera(cameraId: CameraId) {
        if isVirlFrontCamera(cameraId: cameraId) {
            database.virl.lastFrontCameraId = cameraId
        } else if isVirlBackCamera(cameraId: cameraId) {
            database.virl.lastBackCameraId = cameraId
        }
    }

    private func virlBackCamera() -> CameraId? {
        [database.virl.lastBackCameraId, bestBackCameraId].first { isVirlBackCamera(cameraId: $0) }
            ?? videoSources.back.first?.id
    }

    private func virlFrontCamera() -> CameraId? {
        [database.virl.lastFrontCameraId, bestFrontCameraId].first { isVirlFrontCamera(cameraId: $0) }
            ?? videoSources.front.first?.id
    }

    func flipVirlCamera() {
        guard let scene = getSelectedScene() else {
            return
        }
        let currentCameraId = getCameraId(scene: scene)
        rememberVirlCamera(cameraId: currentCameraId)
        let cameraId = isVirlBackCamera(cameraId: currentCameraId) ? virlFrontCamera() : virlBackCamera()
        guard let cameraId else {
            return
        }
        selectVirlCamera(cameraId: cameraId)
    }

    private func pipWidget() -> SettingsWidget? {
        guard let id = database.virl.pipWidgetId else {
            return nil
        }
        return database.widgets.first { $0.id == id }
    }

    private func updatePipCamera(mainCameraId: CameraId) {
        guard database.virl.pipEnabled, let widget = pipWidget() else {
            return
        }
        let cameraId = isVirlFrontCamera(cameraId: mainCameraId) ? virlBackCamera() : virlFrontCamera()
        guard let cameraId else {
            return
        }
        widget.videoSource.updateCameraId(
            settingsCameraId: cameraIdToSettingsCameraId(cameraId: cameraId)
        )
    }

    func setPipCamera(on: Bool) {
        database.virl.pipEnabled = on
        if on {
            let widget: SettingsWidget
            if let existing = pipWidget() {
                widget = existing
            } else {
                widget = SettingsWidget(name: makeUniqueName(name: String(localized: "Second camera"),
                                                             existingNames: database.widgets))
                widget.type = .videoSource
                database.widgets.append(widget)
                database.virl.pipWidgetId = widget.id
            }
            widget.enabled = true
            for scene in database.scenes where !scene.widgets.contains(where: { $0.widgetId == widget.id }) {
                scene.widgets.append(SettingsSceneWidget(widget: widget))
            }
            updatePipLayout()
            updatePipCamera(mainCameraId: getCameraId(scene: getSelectedScene()))
        } else if let widget = pipWidget() {
            for scene in database.scenes {
                scene.widgets.removeAll { $0.widgetId == widget.id }
            }
        }
        sceneUpdated(attachCamera: true)
        storeSettings()
    }

    private func updatePipLayout() {
        guard let widget = pipWidget() else {
            return
        }
        for scene in database.scenes {
            for sceneWidget in scene.widgets where sceneWidget.widgetId == widget.id {
                sceneWidget.layout.alignment = database.virl.pipCorner
                sceneWidget.layout.size = database.virl.pipSize
                sceneWidget.layout.x = 2
                sceneWidget.layout.y = 3
            }
        }
    }

    func pipLayoutChanged() {
        updatePipLayout()
        sceneUpdated()
    }

    func externalCameraStream() -> SettingsRtmpServerStream? {
        guard let id = database.virl.externalCameraId else {
            return nil
        }
        return getRtmpStream(id: id)
    }

    func setExternalCamera(on: Bool) {
        if on {
            if externalCameraStream() == nil {
                let stream = SettingsRtmpServerStream()
                stream.name = makeUniqueName(name: externalCameraName,
                                             existingNames: database.rtmpServer.streams)
                stream.streamKey = randomHumanString()
                database.rtmpServer.streams.append(stream)
                database.virl.externalCameraId = stream.id
            }
            database.rtmpServer.enabled = true
        } else {
            database.rtmpServer.enabled = false
        }
        reloadRtmpServer()
        updateRtmpVideoSourcesAndMics()
        storeSettings()
    }

    func externalCameraConnected(streamId: UUID) {
        guard database.virl.externalCameraAutoSwitch, streamId == database.virl.externalCameraId,
              let scene = getSelectedScene()
        else {
            return
        }
        let currentCameraId = getCameraId(scene: scene)
        guard currentCameraId != streamId.uuidString else {
            return
        }
        toolkit.cameraBeforeExternal = currentCameraId
        sceneSetCamera(scene: scene,
                       settingsCameraId: cameraIdToSettingsCameraId(cameraId: streamId.uuidString))
    }

    func externalCameraDisconnected(streamId: UUID) {
        guard database.virl.externalCameraAutoSwitch, streamId == database.virl.externalCameraId,
              let scene = getSelectedScene(), getCameraId(scene: scene) == streamId.uuidString,
              let cameraId = toolkit.cameraBeforeExternal ?? videoSources.back.first?.id
        else {
            return
        }
        toolkit.cameraBeforeExternal = nil
        sceneSetCamera(scene: scene, settingsCameraId: cameraIdToSettingsCameraId(cameraId: cameraId))
    }
}
