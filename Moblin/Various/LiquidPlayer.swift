import MetalKit

@MainActor
class LiquidPipeline: ObservableObject {
    static let shared = LiquidPipeline()
    let device = MTLCreateSystemDefaultDevice()
    private(set) var state: (any MTLRenderPipelineState)?
    @Published var hasFailed = false
    private var isPreparing = false

    func prepare() {
        guard !isPreparing else {
            return
        }
        isPreparing = true
        guard let device else {
            hasFailed = true
            return
        }
        device.makeLibrary(source: liquidShaderSource, options: nil) { @Sendable library, error in
            if let error {
                logger.info("liquid: \(error)")
            }
            nonisolated(unsafe) let state = library.flatMap { makeState(library: $0) }
            DispatchQueue.main.async {
                self.state = state
                self.hasFailed = state == nil
            }
        }
    }
}

private func makeState(library: any MTLLibrary) -> (any MTLRenderPipelineState)? {
    let descriptor = MTLRenderPipelineDescriptor()
    descriptor.vertexFunction = library.makeFunction(name: "liquidVertex")
    descriptor.fragmentFunction = library.makeFunction(name: "liquidFragment")
    descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
    return try? library.device.makeRenderPipelineState(descriptor: descriptor)
}

@MainActor
class LiquidPlayer {
    var stage = LiquidStage()
    private var startTime = CACurrentMediaTime()

    func reset() {
        stage = LiquidStage()
        startTime = CACurrentMediaTime()
    }

    func now() -> Double {
        CACurrentMediaTime() - startTime
    }
}

class LiquidMetalView: MTKView {
    private let player: LiquidPlayer
    private let queue: (any MTLCommandQueue)?

    init(player: LiquidPlayer) {
        self.player = player
        let device = LiquidPipeline.shared.device
        queue = device?.makeCommandQueue()
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        autoResizeDrawable = false
        preferredFramesPerSecond = isWeakPhone() ? 30 : 60
    }

    @available(*, unavailable)
    required init(coder _: NSCoder) {
        fatalError("Not used")
    }

    private func isWeakPhone() -> Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled || device?.supportsFamily(.apple6) != true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = isWeakPhone() ? 1.0 : 1.6
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if size.width > 0, size.height > 0, size != drawableSize {
            drawableSize = size
        }
    }

    override func draw(_: CGRect) {
        let time = player.now()
        if player.stage.isDone(time: time) {
            isPaused = true
        }
        guard drawableSize.width > 0, drawableSize.height > 0,
              let state = LiquidPipeline.shared.state,
              let pass = currentRenderPassDescriptor,
              let drawable = currentDrawable,
              let buffer = queue?.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else {
            return
        }
        var uniforms = player.stage.uniforms(
            width: drawableSize.width,
            height: drawableSize.height,
            time: time
        )
        if player.stage.isDone(time: time) {
            uniforms.tintColor.w = 0
        }
        encoder.setRenderPipelineState(state)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<LiquidUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}
