import SwiftUI

private let recapStorage = SimpleStringStorage(key: "virlRecaps")
private let recapCurrentStorage = SimpleStringStorage(key: "virlRecapCurrent")
private let maximumRecaps = 30
private let storeInterval: ContinuousClock.Duration = .seconds(60)
private let checkInterval: ContinuousClock.Duration = .seconds(28)

@MainActor
class VirlRecapState: ObservableObject {
    @Published var recaps: [LiveRecap] = []
    @Published var presented: LiveRecap?
    var tracker = LiveRecapTracker()
    var updating = false
    var checkTime: ContinuousClock.Instant?
    var storeTime: ContinuousClock.Instant?
    var pictureTime: ContinuousClock.Instant?
    var momentPictureId: UUID?
}

extension Model {
    func loadVirlRecaps() {
        let decoder = JSONDecoder()
        if let recaps = try? decoder.decode([LiveRecap].self, from: Data(recapStorage.get().utf8)) {
            virlRecap.recaps = recaps
        }
        if let tracker = try? decoder.decode(LiveRecapTracker.self,
                                             from: Data(recapCurrentStorage.get().utf8))
        {
            virlRecap.tracker = tracker
        }
        removeOldRecapPictures()
    }

    func updateVirlRecap() {
        let platformsLive = platformsLive()
        guard isLive || virlRecap.tracker.isLive() || platformsLive == true, !virlRecap.updating else {
            return
        }
        if let checkTime = virlRecap.checkTime, checkTime.duration(to: .now) < checkInterval {
            return
        }
        virlRecap.checkTime = .now
        virlRecap.updating = true
        Task { @MainActor in
            let control = await fetchRecapControl()
            virlRecap.updating = false
            updateVirlRecap(control: control, platformsLive: platformsLive)
        }
    }

    func recordRecapActivity(_ activity: SettingsVirlActivity) {
        virlRecap.tracker.addActivity(name: activity.rawValue)
    }

    func recordRecapMessage(platform: Platform, user: String) {
        virlRecap.tracker.addMessage(chatter: "\(platform.imageName())/\(user.lowercased())")
    }

    func recordRecapNewChatter() {
        virlRecap.tracker.addNewChatter()
    }

    func recordRecapVoiceFirst(on: Bool) {
        virlRecap.tracker.setVoiceFirst(on: on, now: Date())
    }

    func recordRecapMoment() -> Int? {
        let moment = virlRecap.tracker.addMoment(now: Date())
        if moment != nil {
            takeRecapPicture(isMoment: true)
        }
        return moment
    }

    func deleteRecaps(offsets: IndexSet) {
        virlRecap.recaps.remove(atOffsets: offsets)
        storeRecaps()
    }

    private func fetchRecapControl() async -> ToolkitControl? {
        guard database.virl.isPaired(), let data = try? await toolkitCall(path: "/control", timeout: 6) else {
            return nil
        }
        return try? JSONDecoder().decode(ToolkitControl.self, from: data)
    }

    private func updateVirlRecap(control: ToolkitControl?, platformsLive: Bool?) {
        var obs: LiveRecapObs?
        if let control, control.isObsConnected() {
            obs = LiveRecapObs(streaming: control.streaming, seconds: control.seconds)
        }
        let peakViewers = virlRecap.tracker.current?.peakViewers
        let finished = virlRecap.tracker.update(now: Date(),
                                                obs: obs,
                                                platformsLive: platformsLive,
                                                platformStart: twitchStreamStartTime,
                                                viewers: totalViewers())
        if isLive, let current = virlRecap.tracker.current,
           peakViewers.map({ current.peakViewers > $0 }) ?? true
        {
            takeRecapPicture(isMoment: false)
        }
        storeCurrentRecap(force: finished != nil)
        if let finished {
            Task { @MainActor in
                try? await sleep(seconds: 3)
                await finishRecap(recap: finished)
            }
        }
    }

    private func finishRecap(recap: LiveRecap) async {
        var recap = recap
        if let details = await fetchRecapControl()?.recap, details.isSameStream(start: recap.start) {
            if let end = details.endDate(), end > recap.start {
                recap.end = end
            }
            recap.drops = details.drops?.count
            recap.breakSeconds = details.breakSeconds
            recap.report = details.report()
        }
        virlRecap.recaps.insert(recap, at: 0)
        virlRecap.recaps = Array(virlRecap.recaps.prefix(maximumRecaps))
        storeRecaps()
        makeToast(title: String(localized: "Your stream recap is ready"),
                  subTitle: String(localized: "Tap to see it."))
        {
            self.virlRecap.presented = recap
        }
    }

    private func storeRecaps() {
        if let data = try? JSONEncoder().encode(virlRecap.recaps) {
            try? recapStorage.set(String.fromUtf8(data: data))
        }
    }

    private func storeCurrentRecap(force: Bool) {
        if !force, let storeTime = virlRecap.storeTime, storeTime.duration(to: .now) < storeInterval {
            return
        }
        virlRecap.storeTime = .now
        if let data = try? JSONEncoder().encode(virlRecap.tracker) {
            try? recapCurrentStorage.set(String.fromUtf8(data: data))
        }
    }

    private func platformsLive() -> Bool? {
        var result: Bool?
        for status in statusTopLeft.streamingPlatformStatuses {
            switch status.status {
            case .live:
                return true
            case .offline:
                result = false
            case .unknown:
                break
            }
        }
        return result
    }

    private func totalViewers() -> Int? {
        var total: Int?
        for status in statusTopLeft.streamingPlatformStatuses {
            if case let .live(viewerCount) = status.status {
                total = (total ?? 0) + viewerCount
            }
        }
        return total
    }
}
