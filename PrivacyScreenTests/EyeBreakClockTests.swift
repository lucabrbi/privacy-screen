import XCTest

final class EyeBreakClockTests: XCTestCase {

    func testRemindsAfterTwentyMinutesOfContinuousUse() {
        var session = Session()
        XCTAssertEqual(session.reminders(during: 20 * 60 - 1), 0)
        XCTAssertEqual(session.reminders(during: 1), 1)
    }

    func testRemindsAgainAfterEveryFurtherTwentyMinutes() {
        var session = Session()
        for _ in 1...6 {
            XCTAssertEqual(session.reminders(during: 20 * 60 - 1), 0)
            XCTAssertEqual(session.reminders(during: 1), 1)
        }
    }

    func testStoppingFlickerStartsTheCountAgain() {
        var session = Session()
        XCTAssertEqual(session.reminders(during: 19 * 60), 0)
        XCTAssertEqual(session.reminders(during: 1, flickerIsShowing: false), 0)
        XCTAssertEqual(session.reminders(during: 20 * 60), 0, "The first tick after the break starts a new count")
        XCTAssertEqual(session.reminders(during: 1), 1)
    }

    func testNeverRemindsWhileFlickerIsNotShowing() {
        var session = Session()
        XCTAssertEqual(session.reminders(during: 2 * 3600, flickerIsShowing: false), 0)
    }

    func testWakingFromSleepStartsTheCountAgain() {
        for hoursAsleep in [0.01, 0.4, 8] {
            var session = Session()
            XCTAssertEqual(session.reminders(during: 20 * 60 - 1), 0)
            session.now += hoursAsleep * 3600
            XCTAssertEqual(session.reminders(during: 20 * 60), 0, "Asleep for \(hoursAsleep) hours")
            XCTAssertEqual(session.reminders(during: 1), 1)
        }
    }

    func testLateTicksStillCountAsUse() {
        var clock = EyeBreakClock()
        var reminders: [TimeInterval] = []
        for now in stride(from: 0.0, through: 3600, by: 10) where clock.tick(flickerIsShowing: true, now: now) {
            reminders.append(now)
        }
        XCTAssertEqual(reminders, [1200, 2400, 3600])
    }

    func testTheFirstTickNeverRemindsHoweverLongTheMacHasBeenOn() {
        var clock = EyeBreakClock()
        XCTAssertFalse(clock.tick(flickerIsShowing: true, now: 5_000_000))
        XCTAssertFalse(clock.tick(flickerIsShowing: true, now: 5_000_001))
    }

    func testTwoTicksInTheSameInstantRemindOnlyOnce() {
        var clock = EyeBreakClock()
        for now in stride(from: 0.0, to: 1200, by: 1) {
            XCTAssertFalse(clock.tick(flickerIsShowing: true, now: now))
        }
        XCTAssertTrue(clock.tick(flickerIsShowing: true, now: 1200))
        XCTAssertFalse(clock.tick(flickerIsShowing: true, now: 1200))
    }
}

/// Ticks once a second, starting with the tick at which flicker appears.
private struct Session {
    var clock = EyeBreakClock()
    var now: TimeInterval = 90_000

    init() {
        _ = clock.tick(flickerIsShowing: true, now: now)
    }

    /// Returns how many reminders came up.
    mutating func reminders(during seconds: Int, flickerIsShowing: Bool = true) -> Int {
        var count = 0
        for _ in 0..<seconds {
            now += 1
            if clock.tick(flickerIsShowing: flickerIsShowing, now: now) { count += 1 }
        }
        return count
    }
}
