import XCTest

final class CadenceGuardTests: XCTestCase {

    // MARK: Normal running

    func testSteadyFlickerIsLeftAlone() {
        var display = FlickeringDisplay()
        for _ in 1...600 {
            XCTAssertEqual(display.poll(drawn: 120), .running)
        }
    }

    /// More than a MacBook Pro was measured to miss in quiet seconds.
    func testSixPercentMissedNeverPauses() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...600 {
            XCTAssertEqual(display.poll(drawn: 113, missed: 7), .running)
        }
    }

    func testExactlyFifteenPercentMissedIsStillFine() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...20 {
            XCTAssertEqual(display.poll(drawn: 85, missed: 15), .running)
        }
    }

    // MARK: Missed refreshes

    func testMoreThanFifteenPercentMissedForFiveChecksPauses() {
        XCTAssertEqual(Tuning.cadenceBadChecks, 5)
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.missTooMuch(drawn: 849, missed: 151)
        XCTAssertEqual(display.watchdog.state, .paused(hz: 102))
    }

    func testOneBadCheckBetweenGoodOnesIsForgiven() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...10 {
            XCTAssertEqual(display.poll(drawn: 60, missed: 60), .running)
            XCTAssertEqual(display.poll(drawn: 120), .running)
        }
    }

    func testPauseReportsTheRateThatWasReallyReached() {
        var halved = FlickeringDisplay.pastTheGracePeriod(refreshHz: 120)
        halved.missTooMuch()
        XCTAssertEqual(halved.watchdog.state, .paused(hz: 60))

        var busy = FlickeringDisplay.pastTheGracePeriod(refreshHz: 144)
        busy.missTooMuch(drawn: 108, missed: 36)
        XCTAssertEqual(busy.watchdog.state, .paused(hz: 108))
    }

    // MARK: Frames without noise

    func testNoiseThatIsMissingForASecondIsForgiven() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...10 {
            // The same second without noise, as two checks can happen to divide it.
            XCTAssertEqual(display.poll(drawn: 120, withoutNoise: 60), .running)
            XCTAssertEqual(display.poll(drawn: 120, withoutNoise: 60), .running)
            XCTAssertEqual(display.poll(drawn: 120, withoutNoise: 120), .running)
            XCTAssertEqual(display.poll(drawn: 120), .running)
        }
    }

    /// Seen on a real Mac: flicker was paused with the words "about 120 a second got through".
    func testASteadyDisplayIsNotPausedWhileItsNoiseIsOnItsWayBack() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...5 {
            for drawn in [120, 117, 114, 106] {
                XCTAssertEqual(display.poll(drawn: drawn, missed: 120 - drawn, withoutNoise: drawn), .running)
            }
        }
    }

    func testNoiseThatStaysAwayPausesWhileRefreshesAreStillMissed() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1..<Tuning.cadenceBadChecks {
            XCTAssertEqual(display.poll(drawn: 104, missed: 16, withoutNoise: 104), .running)
        }
        XCTAssertEqual(display.poll(drawn: 104, missed: 16, withoutNoise: 53), .paused(hz: 104))
    }

    // MARK: Stalls

    func testHalfASecondWithoutAFramePausesAtOnce() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        XCTAssertEqual(display.poll(after: 0.4375, drawn: 0), .running)
        XCTAssertEqual(display.poll(after: 0.0625, drawn: 0), .paused(hz: 0))
    }

    func testRendererThatNeverDrawsCountsAsStalled() {
        var display = FlickeringDisplay()
        XCTAssertEqual(display.poll(after: 1, drawn: 0), .running, "Still within the grace period")
        XCTAssertEqual(display.poll(after: 1, drawn: 0), .paused(hz: 0))
    }

    // MARK: Grace period after a start

    func testTheFirstOneAndAHalfSecondsAreIgnored() {
        var display = FlickeringDisplay()
        XCTAssertEqual(display.poll(after: 0.5, drawn: 0), .running)
        XCTAssertEqual(display.poll(after: 0.5, drawn: 10, missed: 50), .running)
        XCTAssertEqual(display.poll(after: 0.4375, drawn: 10, missed: 50), .running)
        // This check is the first one that counts. Part of what it covers was still within the grace period.
        XCTAssertEqual(display.poll(after: 1, drawn: 60, missed: 60), .running)
        display.missTooMuch()
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
    }

    func testTheGracePeriodEndsAfterExactlyOneAndAHalfSeconds() {
        var early = FlickeringDisplay()
        XCTAssertEqual(early.poll(after: 1.4375, drawn: 0), .running)

        var onTime = FlickeringDisplay()
        XCTAssertEqual(onTime.poll(after: 1.5, drawn: 0), .paused(hz: 0))
    }

    // MARK: Retrying

    func testRetriesThreeSecondsAfterAPause() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.missTooMuch()
        XCTAssertEqual(display.poll(after: 2.9375, drawn: 0), .paused(hz: 60))
        XCTAssertEqual(display.poll(after: 0.0625, drawn: 0), .running)
    }

    func testEveryFurtherPauseWaitsTwiceAsLongUpToALimitAndNeverGivesUp() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for wait: TimeInterval in [3, 6, 12, 24, 24, 24, 24, 24, 24, 24] {
            display.missTooMuch()
            XCTAssertEqual(display.poll(after: wait - 0.0625, drawn: 0), .paused(hz: 60))
            XCTAssertEqual(display.poll(after: 0.0625, drawn: 0), .running)
            display.settle()
        }
    }

    func testAPauseLongAgoNoLongerMakesTheWaitLonger() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...20 {
            display.missTooMuch()
            XCTAssertEqual(display.poll(after: 3, drawn: 0), .running)
            display.settle()
            for _ in 1...121 { XCTAssertEqual(display.poll(drawn: 120), .running) }
        }
    }

    func testABusyMacThatGetsAHundredAndSixRefreshesThroughKeepsFlickering() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...60 { XCTAssertEqual(display.poll(drawn: 106, missed: 14), .running) }
    }

    /// Otherwise a retry would show noise on a display that is still too slow.
    func testTheLongestWaitIsRememberedAsSlow() {
        XCTAssertLessThan(Tuning.cadenceLongestRetryDelay, Tuning.slownessMemory)
    }

    func testARetryGetsItsOwnGracePeriodAndACleanCount() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.missTooMuch()
        display.poll(after: 3, drawn: 0)

        XCTAssertEqual(display.poll(drawn: 10, missed: 110), .running, "Within the new grace period")
        XCTAssertEqual(display.poll(drawn: 10, missed: 110), .running, "Only the starting point for the next check")
        display.missTooMuch()
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
    }

    func testStartingWhilePausedDoesNotSkipTheWait() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.missTooMuch()
        display.start()
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
        XCTAssertEqual(display.poll(after: 2, drawn: 0), .paused(hz: 60))
        XCTAssertEqual(display.poll(after: 1, drawn: 0), .running)
    }

    func testResetForgetsEarlierPauses() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...10 {
            display.missTooMuch()
            XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
            display.watchdog.reset()
            XCTAssertEqual(display.watchdog, CadenceGuard(refreshHz: 120))
            display.settle()
        }
    }

    // MARK: Renderer restarts

    func testTotalsThatStartAgainFromZeroAreNotComparedWithOldOnes() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.poll(drawn: 5000, missed: 100)
        for _ in 1...10 {
            display.restartRenderer()
            XCTAssertEqual(display.poll(drawn: 100, missed: 20), .running, "A restart gets a grace period of its own")
        }
    }

    func testFewerMissedRefreshesThanBeforeAlsoMeansARestart() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.poll(drawn: 10, missed: 5)
        display.restartRenderer()
        XCTAssertEqual(display.poll(drawn: 900, missed: 1), .running)
        XCTAssertEqual(display.poll(drawn: 60, missed: 60), .running, "Within the new grace period")
        XCTAssertEqual(display.poll(drawn: 60, missed: 60), .running, "Only the starting point for the next check")
    }

    func testTroubleAfterARendererRestartIsStillCaught() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.poll(drawn: 5000)
        display.restartRenderer()
        display.poll(drawn: 120)
        display.settle(callingStart: false)
        display.missTooMuch()
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
    }

    // MARK: Uneven polling

    func testALatePollCountsAsOneCheckHoweverMuchItCovers() {
        var steady = FlickeringDisplay.pastTheGracePeriod()
        XCTAssertEqual(steady.poll(after: 30, drawn: 3600), .running)

        var struggling = FlickeringDisplay.pastTheGracePeriod()
        XCTAssertEqual(struggling.poll(after: 30, drawn: 1800, missed: 1800), .running)
        struggling.missTooMuch(afterBadChecks: 1)
        XCTAssertEqual(struggling.watchdog.state, .paused(hz: 60))
    }

    func testASecondPollInTheSameInstantIsNotASecondCheck() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        XCTAssertEqual(display.poll(drawn: 60, missed: 60), .running)
        XCTAssertEqual(display.poll(after: 0, drawn: 0), .running, "Nothing new to judge")
        display.missTooMuch(afterBadChecks: 1)
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60), "And it does not break the row either")
    }

    /// A renderer may report when its last frame is due to appear, which can be a moment from now.
    func testACheckWithoutNewRefreshesNeitherCountsNorBreaksTheRow() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        XCTAssertEqual(display.poll(drawn: 60, missed: 60, lastFrameDueIn: 0.03125), .running)
        XCTAssertEqual(display.poll(after: 0.515625, drawn: 0), .running, "Too early to call it a stall")
        display.missTooMuch(afterBadChecks: 1)
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
    }

    /// Moving a slider can cause a poll on every frame. A short hiccup then spans several polls.
    func testPollsInQuickSuccessionAreJudgedTogether() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        display.poll(after: 0.015625, drawn: 0, missed: 2)
        XCTAssertEqual(display.poll(after: 0.015625, drawn: 1, missed: 1), .running)
        for _ in 1...200 {
            XCTAssertEqual(display.poll(after: 0.015625, drawn: 2), .running)
        }
    }

    func testQuickPollingDoesNotHideLastingTrouble() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        var polls = 0
        while display.watchdog.state == .running, polls < 1000 {
            display.poll(after: 0.015625, drawn: 1, missed: 1)
            polls += 1
        }
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
        XCTAssertEqual(polls, 32 * Tuning.cadenceBadChecks, "Checks of half a second each")
    }

    // MARK: Sleep

    func testAGapBeforeAStartIsNotCountedAsMissedRefreshes() {
        var display = FlickeringDisplay.pastTheGracePeriod()
        for _ in 1...5 {
            let eightHours: TimeInterval = 8 * 3600
            display.now += eightHours
            display.start()
            // The renderer sees the whole night as missed refreshes in its first frame.
            XCTAssertEqual(display.poll(drawn: 120, missed: 120 * Int(eightHours)), .running)
            for _ in 1...10 {
                XCTAssertEqual(display.poll(drawn: 120), .running)
            }
        }
    }

    func testAFirstPollLongAfterAStartOnlySetsTheStartingPoint() {
        var display = FlickeringDisplay()
        XCTAssertEqual(display.poll(after: 60, drawn: 3600, missed: 3600), .running)
        XCTAssertEqual(display.poll(drawn: 120), .running)
    }

    // MARK: Forgetting to call start

    func testADisplayThatWasNeverStartedIsStillWatched() {
        var display = FlickeringDisplay()
        display.watchdog.reset()
        XCTAssertEqual(display.poll(drawn: 60, missed: 60), .running, "Counts as the start")
        display.settle(callingStart: false)
        display.missTooMuch()
        XCTAssertEqual(display.watchdog.state, .paused(hz: 60))
    }
}

