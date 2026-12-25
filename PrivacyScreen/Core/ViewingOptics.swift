import Foundation

/// Converts between how fine a pattern looks to the user and how many pixels its cells need.
///
/// Fineness is measured in cycles per degree of the viewer's sight. The same cells look finer from further away,
/// and that is the only thing the dither relies on. It does not narrow the panel's viewing angle: each pixel sends
/// its light in the same directions whatever is drawn, and only hardware can change that.
enum ViewingOptics {

    static func pixelsPerDegree(pixelsPerInch: Double, distanceCM: Double) -> Double {
        let halfDegree = 0.5 * Double.pi / 180
        let degreeInCM = 2 * distanceCM * tan(halfDegree)
        return pixelsPerInch / 2.54 * degreeInCM
    }

    /// The whole number of pixels per cell that comes closest to the wanted fineness on this display.
    static func cellPixels(cyclesPerDegree: Double, pattern: DitherPattern, display: DisplayFacts) -> Int {
        let wanted = pixelsPerDegree(of: display) / (cyclesPerDegree * pattern.cellsPerCycle)
        // One-pixel cells do not survive being resampled to another pixel grid.
        return wholePixels(wanted, atLeast: display.isScaled ? 2 : 1)
    }

    /// What cells of this size really give, which differs from what was asked for because cells are whole pixels.
    static func cyclesPerDegree(cellPixels: Int, pattern: DitherPattern, display: DisplayFacts) -> Double {
        pixelsPerDegree(of: display) / (Double(cellPixels) * pattern.cellsPerCycle)
    }

    /// The whole number of pixels per noise cell. Cells have a fixed size in points, like the text they hide, but stay
    /// small enough for the eye that the noise does not count as flashing.
    static func grainPixels(display: DisplayFacts) -> Int {
        let wanted = Tuning.noiseGrainPoints * display.pixelsPerPoint
        let limit = (Tuning.noiseGrainLimitDegrees * pixelsPerDegree(of: display)).rounded(.down)
        return wholePixels(min(wanted, limit), atLeast: 1)
    }

    /// Rounds to whole pixels, never below `minimum`. A value that is not a usable number also gives `minimum`.
    static func wholePixels(_ value: Double, atLeast minimum: Int) -> Int {
        max(minimum, Int(exactly: value.rounded()) ?? minimum)
    }

    private static func pixelsPerDegree(of display: DisplayFacts) -> Double {
        pixelsPerDegree(pixelsPerInch: display.pixelsPerInch, distanceCM: Tuning.viewingDistanceCM)
    }
}

private extension DitherPattern {
    /// Stripes repeat every two cells. A checkerboard's strongest repeat runs diagonally, every 1.41 cells.
    var cellsPerCycle: Double {
        switch self {
        case .checkerboard: return 2.0.squareRoot()
        case .columns, .rows: return 2
        }
    }
}
