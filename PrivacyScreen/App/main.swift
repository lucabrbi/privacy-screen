import AppKit

// The first thing that happens, before AppKit starts: from here on macOS lets this process neither use the network nor
// write to the disk.
let lock = RuntimeLock.engage()

// Code at the top level of this file runs on the main thread, but Swift 5 does not take that for granted.
MainActor.assumeIsolated {
    let app = NSApplication.shared

    // Without the lock, the promise that nothing is sent or saved would rest on good behavior alone. So the app does
    // not run then.
    guard lock.isEngaged else {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Privacy Screen cannot run safely"
        let problem = lock.problem ?? "The network and the disk are not blocked."
        alert.informativeText = "\(problem)\n\nThe app will quit now."
        alert.addButton(withTitle: "Quit")
        // An app without a Dock icon does not come to the front by itself.
        app.activate(ignoringOtherApps: true)
        alert.runModal()
        exit(EXIT_FAILURE)
    }

    let delegate = AppDelegate()
    app.delegate = delegate
    // `NSApplication` does not keep its delegate alive, so this has to, for as long as the app runs.
    withExtendedLifetime(delegate) { app.run() }
}