/// Plays a renderer and the timer that polls it. Times are multiples of 1/64 s, so they add up exactly.
private struct FlickeringDisplay {
    var watchdog: CadenceGuard
    var now: TimeInterval = 5000
    private var sample = CadenceSample()

    init(refreshHz: Double = 120) {
        watchdog = CadenceGuard(refreshHz: refreshHz)
        watchdog.start(now: now)
    }

    /// The next poll is the first one that gets judged.
    static func pastTheGracePeriod(refreshHz: Double = 120) -> FlickeringDisplay {
        var display = FlickeringDisplay(refreshHz: refreshHz)
        display.settle()
        return display
    }

    /// Lets time pass, adds what the renderer did in it, and checks.
    @discardableResult
    mutating func poll(
        after seconds: TimeInterval = 1,
        drawn: Int,
        missed: Int = 0,
        withoutNoise: Int = 0,
        lastFrameDueIn delay: TimeInterval = 0
    ) -> CadenceGuard.State {
        now += seconds
        sample.framesDrawn += drawn
        sample.refreshesMissed += missed
        sample.framesWithoutNoise += withoutNoise
        if drawn > 0 { sample.lastFrameAt = now + delay }
        return watchdog.check(sample, now: now)
    }

    mutating func start() {
        watchdog.start(now: now)
    }

