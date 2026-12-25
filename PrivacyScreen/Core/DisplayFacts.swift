import Foundation

/// How fast a panel's pixels change, which decides how much noise survives in a photo.
///
/// macOS has no way to ask for this, so the app guesses and the user can correct the guess.
enum PanelKind: String, CaseIterable, Identifiable, Sendable {
    /// Takes tens of milliseconds to settle, like the LCD in most MacBook Pros.
    case slowLCD
    /// Mostly settles within one refresh, like an external gaming monitor.
    case fastLCD
    /// Switches almost at once.
    case oled

    var id: String { rawValue }

    /// Multiplies the noise, to make up for some of what a slow panel blurs away.
    var noiseGain: Double {
        switch self {
        case .slowLCD: return Tuning.noiseGainSlowLCD
        case .fastLCD: return Tuning.noiseGainFastLCD
        case .oled: return Tuning.noiseGainOLED
        }
    }
}

/// What the app needs to know about one connected display.
struct DisplayFacts: Equatable, Identifiable, Sendable {
    /// The display's `CGDirectDisplayID`.
    let id: UInt32
    var name: String
    /// For mirrored displays, the rate of the slowest one.
    var refreshHz: Double
    /// Density of the framebuffer the overlay draws into, as it appears on the glass.
    var pixelsPerInch: Double
    /// True when the display does not report a believable physical size.
    var pixelsPerInchIsGuess: Bool
    var pixelsPerPoint: Double
    var isBuiltIn: Bool
    /// True when the framebuffer is resampled to fit the panel, which can turn a one-pixel pattern into bands.
    var isScaled: Bool
    /// How many rows of pixels the panel itself has, whatever resolution is chosen. `nil` if macOS does not say.
    var nativePixelsHigh: Int?

    var likelyPanelKind: PanelKind {
        if name.uppercased().contains("OLED") || isOLEDMacBookPro { return .oled }
        return isBuiltIn ? .slowLCD : .fastLCD
    }

    /// The MacBook Pros with an OLED display have 1986 or 2266 rows. The LCD models have 1964 or 2234.
    private var isOLEDMacBookPro: Bool {
        isBuiltIn && (nativePixelsHigh == 1986 || nativePixelsHigh == 2266)
    }
}
