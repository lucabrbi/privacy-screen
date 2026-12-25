import XCTest

final class OverlayRecipeTests: XCTestCase {

    private func recipe(
        _ settings: ShieldSettings,
        display: DisplayFacts = .macBookPro,
        flicker: FlickerStatus = .available,
        frontmost: AppIdentity? = .mail,
        ditherPhase: UInt32 = 0
    ) -> OverlayRecipe {
        OverlayRecipe(
            settings: settings,
            display: display,
            flicker: flicker,
            frontmost: frontmost,
            ditherPhase: ditherPhase
        )
    }

    private func switchedOn(dither: Bool = false, flicker: Bool = false) -> ShieldSettings {
        var settings = ShieldSettings()
        settings.dither.isOn = dither
        settings.flicker.isOn = flicker
        return settings
    }

    // MARK: Which effects show

    func testNothingSwitchedOnGivesTheIdleRecipe() {
        let result = recipe(switchedOn())
        XCTAssertEqual(result, .idle)
        XCTAssertTrue(result.isIdle)
        XCTAssertFalse(result.needsEveryRefresh)
    }

    func testDitherAloneIsDrawnOnce() {
        let result = recipe(switchedOn(dither: true))
        XCTAssertGreaterThan(result.ditherAlpha, 0)
        XCTAssertEqual(result.noiseAlpha, 0)
        XCTAssertFalse(result.isIdle)
        XCTAssertFalse(result.needsEveryRefresh)
    }

    func testFlickerAloneNeedsEveryRefresh() {
        let result = recipe(switchedOn(flicker: true))
        XCTAssertEqual(result.ditherAlpha, 0)
        XCTAssertGreaterThan(result.noiseAlpha, 0)
        XCTAssertFalse(result.isIdle)
        XCTAssertTrue(result.needsEveryRefresh)
    }

    func testBothModesTogetherAreTheSumOfEachAlone() {
        let dither = recipe(switchedOn(dither: true))
        let flicker = recipe(switchedOn(flicker: true))
        let both = recipe(switchedOn(dither: true, flicker: true))

        var expected = dither
        expected.noiseAlpha = flicker.noiseAlpha
        expected.noiseGrainPixels = flicker.noiseGrainPixels
        XCTAssertEqual(both, expected)
        XCTAssertTrue(both.needsEveryRefresh)
    }

    func testFlickerIsLeftOutWhereItCannotRunButDitherStays() {
        let refusals: [FlickerStatus] = [
            .refreshTooLow(hz: 60),
            .limitedByLowPowerMode(hz: 60),
            .pausedUnsteady(hz: 90)
        ]
        for refusal in refusals {
            XCTAssertEqual(
                recipe(switchedOn(dither: true, flicker: true), flicker: refusal),
                recipe(switchedOn(dither: true))
            )
            XCTAssertEqual(recipe(switchedOn(flicker: true), flicker: refusal), .idle)
        }
    }

    // MARK: App filters

    func testDitherFilterLimitsOnlyDither() {
        var limited = switchedOn(dither: true, flicker: true)
        limited.dither.filter.isEnabled = true
        limited.dither.filter.add(.mail)

        XCTAssertEqual(recipe(limited, frontmost: .mail), recipe(switchedOn(dither: true, flicker: true)))
        XCTAssertEqual(recipe(limited, frontmost: .notes), recipe(switchedOn(flicker: true)))
        XCTAssertEqual(recipe(limited, frontmost: nil), recipe(switchedOn(flicker: true)))
    }

    func testFlickerFilterLimitsOnlyFlicker() {
        var limited = switchedOn(dither: true, flicker: true)
        limited.flicker.filter.isEnabled = true
        limited.flicker.filter.add(.notes)

        XCTAssertEqual(recipe(limited, frontmost: .notes), recipe(switchedOn(dither: true, flicker: true)))
        XCTAssertEqual(recipe(limited, frontmost: .mail), recipe(switchedOn(dither: true)))
        XCTAssertEqual(recipe(limited, frontmost: nil), recipe(switchedOn(dither: true)))
    }

    func testEnabledFiltersWithEmptyListsLeaveNothingToDraw() {
        var limited = switchedOn(dither: true, flicker: true)
        limited.dither.filter.isEnabled = true
        limited.flicker.filter.isEnabled = true
        XCTAssertEqual(recipe(limited, frontmost: .mail), .idle)
        XCTAssertEqual(recipe(limited, frontmost: nil), .idle)
    }

    // MARK: Strength

    func testAlphaIsStrengthTimesAmplitude() {
        var settings = switchedOn(dither: true, flicker: true)
        settings.dither.strength = 0.5
        settings.dither.amplitude = 0.8
        settings.flicker.strength = 0.5
        settings.flicker.noiseAmplitude = 0.6
        settings.panelKinds[DisplayFacts.macBookPro.id] = .fastLCD

        let result = recipe(settings)
        XCTAssertEqual(result.ditherAlpha, 0.4, accuracy: 0.000_01)
        XCTAssertEqual(Double(result.noiseAlpha), 0.3 * Tuning.noiseGainFastLCD, accuracy: 0.000_01)
    }

