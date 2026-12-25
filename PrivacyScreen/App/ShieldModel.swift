import Foundation
import Observation

/// What one connected display is and what it is showing.
struct DisplayStatus: Equatable, Identifiable, Sendable {
    var facts: DisplayFacts
    var flicker: FlickerStatus
    var panelKind: PanelKind
    /// What is on that display right now, after app filters and pauses.
    var showsDither: Bool
    var showsFlicker: Bool

    var id: UInt32 { facts.id }
}

/// The app's whole state, shared by the menu, the overlays and the shortcut.
///
/// It lives in memory only. Nothing here is saved, so every launch starts with both effects off.
@MainActor
@Observable
final class ShieldModel {

    var settings = ShieldSettings() {
        didSet {
            if settings != oldValue { onSettingsChange?() }
        }
    }

    /// Written by `OverlayCoordinator`.
    var displays: [DisplayStatus] = []

    /// Written by `FrontmostAppMonitor`. Never this app itself, or an effect would vanish while its sliders are in use.
    var frontmostApp: AppIdentity?

    /// Regular apps, sorted by name, for the app-list menus.
    var runningApps: [AppIdentity] = []

    /// True once macOS has accepted the shortcut. That does not rule out that another app uses the same keys.
    var shortcutIsAvailable = false

    /// Asked again on every launch, because nothing is saved.
    var hasAcceptedFlickerWarning = false

    /// The warning before the first flicker is showing and waits for an answer. Flicker stays off until then.
    ///
    /// It is kept here and not in the panel, because the popover and the window can both be open. If each had its own
    /// question, saying no in one could leave running what was accepted in the other.
    var isAskingAboutFlicker = false

    /// Set when Metal could not start, so there is no overlay at all.
    var overlayProblem: String?

    /// Called after a change to `settings`, but not when it is set to the value it already has.
    @ObservationIgnored var onSettingsChange: (() -> Void)?

    /// Everything off, or back on as it was. The shortcut and the panel's main button both do exactly this.
    ///
    /// Flicker comes back only while its warning counts as accepted, which ends when the user asks macOS to dim flashing
    /// lights.
    func toggleEverything() {
        let wasOff = settings.isEverythingOff
        var changed = settings
        changed.toggleEverything()
        if !hasAcceptedFlickerWarning { changed.flicker.isOn = false }
        settings = changed
        // If flicker was the only effect in use, nothing came back. Asking is better than doing nothing at all.
        isAskingAboutFlicker = wasOff && settings.isEverythingOff
    }

    /// For the switch in the panel. Switching flicker on for the first time only asks.
    func setFlicker(on wantsOn: Bool) {
        isAskingAboutFlicker = wantsOn && !hasAcceptedFlickerWarning
        if !isAskingAboutFlicker { settings.flicker.isOn = wantsOn }
    }

    func acceptFlickerWarning() {
        isAskingAboutFlicker = false
        // Accepted first, because changing the settings makes the overlays act at once.
        hasAcceptedFlickerWarning = true
        settings.flicker.isOn = true
    }

    func declineFlickerWarning() {
        setFlicker(on: false)
    }

    /// Whether any display is showing an effect at this moment.
    var isShowingAnything: Bool {
        displays.contains { $0.showsDither || $0.showsFlicker }
    }

    /// Whether the user is less protected than the switches suggest: flicker is on but a display cannot run it, or
    /// there is no overlay.
    var needsAttention: Bool {
        if overlayProblem != nil { return true }
        return settings.flicker.isOn && displays.contains { !$0.flicker.canRun }
    }
}
