import SwiftUI

/// The connected displays, whether flicker can run on each, and what type of panel it has.
@MainActor
struct DisplayList: View {
    @Bindable var model: ShieldModel

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text("Displays")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if model.displays.isEmpty {
                    Text("No display was found.")
                } else {
                    ForEach(model.displays) { display in
                        row(for: display)
                        Divider()
                    }
                    aboutPanelTypes
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Displays")
    }

    private var aboutPanelTypes: some View {
        Text("macOS does not say what type a panel is, so correct this if the guess is wrong. Slow panels blur most of the "
            + "noise away in photos, so flicker adds more there.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row(for display: DisplayStatus) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(display.facts.name)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text(refreshRate(of: display.facts))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)
            if let explanation = display.flicker.explanation {
                WarningNote(text: explanation)
            } else if model.overlayProblem == nil {
                Label("Flicker can run here.", systemImage: "checkmark.circle")
                    .font(.subheadline)
            }
            Picker("Panel type", selection: panelKind(of: display.facts)) {
                ForEach(PanelKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .controlSize(.small)
        }
        // With several displays there are several menus of the same name.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(display.facts.name)
    }

    private func refreshRate(of display: DisplayFacts) -> String {
        let hz = FlickerStatus.wholeHz(display.refreshHz)
        return hz > 0 ? "\(hz) Hz" : "Unknown rate"
    }

    private func panelKind(of display: DisplayFacts) -> Binding<PanelKind> {
        Binding {
            model.settings.panelKind(for: display)
        } set: {
            model.settings.panelKinds[display.id] = $0
        }
    }
}

private extension PanelKind {
    var title: String {
        switch self {
        case .slowLCD: return "Slow LCD (most MacBooks)"
        case .fastLCD: return "Fast LCD"
        case .oled: return "OLED"
        }
    }
}
