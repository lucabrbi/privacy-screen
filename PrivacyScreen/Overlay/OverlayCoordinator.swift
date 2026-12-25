import AppKit
import MediaAccessibility
import QuartzCore

/// Decides what every display shows, and keeps that right while settings, displays and the state of the Mac change.
///
/// Everything comes together in `refresh`, which works out the whole picture anew each time. Whatever happens, the answer
/// is to call it, so no combination of events can leave flicker running where it must not.
@MainActor
final class OverlayCoordinator {

    /// A connected display and what has to be remembered about it from one refresh to the next.
    private struct Display {
        var facts: DisplayFacts
        /// `nil` if Metal could not start.
        let overlay: DisplayOverlay?
        var cadence: CadenceGuard
        var status = FlickerStatus.available
        var recipe = OverlayRecipe.idle
        var canBeSeen = false
        /// Flicker is alternating there right now, and somebody can see it.
        var isFlickering = false
        /// Problems the user has already been told about, so that no notice comes back over and over.
        var explained: [FlickerStatus] = []

        /// Gives a display that was paused another chance at once.
        mutating func startOver() {
            cadence.reset()
            isFlickering = false
        }
    }

    private let model: ShieldModel
    private let notices: NoticePresenter
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    /// In the order of `NSScreen.screens`.
    private var displays: [Display] = []

    private var isRunning = false
    private var isRefreshing = false
    private var needsAnotherRefresh = false

    private var screensAreAwake = true
    /// False while another user's session is on screen.
    private var sessionIsActive = true

    // What the last refresh found, to notice when one of these switches.
    private var flickerWasOn = false
    private var lowPowerModeWasOn = false
    private var lightsWereDimmed = false

    private var ditherPhase: UInt32 = 0
    private var ditherTimer: Timer?
    private var flickerTimer: Timer?
    private var eyeBreakClock = EyeBreakClock()

    init(model: ShieldModel, notices: NoticePresenter) {
        self.model = model
        self.notices = notices
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        lightsWereDimmed = MADimFlashingLightsEnabled()
        observeSystem()
        refresh()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
        displays.forEach { $0.overlay?.close() }
        displays = []
        publish()
        updateBackgroundWork()
    }

    /// Brings every display in line with the settings and the state of the Mac. Does nothing if all of it is unchanged.
    func refresh() {
        guard isRunning else { return }
        // A refresh can cause another one, for example by changing a setting. That one has to wait for its turn, or the
        // two would work on the same displays.
        guard !isRefreshing else {
            needsAnotherRefresh = true
            return
        }
        isRefreshing = true
        repeat {
            needsAnotherRefresh = false
            update()
        } while needsAnotherRefresh
        isRefreshing = false
    }

    private func update() {
        respectDimmedLights()
        matchConnectedScreens()

        var settings = model.settings
        // Whatever the switch says, nothing may flash before the user has read what flashing can do.
        if !model.hasAcceptedFlickerWarning { settings.flicker.isOn = false }
        let isLowPowerModeOn = ProcessInfo.processInfo.isLowPowerModeEnabled
        forgetOldTrouble(flickerIsOn: settings.flicker.isOn, isLowPowerModeOn: isLowPowerModeOn)

        for index in displays.indices {
            displays[index] = updated(displays[index], settings: settings, isLowPowerModeOn: isLowPowerModeOn)
        }
        publish()
        updateBackgroundWork()
        if settings.flicker.isOn { explainProblems() }
    }
}

// MARK: - One refresh, step by step

private extension OverlayCoordinator {

    /// Someone who asks macOS to dim flashing lights while flicker is allowed gets it switched off, and has to accept the
    /// warning again. If the setting was already on when they accepted it, the warning mentioned that, so flicker may stay.
    func respectDimmedLights() {
        let areDimmed = MADimFlashingLightsEnabled()
        let isNew = areDimmed && !lightsWereDimmed
        lightsWereDimmed = areDimmed
        guard isNew, model.hasAcceptedFlickerWarning else { return }
        model.hasAcceptedFlickerWarning = false
        guard model.settings.flicker.isOn else { return }
        model.settings.flicker.isOn = false
        notices.show(
            "Flicker is off now because macOS was set to dim flashing lights. If you still want flicker, you can switch it "
                + "on again. The app will ask you first.",
            on: nil
        )
    }

