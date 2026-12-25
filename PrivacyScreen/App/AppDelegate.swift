import AppKit
import Carbon.HIToolbox

/// Makes the parts of the app and connects them. They live until the app quits.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var coordinator: OverlayCoordinator?
    private var frontmostAppMonitor: FrontmostAppMonitor?
    private var statusItem: StatusItemController?
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = ShieldModel()
        let coordinator = OverlayCoordinator(model: model, notices: NoticePresenter())
        let refresh = { @MainActor in coordinator.refresh() }
        self.coordinator = coordinator

        frontmostAppMonitor = FrontmostAppMonitor(model: model, onChange: refresh)
        let statusItem = StatusItemController(model: model)
        self.statusItem = statusItem
        // Control-Option-Command-P
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_P), modifiers: UInt32(controlKey | optionKey | cmdKey)) { [weak statusItem] in
            model.toggleEverything()
            // The question is in the panel, where nobody would find it if the panel stayed closed.
            if model.isAskingAboutFlicker { statusItem?.showPanelInWindow() }
        }

        model.onSettingsChange = refresh
        // Without the shortcut everything else still works, and the panel does not mention it.
        model.shortcutIsAvailable = hotKey != nil
        coordinator.start()

        NSApp.mainMenu = makeMenu()
    }

    /// Nobody ever sees this menu, because an app without a Dock icon does not get to show one. It is here for
    /// Command-W, which closes the panel from the keyboard.
    private func makeMenu() -> NSMenu {
        let window = NSMenuItem()
        window.submenu = NSMenu()
        window.submenu?.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        let menu = NSMenu()
        menu.addItem(window)
        return menu
    }

    /// Opening the app while it is already running shows the panel in a window. The menu-bar icon can be hidden, and
    /// without it there would be no other way in.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        statusItem?.showPanelInWindow()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stop()
    }
}
