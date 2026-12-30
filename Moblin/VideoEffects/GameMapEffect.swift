import CoreImage
import MapKit
import MetalPetal

private let snapshotPoints = 640.0
private let snapshotScale = 2.0
private let cameraAngle = Double.pi / 12
private let gameMapQueue = DispatchQueue(label: "com.virl.game-map", qos: .utility)

private struct GameMapGround: @unchecked Sendable {
    let snapshot: MKMapSnapshotter.Snapshot
    let image: CIImage
    let pixelsPerPoint: Double
    let pixelsPerMeter: Double
    let center: GameMapPoint
    let meters: Double
    let heading: Double
    let look: GameMapLook

    func pixel(point: GameMapPoint) -> CGPoint {
        let point = snapshot.point(for: CLLocationCoordinate2D(latitude: point.latitude,
                                                               longitude: point.longitude))
        return CGPoint(x: point.x * pixelsPerPoint, y: image.extent.height - point.y * pixelsPerPoint)
    }
}

private struct GameMapParts: @unchecked Sendable {
    let look: GameMapLook
    let size: CGSize
    let mask: CIImage
    let frame: CIImage
    let arrow: CIImage
    let destination: CIImage
    let north: CIImage
}

private struct GameMapImage: @unchecked Sendable {
    let image: CIImage?
}

private func centered(_ image: CIImage, x: Double, y: Double, angle: Double = 0) -> CIImage {
    image.transformed(by: CGAffineTransform(translationX: -image.extent.midX, y: -image.extent.midY)
        .concatenating(CGAffineTransform(rotationAngle: angle))
        .concatenating(CGAffineTransform(translationX: x, y: y)))
}

private func formatLeft(meters: Double, seconds: Double) -> String {
    let minutes = Int((seconds / 60).rounded(.up))
    let time = minutes >= 60
        ? String(localized: "\(minutes / 60) h \(minutes % 60) min")
        : String(localized: "\(minutes) min")
    return "\(format(distance: meters >= 1000 ? meters : (meters / 10).rounded() * 10)) · \(time)"
}

final class GameMapEffect: VideoEffect, @unchecked Sendable {
    private var settings = SettingsVirlGameMap()
    private var motion = GameMapMotion()
    private var route: GameMapRoute?
    private var routeImage: CIImage?
    private var routeTime = 0.0
    private var isDrawingRoute = false
    private var routeNumber = 0
    private var ground: GameMapGround?
    private var nextGround: GameMapGround?
    private var isMakingGround = false
    private var groundTime = 0.0
    private var snapshotter: MKMapSnapshotter?
    private var parts: GameMapParts?
    private var leftText = ""
    private var leftImage: CIImage?

    func setSettings(settings: SettingsVirlGameMap) {
        processorPipelineQueue.async {
            if settings.look != self.settings.look || settings.size != self.settings.size {
                self.leftText = ""
            }
            self.settings = settings
            self.motion.delay = Double(settings.delayMinutes) * 60
        }
    }

    func setRoute(route: GameMapRoute?) {
        processorPipelineQueue.async {
            self.route = route
            if let nextGround = self.nextGround {
                self.ground = nextGround
                self.nextGround = nil
            }
            self.routeNumber += 1
            self.routeImage = nil
            self.routeTime = 0
            self.leftText = ""
            self.leftImage = nil
        }
    }

    func add(place: GameMapPlace?) {
        processorPipelineQueue.async {
            self.motion.add(place: place, time: ProcessInfo.processInfo.systemUptime)
        }
    }

    func reset() {
        processorPipelineQueue.async {
            self.motion.reset()
            self.ground = nil
            self.nextGround = nil
            self.routeImage = nil
            self.leftText = ""
            self.leftImage = nil
        }
    }

    override func execute(_ image: CIImage, _: VideoEffectInfo) -> CIImage {
        guard let map = makeMap(videoSize: image.extent.size) else {
            return image
        }
        let position = position(size: map.extent.size, videoSize: image.extent.size)
        return map
            .transformed(by: CGAffineTransform(translationX: image.extent.minX + position.x,
                                               y: image.extent.maxY - position.y - map.extent.height))
            .composited(over: image)
            .cropped(to: image.extent)
    }

