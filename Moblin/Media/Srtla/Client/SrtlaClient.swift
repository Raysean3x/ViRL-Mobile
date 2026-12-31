// SRTLA is a bonding protocol on top of SRT.
// Designed by rationalsa for the BELABOX project.
// https://github.com/BELABOX/srtla

import Foundation
import Network

protocol SrtlaDelegate: AnyObject {
    func srtlaReady(port: UInt16)
    func srtlaError(message: String)
    func srtlaReceivedPacket(packet: Data)
    func moblinkStreamerDestinationAddress(address: String, port: UInt16)
    func moblinkStreamerRestartTunnel(relayId: UUID)
}

private enum State {
    case idle
    case waitForRemoteSocketConnected
    case waitForProbe
    case waitForGroupId
    case waitForRegistered
    case waitForLocalSocketListening
    case running
}

class SrtlaNetworkInterfaces {
    var names: [String: String] = [:]
}

let srtlaClientQueue = DispatchQueue(label: "com.eerimoq.srtla-client")

class SrtlaClient: NSObject, @unchecked Sendable {
    private var remoteConnections: [RemoteConnection] = []
    private var localListener: LocalListener?
    private weak let delegate: (any SrtlaDelegate)?
    private let passThrough: Bool
    private var connectTimer = SimpleTimer(queue: srtlaClientQueue)
    private var state: State = .idle {
        didSet {
            logger.debug("srtla: State \(oldValue) -> \(state)")
        }
    }

    private let networkPathMonitor = NWPathMonitor()
    private let mpegtsPacketsPerPacket: Int
    private let packetPadding: Bool
    private var host: String = ""
    private var port: Int = 0
    private var groupId: Data?
    private let home: SrtlaHome?
    private var linkRoutes: [String: SrtlaLinkRoute] = [:]
    private var linkTimer = SimpleTimer(queue: srtlaClientQueue)
    private var homeRoute = SrtlaHomeRoute()

    private var totalByteCount: Int64 = 0
    private var networkInterfaces: SrtlaNetworkInterfaces
    private var connectionPriorities: [SettingsStreamSrtConnectionPriority]
    private var latestFlushDataPacketsTime = ContinuousClock.now
    private var srtAckDeduplicator = SrtAckDeduplicator()
    private let srtImplementation: SettingsStreamSrtImplementation
    private let srtlaImplementation: SettingsStreamSrtlaImplementation

    init(
        delegate: any SrtlaDelegate,
        passThrough: Bool,
        mpegtsPacketsPerPacket: Int,
        packetPadding: Bool,
        networkInterfaceNames: [SettingsNetworkInterfaceName],
        connectionPriorities: SettingsStreamSrtConnectionPriorities,
        srtImplementation: SettingsStreamSrtImplementation,
        srtlaImplementation: SettingsStreamSrtlaImplementation,
        home: SrtlaHome? = nil
    ) {
        self.delegate = delegate
        self.passThrough = passThrough
        self.mpegtsPacketsPerPacket = mpegtsPacketsPerPacket
        self.packetPadding = packetPadding
        networkInterfaces = .init()
        self.connectionPriorities = .init()
        self.srtImplementation = srtImplementation
        self.srtlaImplementation = srtlaImplementation
        self.home = home
        super.init()
        setNetworkInterfaceNames(networkInterfaceNames: networkInterfaceNames)
        updateConnectionPriorities(connectionPriorities: connectionPriorities)
        logger.debug("srtla: SRT instead of SRTLA: \(passThrough)")
        if passThrough {
            remoteConnections.append(RemoteConnection(
                type: nil,
                mpegtsPacketsPerPacket: mpegtsPacketsPerPacket,
                packetPadding: packetPadding,
                interface: nil,
                networkInterfaces: networkInterfaces,
                priority: 1.0
            ))
        }
    }

    deinit {
        logger.debug("srtla: srtla deinit")
    }

