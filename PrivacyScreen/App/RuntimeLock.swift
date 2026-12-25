/// Takes the network, and writing to the disk, away from this app before it does anything else.
///
/// The app promises that nothing is sent anywhere and nothing is saved. Its own code keeps to that, but system
/// frameworks run in the same process and save things unasked: AppKit, for example, remembers where a menu-bar icon
/// was. So macOS is told to refuse, for the whole process and for as long as it runs. `SandboxLock.c` has the rules.
///
/// App Sandbox, the usual way to confine an app, is deliberately switched off. It would make macOS create a folder on
/// disk for this app and allow writing in it, and an app that is already in App Sandbox cannot set stricter rules.
///
/// The lock covers this app, not macOS. The system keeps records about every app it runs, such as usage history, crash
/// reports and its own log. No app can prevent that.
struct RuntimeLock {

    struct Report {
        var blocksNetwork: Bool
        var blocksDisk: Bool
        /// What went wrong, written for the user. Nil when the lock works.
        var problem: String?

        var isEngaged: Bool { blocksNetwork && blocksDisk }
    }

    /// Locks the app and then tries to break the lock, because only a refused attempt proves that it works.
    ///
    /// Call this once, before AppKit starts. The app must not run unless the report says that the lock is engaged.
    static func engage() -> Report {
        if let reason = SandboxLockApply() {
            return Report(
                blocksNetwork: false,
                blocksDisk: false,
                problem: "macOS did not accept the rules that keep this app away from the network and the disk. "
                    + "The reason it gave: \(String(cString: reason))"
            )
        }
        let blocksNetwork = SandboxLockRefusesConnections()
        let blocksDisk = SandboxLockRefusesFiles()
        let stillPossible = (blocksNetwork ? [] : ["use the network"]) + (blocksDisk ? [] : ["save files"])
        return Report(
            blocksNetwork: blocksNetwork,
            blocksDisk: blocksDisk,
            problem: stillPossible.isEmpty ? nil : "macOS accepted the rules that keep this app away from the network "
                + "and the disk, but a test showed that it can still \(stillPossible.joined(separator: " and "))."
        )
    }
}
