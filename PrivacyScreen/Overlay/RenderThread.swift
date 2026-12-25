import Foundation

/// A background thread on which one display is drawn.
///
/// Flicker has to deliver a frame for every refresh. On the main thread, an open menu or a slow layout would hold frames
/// up, and the alternation would turn into visible flashing. Every display has a thread of its own, because Metal can
/// wait up to a second for a display that is in trouble, and the others must not wait with it.
///
/// Work runs in the order it was sent and one piece at a time, so whatever is used only on this thread needs no lock.
final class RenderThread {

    /// Deliberately private. Only very few run loop functions may be called from another thread, and those are used here.
    private let runLoop: CFRunLoop
    private let lock = NSLock()
    private var isStopped = false

    init() {
        let start = Start()
        let thread = Thread {
            // A run loop with nothing to wait for ends at once, and the thread with it. This port never gets a message.
            RunLoop.current.add(Port(), forMode: .common)
            start.runLoop = CFRunLoopGetCurrent()
            start.isReady.signal()
            CFRunLoopRun()
        }
        thread.name = "Overlay drawing"
        thread.qualityOfService = .userInteractive
        thread.start()
        start.isReady.wait()
        runLoop = start.runLoop
    }

    /// Runs `work` on the thread soon, and returns without waiting for it. Does nothing after `stop`.
    func perform(_ work: @escaping () -> Void) {
        send(work, isLast: false)
    }

    /// Runs what was sent before, then `work`, and then ends the thread.
    func stop(after work: @escaping () -> Void) {
        send(work, isLast: true)
    }

    private func send(_ work: @escaping () -> Void, isLast: Bool) {
        lock.withLock {
            // Work that is never done would stay in the run loop, and keep alive whatever it refers to.
            guard !isStopped else { return }
            isStopped = isLast
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
                // Frames that have been drawn have to be let go of at once, because there are only three to go around.
                autoreleasepool(invoking: work)
                if isLast { CFRunLoopStop(CFRunLoopGetCurrent()) }
            }
        }
        // Without this, the block waits until something else happens to wake the thread.
        CFRunLoopWakeUp(runLoop)
    }

    /// Hands the new thread's run loop over to the thread that is waiting for it.
    private final class Start: @unchecked Sendable {
        let isReady = DispatchSemaphore(value: 0)
        /// Written before the signal and read after the wait.
        var runLoop: CFRunLoop!
    }
}
