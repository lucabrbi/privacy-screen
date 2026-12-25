import AppKit
import IOKit.graphics

extension NSScreen {
    /// The number by which Core Graphics knows this display. `nil` if the screen is no longer connected.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// Reads the facts about a display from macOS. This takes about a tenth of a millisecond, so nothing is cached that could
/// go out of date.
extension DisplayFacts {

    /// Fails for a screen that is no longer connected.
    @MainActor
    init?(screen: NSScreen) {
        guard let id = screen.displayID else { return nil }
        let mirrors = Self.mirrors(of: id)
        let scale = Double(screen.backingScaleFactor)
        let native = Self.nativeMode(of: id)
        // Longer sides are compared with longer sides, so that it makes no difference whether the display is rotated.
        let longSide = max(screen.frame.width, screen.frame.height) * scale
        let density = Self.pixelsPerInch(of: id, longSide: longSide, scale: scale)
        self.init(
            id: id,
            name: screen.localizedName,
            refreshHz: Self.refreshHz(of: screen, mirrors: mirrors),
            pixelsPerInch: density ?? Self.usualPointsPerInch * scale,
            pixelsPerInchIsGuess: density == nil,
            pixelsPerPoint: scale,
            // Low Power Mode slows the built-in display down even when it only mirrors another one.
            isBuiltIn: ([id] + mirrors).contains { CGDisplayIsBuiltin($0) != 0 },
            isScaled: native.map { Double(max($0.pixelWidth, $0.pixelHeight)) != longSide } ?? false,
            nativePixelsHigh: native?.pixelHeight
        )
    }

    // MARK: Refresh rate

    /// The rate of the slowest display that shows this picture, or 0 if one of them does not say.
    private static func refreshHz(of screen: NSScreen, mirrors: [CGDirectDisplayID]) -> Double {
        // `maximumFramesPerSecond` would turn 119.88 into a whole number.
        let interval = screen.minimumRefreshInterval
        let ownRate = interval > 0 ? 1 / interval : 0
        // Mirrors have no `NSScreen`. Their mode may give the rate as 0, which rightly keeps flicker off.
        let mirrorRates = mirrors.map { CGDisplayCopyDisplayMode($0)?.refreshRate ?? 0 }
        let slowest = mirrorRates.reduce(ownRate, min)
        // Two decimals tell 119.88 from 120. The rest is noise, and must not look like a change of the display.
        return (slowest * 100).rounded() / 100
    }

    /// The displays that copy this one. `NSScreen` leaves them out.
    private static func mirrors(of id: CGDirectDisplayID) -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 1 else { return [] }
        var online = [CGDirectDisplayID](repeating: kCGNullDirectDisplay, count: Int(count))
        guard CGGetOnlineDisplayList(count, &online, &count) == .success else { return [] }
        return online.prefix(Int(count)).filter { CGDisplayMirrorsDisplay($0) == id }
    }

    // MARK: Pixels

    /// The mode that uses every pixel of the panel exactly once. `nil` if macOS lists no modes.
    private static func nativeMode(of id: CGDirectDisplayID) -> CGDisplayMode? {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        let native = modes.filter { $0.ioFlags & UInt32(kDisplayModeNativeFlag) != 0 }
        // A MacBook with a notch can have a second native mode, which leaves out the rows beside the notch.
        if let tallest = native.max(by: { $0.pixelHeight < $1.pixelHeight }) { return tallest }
        // Some displays mark no mode as native. Modes with more pixels than points are left out, because they can be
        // larger than the panel and get scaled down to it.
        return modes.filter { $0.pixelWidth == $0.width }
            .max { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }
    }

    /// Apple's own desktop displays have about this many. It stands in when a display does not tell its size.
    private static let usualPointsPerInch = 110.0

    /// From a wall-sized television to a very small, very sharp monitor. Projectors and adapters often report a size that
    /// falls outside.
    private static let believablePointsPerInch = 20.0...250.0

    /// `nil` if the display does not report a believable size.
    private static func pixelsPerInch(of id: CGDirectDisplayID, longSide: Double, scale: Double) -> Double? {
        let millimeters = CGDisplayScreenSize(id)
        let inches = max(millimeters.width, millimeters.height) / 25.4
        guard inches > 0 else { return nil }
        let density = longSide / inches
        guard believablePointsPerInch.contains(density / scale) else { return nil }
        // For a display of unknown size, macOS makes one up that gives exactly 72 per inch.
        let isMadeUp = [density, density / scale].contains { abs($0 - 72) < 0.1 }
        return isMadeUp ? nil : density
    }
}
