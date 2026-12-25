import Foundation

/// The two effects. They are independent and can run together.
enum ShieldMode: String, CaseIterable, Identifiable, Sendable {
    case dither, flicker

    var id: String { rawValue }
}

struct AppIdentity: Hashable, Identifiable, Sendable {
    let bundleID: String
    let name: String

    var id: String { bundleID }
}

/// Limits an effect to the time one of the listed apps is frontmost.
struct AppFilter: Equatable, Sendable {
    var isEnabled = false
    private(set) var apps: [AppIdentity] = []

    /// A disabled filter allows everything. An enabled one allows only listed apps, so an empty list allows
    /// none, and neither does an unknown frontmost app (`nil`).
    func allows(_ frontmost: AppIdentity?) -> Bool {
        guard isEnabled else { return true }
        guard let frontmost else { return false }
        return contains(frontmost)
    }

    mutating func add(_ app: AppIdentity) {
        guard !contains(app) else { return }
        apps.append(app)
    }

    mutating func remove(_ app: AppIdentity) {
        apps.removeAll { $0.bundleID == app.bundleID }
    }

    /// Compares bundle IDs only, because an app's name depends on the system language and on what its file is called.
    private func contains(_ app: AppIdentity) -> Bool {
        apps.contains { $0.bundleID == app.bundleID }
    }
}

enum DitherPattern: UInt32, CaseIterable, Identifiable, Sendable {
    case checkerboard = 0, columns = 1, rows = 2

    var id: UInt32 { rawValue }
}

/// A fine, static pattern of gray cells over the content.
///
/// Someone close enough sees between the cells. Someone too far away to resolve them sees the content mixed with
/// gray. The gain is marginal: at best it lowers the far viewer's contrast to about 3:1. It does nothing against
/// a person reading over your shoulder at close range, and almost nothing against a side view.
struct DitherSettings: Equatable, Sendable {
    var isOn = false
    /// 0...1, the main slider.
    var strength = Tuning.ditherStrength
    var filter = AppFilter()
    /// 0...1, advanced: how solid the masked cells are at full strength.
    var amplitude = Tuning.ditherAmplitude
    /// Advanced: how fine the pattern should look from `Tuning.viewingDistanceCM`.
    var cyclesPerDegree = Tuning.ditherCyclesPerDegree
    var pattern = DitherPattern.checkerboard
}

/// Noise that is added in one refresh and taken away in the next.
///
/// The eye averages the two and sees the content, with less contrast. A screenshot, or at 120 Hz a camera exposure shorter
/// than about one refresh, keeps the noise. It does not stop a longer exposure, a phone that merges several exposures
/// into one photo, averaged video frames, a steady watcher or an ordinary glance. All of these take in both halves.
/// It can strain the eyes.
struct FlickerSettings: Equatable, Sendable {
    var isOn = false
    /// 0...1, the main slider.
    var strength = Tuning.flickerStrength
    var filter = AppFilter()
    /// 0...1, advanced: how much noise full strength adds.
    var noiseAmplitude = Tuning.noiseAmplitude
}

/// Everything the user can change. It lives in memory only and is gone when the app quits.
struct ShieldSettings: Equatable, Sendable {
    var dither = DitherSettings() {
        didSet { rememberActiveModes() }
    }
    var flicker = FlickerSettings() {
        didSet { rememberActiveModes() }
    }
    /// The user's corrections to `DisplayFacts.likelyPanelKind`, by display ID.
    var panelKinds: [UInt32: PanelKind] = [:]

    /// What was on the last time anything was on. Empty until a mode is first switched on.
    private var lastActiveModes: Set<ShieldMode> = []

    var activeModes: Set<ShieldMode> {
        var modes: Set<ShieldMode> = []
        if dither.isOn { modes.insert(.dither) }
        if flicker.isOn { modes.insert(.flicker) }
        return modes
    }

    var isEverythingOff: Bool { activeModes.isEmpty }

    /// Whether anything has been on since launch, so that there is something to turn back on.
    var hasBeenOn: Bool { !lastActiveModes.isEmpty }

    func panelKind(for display: DisplayFacts) -> PanelKind {
        panelKinds[display.id] ?? display.likelyPanelKind
    }

    mutating func set(_ mode: ShieldMode, on: Bool) {
        switch mode {
        case .dither: dither.isOn = on
        case .flicker: flicker.isOn = on
        }
    }

    mutating func turnEverythingOff() {
        let modes = activeModes
        guard !modes.isEmpty else { return }
        dither.isOn = false
        flicker.isOn = false
        // Switching them off one after the other left only the second one remembered.
        lastActiveModes = modes
    }

    /// Brings back whatever was on last, no matter whether the shortcut or a switch turned it off.
    ///
    /// If nothing has been on since launch, this turns on dither alone. Flicker may only ever start by itself if the
    /// user has already started it once, because its warning has to be accepted first.
    mutating func turnBackOn() {
        let modes = lastActiveModes.isEmpty ? [.dither] : lastActiveModes
        for mode in modes {
            set(mode, on: true)
        }
    }

    mutating func toggleEverything() {
        if isEverythingOff {
            turnBackOn()
        } else {
            turnEverythingOff()
        }
    }

    /// Runs on every change, so the memory is right even when a mode's `isOn` is set directly.
    private mutating func rememberActiveModes() {
        let modes = activeModes
        if !modes.isEmpty { lastActiveModes = modes }
    }
}