    /// Adds, moves and closes overlays until there is exactly one per connected display.
    func matchConnectedScreens() {
        var connected: [(screen: NSScreen, facts: DisplayFacts)] = []
        for screen in NSScreen.screens {
            guard let facts = DisplayFacts(screen: screen), !connected.contains(where: { $0.facts.id == facts.id })
            else { continue }
            connected.append((screen, facts))
        }
        // These go first. macOS moves the windows of a lost display to one that is left, where they would cover it twice.
        for display in displays where !connected.contains(where: { $0.facts.id == display.facts.id }) {
            display.overlay?.close()
        }
        displays = connected.map { screen, facts in
            guard let known = displays.first(where: { $0.facts.id == facts.id }) else {
                return Display(
                    facts: facts,
                    overlay: DisplayOverlay(screen: screen, facts: facts),
                    cadence: CadenceGuard(refreshHz: facts.refreshHz)
                )
            }
            return moved(known, to: screen, facts: facts)
        }
    }

    private func moved(_ display: Display, to screen: NSScreen, facts: DisplayFacts) -> Display {
        display.overlay?.move(to: screen, facts: facts)
        guard facts != display.facts else { return display }
        var display = display
        if facts.refreshHz != display.facts.refreshHz { display.explained = [] }
        display.facts = facts
        // The guard's record is about the display as it was, and its rate cannot be changed.
        display.cadence = CadenceGuard(refreshHz: facts.refreshHz)
        display.isFlickering = false
        return display
    }

    /// Switching flicker on or off, or Low Power Mode off, gives displays that could not keep up a clean record. Without
    /// that, a pause would go on being announced after flicker was switched off.
    func forgetOldTrouble(flickerIsOn: Bool, isLowPowerModeOn: Bool) {
        let wasSwitched = flickerIsOn != flickerWasOn
        let lowPowerModeEnded = lowPowerModeWasOn && !isLowPowerModeOn
        flickerWasOn = flickerIsOn
        lowPowerModeWasOn = isLowPowerModeOn
        for index in displays.indices {
            if wasSwitched || lowPowerModeEnded { displays[index].startOver() }
            if wasSwitched { displays[index].explained = [] }
            // The next time the user switches Low Power Mode on, it is news again.
            if lowPowerModeEnded { displays[index].explained.removeAll { $0 == .limitedByLowPowerMode(hz: 0) } }
        }
    }

    private func updated(_ display: Display, settings: ShieldSettings, isLowPowerModeOn: Bool) -> Display {
        var display = display
        display.status = .evaluate(
            display: display.facts,
            cadence: display.cadence.state,
            isLowPowerModeOn: isLowPowerModeOn
        )
        guard let overlay = display.overlay else { return display }
        display.recipe = OverlayRecipe(
            settings: settings,
            display: display.facts,
            flicker: display.status,
            frontmost: model.frontmostApp,
            ditherPhase: ditherPhase
        )
        display.canBeSeen = screensAreAwake && sessionIsActive && overlay.canBeSeen
        // In this order a renderer that wakes up never starts with a recipe that is no longer allowed.
        overlay.apply(display.recipe)
        overlay.setSuspended(!display.canBeSeen)

        let isFlickering = display.recipe.needsEveryRefresh && display.canBeSeen
        if isFlickering && !display.isFlickering { display.cadence.start(now: CACurrentMediaTime()) }
        display.isFlickering = isFlickering
        return display
    }

    /// Writes only what changed, because every write makes the panel and the menu-bar icon draw themselves again.
    func publish() {
        let statuses = displays.map { display in
            DisplayStatus(
                facts: display.facts,
                flicker: display.status,
                panelKind: model.settings.panelKind(for: display.facts),
                showsDither: display.recipe.ditherAlpha > 0,
                showsFlicker: display.recipe.noiseAlpha > 0
            )
        }
        if model.displays != statuses { model.displays = statuses }

        let failed = displays.filter { $0.overlay == nil }.map(\.facts.name)
        let place = failed.count < displays.count ? " on \(failed.joined(separator: " and "))" : ""
        let problem = failed.isEmpty ? nil : "Neither effect can be shown\(place), because Metal, the part of macOS that draws "
            + "them, did not start. Restarting the Mac may help."
        if model.overlayProblem != problem { model.overlayProblem = problem }
    }

    /// Tells the user why flicker is on but not running, on the display concerned and once per problem.
    func explainProblems() {
        for index in displays.indices where displays[index].canBeSeen {
            let status = displays[index].status
            guard let explanation = status.explanation, !displays[index].explained.contains(status.withoutRate)
            else { continue }
            displays[index].explained.append(status.withoutRate)
            notices.show(explanation, on: displays[index].facts.id)
        }
    }
}

// MARK: - Work that goes on while something shows

private extension OverlayCoordinator {

    /// Starts and stops the timers, so that the app does nothing at all while nothing shows.
    func updateBackgroundWork() {
        let isFlickering = displays.contains { $0.isFlickering }
        // A paused display is asked as well, or it could never resume.
        watchFlicker(isFlickering || displays.contains(where: isWaitingToResume))
        alternateDither(displays.contains { $0.canBeSeen && $0.recipe.ditherAlpha > 0 })
    }

