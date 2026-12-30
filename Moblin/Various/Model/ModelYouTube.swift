import AppAuth
import AppAuthCore
import Foundation

private let youTubeVideoIdSearchInterval: ContinuousClock.Duration = .seconds(120)

class YouTube {
    // periphery: ignore
    var session: (any OIDExternalUserAgentSession)?
}

extension Model {
    func youTubeVideoIdUpdated() {
        reloadViewers()
        reloadYouTubeLiveChat()
        resetChat()
    }

    func updateViewersYouTube() -> StreamingPlatformStatus {
        StreamingPlatformStatus(platform: .youTube, status: youTubePlatformStatus)
    }

    func youTubeSignIn(stream: SettingsStream) {
        guard let rootViewController = getRootViewController() else {
            return
        }
        OIDAuthorizationService.discoverConfiguration(forIssuer: youTubeIssuer) { configuration, _ in
            guard let configuration else {
                return
            }
            nonisolated(unsafe) let serviceConfiguration = configuration
            MainActor.assumeIsolated {
                self.youTubeSignIn(stream: stream,
                                   configuration: serviceConfiguration,
                                   rootViewController: rootViewController)
            }
        }
    }

    private func youTubeSignIn(stream: SettingsStream,
                               configuration: OIDServiceConfiguration,
                               rootViewController: UIViewController)
    {
        let request = OIDAuthorizationRequest(configuration: configuration,
                                              clientId: youTubeClientId,
                                              clientSecret: nil,
                                              scopes: youTubeScopes,
                                              redirectURL: youTubeRedirectUri,
                                              responseType: OIDResponseTypeCode,
                                              additionalParameters: nil)
        #if targetEnvironment(macCatalyst)
        guard let userAgent = OIDExternalUserAgentCatalyst(presenting: rootViewController) else {
            return
        }
        #else
        guard let userAgent = OIDExternalUserAgentIOS(presenting: rootViewController) else {
            return
        }
        #endif
        youTube.session = OIDAuthState.authState(byPresenting: request,
                                                 externalUserAgent: userAgent,
                                                 callback: makeYouTubeSignInCallback(stream: stream))
    }

    private nonisolated func makeYouTubeSignInCallback(stream: SettingsStream)
        -> OIDAuthStateAuthorizationCallback
    {
        { authState, _ in
            nonisolated(unsafe) let authState = authState
            DispatchQueue.main.async {
                stream.youTubeAuthState = authState
                stream.youTubeWantsToBeLoggedIn = authState != nil
                stream.youTubeNotLoggedInCount = 0
                self.youTube.session = nil
                if authState != nil {
                    self.youTubeSignedIn(stream: stream)
                }
            }
        }
    }

    func youTubeSignOut(stream: SettingsStream) {
        stream.youTubeAuthState = nil
        stream.youTubeWantsToBeLoggedIn = false
        removeYouTubeAuthStateInKeychain(streamId: stream.id)
    }

    func makeNotLoggedInToYouTubeToastIfNeeded() {
        guard stream.youTubeWantsToBeLoggedIn, !stream.isYouTubeAuthorized() else {
            return
        }
        stream.youTubeNotLoggedInCount += 1
        if stream.youTubeNotLoggedInCount >= maxNotLoggedInToastCount {
            stream.youTubeWantsToBeLoggedIn = false
        }
        makeNotLoggedInToToast(platform: .youTube)
    }

    func getYouTubeApi(stream: SettingsStream, onCompleted: @escaping (YouTubeApi?) -> Void) {
        getYouTubeAccesssToken(stream: stream) { [weak self] in
            guard let accessToken = $0 else {
                onCompleted(nil)
                return
            }
            let youTubeApi = YouTubeApi(accessToken: accessToken)
            youTubeApi.onUnauthorized = { [weak self] in
                self?.youTubeApiUnauthorized(stream: stream)
            }
            onCompleted(youTubeApi)
        }
    }

    private func youTubeApiUnauthorized(stream: SettingsStream) {
        guard stream.isYouTubeAuthorized() else {
            return
        }
        stream.youTubeAuthState = nil
        removeYouTubeAuthStateInKeychain(streamId: stream.id)
        makeNotLoggedInToToast(platform: .youTube)
    }