    func start(uri: String, timeout: Double, dnsLookupStrategy: SettingsDnsLookupStrategy) {
        srtlaClientQueue.async {
            guard let url = URL(string: uri), var host = url.host, let port = url.port else {
                logger.info("srtla: Malformed URL")
                return
            }
            if IPv4Address(host) == nil, IPv6Address(host) == nil {
                logger.info("dns: Lookup strategy \(dnsLookupStrategy)")
                switch dnsLookupStrategy {
                case .ipv4:
                    host = performDnsLookup(host: host, family: .ipv4) ?? host
                case .ipv6:
                    host = performDnsLookup(host: host, family: .ipv6) ?? host
                case .ipv4AndIpv6:
                    host = performDnsLookup(host: host, family: .unspec) ?? host
                case .system:
                    break
                }
            }
            if !self.passThrough {
                self.networkPathMonitor.pathUpdateHandler = self.handleNetworkPathUpdate(path:)
                self.networkPathMonitor.start(queue: srtlaClientQueue)
            }
            self.totalByteCount = 0
            self.srtAckDeduplicator = .init()
            self.host = host
            self.port = port
            logger.info("srtla: Using destination address \(host) and port \(port)")
            for connection in self.remoteConnections {
                self.startRemote(connection: connection,
                                 host: NWEndpoint.Host(host),
                                 port: NWEndpoint.Port(integer: port))
            }
            logger.debug("srtla: Setting connect timer to \(timeout) seconds")
            self.connectTimer.startSingleShot(timeout: timeout) {
                logger.debug("srtla: Connect timer expired after \(timeout) seconds")
                self.onDisconnected(message: "connect timer expired")
            }
            self.state = .waitForRemoteSocketConnected
            if self.home?.link != nil {
                self.linkTimer.startPeriodic(interval: 0.5) {
                    self.updateLinks()
                }
            }
            self.delegate?.moblinkStreamerDestinationAddress(address: host, port: UInt16(clamping: port))
        }
    }

    func stop() {
        srtlaClientQueue.async {
            for connection in self.remoteConnections {
                self.stopRemote(connection: connection)
            }
            self.remoteConnections = []
            self.stopListener()
            self.cancelConnectTimer()
            self.linkTimer.stop()
            self.linkRoutes = [:]
            self.state = .idle
            self.networkPathMonitor.cancel()
        }
    }

    func addMoblink(endpoint: NWEndpoint, id: UUID, name: String) {
        guard case let .hostPort(host, port) = endpoint else {
            return
        }
        srtlaClientQueue.async {
            guard self.state != .idle else {
                return
            }
            let remoteConnection = RemoteConnection(
                type: .other,
                mpegtsPacketsPerPacket: self.mpegtsPacketsPerPacket,
                packetPadding: self.packetPadding,
                interface: nil,
                networkInterfaces: self.networkInterfaces,
                priority: self.getRelayConnectionPriority(relayId: id),
                relayId: id,
                relayName: name
            )
            self.startRemote(connection: remoteConnection, host: host, port: port)
            if let groupId = self.groupId {
                remoteConnection.register(groupId: groupId)
            }
            self.remoteConnections.append(remoteConnection)
        }
    }

    func removeMoblink(endpoint: NWEndpoint) {
        guard case let .hostPort(host, port) = endpoint else {
            return
        }
        srtlaClientQueue.async {
            guard self.state != .idle, let remoteConnection = self.remoteConnections
                .first(where: { $0.destinationHost == host && $0.destinationPort == port })
            else {
                return
            }
            self.stopRemote(connection: remoteConnection)
            self.remoteConnections.removeAll(where: { $0 === remoteConnection })
        }
    }

    func setNetworkInterfaceNames(networkInterfaceNames: [SettingsNetworkInterfaceName]) {
        srtlaClientQueue.async {
            self.networkInterfaces.names.removeAll()
            for interface in networkInterfaceNames {
                self.networkInterfaces.names[interface.interfaceName] = interface.name
            }
        }
    }

