import XCTest

final class FlickerStatusTests: XCTestCase {

    private let everyCadence: [CadenceGuard.State] = [.running, .paused(hz: 60)]

    private func status(
        refreshHz: Double = 120,
        isBuiltIn: Bool = false,
        cadence: CadenceGuard.State = .running,
        lowPower: Bool = false
    ) -> FlickerStatus {
        .evaluate(
            display: .sample(refreshHz: refreshHz, isBuiltIn: isBuiltIn),
            cadence: cadence,
            isLowPowerModeOn: lowPower
        )
    }

    func testSixtyHertzPanelIsNeverAllowedWhateverTheGuardSays() {
        for cadence in everyCadence {
            for lowPower in [false, true] {
                for isBuiltIn in [false, true] {
                    let result = status(refreshHz: 60, isBuiltIn: isBuiltIn, cadence: cadence, lowPower: lowPower)
                    XCTAssertEqual(result, .refreshTooLow(hz: 60))
                    XCTAssertFalse(result.canRun)
                }
            }
        }
    }

    func testRefreshRatesAroundTheLimit() {
        XCTAssertEqual(status(refreshHz: 118.9), .refreshTooLow(hz: 119))
        XCTAssertEqual(status(refreshHz: 118.999), .refreshTooLow(hz: 119))
        XCTAssertEqual(status(refreshHz: 119), .available)
        XCTAssertEqual(status(refreshHz: 119.88), .available, "Many 120 Hz displays really run at 119.88 Hz")
        XCTAssertEqual(status(refreshHz: 120), .available)
    }

    func testOtherCommonRefreshRates() {
        XCTAssertEqual(status(refreshHz: 59.94), .refreshTooLow(hz: 60))
        XCTAssertEqual(status(refreshHz: 75), .refreshTooLow(hz: 75))
        XCTAssertEqual(status(refreshHz: 100), .refreshTooLow(hz: 100))
        for rate in [143.98, 144, 165, 240] {
            XCTAssertEqual(status(refreshHz: rate), .available)
        }
    }

    func testDisplayWithAnUnknownRefreshRateIsRefused() {
        XCTAssertEqual(status(refreshHz: 0), .refreshTooLow(hz: 0))
        XCTAssertEqual(status(refreshHz: .nan), .refreshTooLow(hz: 0))
    }

    /// Waiting for the guard would mean seconds of alternating at 30 Hz.
    func testBuiltInDisplayIsRefusedAtOnceInLowPowerMode() {
        for cadence in everyCadence {
            XCTAssertEqual(
                status(isBuiltIn: true, cadence: cadence, lowPower: true),
                .limitedByLowPowerMode(hz: 60)
            )
        }
        XCTAssertEqual(status(isBuiltIn: true, lowPower: false), .available)
    }

    func testExternalDisplayMayRunInLowPowerModeUntilItMissesRefreshes() {
        XCTAssertEqual(status(cadence: .running, lowPower: true), .available)
        XCTAssertEqual(status(cadence: .paused(hz: 72), lowPower: true), .limitedByLowPowerMode(hz: 72))
    }

    func testPausedDisplaySaysThatItComesBack() {
        XCTAssertEqual(status(cadence: .paused(hz: 87)), .pausedUnsteady(hz: 87))
        XCTAssertEqual(FlickerStatus.pausedUnsteady(hz: 87).explanation?.contains("comes back by itself"), true)
    }

    func testOnlyAvailableDisplaysCanRun() {
        XCTAssertTrue(FlickerStatus.available.canRun)
        XCTAssertFalse(FlickerStatus.refreshTooLow(hz: 60).canRun)
        XCTAssertFalse(FlickerStatus.limitedByLowPowerMode(hz: 60).canRun)
        XCTAssertFalse(FlickerStatus.pausedUnsteady(hz: 87).canRun)
    }

    func testOnlyAProblemHasAnExplanation() {
        XCTAssertNil(FlickerStatus.available.explanation)
        for hz in [0, 60] {
            for status: FlickerStatus in [
                .refreshTooLow(hz: hz), .limitedByLowPowerMode(hz: hz), .pausedUnsteady(hz: hz)
            ] {
                let text = status.explanation ?? ""
                XCTAssertTrue(text.hasPrefix("Flicker is"), text)
                XCTAssertEqual(text.contains("60"), hz == 60, "Names the rate only if it is known: \(text)")
                XCTAssertFalse(text.contains(" 0 "), text)
            }
        }
    }
}