    override func executeMetalPetal(_ image: MTIImage, _: VideoEffectInfo) -> MTIImage {
        guard let map = makeMap(videoSize: image.extent.size) else {
            return image
        }
        let size = map.extent.size
        let position = position(size: size, videoSize: image.extent.size)
        let filter = MTIMultilayerCompositingFilter()
        filter.inputBackgroundImage = image
        filter.layers = [
            .init(content: MTIImage(ciImage: map, isOpaque: false),
                  position: CGPoint(x: position.x + size.width / 2, y: position.y + size.height / 2),
                  size: size),
        ]
        return filter.outputImage ?? image
    }

    private func position(size: CGSize, videoSize: CGSize) -> CGPoint {
        let margin = min(videoSize.width, videoSize.height) * 0.035
        return CGPoint(x: settings.corner.isLeft() ? margin : videoSize.width - size.width - margin,
                       y: settings.corner.isTop() ? margin : videoSize.height - size.height - margin)
    }

    private func makeMap(videoSize: CGSize) -> CIImage? {
        let time = ProcessInfo.processInfo.systemUptime
        guard let place = motion.place(time: time) else {
            return nil
        }
        let palette = settings.look.palette()
        let height = (min(videoSize.width, videoSize.height) * settings.size / 100).rounded()
        let width = palette.shape == .wide ? (height * 1.45).rounded() : height
        let view = GameMapView(width: width,
                               height: height,
                               isRound: palette.shape == .round,
                               tilt: palette.tilt,
                               centerY: settings.turns ? 0.32 : 0.5)
        let meters = gameMapSpan(meters: settings.zoom.meters(), speed: place.speed)
        let heading = settings.turns ? place.course : 0
        requestGround(time: time, place: place, meters: meters, heading: heading, view: view)
        updateParts(size: CGSize(width: width, height: height), playerY: view.player().y)
        guard let ground, let parts, ground.look == settings.look else {
            return nil
        }
        updateRoute(time: time, place: place, ground: nextGround ?? ground)
        let map = drawMap(view: view,
                          place: place,
                          ground: ground,
                          parts: parts,
                          scale: height / (meters * ground.pixelsPerMeter),
                          heading: heading)
        guard settings.showLeft, let leftImage else {
            return map
        }
        let gap = (height * 0.035).rounded()
        let stripHeight = (leftImage.extent.height + gap).rounded(.up)
        let isTop = settings.corner.isTop()
        let leftHeight = leftImage.extent.height
        let leftY = isTop ? leftHeight / 2 : height + gap + leftHeight / 2
        let left = centered(leftImage, x: width / 2, y: leftY)
        return left
            .composited(over: map.transformed(by: CGAffineTransform(translationX: 0,
                                                                    y: isTop ? stripHeight : 0)))
            .composited(over: CIImage(color: .clear))
            .cropped(to: CGRect(x: 0, y: 0, width: width, height: height + stripHeight))
    }

