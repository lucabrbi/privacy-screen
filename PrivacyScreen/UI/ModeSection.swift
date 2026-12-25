import SwiftUI

/// What both effects have in common: a switch, a plain description, a strength, an app list and advanced settings.
@MainActor
struct ModeSection<Notices: View, Advanced: View>: View {
    let title: String
    /// One sentence on what the effect does.
    let purpose: String
    /// One sentence on what it does not protect against. Always visible: relying on the effect for the wrong thing is
    /// worse than not having it.
    let limits: String
    @Binding var isOn: Bool
    var canSwitchOn = true
    @Binding var strength: Double
    @Binding var filter: AppFilter
    let model: ShieldModel
    /// A question about the effect is showing below the switch.
    var isAsking = false
    @ViewBuilder let notices: Notices
    @ViewBuilder let advanced: Advanced

    @State private var showsAdvanced = false
    @AccessibilityFocusState private var isAtSwitch: Bool

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $isOn) {
                    Text(title)
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                // Never locked while on, so that the effect can always be switched off.
                .disabled(!isOn && !canSwitchOn)
                .accessibilityFocused($isAtSwitch)
                // VoiceOver was on the question, which is gone now. The switch says how it was answered.
                .onChange(of: isAsking) {
                    if !isAsking { isAtSwitch = true }
                }
                notices
                descriptions
                ValueSlider(title: "Strength", value: $strength.percent, range: 0...100, unit: "%")
                AppFilterEditor(
                    filter: $filter,
                    effect: title.lowercased(),
                    effectIsOn: isOn,
                    runningApps: model.runningApps,
                    frontmostApp: model.frontmostApp
                )
                DisclosureGroup(isExpanded: $showsAdvanced) {
                    VStack(alignment: .leading, spacing: 10) {
                        advanced
                    }
                    .padding(.top, 8)
                } label: {
                    // By itself only the small triangle takes clicks.
                    Text("Advanced")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { showsAdvanced.toggle() }
                }
            }
            .padding(6)
        }
        // Both effects have a "Strength" and an "Advanced". The name of the group tells VoiceOver users which is which.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var descriptions: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(purpose)
            Text(limits)
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Dither

@MainActor
struct DitherSection: View {
    @Bindable var model: ShieldModel

    var body: some View {
        ModeSection(
            title: "Dither",
            purpose: "Adds a fine gray pattern that blurs into the picture from further away and lowers its contrast.",
            limits: "The gain is marginal: it does nothing against someone close behind you and little against a view "
                + "from the side.",
            isOn: $model.settings.dither.isOn,
            strength: $model.settings.dither.strength,
            filter: $model.settings.dither.filter,
            model: model
        ) {
            EmptyView()
        } advanced: {
            Picker("Pattern", selection: $model.settings.dither.pattern) {
                ForEach(DitherPattern.allCases) { pattern in
                    Text(pattern.title).tag(pattern)
                }
            }
            .controlSize(.small)
            frequency
            ValueSlider(
                title: "Amplitude",
                value: $model.settings.dither.amplitude.percent,
                range: 0...100,
                unit: "%",
                explanation: "How solid the gray cells are at full strength."
            )
        }
    }

