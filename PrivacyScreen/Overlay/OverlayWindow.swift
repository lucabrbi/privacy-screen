import AppKit

/// A transparent window above everything else that lets every click through and never takes the keyboard.
///
/// There is one per display, because a window shows on one display only while "Displays have separate Spaces" is on, which
/// is how macOS comes. Notices use the same kind of window.
final class OverlayWindow: NSWindow {

    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = .screenSaver
        // Present on every Space, over other apps' full-screen windows, and in place during Mission Control.
        collectionBehavior = [
            .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle
        ]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        // Screenshots and recordings of the whole screen are meant to include the noise.
        sharingType = .readOnly
        // Hiding this app, or switching to another one, must not take the overlay away.
        canHide = false
        hidesOnDeactivate = false
        animationBehavior = .none
        // Swift owns the window. AppKit releasing it as well would crash.
        isReleasedWhenClosed = false
        // Nothing about this app is saved, window positions included.
        isRestorable = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
