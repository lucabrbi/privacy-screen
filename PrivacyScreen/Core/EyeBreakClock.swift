import Foundation

/// Says when to suggest a break from flicker, which can tire the eyes even while it looks steady.
struct EyeBreakClock: Equatable, Sendable {
    /// When the current stretch of use, or the last reminder, was. `nil` while flicker is not showing.
    private var countingFrom: TimeInterval?
    private var lastTick: TimeInterval = 0

    /// Call about once a second, with `false` whenever flicker is not showing or the display is asleep.
    ///
    /// Returns true once for every 20 minutes of continuous use.
    mutating func tick(flickerIsShowing: Bool, now: TimeInterval) -> Bool {
        defer { lastTick = now }
        guard flickerIsShowing else {
            countingFrom = nil
            return false
        }
        guard let start = countingFrom, (0...Tuning.eyeBreakLongestGap).contains(now - lastTick) else {
            countingFrom = now
            return false
        }
        guard now - start >= Tuning.eyeBreakInterval else { return false }
        countingFrom = now
        return true
    }
}
