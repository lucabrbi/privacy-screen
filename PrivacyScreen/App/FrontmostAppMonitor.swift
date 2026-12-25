import AppKit

/// Keeps `ShieldModel` up to date about which app is in front and which apps are running.
///
/// It learns the names and bundle IDs of apps from macOS, and nothing about what they show or what happens in them.
/// That needs no permission.
@MainActor
final class FrontmostAppMonitor {

    private let model: ShieldModel
    private let onChange: @MainActor () -> Void
    private let workspace = NSWorkspace.shared

    /// Fills in the model at once. `onChange` is called after each later change of the frontmost app.
    init(model: ShieldModel, onChange: @escaping @MainActor () -> Void) {
        self.model = model
        self.onChange = onChange
        model.frontmostApp = currentFrontmostApp()
        model.runningApps = currentRunningApps()
        observe()
    }

    /// The observers are never removed, because the monitor lives as long as the app.
    private func observe() {
        let events = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification
        ]
        for event in events {
            // NSWorkspace posts to its own notification center, never to the default one.
            workspace.notificationCenter.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
    }

    private func update() {
        let runningApps = currentRunningApps()
        if model.runningApps != runningApps { model.runningApps = runningApps }

        let frontmostApp = currentFrontmostApp()
        guard model.frontmostApp != frontmostApp else { return }
        model.frontmostApp = frontmostApp
        onChange()
    }

    /// Nil if macOS does not say, or if the app has no bundle ID to recognize it by.
    private func currentFrontmostApp() -> AppIdentity? {
        let frontmost = workspace.frontmostApplication
        // While the user works in this app's own panel, the app they came from still owns the menu bar. It has to keep
        // counting as the frontmost one, or an effect would vanish while its sliders are being adjusted.
        return (frontmost == .current ? workspace.menuBarOwningApplication : frontmost).flatMap(identity)
    }

    /// Only apps with a Dock icon, because those are the ones people know by name.
    private func currentRunningApps() -> [AppIdentity] {
        var seen: Set<String> = []
        return workspace.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
            .compactMap(identity)
            // The same app can be running twice.
            .filter { seen.insert($0.bundleID).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func identity(of app: NSRunningApplication) -> AppIdentity? {
        guard let bundleID = app.bundleIdentifier else { return nil }
        return AppIdentity(bundleID: bundleID, name: app.localizedName ?? bundleID)
    }
}