    private func isWaitingToResume(_ display: Display) -> Bool {
        guard case .paused = display.cadence.state else { return false }
        return display.canBeSeen && flickerWasOn && model.settings.flicker.filter.allows(model.frontmostApp)
    }

    func watchFlicker(_ isNeeded: Bool) {
        if isNeeded, flickerTimer == nil {
            flickerTimer = repeating(every: Tuning.cadenceCheckInterval) { $0.checkFlicker() }
        } else if !isNeeded, let timer = flickerTimer {
            timer.invalidate()
            flickerTimer = nil
            // Nothing flickers any more, which is a break.
            _ = eyeBreakClock.tick(flickerIsShowing: false, now: CACurrentMediaTime())
        }
    }

    /// Once a second while flicker shows or is paused.
    func checkFlicker() {
        // First of all, in case something changed that no notification told about.
        refresh()
        let now = CACurrentMediaTime()
        var somethingChanged = false
        for index in displays.indices {
            guard let overlay = displays[index].overlay,
                  displays[index].isFlickering || isWaitingToResume(displays[index])
            else { continue }
            let before = displays[index].cadence.state
            let after = displays[index].cadence.check(overlay.cadence, now: now)
            if after != before { somethingChanged = true }
        }
        if eyeBreakClock.tick(flickerIsShowing: displays.contains { $0.isFlickering }, now: now) {
            notices.show(
                "Flicker has been on for \(Int(Tuning.eyeBreakInterval / 60)) minutes. Give your eyes a rest: look at "
                    + "something far away for a while, or switch flicker off.",
                on: nil
            )
        }
        if somethingChanged { refresh() }
    }

    func alternateDither(_ isNeeded: Bool) {
        if isNeeded, ditherTimer == nil {
            ditherTimer = repeating(every: Tuning.ditherPhaseInterval) { coordinator in
                coordinator.ditherPhase ^= 1
                coordinator.refresh()
            }
        } else if !isNeeded, let timer = ditherTimer {
            timer.invalidate()
            ditherTimer = nil
            // Dither that is only ever on for a minute at a time would otherwise always gray the same cells.
            ditherPhase ^= 1
        }
    }

    func repeating(
        every interval: TimeInterval,
        _ action: @escaping @MainActor @Sendable (OverlayCoordinator) -> Void
    ) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        // Lets macOS combine it with other work, which saves power.
        timer.tolerance = interval / 10
        // In the common modes it also fires while a menu is open or a slider is being dragged.
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

// MARK: - Listening to the system

private extension OverlayCoordinator {

    func observeSystem() {
        // Until this has been read once, macOS does not report changes of it.
        _ = ProcessInfo.processInfo.thermalState

        for name in [
            NSApplication.didChangeScreenParametersNotification,
            NSWindow.didChangeOcclusionStateNotification,
            .NSProcessInfoPowerStateDidChange,
            // A hot Mac may run its displays at a lower rate.
            ProcessInfo.thermalStateDidChangeNotification,
            Notification.Name(kMADimFlashingLightsChangedNotification as String)
        ] {
            observe(name, in: .default) { $0.refresh() }
        }

        // These four are posted here and nowhere else.
        let workspace = NSWorkspace.shared.notificationCenter
        observe(NSWorkspace.screensDidSleepNotification, in: workspace) { $0.screensAreAwake = false; $0.refresh() }
        observe(NSWorkspace.screensDidWakeNotification, in: workspace) { $0.screensAreAwake = true; $0.refresh() }
        observe(NSWorkspace.sessionDidResignActiveNotification, in: workspace) { $0.sessionIsActive = false; $0.refresh() }
        observe(NSWorkspace.sessionDidBecomeActiveNotification, in: workspace) { $0.sessionIsActive = true; $0.refresh() }
    }

    func observe(
        _ name: Notification.Name,
        in center: NotificationCenter,
        _ action: @escaping @MainActor @Sendable (OverlayCoordinator) -> Void
    ) {
        // The main queue is essential: macOS posts changes of Low Power Mode and heat on another thread.
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        observers.append((center, token))
    }
}

private extension FlickerStatus {
    /// The same status without the measured rate, which is a little different every time.
    var withoutRate: FlickerStatus {
        switch self {
        case .available: return .available
        case .refreshTooLow: return .refreshTooLow(hz: 0)
        case .limitedByLowPowerMode: return .limitedByLowPowerMode(hz: 0)
        case .pausedUnsteady: return .pausedUnsteady(hz: 0)
        }
    }
}