    func setConnectionPriorities(connectionPriorities: SettingsStreamSrtConnectionPriorities) {
        srtlaClientQueue.async {
            self.updateConnectionPriorities(connectionPriorities: connectionPriorities)
            for connection in self.remoteConnections {
                if let relayId = connection.relayId {
                    connection.setPriority(priority: self.getRelayConnectionPriority(relayId: relayId))
                } else {
                    let name = interfaceName(type: connection.type, interface: connection.interface)
                    connection.setPriority(priority: self.getConnectionPriority(name: name))
                }
            }
        }
    }

    func isSendingHome() -> Bool {
        srtlaClientQueue.sync {
            let now = ContinuousClock.now
            let isHostHome = isPrivateIpv4(host: host)
            return remoteConnections.contains {
                $0.isAlive(now: now) && ($0.isHome || (isHostHome && $0.link == nil))
            }
        }
    }

    func connectionStatistics() -> [BondingConnection] {
        var connections: [BondingConnection] = []
        srtlaClientQueue.sync {
            for connection in remoteConnections where connection.isEnabled() {
                guard let byteCount = connection.getDataSentDelta() else {
                    continue
                }
                let name = connection.typeString
                if home != nil, let index = connections.firstIndex(where: { $0.name == name }) {
                    let other = connections[index]
                    connections[index] = BondingConnection(
                        name: name,
                        usage: other.usage + byteCount,
                        rtt: byteCount > other.usage ? connection.rtt : other.rtt
                    )
                    continue
                }
                connections.append(BondingConnection(
                    name: name,
                    usage: byteCount,
                    rtt: connection.rtt
                ))
            }
        }
        return connections
    }

    func logStatistics() {
        srtlaClientQueue.async {
            for connection in self.remoteConnections {
                connection.logStatistics()
            }
        }
    }

    func getTotalByteCount() -> Int64 {
        srtlaClientQueue.sync {
            totalByteCount
        }
    }

    func handleLocalPacket(packet: Data) {
        guard let connection = selectRemoteConnection() else {
            return
        }
        connection.sendSrtPacket(packet: packet)
        if isSrtDataPacket(packet: packet) {
            let now = ContinuousClock.now
            if latestFlushDataPacketsTime.duration(to: now) > .milliseconds(15) {
                latestFlushDataPacketsTime = now
                for remoteConnection in remoteConnections {
                    remoteConnection.flushDataPackets()
                }
            }
        }
        totalByteCount += Int64(packet.count)
    }

    private func updateConnectionPriorities(connectionPriorities: SettingsStreamSrtConnectionPriorities) {
        self.connectionPriorities = .init()
        guard connectionPriorities.enabled, let lowestPriority = connectionPriorities.priorities
            .filter({ priority in priority.enabled })
            .min(by: { first, second in
                first.priority < second.priority
            })
        else {
            return
        }
        for connectionPriority in connectionPriorities.priorities {
            let priority = connectionPriority.clone()
            priority.priority -= lowestPriority.priority
            priority.priority += 1
            self.connectionPriorities.append(priority)
        }
    }

    private func getConnectionPriority(name: String) -> Float {
        guard let priority = connectionPriorities.first(where: { $0.name == name }) else {
            return 1
        }
        if priority.enabled {
            return Float(priority.priority)
        } else {
            return 0
        }
    }

    private func getRelayConnectionPriority(relayId: UUID) -> Float {
        guard let priority = connectionPriorities.first(where: { $0.relayId == relayId }) else {
            return 1
        }
        if priority.enabled {
            return Float(priority.priority)
        } else {
            return 0
        }
    }

