import Foundation

/// Everything the renderer needs to know to draw one display. Equal recipes draw equal frames.
///
/// The values of an effect that is not showing stay at their defaults, so changing a hidden effect's settings does
/// not cause a redraw.
struct OverlayRecipe: Equatable, Sendable {
    var ditherAlpha: Float = 0
    var ditherCellPixels: UInt32 = 1
    var ditherPattern = DitherPattern.checkerboard
    /// 0 or 1: which half of the cells is masked. Swapped now and then so that all pixels age alike.
    var ditherPhase: UInt32 = 0
    var noiseAlpha: Float = 0
    var noiseGrainPixels: UInt32 = 1

    static let idle = OverlayRecipe()

    var isIdle: Bool { ditherAlpha <= 0 && noiseAlpha <= 0 }

    /// Dither is a still picture that is drawn once. Flicker has to alternate on every refresh.
    var needsEveryRefresh: Bool { noiseAlpha > 0 }

    init() {}

    init(
        settings: ShieldSettings,
        display: DisplayFacts,
        flicker: FlickerStatus,
        frontmost: AppIdentity?,
        ditherPhase: UInt32
    ) {
        if settings.dither.isOn, settings.dither.filter.allows(frontmost) {
            addDither(settings.dither, display: display, phase: ditherPhase)
        }
        if settings.flicker.isOn, settings.flicker.filter.allows(frontmost), flicker.canRun {
            addNoise(settings.flicker, display: display, gain: settings.panelKind(for: display).noiseGain)
        }
    }

    private mutating func addDither(_ dither: DitherSettings, display: DisplayFacts, phase: UInt32) {
        let alpha = Self.alpha(dither.strength * dither.amplitude)
        guard alpha > 0 else { return }
        let cell = ViewingOptics.cellPixels(
            cyclesPerDegree: dither.cyclesPerDegree,
            pattern: dither.pattern,
            display: display
        )
        ditherAlpha = alpha
        ditherCellPixels = UInt32(clamping: cell)
        ditherPattern = dither.pattern
        ditherPhase = phase
    }

    private mutating func addNoise(_ flicker: FlickerSettings, display: DisplayFacts, gain: Double) {
        let alpha = Self.alpha(flicker.strength * flicker.noiseAmplitude * gain, atMost: Tuning.noiseAlphaLimit)
        guard alpha > 0 else { return }
        noiseAlpha = alpha
        noiseGrainPixels = UInt32(clamping: ViewingOptics.grainPixels(display: display))
    }

    /// The order matters: `max` comes first, so that a value that is not a number becomes 0 and nothing shows.
    private static func alpha(_ value: Double, atMost limit: Double = 1) -> Float {
        Float(min(limit, max(0, value)))
    }
}