    /// Runs steadily until the grace period is over and there is something to compare the next poll with.
    mutating func settle(callingStart: Bool = true) {
        if callingStart { start() }
        poll(drawn: 120)
        poll(drawn: 120)
    }

    /// Misses refreshes exactly long enough for a pause, and checks that it does not come earlier.
    mutating func missTooMuch(drawn: Int = 60, missed: Int = 60, afterBadChecks earlier: Int = 0) {
        for _ in 1..<(Tuning.cadenceBadChecks - earlier) {
            XCTAssertEqual(poll(drawn: drawn, missed: missed), .running, "Too early for a pause")
        }
        poll(drawn: drawn, missed: missed)
    }

    mutating func restartRenderer() {
        sample = CadenceSample()
    }
}

final class FrameTallyTests: XCTestCase {

    func testFramesOnTimeMissNothingEvenIfTheirTimesJitter() {
        var display = PresentingDisplay(refreshHz: 120)
        for frame in 0..<12_000 {
            display.present(after: frame.isMultiple(of: 2) ? 1.3 : 0.7)
        }
        XCTAssertEqual(display.tally.sample.framesDrawn, 12_001)
        XCTAssertEqual(display.tally.sample.refreshesMissed, 0)
        XCTAssertEqual(display.tally.sample.framesWithoutNoise, 0)
    }

