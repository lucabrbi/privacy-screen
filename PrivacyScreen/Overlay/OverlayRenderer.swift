import AppKit
import Metal
import QuartzCore

/// Draws the overlay of one display.
///
/// Dither is a still picture, drawn once. Flicker is drawn again for every refresh, driven by a display link.
///
/// Three kinds of threads are involved, and two rules keep them apart. Every `var` in this class is used only on its
/// `RenderThread`: the functions that the main thread calls send work there and return at once. What Metal reports from
/// its own threads goes into `FrameLog`, the only thing here that several threads use, and that has a lock.
///
/// Call `shutDown()` before letting go of a renderer. Until then its display link keeps it alive.
final class OverlayRenderer: NSObject {

    private let layer: CAMetalLayer
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let frameLog = FrameLog()
    private let thread = RenderThread()
    /// Differs per display and per launch, so that two screenshots do not share one noise pattern.
    private let noiseSeed = UInt32.random(in: .min ... .max)

    /// Nil after `shutDown`. Paused whenever nothing flickers, because it would cost power even with nothing to draw.
    private var link: CADisplayLink?
    private var recipe = OverlayRecipe.idle
    private var refreshHz = 0.0
    private var displaySize: CGSize
    private var isSuspended = false
    /// The picture on screen is out of date, and no link is running that would replace it.
    private var needsStillPicture = false
    /// How many still pictures were drawn, to recognize a late report about an earlier one.
    private var stillPictureNumber = 0
    private var repeatsLeft = 0

    /// False while the layer may hold an old frame, which could be one of noise. The window has to be hidden then.
    private var isPictureCurrent = true {
        didSet {
            guard isPictureCurrent != oldValue, let onPictureChange else { return }
            DispatchQueue.main.async { [isPictureCurrent] in
                MainActor.assumeIsolated { onPictureChange(isPictureCurrent) }
            }
        }
    }
    private var onPictureChange: (@MainActor (Bool) -> Void)?

    /// Counts the frames that were really drawn. Never derive it from a clock: after a missed refresh that could show the
    /// same state several times in a row, which is a visible flash.
    private var frameIndex: UInt32 = 0
    private var currentPair = Pair(recipe: .idle, showsNoise: false)
    private var skipsNextRefresh = false
    /// Tells the frames of this stretch of flicker from those of earlier ones that are reported late.
    private var logRun = 0
    /// Held while flicker shows, so that macOS does not slow the app down to save power.
    private var activity: NSObjectProtocol?

    /// What two complementary frames have in common. If they differed in anything but their order, they would not cancel.
    private struct Pair {
        var recipe: OverlayRecipe
        var showsNoise: Bool
    }

    /// Returns nil if this Mac cannot draw with Metal. The view must already be in its window.
    @MainActor
    init?(view: OverlayView) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let pipeline = Self.makePipeline(device: device, pixelFormat: view.metalLayer.pixelFormat)
        else { return nil }
        self.queue = queue
        self.pipeline = pipeline
        layer = view.metalLayer
        layer.device = device
        displaySize = view.convertToBacking(view.bounds).size
        super.init()

        // The view's link follows its window from display to display. Only the main thread can make one, but the
        // callbacks come to the thread whose run loop it is added to.
        let link = view.displayLink(target: self, selector: #selector(refresh(_:)))
        link.isPaused = true
        self.link = link
        thread.perform { link.add(to: .current, forMode: .common) }
    }

