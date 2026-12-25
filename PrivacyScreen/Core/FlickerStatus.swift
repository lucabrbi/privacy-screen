import Foundation

/// Whether flicker may run on a display, and if not, why not.
enum FlickerStatus: Equatable, Sendable {
    case available
    /// Slower than 120 Hz, so the alternation itself would be visible. Never allowed.
    case refreshTooLow(hz: Int)
    /// Low Power Mode keeps the display below its full rate.
    case limitedByLowPowerMode(hz: Int)
    /// Refreshes are being missed for some other reason, such as a busy Mac. `hz` is the rate that was really
    /// reached, or 0 if drawing stopped altogether.
    case pausedUnsteady(hz: Int)

    var canRun: Bool { self == .available }

    /// Why flicker is not running on a display and what the user can do about it. `nil` when it can run.
    var explanation: String? {
        switch self {
        case .available:
            return nil
        case .refreshTooLow(let hz):
            let reason = hz > 0 ? "It refreshes at \(hz) Hz" : "macOS does not say how fast it refreshes"
            return "Flicker is off on this display. \(reason), and flicker needs 120 Hz or more: any slower and you would see "
                + "it flash. If the display can go faster, choose a higher rate in System Settings > Displays."
        case .limitedByLowPowerMode(let hz):
            let rate = hz > 0 ? "at \(hz) Hz" : "below its full rate"
            return "Flicker is off on this display because Low Power Mode holds it \(rate). You can turn that mode off in "
                + "System Settings > Battery."
        case .pausedUnsteady(let hz):
            let reason = hz > 0
                ? "it missed too many refreshes (about \(hz) a second got through)"
                : "it stopped refreshing"
            return "Flicker is paused on this display because \(reason). It comes back by itself as soon as the Mac is less busy."
        }
    }

    /// The display's own refresh rate comes first: no reading from the cadence guard can make a 60 Hz panel usable.
    static func evaluate(
        display: DisplayFacts,
        cadence: CadenceGuard.State,
        isLowPowerModeOn: Bool
    ) -> FlickerStatus {
        guard display.refreshHz >= Tuning.minimumFlickerHz else {
            return .refreshTooLow(hz: wholeHz(display.refreshHz))
        }
        // A MacBook Pro still reports 120 Hz while Low Power Mode holds it at 60 Hz. The guard would find out, but only
        // after seconds of alternating at 30 Hz, which can trigger seizures. So flicker does not even start.
        if isLowPowerModeOn, display.isBuiltIn {
            return .limitedByLowPowerMode(hz: Tuning.lowPowerModeHz)
        }
        switch cadence {
        case .running:
            return .available
        case .paused(let hz):
            return isLowPowerModeOn ? .limitedByLowPowerMode(hz: hz) : .pausedUnsteady(hz: hz)
        }
    }

    /// Rounds a rate for display. A rate that is not a usable number becomes 0 instead of a crash.
    static func wholeHz(_ rate: Double) -> Int {
        Int(exactly: rate.rounded()) ?? 0
    }
}