    func testEveryRefreshBetweenTwoFramesIsCounted() {
        var display = PresentingDisplay(refreshHz: 120)
        display.present(after: 2)
        XCTAssertEqual(display.tally.sample.refreshesMissed, 1)
        display.present(after: 1)
        XCTAssertEqual(display.tally.sample.refreshesMissed, 1)
        display.present(after: 5)
        XCTAssertEqual(display.tally.sample.refreshesMissed, 5)
    }

    /// Such displays exist: the rate they announce is the most they can do, not what they are doing.
    func testADisplayThatIsSlowerThanItSaysIsNoticed() {
        for (realHz, missedPerSecond) in [(100.0, 20), (90.0, 30), (75.0, 45), (60.0, 60)] {
            var display = PresentingDisplay(refreshHz: 120)
            for _ in 0..<Int(realHz * 10) { display.present(after: 120 / realHz) }
            XCTAssertEqual(display.tally.sample.refreshesMissed, missedPerSecond * 10, accuracy: 1, "\(realHz) Hz")
        }
    }

    func testARateThatIsAHairOffIsNotATrouble() {
        for realHz in [119.88, 119.98, 120.02, 120.12] {
            var display = PresentingDisplay(refreshHz: 120)
            for _ in 0..<72_000 { display.present(after: 120 / realHz) }
            XCTAssertLessThan(display.tally.sample.refreshesMissed, 80, "Out of 72,000, at \(realHz) Hz")
        }
    }

    /// A display that is a little faster than it says must not save up time that hides real misses afterward.
    func testEarlyFramesBuildUpNoCredit() {
        var display = PresentingDisplay(refreshHz: 120)
        for _ in 0..<72_000 { display.present(after: 0.99) }
        for _ in 0..<120 { display.present(after: 2) }
        XCTAssertEqual(display.tally.sample.refreshesMissed, 120, accuracy: 1)
    }

    // MARK: Leaving out noise

    func testADropTo60HzStopsTheNoiseWithinThreeFrames() {
        var display = PresentingDisplay(refreshHz: 120)
        for _ in 0..<600 { display.present(after: 1) }
        display.present(after: 2)
        display.present(after: 2)
        XCTAssertFalse(display.tally.leavesOutNoise)
        display.present(after: 2)
        XCTAssertTrue(display.tally.leavesOutNoise)
        for _ in 0..<6000 {
            display.present(after: 2)
            XCTAssertTrue(display.tally.leavesOutNoise, "It must never try again while the display stays slow")
        }
    }

    func testSingleLateFramesLeaveTheNoiseAlone() {
        var display = PresentingDisplay(refreshHz: 120)
        for _ in 0..<1000 {
            for refreshes in [2.0, 2, 1, 1, 1, 3, 1] { display.present(after: refreshes) }
            for _ in 0..<60 { display.present(after: 1) }
            XCTAssertFalse(display.tally.leavesOutNoise)
        }
    }