    private static func makePipeline(device: MTLDevice, pixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        guard let library = device.makeDefaultLibrary() else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "overlayVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "overlayFragment")
        // No blending: every frame replaces the last one. macOS blends the layer with what is behind it.
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    // MARK: Called from the main thread

    /// Shows a recipe from now on. An idle one leaves the overlay clear. `refreshHz` is the display's full rate.
    func apply(_ recipe: OverlayRecipe, refreshHz: Double) {
        thread.perform { [self] in
            guard recipe != self.recipe || refreshHz != self.refreshHz else { return }
            // A link's rate may only be changed while it is paused. `update` starts it again.
            if refreshHz != self.refreshHz { pauseFlicker() }
            self.recipe = recipe
            self.refreshHz = refreshHz
            update()
        }
    }

    /// `pixels` is the full size of the display. Draws again even if it is the same, since the display may be another one.
    func resize(to pixels: CGSize) {
        thread.perform { [self] in
            displaySize = pixels
            update()
        }
    }

    /// While nobody can see the window, macOS lets few frames through, so nothing is drawn except one clear frame. The
    /// recipe is kept, and drawn when this ends.
    func setSuspended(_ isSuspended: Bool) {
        thread.perform { [self] in
            guard isSuspended != self.isSuspended else { return }
            self.isSuspended = isSuspended
            if isSuspended { isPictureCurrent = false }
            update()
        }
    }

    /// Calls `action` on the main thread with false when an old frame may be stuck on the layer, and with true once a new
    /// one has replaced it.
    func whenPictureChanges(_ action: @escaping @MainActor (Bool) -> Void) {
        thread.perform { [self] in onPictureChange = action }
    }

    /// Totals since flicker last started, for `CadenceGuard`.
    var cadence: CadenceSample { frameLog.sample }

    /// Stops for good and lets go of everything. Whatever is called afterwards does nothing.
    func shutDown() {
        thread.stop { [self] in
            pauseFlicker()
            link?.invalidate()
            link = nil
            onPictureChange = nil
        }
    }

    // MARK: On the render thread

    /// Brings what is running in line with what is wanted.
    private func update() {
        guard let link else { return }
        if recipe.needsEveryRefresh, !isSuspended {
            if link.isPaused { startFlicker(link) }
        } else {
            pauseFlicker()
            requestStillPicture()
        }
    }

    private func startFlicker(_ link: CADisplayLink) {
        // Without a range, some windows get only 60 callbacks a second.
        let hz = Float(refreshHz)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: hz, maximum: hz, preferred: hz)
        skipsNextRefresh = false
        logRun = frameLog.start(refreshHz: refreshHz)
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Flicker needs a new frame for every refresh"
        )
        link.isPaused = false
    }

    private func pauseFlicker() {
        link?.isPaused = true
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    /// Draws soon rather than now. Everything that the main thread has sent by then is taken in first, so a slider that
    /// moves faster than frames can be drawn does not leave behind a queue of outdated pictures.
    private func requestStillPicture() {
        repeatsLeft = Self.mostRepeats
        guard !needsStillPicture else { return }
        needsStillPicture = true
        thread.perform { [self] in drawStillPicture() }
    }

    private func drawStillPicture() {
        guard needsStillPicture else { return }
        needsStillPicture = false
        // If flicker has started in the meantime, it draws.
        guard let link, link.isPaused else { return }
        guard !isSuspended else {
            // Clears away the last frame of noise. If that fails, the window stays hidden, and resuming draws.
            _ = draw(Pair(recipe: .idle, showsNoise: false), whenPresented: nil)
            return
        }
        stillPictureNumber += 1
        let drew = draw(Pair(recipe: recipe, showsNoise: false)) { [weak self, thread, stillPictureNumber] time in
            guard time <= 0 else { return }
            thread.perform { self?.repeatStillPicture(stillPictureNumber) }
        }
        isPictureCurrent = drew
        if drew {
            // If this came in the middle of a pair, the other half is too late now. Flicker starts again with a new pair.
            // Without a still picture in between, it finishes the old one.
            if !frameIndex.isMultiple(of: 2) { frameIndex &+= 1 }
            return
        }
        // An old frame is still on the layer, so do not give up.
        drawStillPictureLater()
    }

    /// Metal says that a picture never reached the glass. That is normal for the clear one, because the window is hidden by
    /// then. It also happens to a pattern that is drawn at the moment when the window appears, and nothing would draw that
    /// again.
    private func repeatStillPicture(_ number: Int) {
        guard number == stillPictureNumber, !recipe.isIdle, repeatsLeft > 0 else { return }
        repeatsLeft -= 1
        drawStillPictureLater()
    }

    private func drawStillPictureLater() {
        needsStillPicture = true
        let timer = Timer(timeInterval: Self.retryDelay, repeats: false) { [weak self] _ in self?.drawStillPicture() }
        RunLoop.current.add(timer, forMode: .common)
    }

    @objc private func refresh(_ link: CADisplayLink) {
        // A callback can already be on its way when the link is paused. Its noise would then stay on screen.
        guard !link.isPaused else { return }
        guard !skipsNextRefresh else {
            skipsNextRefresh = false
            return
        }
        // Changes wait for the pair to be complete, at most one refresh.
        if frameIndex.isMultiple(of: 2) {
            currentPair = Pair(recipe: recipe, showsNoise: !frameLog.isTooSlowForNoise)
        }
        autoreleasepool {
            let drew = draw(currentPair, at: link.targetTimestamp) { [frameLog, logRun] in
                frameLog.frameReachedGlass(at: $0, run: logRun)
            }
            if drew { frameIndex &+= 1 }
            isPictureCurrent = drew
        }
    }

    /// Returns false if there was no frame to draw into. The screen then stays as it was. `whenPresented` gets the time when
    /// the frame reached the glass, or 0 if it never did, on one of Metal's threads.
    ///
    /// Flicker has to say with `time` for which refresh its frame is meant. Without that, two frames now and then end up in
    /// the same refresh and the next one gets none: in a test on a MacBook Pro, only 85 to 115 of 120 refreshes a second
    /// then got a frame.
    private func draw(_ pair: Pair, at time: CFTimeInterval? = nil, whenPresented: ((TimeInterval) -> Void)?) -> Bool {
        let size = pair.recipe.drawingSize(displaySize: displaySize)
        if layer.drawableSize != size { layer.drawableSize = size }

        let askedAt = CACurrentMediaTime()
        guard let drawable = layer.nextDrawable() else { return false }
        // A wait means that all frames are still queued for the display. Leaving out one callback empties the queue a
        // little. Otherwise every frame from now on would wait.
        skipsNextRefresh = CACurrentMediaTime() - askedAt > Self.longestWait

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass)
        else { return false }

        var uniforms = OverlayUniforms(
            recipe: pair.recipe,
            showsNoise: pair.showsNoise,
            noiseSeed: noiseSeed,
            frameIndex: frameIndex
        )
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<OverlayUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()

        if let whenPresented { drawable.addPresentedHandler { whenPresented($0.presentedTime) } }
        if let time { commands.present(drawable, atTime: time) } else { commands.present(drawable) }
        commands.commit()
        return true
    }

    /// In seconds. Taking a free frame needs far less than this, and waiting for one far more.
    private static let longestWait = 0.002
    /// In seconds. Long enough for a window that has just appeared to be on screen.
    private static let retryDelay = 0.1
    /// Once is enough as a rule. The limit is for a window that macOS does not show for some reason of its own.
    private static let mostRepeats = 5
}

/// Shares a `FrameTally` between threads.
///
/// Only the moment when a frame reaches the glass shows whether flicker is steady. Drawing and the display link keep perfect
/// time even while refreshes are missed. Metal reports these moments on its own threads, the render thread asks whether
/// noise may be shown, and the main thread reads the totals, so everything is behind one lock that is never held for long.
private final class FrameLog {

    private let lock = NSLock()
    private var run = 0
    private var tally = FrameTally(refreshHz: 0, startedAt: 0)

    var sample: CadenceSample { lock.withLock { tally.sample } }

    var isTooSlowForNoise: Bool { lock.withLock { tally.leavesOutNoise } }

    /// Begins to count from zero and returns the number of the new run.
    func start(refreshHz: Double) -> Int {
        lock.withLock {
            run += 1
            tally = tally.restarted(refreshHz: refreshHz, at: CACurrentMediaTime())
            return run
        }
    }

    func frameReachedGlass(at time: TimeInterval, run: Int) {
        lock.withLock {
            // A time of 0 means that the frame was never shown.
            guard run == self.run, time > 0 else { return }
            tally.frameReachedGlass(at: time)
        }
    }
}
