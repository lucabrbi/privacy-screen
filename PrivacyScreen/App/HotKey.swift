import AppKit
import Carbon.HIToolbox

/// One system-wide keyboard shortcut.
///
/// This uses Carbon's `RegisterEventHotKey`. It is old, but the only way that needs no permission: the app tells macOS
/// which keys it wants and hears about those and nothing else. Event taps and global monitors would let it see
/// everything the user types.
///
/// The app has only this one shortcut, so nothing here checks which one was pressed.
@MainActor
final class HotKey {

    private let action: @MainActor () -> Void
    private let trackingObserver: CFRunLoopObserver?
    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?

    /// `keyCode` and `modifiers` are Carbon's, such as `kVK_ANSI_P` and `controlKey`.
    ///
    /// Returns nil if macOS refuses the shortcut. Success does not mean that no other app uses the same keys: macOS
    /// then tells both.
    init?(keyCode: UInt32, modifiers: UInt32, action: @escaping @MainActor () -> Void) {
        self.action = action
        trackingObserver = Self.makeTrackingObserver()

        // Safe although nothing here keeps this object alive, because `deinit` removes the handler.
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let hotKey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            // Carbon calls this on the main thread.
            MainActor.assumeIsolated { hotKey.action() }
            return noErr
        }, 1, [hotKeyPressed], context, &handler)
        guard installed == noErr else { return nil }

        // macOS wants a signature and a number to tell shortcuts apart. This one reads "PScr".
        let id = EventHotKeyID(signature: 0x5053_6372, id: 1)
        let registered = RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKey)
        guard registered == noErr else { return nil }

        let tracking = CFRunLoopMode(RunLoop.Mode.eventTracking.rawValue as CFString)
        CFRunLoopAddObserver(CFRunLoopGetMain(), trackingObserver, tracking)
    }

    /// Also runs when `init` gives up halfway.
    deinit {
        CFRunLoopObserverInvalidate(trackingObserver)
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }

    /// Delivers the shortcut while one of this app's own menus is open or a slider is being dragged.
    ///
    /// AppKit runs a loop of its own then and leaves the shortcut in the queue until that is over. That is too late for
    /// a shortcut that has to stop flashing light, and a user who presses it again would turn everything back on. So
    /// this takes the shortcut, and nothing else, out of the queue whenever that loop has nothing to do.
    private static func makeTrackingObserver() -> CFRunLoopObserver? {
        CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 0) { _, _ in
            var event: EventRef?
            while ReceiveNextEvent(1, [hotKeyPressed], 0, true, &event) == noErr, let pressed = event {
                SendEventToEventTarget(pressed, GetApplicationEventTarget())
                ReleaseEvent(pressed)
            }
        }
    }
}

private let hotKeyPressed = EventTypeSpec(
    eventClass: OSType(kEventClassKeyboard),
    eventKind: UInt32(kEventHotKeyPressed)
)