    func startFetchingYouTubeChatVideoId() {
        youTubeFetchVideoIdStartTime = .now
    }

    func stopFetchingYouTubeChatVideoId() {
        youTubeFetchVideoIdStartTime = nil
    }

    private func isTimeToSearchForYouTubeStream() -> Bool {
        if case .live = youTubePlatformStatus {
            return false
        }
        guard let youTubeVideoIdSearchTime else {
            return true
        }
        return youTubeVideoIdSearchTime.duration(to: .now) > youTubeVideoIdSearchInterval
    }

    func tryToFetchYouTubeVideoId() {
        guard database.chat.enabled else {
            return
        }
        if stream.isYouTubeAuthorized() {
            if youTubeFetchVideoIdStartTime != nil {
                stopFetchingYouTubeChatVideoId()
                youTubeVideoIdSearchTime = nil
            }
            if isTimeToSearchForYouTubeStream() {
                youTubeVideoIdSearchTime = .now
                fetchActiveYouTubeVideoIds()
            }
            return
        }
        guard !stream.youTubeHandle.isEmpty, let youTubeFetchVideoIdStartTime else {
            return
        }
        guard youTubeFetchVideoIdStartTime.duration(to: .now) < .seconds(60) else {
            stopFetchingYouTubeChatVideoId()
            makeErrorToast(title: String(localized: "Failed to fetch YouTube Video ID"),
                           subTitle: String(localized: "You must be live on YouTube for this to work."))
            return
        }
        Task {
            if let videoId = try? await fetchYouTubeVideoId(handle: stream.youTubeHandle) {
                stopFetchingYouTubeChatVideoId()
                setYouTubeVideoIds(videoIds: videoId, stream: stream)
            }
        }
    }

    private func fetchActiveYouTubeVideoIds() {
        let stream = stream
        getYouTubeApi(stream: stream) { youTubeApi in
            youTubeApi?.listLiveBroadcasts(status: "active") { response in
                guard case let .success(listResponse) = response, !listResponse.items.isEmpty else {
                    return
                }
                self.setYouTubeVideoIds(videoIds: listResponse.items.map(\.id).joined(separator: ","),
                                        stream: stream)
            }
        }
    }

    private func setYouTubeVideoIds(videoIds: String, stream: SettingsStream) {
        guard videoIds != stream.youTubeVideoIds else {
            return
        }
        stream.youTubeVideoIds = videoIds
        if stream.enabled {
            youTubeVideoIdUpdated()
        }
    }

    func isYouTubeViewersConfigured() -> Bool {
        stream.isYouTubeAuthorized() && !stream.youTubeVideoIds.isEmpty
    }

    func isYouTubeLiveChatConfigured() -> Bool {
        database.chat.enabled && !stream.youTubeVideoIds.isEmpty
    }

    func isYouTubeLiveChatConnected() -> Bool {
        for youTubeLiveChat in youTubeLiveChats.values where !youTubeLiveChat.isConnected() {
            return false
        }
        return true
    }

    func hasYouTubeLiveChatEmotes() -> Bool {
        for youTubeLiveChat in youTubeLiveChats.values where !youTubeLiveChat.hasEmotes() {
            return false
        }
        return true
    }

    func reloadYouTubeLiveChat() {
        for chat in youTubeLiveChats.values {
            chat.stop()
        }
        youTubeLiveChats.removeAll()
        if isYouTubeLiveChatConfigured(), !isRemoteControlChatAndEvents(platform: .youTube) {
            for videoId in stream.getYouTubeVideoIds() {
                let chat = YouTubeLiveChat(delegate: self, videoId: videoId, settings: stream.chat)
                youTubeLiveChats[videoId] = chat
                chat.start()
            }
        }
        updateChatMoreThanOneChatConfigured()
    }

    func updateYouTubeStream(monotonicNow: ContinuousClock.Instant) {
        guard isYouTubeViewersConfigured() else {
            youTubePlatformStatus = .unknown
            return
        }
        guard youTubeStreamUpdateTime.duration(to: monotonicNow) > youTubeStreamUpdateTimePollDelta else {
            return
        }
        youTubeStreamUpdateTime = monotonicNow
        youTubeStreamUpdateTimePollDelta = min(youTubeStreamUpdateTimePollDelta * 2, .seconds(120))
        getVideo()
    }

