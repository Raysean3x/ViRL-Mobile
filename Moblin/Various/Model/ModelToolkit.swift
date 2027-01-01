import Foundation
import Network
import SwiftUI

private let toolkitServiceType = "_virl._tcp"

enum ToolkitState: Equatable {
    case none
    case checking
    case home
    case away
    case offline
}

struct ToolkitInvite: Equatable, Identifiable {
    let code: String
    let pages: [String]
    let pcName: String

    var id: String {
        code
    }

    init(code: String, pages: [String], pcName: String) {
        self.code = code
        self.pages = pages
        self.pcName = pcName
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == "virl", url.host == "connect",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else {
            return nil
        }
        func value(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value
        }
        guard let code = value("c"), code.count == 6, code.allSatisfy(\.isNumber) else {
            return nil
        }
        let pages = [value("h"), value("p")].compactMap(\.self).filter { isToolkitPage(url: $0) }
        guard !pages.isEmpty else {
            return nil
        }
        self.init(code: code, pages: pages, pcName: value("n") ?? "ViRL Toolkit")
    }
}

struct ToolkitFound: Identifiable, Equatable {
    let name: String
    let url: String

    var id: String {
        name
    }
}

struct ToolkitAudio: Codable, Equatable, Identifiable {
    let name: String
    let muted: Bool

    var id: String {
        name
    }
}

struct ToolkitRecapDrop: Codable, Equatable {
    let at: Int
}

struct ToolkitRecap: Codable, Equatable {
    let start: String
    let end: String
    let breakSeconds: Int?
    let drops: [ToolkitRecapDrop]?
    let smooth: Int?
    let line: String?
    let rough: [LiveRecapRough]?

    enum CodingKeys: String, CodingKey {
        case start
        case end
        case breakSeconds = "break"
        case drops
        case smooth
        case line
        case rough
    }

    func report() -> LiveRecapReport? {
        guard let smooth, let line, let rough, !line.isEmpty else {
            return nil
        }
        return LiveRecapReport(smooth: smooth, line: line, rough: rough)
    }

    private func parse(_ value: String) -> Date? {
        let value = value.replacing(/\.\d+/, with: "")
        return try? Date.ISO8601FormatStyle().parse(value)
    }

    func endDate() -> Date? {
        parse(end)
    }

    func isSameStream(start: Date) -> Bool {
        guard let recapStart = parse(self.start) else {
            return false
        }
        return abs(recapStart.timeIntervalSince(start)) < 120
    }
}

struct ToolkitControl: Codable, Equatable {
    let recap: ToolkitRecap?
    let obs: String
    let scene: String
    let scenes: [String]?
    let streaming: Bool
    let seconds: Int
    let recording: Bool
    let audio: [ToolkitAudio]?

    func isObsConnected() -> Bool {
        obs == "connected"
    }
}

private struct ToolkitAddresses: Codable {
    let pc: String?
    let device: String?
    let home: String?
    let away: String?
    let page: String?
    let homePage: String?
    let token: String?
    let others: [ToolkitOtherPc]?
}

private struct ToolkitOtherPc: Codable {
    let id: String
    let name: String
    let page: String
}

private enum ToolkitCheck {
    case reached(ToolkitState, ToolkitAddresses)
    case removed
    case offline

    func isReached() -> Bool {
        if case .reached = self {
            true
        } else {
            false
        }
    }
}

struct ToolkitError: LocalizedError {
    let message: String
    let status: Int

    var errorDescription: String? {
        message
    }
}

struct ToolkitRoute: Equatable {
    let url: String
    let home: SrtlaHome

    init?(homeUrl: String, awayUrl: String, link: SrtlaLink?) {
        func parse(_ url: String) -> (URLComponents, String, Int)? {
            guard let components = URLComponents(string: url), components.scheme == "srtla",
                  let host = components.host, !host.isEmpty, let port = components.port
            else {
                return nil
            }
            return (components, host, port)
        }
        let homeParts = parse(homeUrl)
        guard let (away, awayHost, awayPort) = parse(awayUrl) else {
            guard let (_, _, homePort) = homeParts, let link else {
                return nil
            }
            url = homeUrl
            home = SrtlaHome(host: nil, port: homePort, link: link)
            return
        }
        url = awayUrl
        if let (homeComponents, homeHost, homePort) = homeParts, homeComponents.query == away.query,
           isPrivateIpv4(host: homeHost), homeHost != awayHost
        {
            home = SrtlaHome(host: homeHost, port: homePort, link: link)
        } else if let link {
            home = SrtlaHome(host: nil, port: awayPort, link: link)
        } else {
            return nil
        }
    }
}

