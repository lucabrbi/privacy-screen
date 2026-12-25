import Foundation

/// The renderer's running totals since it last started to flicker.
struct CadenceSample: Equatable, Sendable {
    /// Frames that really reached the glass.
    var framesDrawn = 0
    /// Refreshes that had to show the previous frame again.
    var refreshesMissed = 0
    /// Those of `framesDrawn` that came while noise was left out, because frames were too slow for it.
    var framesWithoutNoise = 0
    /// When the latest frame reached the glass, on the same clock as `CACurrentMediaTime()`.
    var lastFrameAt: TimeInterval = 0
}

/// Follows the frames of one display while flicker shows. It counts them for `CadenceGuard`, and says when noise has to be
/// left out.
///
/// The guard needs seconds to be sure of a problem. If a display drops to 60 Hz, the alternation drops to 30 Hz, which can
/// trigger seizures, so `leavesOutNoise` answers within a few frames. The frames themselves go on, which shows when the
/// display has recovered.
struct FrameTally: Equatable, Sendable {

    private(set) var sample = CadenceSample()
    private(set) var leavesOutNoise = false

    private let refreshHz: Double
    private var lateFramesInARow = 0

    /// How far the frames are behind, in refreshes, beyond what has been counted as missed. Looking at whole refreshes only
    /// would miss a display that says 120 Hz and runs at 90 Hz: each of its frames is just a third of a refresh late.
    private var lateness = 0.0

    /// What happened since noise was left out, or since the last time the answer was "not yet".
    private var trialRefreshes = 0.0
    private var trialMissed = 0

    /// The share of refreshes missed over about the last second. Newer frames count for more.
    private var recentMissedShare = 0.0

    init(refreshHz: Double, startedAt: TimeInterval) {
        self.refreshHz = refreshHz
        // Nothing has been shown yet, but that must not look as if frames had stopped coming long ago.
        sample.lastFrameAt = startedAt
    }

    /// For flicker that starts again. The totals begin at zero, but trouble a moment ago still counts. Otherwise app lists
    /// that keep switching flicker off and on would give a slow display a fresh start every time.
    func restarted(refreshHz newRefreshHz: Double, at time: TimeInterval) -> FrameTally {
        var next = FrameTally(refreshHz: newRefreshHz, startedAt: time)
        guard newRefreshHz == refreshHz, time - sample.lastFrameAt < Tuning.slownessMemory else { return next }
        next.leavesOutNoise = leavesOutNoise
        next.recentMissedShare = recentMissedShare
        return next
    }

    mutating func frameReachedGlass(at time: TimeInterval) {
        // Before the first frame there was no flicker that could have missed a refresh.
        if sample.framesDrawn > 0 {
            let refreshes = (time - sample.lastFrameAt) * refreshHz
            let missed = countMissed(refreshesSinceLast: refreshes)
            decideAboutNoise(refreshesSinceLast: refreshes, missed: missed)
        }
        sample.framesDrawn += 1
        if leavesOutNoise { sample.framesWithoutNoise += 1 }
        sample.lastFrameAt = max(sample.lastFrameAt, time)
    }

    private mutating func countMissed(refreshesSinceLast refreshes: Double) -> Int {
        // An early frame makes up for the one before it, but no credit builds up that could hide a miss later on.
        lateness = max(-0.5, lateness + refreshes - 1)
        let missed = max(0, Int(lateness.rounded()))
        lateness -= Double(missed)
        sample.refreshesMissed += missed
        return missed
    }

    private mutating func decideAboutNoise(refreshesSinceLast refreshes: Double, missed: Int) {
        // Two frames can be reported at once or out of order.
        guard refreshes > 0 else { return }
        let weight = exp(-refreshes / (Tuning.noiseRecoveryTime * refreshHz))
        recentMissedShare = recentMissedShare * weight + Double(missed) / refreshes * (1 - weight)
        let hasBeenSlow = recentMissedShare > Tuning.noiseMissedShare

        lateFramesInARow = refreshes > Tuning.lateFrameRefreshes ? lateFramesInARow + 1 : 0
        if lateFramesInARow >= Tuning.lateFramesBeforeNoiseStops || (hasBeenSlow && !leavesOutNoise) {
            leavesOutNoise = true
            startTrial()
        } else if leavesOutNoise {
            trialRefreshes += refreshes
            trialMissed += missed
            guard trialRefreshes >= Tuning.noiseRecoveryTime * refreshHz else { return }
            // Asking for no miss at all could keep the noise away for minutes on a Mac that is merely busy.
            let isSteady = Double(trialMissed) <= trialRefreshes * Tuning.noiseRecoveryMissedShare
            if isSteady && !hasBeenSlow { leavesOutNoise = false }
            startTrial()
        }
    }

    private mutating func startTrial() {
        trialRefreshes = 0
        trialMissed = 0
    }
}

