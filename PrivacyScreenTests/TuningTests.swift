import XCTest

/// The defaults may be adjusted at any time. These checks catch a value that cannot work.
final class TuningTests: XCTestCase {

    func testSliderDefaultsAreWithinTheirRanges() {
        let settings = ShieldSettings()
        for value in [
            settings.dither.strength,
            settings.dither.amplitude,
            settings.flicker.strength,
            settings.flicker.noiseAmplitude
        ] {
            XCTAssertGreaterThan(value, 0)
            XCTAssertLessThanOrEqual(value, 1)
        }
        XCTAssertTrue(Tuning.ditherCyclesPerDegreeRange.contains(settings.dither.cyclesPerDegree))
    }

    func testDefaultsAreTheOnesInTuning() {
        let settings = ShieldSettings()
        XCTAssertEqual(settings.dither.strength, Tuning.ditherStrength)
        XCTAssertEqual(settings.dither.amplitude, Tuning.ditherAmplitude)
        XCTAssertEqual(settings.dither.cyclesPerDegree, Tuning.ditherCyclesPerDegree)
        XCTAssertEqual(settings.flicker.strength, Tuning.flickerStrength)
        XCTAssertEqual(settings.flicker.noiseAmplitude, Tuning.noiseAmplitude)
    }

    /// Any other gray would mostly darken or mostly brighten the picture instead of veiling it.
    func testDitherGrayEmitsAboutHalfTheLightOfWhite() {
        let linear = pow((Double(Tuning.ditherGray) + 0.055) / 1.055, 2.4)
        XCTAssertEqual(linear, 0.5, accuracy: 0.1)
    }

    func testDefaultNoiseLeavesSomePictureOnEveryPanel() {
        for kind in PanelKind.allCases {
            let alpha = Tuning.flickerStrength * Tuning.noiseAmplitude * kind.noiseGain
            XCTAssertLessThan(alpha, 1, "\(kind)")
        }
    }

    func testNoiseCellsSwapTheirOrder() {
        XCTAssertGreaterThan(Tuning.swapIntervalPairs, 0)
    }
}