    private func drawMap(view: GameMapView,
                         place: GameMapPlace,
                         ground: GameMapGround,
                         parts: GameMapParts,
                         scale: Double,
                         heading: Double) -> CIImage
    {
        let palette = ground.look.palette()
        let (playerX, playerY) = view.player()
        let flatRect = CGRect(x: 0, y: 0, width: view.flatWidth(), height: view.height)
        let player = ground.pixel(point: place.point)
        let angle = gameMapTurn(from: ground.heading, to: heading) * .pi / 180
        let transform = CGAffineTransform(translationX: -player.x, y: -player.y)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: playerX, y: playerY))
        let land = CIImage(color: CIColor(red: palette.land.red / 255,
                                          green: palette.land.green / 255,
                                          blue: palette.land.blue / 255))
        var map = ground.image.transformed(by: transform).composited(over: land)
        if let routeImage {
            map = routeImage.transformed(by: transform).composited(over: map)
        }
        map = map.cropped(to: flatRect)
        if palette.pixels > 0 {
            let filter = CIFilter.pixellate()
            filter.inputImage = map.clampedToExtent()
            filter.center = .zero
            filter.scale = Float(max(view.height / Double(palette.pixels), 2))
            map = filter.outputImage?.cropped(to: flatRect) ?? map
        }
        let arrowAngle = -gameMapTurn(from: heading, to: place.course) * .pi / 180
        map = centered(parts.arrow, x: playerX, y: playerY, angle: arrowAngle).composited(over: map)
        if let route, route.isDestinationVisible(), let end = route.points.last {
            let point = ground.pixel(point: end).applying(transform)
            let (x, y) = view.clamp(x: point.x, y: point.y, margin: view.height * 0.09)
            map = centered(parts.destination, x: x, y: y).composited(over: map)
        }
        let north = heading * .pi / 180
        let (northX, northY) = view.clamp(x: playerX - sin(north) * view.height * 4,
                                          y: playerY + cos(north) * view.height * 4,
                                          margin: view.height * 0.08)
        map = centered(parts.north, x: northX, y: northY).composited(over: map).cropped(to: flatRect)
        if view.tilt > 0 {
            let inset = view.flatWidth() * view.tilt
            let filter = CIFilter.perspectiveTransform()
            filter.inputImage = map
            filter.topLeft = CGPoint(x: inset, y: view.height)
            filter.topRight = CGPoint(x: view.flatWidth() - inset, y: view.height)
            filter.bottomLeft = .zero
            filter.bottomRight = CGPoint(x: view.flatWidth(), y: 0)
            map = (filter.outputImage ?? map)
                .transformed(by: CGAffineTransform(translationX: -(view.flatWidth() - view.width) / 2, y: 0))
        }
        let filter = CIFilter.sourceInCompositing()
        filter.inputImage = map
        filter.backgroundImage = parts.mask
        return parts.frame
            .composited(over: filter.outputImage ?? map)
            .cropped(to: CGRect(x: 0, y: 0, width: view.width, height: view.height))
    }

    private func updateParts(size: CGSize, playerY: Double) {
        let look = settings.look
        guard parts?.look != look || parts?.size != size,
              let mask = makeGameMapMask(size: size, look: look),
              let frame = makeGameMapFrame(size: size, playerY: playerY, look: look),
              let arrow = makeGameMapArrow(height: size.height, look: look),
              let destination = makeGameMapDestination(height: size.height, look: look),
              let north = makeGameMapText("N", height: size.height, look: look, isPill: false)
        else {
            return
        }
        parts = GameMapParts(look: look,
                             size: size,
                             mask: CIImage(cgImage: mask),
                             frame: CIImage(cgImage: frame),
                             arrow: CIImage(cgImage: arrow),
                             destination: CIImage(cgImage: destination),
                             north: CIImage(cgImage: north))
    }

    private func updateRoute(time: Double, place: GameMapPlace, ground: GameMapGround) {
        guard route != nil, !isDrawingRoute, time - routeTime > 1 else {
            return
        }
        routeTime = time
        guard let progress = route?.update(location: place.point), let route else {
            return
        }
        let pieces = route.pieces().map { $0.map { ground.pixel(point: $0) } }
        let size = ground.image.extent.size
        let lineWidth = ground.meters * ground.pixelsPerMeter * 0.045
        let text = route.isDestinationVisible()
            ? formatLeft(
                meters: progress.remaining,
                seconds: route.secondsLeft(remaining: progress.remaining)
            )
            : ""
        let isNewText = text != leftText
        let height = parts?.size.height ?? 300
        let number = routeNumber
        isDrawingRoute = true
        gameMapQueue.async {
            let image = makeGameMapRoute(pieces: pieces, size: size, lineWidth: lineWidth, look: ground.look)
            let routeImage = GameMapImage(image: image.map { CIImage(cgImage: $0) })
            let left = isNewText && !text.isEmpty
                ? makeGameMapText(text, height: height, look: ground.look, isPill: true)
                : nil
            let leftImage = GameMapImage(image: left.map { CIImage(cgImage: $0) })
            processorPipelineQueue.async {
                self.isDrawingRoute = false
                guard number == self.routeNumber, ground.look == self.settings.look else {
                    return
                }
                if self.nextGround?.snapshot === ground.snapshot {
                    self.ground = ground
                    self.nextGround = nil
                }
                if self.ground?.snapshot === ground.snapshot {
                    self.routeImage = routeImage.image
                }
                if isNewText {
                    self.leftText = text
                    self.leftImage = leftImage.image
                }
            }
        }
    }

    private func requestGround(time: Double,
                               place: GameMapPlace,
                               meters: Double,
                               heading: Double,
                               view: GameMapView)
    {
        guard !isMakingGround, time - groundTime > 0.7 else {
            return
        }
        if let ground = nextGround ?? ground, ground.look == settings.look {
            let ratio = meters / ground.meters
            let isFar = place.point.distance(to: ground.center) > ground.meters * 0.35
            let isTurned = abs(gameMapTurn(from: ground.heading, to: heading)) > 30
            guard ratio < 0.7 || ratio > 1.2 || isFar || isTurned else {
                return
            }
        }
        isMakingGround = true
        groundTime = time
        let look = settings.look
        let span = 2 * (view.reach() * 1.2 + 0.4) * meters
        let center = CLLocationCoordinate2D(latitude: place.point.latitude,
                                            longitude: place.point.longitude)
        let camera = MKMapCamera(lookingAtCenter: center,
                                 fromDistance: span / (2 * tan(cameraAngle)),
                                 pitch: 0,
                                 heading: heading)
        let options = MKMapSnapshotter.Options()
        options.camera = camera
        options.size = CGSize(width: snapshotPoints, height: snapshotPoints)
        options.pointOfInterestFilter = .excludingAll
        options.traitCollection = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: .dark),
            UITraitCollection(displayScale: snapshotScale),
        ])
        let snapshotter = MKMapSnapshotter(options: options)
        self.snapshotter = snapshotter
        snapshotter.start(with: gameMapQueue, completionHandler: { snapshot, _ in
            let ground = makeGround(snapshot: snapshot,
                                    center: place.point,
                                    meters: meters,
                                    heading: heading,
                                    look: look)
            processorPipelineQueue.async {
                self.isMakingGround = false
                guard let ground else {
                    self.groundTime = ProcessInfo.processInfo.systemUptime + 4
                    return
                }
                if self.route != nil, self.ground?.look == ground.look {
                    self.nextGround = ground
                } else {
                    self.ground = ground
                    self.nextGround = nil
                    self.routeImage = nil
                }
                self.routeTime = 0
            }
        })
    }
}

private func makeGround(snapshot: MKMapSnapshotter.Snapshot?,
                        center: GameMapPoint,
                        meters: Double,
                        heading: Double,
                        look: GameMapLook) -> GameMapGround?
{
    guard let snapshot, let source = snapshot.image.cgImage,
          let image = makeGameMapGround(image: source, look: look)
    else {
        return nil
    }
    let pixelsPerPoint = Double(image.width) / snapshotPoints
    let coordinate = CLLocationCoordinate2D(latitude: center.latitude, longitude: center.longitude)
    let middle = snapshot.point(for: coordinate)
    let north = snapshot.point(for: coordinate.translateMeters(x: 0, y: 100))
    let pixelsPerMeter = hypot(middle.x - north.x, middle.y - north.y) / 100 * pixelsPerPoint
    guard pixelsPerMeter > 0 else {
        return nil
    }
    return GameMapGround(snapshot: snapshot,
                         image: CIImage(cgImage: image),
                         pixelsPerPoint: pixelsPerPoint,
                         pixelsPerMeter: pixelsPerMeter,
                         center: center,
                         meters: meters,
                         heading: heading,
                         look: look)
}
