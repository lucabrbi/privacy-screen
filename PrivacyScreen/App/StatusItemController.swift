import AppKit
import Observation
import SwiftUI

/// The menu-bar icon, the panel that opens below it, and the same panel in a window of its own.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate, NSWindowDelegate {

    private let model: ShieldModel
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    /// Made when it is first needed, which on most Macs is never.
    private var panelWindow: NSWindow?

    init(model: ShieldModel) {
        self.model = model
        super.init()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = makePanel()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        followModel()
    }

    // MARK: The icon

    /// Shows the model's state now and again after every change to it.
    private func followModel() {
        withObservationTracking {
            show(IconState(model))
        } onChange: { [weak self] in
            // This comes only once, and just before the change. So look again when the change has been made.
            Task { @MainActor in self?.followModel() }
        }
    }

    private func show(_ state: IconState) {
        // Symbols are template images, so macOS draws them in whatever color suits the menu bar.
        statusItem.button?.image = NSImage(systemSymbolName: state.symbol, accessibilityDescription: state.label)
        statusItem.button?.setAccessibilityLabel(state.label)
        statusItem.button?.toolTip = state.label
    }

    // MARK: The popover

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button, let panel = popover.contentViewController?.view else { return }
        popover.contentSize = laidOutSize(of: panel)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        takeKeyboard()
        panel.window?.makeKey()
    }

    func popoverWillClose(_ notification: Notification) {
        // The window takes over from the popover when the app is opened again.
        if panelWindow?.isVisible != true { giveKeyboardBack() }
    }

    // MARK: The window

    /// For when the icon is hidden, by a notch, a full menu bar or the user, and there is nothing to click on.
    func showPanelInWindow() {
        let window = panelWindow ?? makePanelWindow()
        panelWindow = window
        if !window.isVisible, let panel = window.contentView {
            window.setContentSize(laidOutSize(of: panel))
            window.center()
        }
        takeKeyboard()
        window.makeKeyAndOrderFront(nil)
        popover.close()
    }

    private func makePanelWindow() -> NSWindow {
        let window = NSWindow(contentViewController: makePanel())
        window.title = "Privacy Screen"
        window.styleMask = [.titled, .closable]
        window.delegate = self
        window.isReleasedWhenClosed = false
        // Where a window was is saved on disk otherwise, and this app saves nothing.
        window.isRestorable = false
        // Come to the Space the user is in, even a full-screen one, instead of taking them to another.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        return window
    }

    func windowWillClose(_ notification: Notification) {
        giveKeyboardBack()
    }

    // MARK: The panel, wherever it is

    private func makePanel() -> NSViewController {
        let panel = NSHostingController(rootView: ControlPanelView(model: model) { NSApp.terminate(nil) })
        // Lets the popover and the window grow and shrink with the panel, for example when advanced settings unfold.
        panel.sizingOptions = .preferredContentSize
        return panel
    }

    /// SwiftUI views have no size before their first layout. A popover or window that is placed before that ends up far
    /// from the icon, or partly below the screen.
    private func laidOutSize(of panel: NSView) -> NSSize {
        panel.layoutSubtreeIfNeeded()
        return panel.fittingSize
    }

    /// Without this, typing would still go to the app in front, and a click in that app would not close the popover.
    ///
    /// macOS may refuse the newer `activate()` when it did not see a click on this app. This older form is not refused.
    private func takeKeyboard() {
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Without this, the app would stay active with nothing to show for it, and whatever the user types would be lost.
    private func giveKeyboardBack() {
        // If it is not active any more, the user has already gone on to another app.
        guard NSApp.isActive else { return }
        // This app has no menus of its own, so the menu bar still belongs to the app the user came from.
        NSWorkspace.shared.menuBarOwningApplication?.activate(from: .current)
    }
}

/// What the icon says. The shapes differ, because the menu bar has only one color.
private enum IconState {
    case idle, showing, needsAttention

    @MainActor
    init(_ model: ShieldModel) {
        if model.needsAttention {
            self = .needsAttention
        } else {
            self = model.isShowingAnything ? .showing : .idle
        }
    }

    var symbol: String {
        switch self {
        case .idle: return "display"
        case .showing: return "checkerboard.rectangle"
        case .needsAttention: return "display.trianglebadge.exclamationmark"
        }
    }

    var label: String {
        switch self {
        case .idle: return "Privacy Screen, nothing showing"
        case .showing: return "Privacy Screen, showing"
        case .needsAttention: return "Privacy Screen, needs attention"
        }
    }
}
