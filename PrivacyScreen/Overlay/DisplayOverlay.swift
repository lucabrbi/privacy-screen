import AppKit

/// The overlay on one display: a window, the view in it, and the renderer that draws there.
@MainActor
final class DisplayOverlay {

    private let window: OverlayWindow
    private let renderer: OverlayRenderer
    private var facts: DisplayFacts
    private var pixels: CGSize
    private var recipe = OverlayRecipe.idle
    private var isSuspended = false
    /// False while an old frame of noise may be stuck in the window.
    private var isPictureCurrent = true

    /// Fails if Metal is unavailable.
    init?(screen: NSScreen, facts: DisplayFacts) {
        window = OverlayWindow(frame: screen.frame)
        let view = OverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
        window.contentView = view
        // There is nothing in it to read or press, so VoiceOver should not stop there.
        window.setAccessibilityElement(false)
        window.setAccessibilityHidden(true)
        // Idle means fully transparent, never ordered out: a window that was ordered out can come back on one Space only.
        window.alphaValue = 0
        window.orderFrontRegardless()
        guard let renderer = OverlayRenderer(view: view) else {
            window.close()
            return nil
        }
        self.renderer = renderer
        self.facts = facts
        pixels = Self.pixels(of: screen, facts: facts)
        renderer.resize(to: pixels)
        renderer.whenPictureChanges { [weak self] in
            self?.isPictureCurrent = $0
            self?.updateVisibility()
        }
    }

    /// Follows the display to a new place, size or rate. Costs nothing if all of that is unchanged.
    ///
    /// Whatever is showing was worked out for the old size and rate, so a change of those hides it. Call `apply` afterwards.
    func move(to screen: NSScreen, facts newFacts: DisplayFacts) {
        let newPixels = Self.pixels(of: screen, facts: newFacts)
        if newPixels != pixels || newFacts.refreshHz != facts.refreshHz { apply(.idle) }
        facts = newFacts
        // Compared with the window itself, because macOS moves windows on its own when displays come and go.
        if window.frame != screen.frame { window.setFrame(screen.frame, display: false) }
        if newPixels != pixels {
            pixels = newPixels
            renderer.resize(to: newPixels)
        }
    }

    func apply(_ newRecipe: OverlayRecipe) {
        guard newRecipe != recipe else { return }
        recipe = newRecipe
        // The window goes first both ways. Several frames of noise are still queued when the renderer is told to stop, and
        // only an invisible window keeps them off the screen.
        updateVisibility()
        renderer.apply(newRecipe, refreshHz: facts.refreshHz)
    }

    func setSuspended(_ suspend: Bool) {
        guard suspend != isSuspended else { return }
        isSuspended = suspend
        // Stays false until the renderer has drawn something new. So after sleep, or behind the lock screen, no old frame of
        // noise is waiting.
        if suspend { isPictureCurrent = false }
        updateVisibility()
        renderer.setSuspended(suspend)
    }

    private func updateVisibility() {
        let alpha: CGFloat = !recipe.isIdle && !isSuspended && isPictureCurrent ? 1 : 0
        if window.alphaValue != alpha { window.alphaValue = alpha }
    }

    /// False while the window is completely covered, for example by the lock screen. A window that is only transparent
    /// counts as seen.
    var canBeSeen: Bool { window.occlusionState.contains(.visible) }

    var cadence: CadenceSample { renderer.cadence }

    func close() {
        window.alphaValue = 0
        renderer.shutDown()
        window.close()
    }

    private static func pixels(of screen: NSScreen, facts: DisplayFacts) -> CGSize {
        CGSize(width: screen.frame.width * facts.pixelsPerPoint, height: screen.frame.height * facts.pixelsPerPoint)
    }
}