    func testNoiseIsAdjustedForThePanelTheUserPicked() {
        var settings = switchedOn(dither: true, flicker: true)
        settings.flicker.strength = 1
        settings.flicker.noiseAmplitude = 0.5
        let guessed = recipe(settings)
        XCTAssertEqual(Double(guessed.noiseAlpha), 0.5 * Tuning.noiseGainSlowLCD, accuracy: 0.000_01)

        settings.panelKinds[DisplayFacts.macBookPro.id] = .oled
        let corrected = recipe(settings)
        XCTAssertEqual(Double(corrected.noiseAlpha), 0.5 * Tuning.noiseGainOLED, accuracy: 0.000_01)
        XCTAssertEqual(corrected.ditherAlpha, guessed.ditherAlpha, "The panel kind has nothing to do with dither")
    }

    func testAlphaStaysBetweenZeroAndOne() {
        var settings = switchedOn(dither: true, flicker: true)
        settings.flicker.noiseAmplitude = 1
        XCTAssertEqual(Double(recipe(settings).noiseAlpha), Tuning.noiseAlphaLimit, accuracy: 0.000_01, "Some of the picture has to stay")

        settings.dither.strength = 3
        XCTAssertEqual(recipe(settings).ditherAlpha, 1)

        settings.dither.strength = -1
        settings.flicker.strength = .nan
        XCTAssertEqual(recipe(settings), .idle)
    }

    func testStrengthOfZeroIsIdle() {
        var settings = switchedOn(dither: true, flicker: true)
        settings.dither.strength = 0
        settings.flicker.noiseAmplitude = 0
        XCTAssertEqual(recipe(settings), .idle)
    }

    // MARK: Sizes

    func testDitherCellsComeFromTheDisplayAndThePattern() {
        var settings = switchedOn(dither: true)
        settings.dither.cyclesPerDegree = 26
        XCTAssertEqual(recipe(settings, display: .macBookPro).ditherCellPixels, 2)
        XCTAssertEqual(recipe(settings, display: .monitor1440p27).ditherCellPixels, 1)

        settings.dither.pattern = .rows
        settings.dither.cyclesPerDegree = 8
        let result = recipe(settings, display: .macBookPro)
        XCTAssertEqual(result.ditherPattern, .rows)
        XCTAssertEqual(result.ditherCellPixels, 5)
    }

    func testGrainKeepsItsSizeInPointsAsFarAsWholePixelsAllow() {
        for pixelsPerPoint in [1.0, 2.0, 3.0] {
            let display = DisplayFacts.sample(pixelsPerPoint: pixelsPerPoint)
            let grain = recipe(switchedOn(flicker: true), display: display).noiseGrainPixels
            XCTAssertGreaterThanOrEqual(grain, 1)
            XCTAssertEqual(Double(grain), Tuning.noiseGrainPoints * pixelsPerPoint, accuracy: 0.5)
        }
    }

    /// 0.1 degree is 0.873 mm at 50 cm. The sizes in millimeters do not come from the code under test.
    func testGrainStaysSmallEnoughNotToCountAsFlashing() {
        let displays: [DisplayFacts] = [
            .macBookPro, .macBookProMoreSpace, .monitor4K27, .monitor1440p27, .monitor1080p24, .monitor4K32,
            .television4K42
        ]
        for display in displays {
            let grain = recipe(switchedOn(flicker: true), display: display).noiseGrainPixels
            let millimeters = Double(grain) * 25.4 / display.pixelsPerInch
            XCTAssertLessThan(millimeters, 0.873, display.name)
            XCTAssertGreaterThan(millimeters + 25.4 / display.pixelsPerInch, 0.5, "\(display.name): needlessly fine")
        }
    }

    func testGrainIsNeverZero() {
        for pixelsPerPoint in [0, 0.01, Double.nan] {
            let display = DisplayFacts.sample(pixelsPerPoint: pixelsPerPoint)
            XCTAssertEqual(recipe(switchedOn(flicker: true), display: display).noiseGrainPixels, 1)
        }
    }

    // MARK: Avoiding needless redraws

    func testChangingAHiddenEffectGivesTheSameRecipe() {
        let flickerOnly = switchedOn(flicker: true)
        var changedDither = flickerOnly
        changedDither.dither.strength = 0.2
        changedDither.dither.pattern = .columns
        changedDither.dither.cyclesPerDegree = 12
        XCTAssertEqual(recipe(changedDither, ditherPhase: 1), recipe(flickerOnly, ditherPhase: 0))

        let ditherOnly = switchedOn(dither: true)
        var changedFlicker = ditherOnly
        changedFlicker.flicker.strength = 0.2
        changedFlicker.panelKinds[DisplayFacts.macBookPro.id] = .oled
        XCTAssertEqual(recipe(changedFlicker), recipe(ditherOnly))
    }

    func testDitherPhaseIsPassedOnSoTheCellsCanTradePlaces() {
        let first = recipe(switchedOn(dither: true), ditherPhase: 0)
        let second = recipe(switchedOn(dither: true), ditherPhase: 1)
        XCTAssertEqual(first.ditherPhase, 0)
        XCTAssertEqual(second.ditherPhase, 1)
        XCTAssertNotEqual(first, second)
    }
}