    func banYouTubeUser(user: String, channelId: String, duration: Int?) {
        guard stream.isYouTubeAuthorized() else {
            makeNotLoggedInToToast(platform: .youTube)
            return
        }
        getYouTubeApi(stream: stream) { youTubeApi in
            guard let youTubeApi else {
                return
            }
            youTubeApi.listVideos(videoIds: self.stream.youTubeVideoIds) { response in
                guard case let .success(response) = response else {
                    self.makeErrorToast(title: String(localized: "Failed to ban user"))
                    return
                }
                let liveChatIds = response.items.compactMap(\.liveStreamingDetails.activeLiveChatId)
                guard !liveChatIds.isEmpty else {
                    self.makeErrorToast(title: String(localized: "Failed to ban user"))
                    return
                }
                var remaining = liveChatIds.count
                var failed = false
                for liveChatId in liveChatIds {
                    youTubeApi.insertLiveChatBan(liveChatId: liveChatId,
                                                 channelId: channelId,
                                                 duration: duration)
                    { response in
                        switch response {
                        case .success:
                            break
                        default:
                            failed = true
                        }
                        remaining -= 1
                        guard remaining == 0 else {
                            return
                        }
                        if failed {
                            self.makeErrorToast(title: String(localized: "Failed to ban user"))
                        } else if duration == nil {
                            self.makeToast(title: String(localized: "Banned \(user)"))
                        } else {
                            self.makeToast(title: String(localized: "Timed out \(user)"))
                        }
                    }
                }
            }
        }
    }

    private func getYouTubeAccesssToken(stream: SettingsStream, onCompleted: @escaping (String?) -> Void) {
        guard let authState = stream.youTubeAuthState else {
            onCompleted(nil)
            return
        }
        authState.performAction { accessToken, _, error in
            guard let accessToken, error == nil else {
                onCompleted(nil)
                return
            }
            onCompleted(accessToken)
        }
    }

    private func getVideo() {
        getYouTubeApi(stream: stream) { youTubeApi in
            youTubeApi?.listVideos(videoIds: self.stream.youTubeVideoIds) { response in
                switch response {
                case let .success(response):
                    var totalViewers = 0
                    var isLive = false
                    for item in response.items {
                        let liveStreamingDetails = item.liveStreamingDetails
                        if liveStreamingDetails.isLive() {
                            isLive = true
                            totalViewers += Int(liveStreamingDetails.concurrentViewers ?? "0") ?? 0
                        }
                    }
                    if isLive {
                        self.youTubePlatformStatus = .live(viewerCount: totalViewers)
                    } else if !response.items.isEmpty {
                        self.youTubePlatformStatus = .offline
                    } else {
                        self.youTubePlatformStatus = .unknown
                    }
                default:
                    self.youTubePlatformStatus = .unknown
                }
            }
        }
    }
}

extension Model: YouTubeLiveChatDelegate {
    func youTubeLiveChatMakeErrorToast(title: String, subTitle: String) {
        makeErrorToast(title: title, subTitle: subTitle)
    }

    func youTubeLiveChatMakeToast(title: String) {
        makeToast(title: title)
    }

    func youTubeLiveChatAppendMessage(user: String,
                                      userId: String?,
                                      segments: [ChatPostSegment],
                                      isModerator: Bool,
                                      isOwner: Bool,
                                      highlight: ChatHighlight?)
    {
        if let highlight, let activity = youTubeActivity(highlight: highlight) {
            sayActivity(activity, user: user, text: segments.compactMap(\.text).joined())
        }
        appendChatMessage(platform: .youTube,
                          messageId: nil,
                          displayName: user,
                          user: user,
                          userId: userId,
                          userColor: nil,
                          userBadges: [],
                          segments: segments,
                          timestamp: statusOther.digitalClock,
                          timestampTime: .now,
                          isAction: false,
                          isSubscriber: false,
                          isModerator: isModerator,
                          isOwner: isOwner,
                          bits: nil,
                          highlight: highlight,
                          live: true)
    }

    private func youTubeActivity(highlight: ChatHighlight) -> SettingsVirlActivity? {
        switch highlight.image {
        case "message", "doc.plaintext", "diamond":
            .bits
        case "medal":
            .subscription
        case "gift":
            .gift
        default:
            nil
        }
    }
}