    private var frequency: some View {
        VStack(alignment: .leading, spacing: 4) {
            ValueSlider(
                title: "Frequency",
                value: $model.settings.dither.cyclesPerDegree,
                range: Tuning.ditherCyclesPerDegreeRange,
                unit: " cycles per degree",
                explanation: "How fine the pattern looks from \(Int(Tuning.viewingDistanceCM)) cm. Cells are whole "
                    + "pixels, so a display can only come close."
            )
            ForEach(model.displays) { display in
                Text(cellSize(on: display.facts))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func cellSize(on display: DisplayFacts) -> String {
        let dither = model.settings.dither
        let pixels = ViewingOptics.cellPixels(
            cyclesPerDegree: dither.cyclesPerDegree,
            pattern: dither.pattern,
            display: display
        )
        let cycles = ViewingOptics.cyclesPerDegree(cellPixels: pixels, pattern: dither.pattern, display: display)
        let size = "\(display.name): cells of \(pixels) \(pixels == 1 ? "pixel" : "pixels"), "
            + "\(Int(cycles.rounded())) cycles per degree."
        guard display.pixelsPerInchIsGuess else { return size }
        return size + " This is a guess, because the display does not say how large it is."
    }
}

private extension DitherPattern {
    var title: String {
        switch self {
        case .checkerboard: return "Checkerboard"
        case .columns: return "Columns"
        case .rows: return "Rows"
        }
    }
}

// MARK: - Flicker

@MainActor
struct FlickerSection: View {
    @Bindable var model: ShieldModel
    let revealWarning: () -> Void

    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashingLights

    var body: some View {
        ModeSection(
            title: "Flicker",
            purpose: "Adds noise that your eyes average out, but that covers screenshots and very short camera exposures.",
            limits: "It does not stop a person looking, most photos of a MacBook LCD, an ordinary phone photo that merges "
                + "exposures, an exposure of 1/60 s or more, or a capture of a single window. Software can remove the noise "
                + "from a screenshot.",
            isOn: isOn,
            canSwitchOn: canSwitchOn,
            strength: $model.settings.flicker.strength,
            filter: $model.settings.flicker.filter,
            model: model,
            isAsking: model.isAskingAboutFlicker
        ) {
            notices
        } advanced: {
            ValueSlider(
                title: "Noise amplitude",
                value: $model.settings.flicker.noiseAmplitude.percent,
                range: 0...100,
                unit: "%",
                explanation: "How much noise full strength adds. More hides more, but you see less contrast. There is a limit, so that the "
                    + "picture never disappears."
            )
        }
        // A question that is left over would pop up again out of nowhere when a faster display is connected.
        .onChange(of: canSwitchOn) {
            if !canSwitchOn { model.isAskingAboutFlicker = false }
        }
    }

    // MARK: Switching on

    /// Turning the switch on for the first time only asks. The switch keeps showing what is true, which is off.
    private var isOn: Binding<Bool> {
        Binding {
            model.settings.flicker.isOn
        } set: {
            model.setFlicker(on: $0)
        }
    }

    private var canSwitchOn: Bool {
        model.displays.contains { $0.flicker.allowsSwitchingOn }
    }

    // MARK: Notices

    @ViewBuilder private var notices: some View {
        if model.displays.isEmpty {
            WarningNote(text: "No display was found, so flicker cannot run.")
        }
        ForEach(model.displays) { display in
            if let explanation = display.flicker.explanation {
                WarningNote(title: model.displays.count > 1 ? display.facts.name : nil, text: explanation)
            }
        }
        if model.isAskingAboutFlicker && canSwitchOn {
            FlickerWarning(
                dimsFlashingLights: dimsFlashingLights,
                hasBuiltInOLED: hasBuiltInOLED,
                shortcutIsAvailable: model.shortcutIsAvailable,
                accept: model.acceptFlickerWarning,
                decline: model.declineFlickerWarning
            )
            .id(FlickerWarning.id)
            .onAppear(perform: revealWarning)
        }
    }

    private var hasBuiltInOLED: Bool {
        model.displays.contains { $0.facts.isBuiltIn && model.settings.panelKind(for: $0.facts) == .oled }
    }
}

private extension FlickerStatus {
    /// A display that keeps missing refreshes starts over when flicker is switched off and on again, so the switch has to
    /// stay usable. The other reasons end only when the display or Low Power Mode changes.
    var allowsSwitchingOn: Bool {
        switch self {
        case .available, .pausedUnsteady: return true
        case .refreshTooLow, .limitedByLowPowerMode: return false
        }
    }
}

/// Asked once per launch, before anything flashes.
@MainActor
struct FlickerWarning: View {
    /// For scrolling to it.
    static let id = "FlickerWarning"

    let dimsFlashingLights: Bool
    let hasBuiltInOLED: Bool
    let shortcutIsAvailable: Bool
    let accept: () -> Void
    let decline: () -> Void

    @AccessibilityFocusState private var isRead: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("Flicker is flashing light")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.headline)
            .accessibilityFocused($isRead)
            ForEach(sentences, id: \.self) { sentence in
                Text(sentence)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                // Escape says no. Neither answer is the default button, so Return cannot start it by accident.
                Button("Keep it off", action: decline)
                    .keyboardShortcut(.cancelAction)
                Button("Switch flicker on", action: accept)
            }
        }
        .font(.subheadline)
        .padding(10)
        .overlay {
            RoundedRectangle(cornerRadius: 6).strokeBorder(.orange, lineWidth: 1.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Warning")
        // It appears below a switch that did not move, which nobody would notice who cannot see it.
        .onAppear { isRead = true }
    }

    private var sentences: [String] {
        var sentences: [String] = []
        if dimsFlashingLights {
            sentences.append("This Mac is set to dim flashing lights, and that setting does not dim flicker. If you need "
                + "it, keep flicker off.")
        }
        sentences.append("Flicker can cause eye strain and headaches. Switch it off if you feel unwell.")
        sentences.append("The alternation is 60 Hz or faster, or about 50 Hz while the Mac is busy. That is above the rates "
            + "that usually trigger photosensitive seizures, but some people can react even at 60 Hz.")
        sentences.append("Keep it off if you or anyone who can see this screen has had a seizure or is sensitive to "
            + "flashing light.")
        if hasBuiltInOLED {
            sentences.append("Your built-in OLED display already flickers at 240 Hz by itself below full brightness.")
        }
        sentences.append("While flicker is on, it also starts on any 120 Hz display you connect, and it comes back by itself "
            + "after sleep or a pause.")
        // VoiceOver has a use of its own for these keys, so the button is always mentioned as well.
        sentences.append("To stop it at once, " + (shortcutIsAvailable ? "press Control-Option-Command-P or " : "")
            + "use \"Turn everything off\" at the top of this panel.")
        return sentences
    }
}

// MARK: - Slider

/// A slider with its name and its value. With an explanation it gets a line of its own, and otherwise it saves space.
@MainActor
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    /// Follows the number directly, so it brings its own space if it needs one.
    let unit: String
    var explanation: String?

    var body: some View {
        if let explanation {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    name
                    Spacer()
                    number
                }
                slider
                Text(explanation)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack {
                name
                slider
                number
            }
        }
    }

    // The slider itself tells VoiceOver both the name and the number, so the visible texts would only repeat them.

    private var name: some View {
        Text(title)
            .accessibilityHidden(true)
    }

    private var number: some View {
        Text(valueText)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }

    private var slider: some View {
        Slider(value: whole, in: range) {
            Text(title)
        }
        .labelsHidden()
        .controlSize(.small)
        .accessibilityValue(valueText)
    }

    private var valueText: String { "\(Int(value.rounded()))\(unit)" }

    /// Whole numbers only, so that the value in use is the one that is written. The slider's own steps would draw a
    /// tick mark for each.
    private var whole: Binding<Double> {
        Binding { value } set: { value = $0.rounded() }
    }
}

private extension Binding where Value == Double {
    /// A share between 0 and 1 as a percentage.
    var percent: Binding<Double> {
        Binding { wrappedValue * 100 } set: { wrappedValue = $0 / 100 }
    }
}
