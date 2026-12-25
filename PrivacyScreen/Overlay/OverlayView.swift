import AppKit
import QuartzCore

/// The content of an overlay window: one Metal layer and nothing else. `OverlayRenderer` draws into it.
@MainActor
final class OverlayView: NSView {

    let metalLayer = CAMetalLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        // Metal layers are opaque by default, which would paint the whole display black.
        metalLayer.isOpaque = false
        // Flicker is drawn with one pixel per noise cell and then enlarged. Smoothing would blur the cells into each other.
        metalLayer.magnificationFilter = .nearest
        // AppKit has nothing to draw here.
        layerContentsRedrawPolicy = .never
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Overlay windows are never loaded from a file")
    }

    override func makeBackingLayer() -> CALayer {
        metalLayer
    }
}