@MainActor
class ToolkitProvider: ObservableObject {
    @Published var state: ToolkitState = .none
    @Published var connecting = false
    @Published var mobileData: MobileDataResult?
    var lastMobileDataCheck: ContinuousClock.Instant?
    var checkingMobileData = false
    @Published var errorMessage: String?
    @Published var found: [ToolkitFound] = []
    @Published var control: ToolkitControl?
    @Published var invite: ToolkitInvite?
    @Published var presentingExternalCamera = false
    @Published var people: ToolkitPeople?
    @Published var peopleError: String?
    @Published var sendingPeople = false
    @Published var newGuest: ToolkitPerson?
    @Published var devices: [ToolkitDevice] = []
    @Published var reachable = true
    @Published var selecting: String?
    @Published var pcStates: [String: ToolkitState] = [:]
    var lastOtherPcTry: ContinuousClock.Instant?
    var cameraBeforeExternal: CameraId?
    var browser: NWBrowser?
    var refreshing = false
    var lastRefresh: ContinuousClock.Instant?
    let networkTimer = MainTimer()
}

func isToolkitPage(url: String) -> Bool {
    guard let components = URLComponents(string: url), let host = components.host, !host.isEmpty else {
        return false
    }
    if components.scheme == "https" {
        return host.hasSuffix(".ts.net")
    }
    return components.scheme == "http" && isPrivateIpv4(host: host)
}

func isPrivateIpv4(host: String) -> Bool {
    let parts = host.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
    guard parts.count == 4, host.split(separator: ".", omittingEmptySubsequences: false).count == 4 else {
        return false
    }
    switch (parts[0], parts[1]) {
    case (10, _), (192, 168), (169, 254), (172, 16 ... 31):
        return true
    default:
        return false
    }
}

private func toolkitRequest(page: String,
                            path: String,
                            timeout: Double,
                            token: String? = nil,
                            install: String,
                            phoneName: String = "",
                            body: Data? = nil) async throws -> Data
{
    guard isToolkitPage(url: page), let url = URL(string: page + path) else {
        throw ToolkitError(message: String(localized: "That address isn't a ViRL Toolkit."), status: 0)
    }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    if let token {
        request.setValue(token, forHTTPHeaderField: "X-Token")
    }
    request.setValue(install, forHTTPHeaderField: "X-Install")
    if let name = phoneName.addingPercentEncoding(withAllowedCharacters: .alphanumerics), !name.isEmpty {
        request.setValue(name, forHTTPHeaderField: "X-Phone")
    }
    if let body {
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
    }
    let (data, response) = try await URLSession.shared.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200 ... 299).contains(status) else {
        let text = String(data: data, encoding: .utf8)?.trim() ?? ""
        let isPlain = !text.isEmpty && text.count <= 200
        let message = isPlain ? text : String(localized: "ViRL Toolkit didn't answer.")
        throw ToolkitError(message: message, status: status)
    }
    return data
}

extension Model {
    private func toolkitKeychain(key: String? = nil) -> Keychain {
        Keychain(streamId: key ?? database.virl.pcKey, server: "ViRL Toolkit", logPrefix: "toolkit")
    }

    func openToolkitUrl(url: URL) {
        guard let invite = ToolkitInvite(url: url) else {
            makeErrorToast(title: String(localized: "This code isn't from ViRL Toolkit"))
            return
        }
        guard !isLive, !isRecording else {
            makeErrorToast(title: String(localized: "End your stream first, then connect"))
            return
        }
        toolkit.errorMessage = nil
        toolkit.invite = invite
    }