    private func handleNetworkPathUpdate(path: NWPath) {
        var newRemoteConnections: [RemoteConnection] = []
        for connection in remoteConnections {
            if let interface = connection.interface {
                if path.uniqueAvailableInterfaces().contains(interface) {
                    newRemoteConnections.append(connection)
                } else {
                    stopRemote(connection: connection)
                }
            } else {
                newRemoteConnections.append(connection)
            }
        }
        let interfaceTypes: [NWInterface.InterfaceType] = [.cellular, .wifi, .wiredEthernet]
        for interface in path.uniqueAvailableInterfaces() where interfaceTypes.contains(interface.type) {
            var hosts = [(host, port, false)]
            if let home, let homeHost = home.host, homeHost != host, interface.type != .cellular {
                hosts.append((homeHost, home.port, true))
            }
            for (host, port, isHome) in hosts {
                guard !newRemoteConnections.contains(where: {
                    $0.interface == interface && $0.isHome == isHome && $0.link == nil
                }) else {
                    continue
                }
                let name = interfaceName(type: interface.type, interface: interface)
                let connection = RemoteConnection(
                    type: interface.type,
                    mpegtsPacketsPerPacket: mpegtsPacketsPerPacket,
                    packetPadding: packetPadding,
                    interface: interface,
                    networkInterfaces: networkInterfaces,
                    priority: getConnectionPriority(name: name),
                    isHome: isHome
                )
                newRemoteConnections.append(connection)
                startRemote(connection: connection,
                            host: NWEndpoint.Host(host),
                            port: NWEndpoint.Port(integer: port))
                if let groupId {
                    connection.register(groupId: groupId)
                }
            }
        }
        remoteConnections = newRemoteConnections.sorted(by: { first, second in
            if first.type == .cellular {
                true
            } else if second.type == .cellular {
                false
            } else if first.type == .wifi {
                true
            } else if second.type == .wifi {
                false
            } else {
                true
            }
        })
    }

    private func updateLinks() {
        guard state != .idle, let link = home?.link else {
            return
        }
        let now = ContinuousClock.now
        for direct in remoteConnections {
            guard direct.link == nil, !direct.isHome, let interface = direct.interface else {
                continue
            }
            let existing = remoteConnections.first { $0.link != nil && $0.interface == interface }
            let isAlive = direct.isAlive(now: now) || remoteConnections.contains {
                $0.isHome && $0.interface == interface && $0.isAlive(now: now)
            }
            var route = linkRoutes[interface.name] ?? SrtlaLinkRoute()
            let shouldHaveLink = route.shouldHaveLink(isDirectAlive: isAlive,
                                                      hasLink: existing != nil,
                                                      isRunning: state == .running,
                                                      now: now)
            linkRoutes[interface.name] = route
            if let existing, !shouldHaveLink {
                stopRemote(connection: existing)
                remoteConnections.removeAll { $0 === existing }
            } else if existing == nil, shouldHaveLink {
                startLink(link: link, interface: interface)
            }
        }
    }

    private func startLink(link: SrtlaLink, interface: NWInterface) {
        let name = interfaceName(type: interface.type, interface: interface)
        let connection = RemoteConnection(
            type: interface.type,
            mpegtsPacketsPerPacket: mpegtsPacketsPerPacket,
            packetPadding: packetPadding,
            interface: interface,
            networkInterfaces: networkInterfaces,
            priority: getConnectionPriority(name: name),
            link: link
        )
        connection.delegate = self
        remoteConnections.append(connection)
        connection.startLink()
        if let groupId {
            connection.register(groupId: groupId)
        }
    }

    private func startRemote(connection: RemoteConnection, host: NWEndpoint.Host, port: NWEndpoint.Port) {
        connection.delegate = self
        connection.start(host: host, port: port)
    }

    private func stopRemote(connection: RemoteConnection) {
        connection.stop(reason: "Stopping stream")
        connection.delegate = nil
    }

    private func startListener() {
        switch srtImplementation {
        case .moblin:
            startListenerMoblin()
        case .official:
            startListenerOfficial()
        }
    }

    private func startListenerMoblin() {
        state = .running
        delegate?.srtlaReady(port: 0)
        cancelConnectTimer()
    }

    private func startListenerOfficial() {
        guard localListener == nil else {
            return
        }
        localListener = LocalListener()
        localListener!.onReady = handleLocalReady(port:)
        localListener!.onError = handleLocalError
        localListener!.start()
        state = .waitForLocalSocketListening
    }

    private func stopListener() {
        localListener?.stop()
        localListener?.onReady = nil
        localListener?.onError = nil
        localListener = nil
    }

    private func handleLocalReady(port: UInt16) {
        guard state == .waitForLocalSocketListening else {
            return
        }
        state = .running
        delegate?.srtlaReady(port: port)
        cancelConnectTimer()
    }