    /// Never three late frames in a row, but slow all the same.
    func testSteadySlownessStopsTheNoiseToo() {
        for (pattern, limit) in [([4.0 / 3], 1.5), ([1.2], 3), ([2, 2, 1], 1), ([2, 1], 1)] {
            var display = PresentingDisplay(refreshHz: 120)
            let start = display.now
            while !display.tally.leavesOutNoise, display.now - start < 10 { pattern.forEach { display.present(after: $0) } }
            XCTAssertLessThan(display.now - start, limit, "Seconds of noise with frames \(pattern) refreshes apart")
            for _ in 0..<2000 {
                pattern.forEach { display.present(after: $0) }
                XCTAssertTrue(display.tally.leavesOutNoise)
            }
        }
    }

    /// Two app lists or a busy shortcut can start flicker again every few seconds.
    func testRestartsGiveASlowDisplayNoFreshStart() {
        for refreshes in [4.0 / 3, 1.2, 2] {
            var display = PresentingDisplay(refreshHz: 120)
            var framesWithNoise = 0
            for _ in 0..<200 {
                let end = display.now + 3
                while display.now < end {
                    display.present(after: refreshes)
                    if !display.tally.leavesOutNoise { framesWithNoise += 1 }
                }
                display.restart(after: 0.5)
            }
            XCTAssertLessThan(framesWithNoise, 300, "Out of 200 starts, \(refreshes) refreshes apart")
        }
    }

    func testAnOldRecordIsForgotten() {
        var display = PresentingDisplay.withoutNoise()
        display.restart(after: 5)
        XCTAssertTrue(display.tally.leavesOutNoise)
        display.restart(after: 61)
        XCTAssertFalse(display.tally.leavesOutNoise)
    }

    func testNoiseComesBackAfterASecondAndNoSooner() {
        var display = PresentingDisplay.withoutNoise()
        for _ in 0..<119 {
            display.present(after: 1)
            XCTAssertTrue(display.tally.leavesOutNoise)
        }
        display.present(after: 1.01)
        XCTAssertFalse(display.tally.leavesOutNoise)
        XCTAssertEqual(display.tally.sample.framesWithoutNoise, 120)
    }

    /// Two in a hundred is what this effect misses on a Mac in ordinary use.
    func testAFewLateFramesDoNotKeepTheNoiseAway() {
        var display = PresentingDisplay.withoutNoise()
        for frame in 1...120 { display.present(after: frame.isMultiple(of: 40) ? 2 : 1) }
        XCTAssertFalse(display.tally.leavesOutNoise)
    }

    func testManyLateFramesDoKeepTheNoiseAway() {
        var display = PresentingDisplay.withoutNoise()
        for frame in 1...6000 {
            display.present(after: frame.isMultiple(of: 5) ? 2 : 1)
            XCTAssertTrue(display.tally.leavesOutNoise)
        }
    }

    /// Mean brightness changes a little whenever noise comes or goes. Three such changes a second would be flashing.
    func testNoiseNeverComesAndGoesQuickly() {
        var display = PresentingDisplay(refreshHz: 120)
        var random = SystemRandomNumberGenerator()
        var lastReturn = -Double.infinity
        for _ in 0..<100_000 {
            let wasLeftOut = display.tally.leavesOutNoise
            display.present(after: Double.random(in: 0..<1, using: &random) < 0.4 ? 2 : 1)
            guard wasLeftOut, !display.tally.leavesOutNoise else { continue }
            XCTAssertGreaterThanOrEqual(display.now - lastReturn, 0.99)
            lastReturn = display.now
        }
    }
}

/// Plays a display that shows frames, with the time between them in refreshes.
private struct PresentingDisplay {
    private(set) var tally: FrameTally
    private(set) var now: TimeInterval = 5000
    private let refreshHz: Double

    init(refreshHz: Double) {
        self.refreshHz = refreshHz
        tally = FrameTally(refreshHz: refreshHz, startedAt: now)
        now += 0.05
        tally.frameReachedGlass(at: now)
    }

    /// A moment after three late frames in a row.
    static func withoutNoise() -> PresentingDisplay {
        var display = PresentingDisplay(refreshHz: 120)
        for _ in 1...3 { display.present(after: 2) }
        XCTAssertTrue(display.tally.leavesOutNoise)
        return display
    }

    mutating func restart(after seconds: TimeInterval) {
        now += seconds
        tally = tally.restarted(refreshHz: refreshHz, at: now)
    }

    mutating func present(after refreshes: Double) {
        now += refreshes / refreshHz
        tally.frameReachedGlass(at: now)
    }
}
