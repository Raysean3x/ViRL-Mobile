import Foundation

let externalCameraName = String(localized: "External camera")

extension Model {
    func selectVirlCamera(cameraId: CameraId) {
        guard let scene = getSelectedScene() else {
            return
        }
        toolkit.cameraBeforeExternal = nil
        sceneSetCamera(scene: scene, settingsCameraId: cameraIdToSettingsCameraId(cameraId: cameraId))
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