    func startFindingToolkits() {
        guard toolkit.browser == nil else {
            return
        }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: toolkitServiceType, domain: nil),
                                using: .tcp)
        browser.browseResultsChangedHandler = { [weak toolkit] results, _ in
            let found = results.compactMap { result -> ToolkitFound? in
                guard case let .service(name, _, _, _) = result.endpoint,
                      case let .bonjour(record) = result.metadata,
                      let url = record["url"], isToolkitPage(url: url)
                else {
                    return nil
                }
                return ToolkitFound(name: name, url: url)
            }
            .sorted { $0.name < $1.name }
            Task { @MainActor [weak toolkit] in
                toolkit?.found = found
            }
        }
        browser.start(queue: .main)
        toolkit.browser = browser
    }

    func stopFindingToolkits() {
        toolkit.browser?.cancel()
        toolkit.browser = nil
        toolkit.found = []
    }

    func connectToolkit(invite: ToolkitInvite) async -> Bool {
        guard !toolkit.connecting else {
            return false
        }
        toolkit.connecting = true
        toolkit.errorMessage = nil
        defer {
            toolkit.connecting = false
        }
        let body = [
            "code": invite.code,
            "app": "virl",
            "install": database.virl.install,
            "device": phoneTitle(),
        ]
        var message = String(localized: """
        Couldn't reach your PC. Check that ViRL Toolkit is open, that this phone is on the same Wi-Fi, and \
        that Local Network is on for ViRL Mobile in iPhone Settings.
        """)
        for page in invite.pages {
            do {
                let data = try await toolkitRequest(page: page,
                                                    path: "/pair",
                                                    timeout: 6,
                                                    install: database.virl.install,
                                                    body: JSONEncoder().encode(body))
                let addresses = try JSONDecoder().decode(ToolkitAddresses.self, from: data)
                guard let token = addresses.token, addresses.home != nil || addresses.away != nil else {
                    message = String(localized: "Update ViRL Toolkit on your PC, then try again.")
                    break
                }
                forgetOtherPcs()
                toolkitKeychain().store(value: token)
                saveToolkitAddresses(addresses: addresses, fallbackName: invite.pcName)
                toolkit.state = page.hasPrefix("https") ? .away : .home
                useToolkitStream()
                checkMobileData(force: true)
                makeToast(title: String(localized: "Connected to \(database.virl.pcName)"),
                          subTitle: String(localized: "Tap Start Camera when you're ready."))
                return true
            } catch let error as ToolkitError {
                message = error.message
                break
            } catch {
                logger.info("toolkit: Connect failed with error \(error)")
            }
        }
        toolkit.errorMessage = message
        return false
    }

    private func saveToolkitAddresses(addresses: ToolkitAddresses, fallbackName: String) {
        let virl = database.virl
        let pcName = addresses.pc ?? ""
        virl.pcName = pcName.isEmpty ? fallbackName : pcName
        virl.deviceName = addresses.device ?? ""
        if let home = addresses.home {
            virl.homeUrl = home
        }
        if let away = addresses.away {
            virl.awayUrl = away
        }
        if let homePage = addresses.homePage, isToolkitPage(url: homePage) {
            virl.homePage = homePage
        }
        if let page = addresses.page, page.isEmpty || isToolkitPage(url: page) {
            virl.awayPage = page
            if !page.isEmpty {
                virl.pcLink = page
            }
        }
        storeSettings()
    }

    private func toolkitStream() -> SettingsStream? {
        guard let streamId = database.virl.streamId else {
            return nil
        }
        return findStream(id: streamId)
    }

    private func toolkitStreamUrl() -> String {
        let virl = database.virl
        let useHome = toolkit.state == .home || virl.awayUrl.isEmpty
        return useHome && !virl.homeUrl.isEmpty ? virl.homeUrl : virl.awayUrl
    }

    func toolkitRoute(stream: SettingsStream) -> ToolkitRoute? {
        guard stream.id == database.virl.streamId else {
            return nil
        }
        return ToolkitRoute(homeUrl: database.virl.homeUrl,
                            awayUrl: database.virl.awayUrl,
                            link: toolkitLink())
    }

    func hasToolkitLink() -> Bool {
        toolkitLink() != nil
    }

    func checkMobileData(force: Bool = false) {
        guard database.virl.isPaired(), !isLive, !toolkit.checkingMobileData,
              let url = URLComponents(string: database.virl.awayUrl), let host = url.host,
              let port = url.port
        else {
            return
        }
        if !force, let last = toolkit.lastMobileDataCheck, last.duration(to: .now) < .seconds(30) {
            return
        }
        toolkit.lastMobileDataCheck = .now
        toolkit.checkingMobileData = true
        Task { @MainActor in
            toolkit.mobileData = await MobileDataCheck(host: host, port: port)?.run()
            toolkit.checkingMobileData = false
        }
    }

    private func toolkitLink() -> SrtlaLink? {
        let page = database.virl.awayPage
        guard page.hasPrefix("https://"), isToolkitPage(url: page), let token = toolkitKeychain().load(),
              let url = URL(string: "wss\(page.dropFirst(5))/cam")
        else {
            return nil
        }
        return SrtlaLink(url: url, token: token, install: database.virl.install)
    }

    func toolkitNetworkChanged() {
        guard database.virl.isPaired(), isAppActive || isLive else {
            return
        }
        toolkit.networkTimer.startSingleShot(timeout: 1.5) { [weak self] in
            self?.refreshToolkit(force: true)
        }
    }

    func useToolkitStream() {
        let stream: SettingsStream
        if let existing = toolkitStream() {
            stream = existing
        } else {
            stream = SettingsStream(name: makeUniqueName(name: "ViRL Toolkit",
                                                         existingNames: database.streams))
            stream.resolution = .r1920x1080
            stream.fps = 30
            stream.bitrate = VirlDataUse.balanced.bitrate()
            stream.codec = .h265hevc
            stream.audioCodec = .aac
            stream.audioBitrate = 128_000
            stream.srt.latency = 2000
            stream.srt.implementation = .official
            stream.chat.bttvEmotes = false
            stream.chat.ffzEmotes = false
            stream.chat.seventvEmotes = false
            database.streams.append(stream)
            database.virl.streamId = stream.id
        }
        stream.url = toolkitStreamUrl()
        setCurrentStream(stream: stream)
        reloadStream()
        sceneUpdated(attachCamera: true, updateRemoteScene: false)
        storeSettings()
    }

    func forgetToolkit() {
        guard !isLive else {
            return
        }
        forgetOtherPcs()
        toolkitKeychain().remove()
        let virl = database.virl
        virl.fixedPc = false
        virl.pcName = ""
        virl.deviceName = ""
        virl.homeUrl = ""
        virl.awayUrl = ""
        virl.homePage = ""
        virl.awayPage = ""
        virl.pcLink = ""
        toolkit.state = .none
        toolkit.mobileData = nil
        toolkit.control = nil
        toolkit.people = nil
        toolkit.devices = []
        storeSettings()
    }

    func refreshToolkit(force: Bool = false) {
        guard database.virl.isPaired(), !toolkit.refreshing else {
            return
        }
        if !force, let lastRefresh = toolkit.lastRefresh, lastRefresh.duration(to: .now) < .seconds(5) {
            return
        }
        toolkit.lastRefresh = .now
        toolkit.refreshing = true
        Task { @MainActor in
            await checkToolkit()
            toolkit.refreshing = false
        }
    }

    private func checkToolkit() async {
        if toolkit.state == .none {
            toolkit.state = .checking
        }
        let virl = database.virl
        let key = virl.pcKey
        var check = await checkPc(pc: virl.currentPc())
        guard virl.isPaired(), virl.pcKey == key else {
            return
        }
        setPcState(key: key, check: check)
        if !check.isReached(), !virl.fixedPc, !isLive, let (pc, other) = await findOtherPc() {
            guard virl.isPaired(), virl.pcKey == key, !virl.fixedPc, !isLive else {
                return
            }
            virl.usePc(pc: pc)
            pcChanged()
            check = other
        }
        applyCheck(check: check)
        if case let .reached(_, addresses) = check {
            await updateOtherPcs(others: addresses.others)
        }
    }

    private func checkPc(pc: SettingsVirlPc) async -> ToolkitCheck {
        guard let token = toolkitKeychain(key: pc.key).load() else {
            return .offline
        }
        for (page, reached, timeout) in [
            (pc.homePage, ToolkitState.home, 2.0),
            (pc.awayPage, ToolkitState.away, 6.0),
        ] where !page.isEmpty {
            do {
                let data = try await toolkitRequest(page: page,
                                                    path: "/mobile",
                                                    timeout: timeout,
                                                    token: token,
                                                    install: database.virl.install,
                                                    phoneName: database.virl.phoneName)
                return try .reached(reached, JSONDecoder().decode(ToolkitAddresses.self, from: data))
            } catch let error as ToolkitError where error.status == 401 || error.status == 403
                || error.status == 410
            {
                return .removed
            } catch {
                logger.debug("toolkit: Check failed with error \(error)")
            }
        }
        return .offline
    }

    private func findOtherPc() async -> (SettingsVirlPc, ToolkitCheck)? {
        for pc in database.virl.otherPcs {
            let check = await checkPc(pc: pc)
            setPcState(key: pc.key, check: check)
            if check.isReached() {
                return (pc, check)
            }
        }
        return nil
    }

    private func setPcState(key: String, check: ToolkitCheck) {
        let state = if case let .reached(state, _) = check {
            state
        } else {
            ToolkitState.offline
        }
        if toolkit.pcStates[key] != state {
            toolkit.pcStates[key] = state
        }
    }

    private func applyCheck(check: ToolkitCheck) {
        var state = ToolkitState.offline
        switch check {
        case let .reached(reached, addresses):
            state = reached
            saveToolkitAddresses(addresses: addresses, fallbackName: database.virl.pcName)
            toolkit.errorMessage = nil
        case .removed:
            toolkit.control = nil
            toolkit.errorMessage = String(localized: """
            This phone was removed in ViRL Toolkit. Connect it again.
            """)
        case .offline:
            toolkit.control = nil
        }
        if toolkit.state != state {
            let hasMoved = (toolkit.state == .home && state == .away) ||
                (toolkit.state == .away && state == .home)
            toolkit.state = state
            if hasMoved {
                moveVoiceTalk()
            }
        }
        if !isLive, let stream = toolkitStream() {
            let url = toolkitStreamUrl()
            if !url.isEmpty, stream.url != url {
                stream.url = url
            }
        }
    }

    private func updateOtherPcs(others: [ToolkitOtherPc]?) async {
        guard let others else {
            return
        }
        let virl = database.virl
        let key = virl.pcKey
        for pc in virl.otherPcs where !others.contains(where: { $0.page == pc.link }) {
            toolkitKeychain(key: pc.key).remove()
            virl.otherPcs.removeAll { $0.key == pc.key }
            toolkit.pcStates[pc.key] = nil
        }
        if virl.otherPcs.isEmpty {
            virl.fixedPc = false
        }
        let new = others.filter { other in
            !other.page.isEmpty && !virl.otherPcs.contains { $0.link == other.page }
        }
        guard !new.isEmpty else {
            return
        }
        if let lastTry = toolkit.lastOtherPcTry, lastTry.duration(to: .now) < .seconds(30) {
            return
        }
        toolkit.lastOtherPcTry = .now
        for other in new {
            guard let body = try? JSONEncoder().encode(["id": other.id]),
                  let data = try? await toolkitCall(path: "/mobile/other", timeout: 15, body: body),
                  let addresses = try? JSONDecoder().decode(ToolkitAddresses.self, from: data),
                  let token = addresses.token, virl.isPaired(), virl.pcKey == key
            else {
                continue
            }
            addOtherPc(other: other, addresses: addresses, token: token)
        }
    }

    private func addOtherPc(other: ToolkitOtherPc, addresses: ToolkitAddresses, token: String) {
        func page(_ value: String?) -> String {
            guard let value, isToolkitPage(url: value) else {
                return ""
            }
            return value
        }
        let name = addresses.pc ?? ""
        let pc = SettingsVirlPc(key: "toolkit-\(UUID().uuidString)",
                                name: name.isEmpty ? other.name : name,
                                deviceName: addresses.device ?? "",
                                homeUrl: addresses.home ?? "",
                                awayUrl: addresses.away ?? "",
                                homePage: page(addresses.homePage),
                                awayPage: other.page,
                                link: other.page)
        guard isToolkitPage(url: other.page) else {
            return
        }
        toolkitKeychain(key: pc.key).store(value: token)
        database.virl.otherPcs.append(pc)
        toolkit.pcStates[pc.key] = .away
        storeSettings()
        makeToast(title: String(localized: "\(pc.name) is ready too"),
                  subTitle: String(localized: "Your camera goes to whichever PC is on."))
    }

    private func forgetOtherPcs() {
        for pc in database.virl.otherPcs {
            toolkitKeychain(key: pc.key).remove()
        }
        database.virl.otherPcs = []
        toolkit.pcStates = [:]
        toolkit.lastOtherPcTry = nil
    }

    private func pcChanged() {
        toolkit.control = nil
        toolkit.people = nil
        toolkit.devices = []
        toolkit.lastOtherPcTry = nil
        storeSettings()
    }

    func chooseAutomaticPc() {
        guard !isLive else {
            return
        }
        database.virl.fixedPc = false
        storeSettings()
        refreshToolkit(force: true)
    }

    func choosePc(key: String) {
        let virl = database.virl
        guard !isLive else {
            return
        }
        virl.fixedPc = true
        if let pc = virl.otherPcs.first(where: { $0.key == key }) {
            virl.usePc(pc: pc)
            toolkit.state = toolkit.pcStates[key] ?? .checking
            pcChanged()
            useToolkitStream()
        }
        storeSettings()
        toolkit.refreshing = false
        refreshToolkit(force: true)
    }

    func keepPcReady() {
        let virl = database.virl
        guard isAppActive, !isLive, !virl.fixedPc, !virl.otherPcs.isEmpty else {
            return
        }
        if let lastRefresh = toolkit.lastRefresh, lastRefresh.duration(to: .now) < .seconds(12) {
            return
        }
        refreshToolkit()
    }

    func updatePcStates() async {
        for pc in database.virl.otherPcs {
            let check = await checkPc(pc: pc)
            if database.virl.allPcs().contains(where: { $0.key == pc.key }) {
                setPcState(key: pc.key, check: check)
            }
        }
    }

    func markToolkitMoment(showToast: Bool) {
        guard database.virl.isPaired() else {
            return
        }
        Task { @MainActor in
            let data = try? await toolkitCall(path: "/mark", timeout: 6, body: Data("{}".utf8))
            guard showToast else {
                return
            }
            if data != nil {
                makeToast(title: String(localized: "Moment marked in your recording"))
            } else {
                makeErrorToast(title: String(localized: "Nothing to mark"),
                               subTitle: String(localized: "Go live or record first."))
            }
        }
    }

    private func toolkitControlPage() -> String? {
        switch toolkit.state {
        case .home:
            database.virl.homePage
        case .away:
            database.virl.awayPage
        default:
            nil
        }
    }

    func makeVoiceTalkRequest(page: String? = nil) -> URLRequest? {
        guard let base = page ?? toolkitControlPage(), isToolkitPage(url: base), base.hasPrefix("http"),
              let url = URL(string: "ws\(base.dropFirst(4))/voice")
        else {
            return nil
        }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue(database.virl.install, forHTTPHeaderField: "X-Install")
        if page == nil {
            guard let token = toolkitKeychain().load() else {
                return nil
            }
            request.setValue(token, forHTTPHeaderField: "X-Token")
        }
        return request
    }

    func toolkitCall(path: String, timeout: Double, body: Data? = nil) async throws -> Data {
        guard let page = toolkitControlPage(), let token = toolkitKeychain().load() else {
            throw ToolkitError(message: String(localized: "ViRL Toolkit isn't connected"), status: 0)
        }
        return try await toolkitRequest(page: page,
                                        path: path,
                                        timeout: timeout,
                                        token: token,
                                        install: database.virl.install,
                                        body: body)
    }

    func updateToolkitControl() async {
        guard let page = toolkitControlPage(), let token = toolkitKeychain().load() else {
            refreshToolkit()
            return
        }
        do {
            let data = try await toolkitRequest(page: page,
                                                path: "/control",
                                                timeout: 5,
                                                token: token,
                                                install: database.virl.install)
            let control = try JSONDecoder().decode(ToolkitControl.self, from: data)
            if toolkit.control != control {
                toolkit.control = control
            }
        } catch {
            refreshToolkit()
        }
    }

    func sendToolkitOrder(_ order: [String: String]) {
        guard let page = toolkitControlPage(), let token = toolkitKeychain().load() else {
            makeErrorToast(title: String(localized: "ViRL Toolkit isn't connected"))
            return
        }
        Task { @MainActor in
            do {
                _ = try await toolkitRequest(page: page,
                                             path: "/control",
                                             timeout: 12,
                                             token: token,
                                             install: database.virl.install,
                                             body: JSONEncoder().encode(order))
            } catch {
                makeErrorToast(title: String(localized: "That didn't work"),
                               subTitle: error.localizedDescription)
            }
            await updateToolkitControl()
        }
    }
}