/// Pauses flicker on a display that keeps missing refreshes.
///
/// A missed refresh holds one noise frame on screen for longer. A few go unnoticed, but many of them turn the
/// alternation into slow, visible flicker, which is tiring and no longer hides anything well. It also pauses flicker when
/// noise has to be left out for longer, because the panel would otherwise claim an effect that is not there.
///
/// How to use it: call `start` whenever flicker begins to show on the display. Call `check` about once a second while
/// flicker should be showing, and also while it is paused, or it can never resume.
///
/// Do not check while flicker is switched off, while the display is asleep, or while nobody can see the overlay, for
/// example behind the lock screen. macOS lets little or nothing be drawn then, and the guard would take that for a
/// fault. Call `start` again when that is over.
struct CadenceGuard: Equatable, Sendable {

    /// `hz` is the rate at which frames really arrived, and 0 if they stopped arriving.
    enum State: Equatable, Sendable {
        case running
        /// Resumes by itself after a wait, however often this has happened. A Mac that is busy now may be quiet in a minute.
        case paused(hz: Int)
    }

    private struct Baseline: Equatable {
        var sample: CadenceSample
        var takenAt: TimeInterval
    }

    private(set) var state = State.running
    private let refreshHz: Double
    private var startedAt: TimeInterval?
    /// The sample that the next one is compared with.
    private var baseline: Baseline?
    private var badChecksInARow = 0
    private var recentPauses: [TimeInterval] = []

    init(refreshHz: Double) {
        self.refreshHz = refreshHz
    }

    /// Flicker has just started on this display. Everything counted so far is forgotten, except earlier pauses.
    /// Does nothing while paused, because flicker is not allowed to start then.
    mutating func start(now: TimeInterval) {
        guard state == .running else { return }
        startedAt = now
        baseline = nil
        badChecksInARow = 0
    }

    @discardableResult
    mutating func check(_ sample: CadenceSample, now: TimeInterval) -> State {
        switch state {
        case .running:
            judge(sample, now: now)
        case .paused:
            resumeIfRested(now: now)
        }
        return state
    }

    /// Starts over with a clean record. For when the user toggles the mode, the display changes, or Low Power Mode
    /// goes off, since a display that was paused may well keep up now.
    mutating func reset() {
        self = CadenceGuard(refreshHz: refreshHz)
    }

    private mutating func judge(_ sample: CadenceSample, now: TimeInterval) {
        guard let startedAt else {
            // A forgotten `start` may delay the guard, but must not disable it.
            start(now: now)
            return
        }
        guard now - startedAt >= Tuning.cadenceGracePeriod else { return }
        guard now - sample.lastFrameAt < Tuning.cadenceStall else {
            pause(hz: 0, now: now)
            return
        }
        guard let baseline else {
            // The first check after the grace period is only a starting point, so nothing from before it counts.
            self.baseline = Baseline(sample: sample, takenAt: now)
            return
        }
        let drawn = sample.framesDrawn - baseline.sample.framesDrawn
        let missed = sample.refreshesMissed - baseline.sample.refreshesMissed
        let withoutNoise = sample.framesWithoutNoise - baseline.sample.framesWithoutNoise
        guard drawn >= 0, missed >= 0 else {
            // The totals went down, so the renderer has started again.
            start(now: now)
            return
        }
        guard now - baseline.takenAt >= Tuning.cadenceShortestCheck, drawn + missed > 0 else { return }
        self.baseline = Baseline(sample: sample, takenAt: now)
        judge(drawn: drawn, missed: missed, withoutNoise: withoutNoise, now: now)
    }

    private mutating func judge(drawn: Int, missed: Int, withoutNoise: Int, now: TimeInterval) {
        let refreshes = Double(drawn + missed)
        let missedShare = Double(missed) / refreshes
        let isUnsteady = missedShare > Tuning.cadenceMissedShare
        // Without noise but steady again means that the noise is about to come back. A pause would only hold it up.
        let lacksNoise = missedShare > Tuning.noiseRecoveryMissedShare
            && Double(withoutNoise) > Double(drawn) * Tuning.cadenceNoiselessShare
        guard isUnsteady || lacksNoise else {
            badChecksInARow = 0
            return
        }
        badChecksInARow += 1
        if badChecksInARow >= Tuning.cadenceBadChecks {
            pause(hz: FlickerStatus.wholeHz(refreshHz * Double(drawn) / refreshes), now: now)
        }
    }

    private mutating func pause(hz: Int, now: TimeInterval) {
        recentPauses.removeAll { now - $0 > Tuning.cadencePauseWindow }
        recentPauses.append(now)
        state = .paused(hz: hz)
    }

    private mutating func resumeIfRested(now: TimeInterval) {
        guard let pausedAt = recentPauses.last, now - pausedAt >= retryDelay else { return }
        state = .running
        start(now: now)
    }

    /// Doubles with every recent pause, so that a display that is stuck is not bothered all the time.
    private var retryDelay: TimeInterval {
        // Two minutes hold only a handful of pauses, and the limit keeps the power small in any case.
        let doublings = Double(min(recentPauses.count - 1, 10))
        return min(Tuning.cadenceLongestRetryDelay, Tuning.cadenceRetryDelay * pow(2, doublings))
    }
}