    private func cancelConnectTimer() {
        connectTimer.stop()
    }

    private func handleLocalError(message: String) {
        onDisconnected(message: message)
    }

    private func onDisconnected(message: String) {
        guard state != .idle else {
            return
        }
        stop()
        delegate?.srtlaError(message: message)
        state = .idle
    }

    private func selectHomeConnection() -> RemoteConnection? {
        guard home?.host != nil else {
            return nil
        }
        let now = ContinuousClock.now
        let homes = remoteConnections.filter(\.isHome)
        let steady = homes.filter { $0.isSteady(now: now) }.max { $0.score() < $1.score() }
        let onlyHome = homeRoute.shouldUseOnlyHome(isRegistered: homes.contains { $0.isRegistered() },
                                                   isSteady: steady != nil,
                                                   now: now)
        return onlyHome ? steady : nil
    }

    private func shouldUseLinks() -> Bool {
        guard home?.link != nil, remoteConnections.contains(where: { $0.link != nil && $0.isRegistered() })
        else {
            return false
        }
        let now = ContinuousClock.now
        return !remoteConnections.contains { $0.link == nil && $0.isSteady(now: now) }
    }

    private func selectRemoteConnection() -> RemoteConnection? {
        if let connection = selectHomeConnection() {
            return connection
        }
        var selectedConnection: RemoteConnection?
        var selectedScore = -1
        let useLinks = shouldUseLinks()
        for connection in remoteConnections where (connection.link != nil) == useLinks {
            let score = connection.score()
            if score > selectedScore {
                selectedConnection = connection
                selectedScore = score
            }
        }
        return selectedConnection
    }
}

extension SrtlaClient: RemoteConnectionDelegate {
    func remoteConnectionOnSocketConnected(connection: RemoteConnection) {
        guard state == .waitForRemoteSocketConnected || state == .waitForProbe else {
            return
        }
        if passThrough {
            startListener()
        } else {
            connection.probe()
            state = .waitForProbe
        }
    }

    func remoteConnectionOnRegNgp(connection: RemoteConnection) {
        guard state == .waitForProbe else {
            return
        }
        connection.sendSrtlaReg1()
        state = .waitForGroupId
    }

    func remoteConnectionOnReg2(groupId: Data) {
        guard state == .waitForGroupId else {
            return
        }
        self.groupId = groupId
        for connection in remoteConnections {
            connection.register(groupId: groupId)
        }
        state = .waitForRegistered
    }

    func remoteConnectionOnRegistered() {
        guard state == .waitForRegistered else {
            return
        }
        startListener()
    }

    func remoteConnectionPacketHandler(packet: Data) {
        switch srtImplementation {
        case .moblin:
            delegate?.srtlaReceivedPacket(packet: packet)
        case .official:
            localListener?.sendPacket(packet: packet)
        }
        totalByteCount += Int64(packet.count)
    }

    func remoteConnectionOnSrtAck(number: UInt32, sn: UInt32) -> Bool {
        if srtlaImplementation == .experimental, srtAckDeduplicator.isDuplicate(number: number, sn: sn) {
            return false
        }
        for connection in remoteConnections {
            connection.handleSrtAckSn(sn: sn)
        }
        return true
    }

    func remoteConnectionOnSrtNak(sn: UInt32) {
        for connection in remoteConnections {
            connection.handleSrtNakSn(sn: sn, implementation: srtlaImplementation)
        }
    }

    func remoteConnectionOnSrtlaAck(sn: UInt32) {
        for connection in remoteConnections {
            connection.handleSrtlaAckSn(sn: sn)
        }
    }

    func remoteConnectionOnMoblinkReconnect(connection: RemoteConnection) {
        guard let relayId = connection.relayId else {
            return
        }
        delegate?.moblinkStreamerRestartTunnel(relayId: relayId)
    }
}

private func interfaceName(type: NWInterface.InterfaceType?, interface: NWInterface?) -> String {
    switch type {
    case .cellular:
        "Cellular"
    case .wifi:
        "WiFi"
    default:
        interface?.name ?? ""
    }
}
