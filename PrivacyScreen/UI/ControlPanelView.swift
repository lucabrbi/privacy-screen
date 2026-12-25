import AppKit
import SwiftUI

/// The app's only panel. It appears in the menu-bar popover, and in a small window when the icon is hidden.
///
/// Nothing here is saved. The settings live in the model, and what is folded open is forgotten with the view.
@MainActor
struct ControlPanelView: View {
    @Bindable var model: ShieldModel
    let quit: () -> Void

    var body: some View {
        FittedHeight(limit: heightLimit) {
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                ScrollViewReader { scroller in
                    ScrollView {
                        sections(scroller)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                Divider()
                footer
            }
        }
        .frame(width: 340)
        // The popover follows the panel's size. Animating both at once makes the contents swim, and without any
        // movement there is nothing to tone down for people who asked for less of it.
        .transaction { $0.animation = nil }
    }

    // MARK: Parts

    /// Stays put while the rest scrolls, so that the way to turn everything off is always in reach.
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Privacy Screen")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let problem = model.overlayProblem {
                WarningNote(text: problem)
            }
            mainButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var mainButton: some View {
        Button(action: model.toggleEverything) {
            HStack {
                Text(mainButtonTitle)
                if model.shortcutIsAvailable {
                    Text("⌃⌥⌘P")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Control-Option-Command-P")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }

    private func sections(_ scroller: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            DitherSection(model: model)
            // Its buttons could be below the edge of a small panel, and then the switch would seem to do nothing.
            FlickerSection(model: model) { scroller.scrollTo(FlickerWarning.id) }
            DisplayList(model: model)
        }
        .padding(10)
    }

    private var footer: some View {
        HStack {
            Text("Settings are forgotten when you quit.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Quit Privacy Screen", action: quit)
                .controlSize(.small)
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: Values

    /// Says what the button is about to do. On a fresh start nothing was on before, and then it starts with dither.
    private var mainButtonTitle: String {
        if !model.settings.isEverythingOff { return "Turn everything off" }
        return model.settings.hasBeenOn ? "Turn back on" : "Turn on dither"
    }

    /// What is really on screen, which is less than the switches say while an app list or a slow display holds an
    /// effect back.
    private var summary: String {
        if model.settings.isEverythingOff { return "Everything is off." }
        let showsDither = model.displays.contains { $0.showsDither }
        let showsFlicker = model.displays.contains { $0.showsFlicker }
        switch (showsDither, showsFlicker) {
        case (true, true): return "Dither and flicker are showing."
        case (true, false): return "Dither is showing."
        case (false, true): return "Flicker is showing."
        case (false, false): return "Switched on, but not showing now."
        }
    }

    /// Leaves room for the popover's arrow and edges. The popover may open on any display, so the smallest one counts.
    private var heightLimit: CGFloat {
        // Only read so that SwiftUI works out the limit again when a display is connected or changes its resolution.
        _ = model.displays
        let smallest = NSScreen.screens.map(\.visibleFrame.height).min() ?? 640
        return min(760, smallest - 40)
    }
}

/// Makes its content as tall as it wants to be, up to a limit. A scroll view inside takes care of the rest.
///
/// A scroll view alone would accept any height, so the popover would not know how tall to be.
struct FittedHeight: Layout {
    let limit: CGFloat

    /// A window can be made smaller than the content, but not so small that nothing is left to scroll.
    private let minimum: CGFloat = 240

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let ideal = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let offered = max(minimum, min(limit, proposal.height ?? limit))
        return CGSize(width: ideal.width, height: min(ideal.height, offered))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// Something the user should not miss. The symbol and the words say it, and the color only helps to find it.
struct WarningNote: View {
    var title: String?
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityLabel("Warning")
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title).fontWeight(.semibold)
                }
                Text(text)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
