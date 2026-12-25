import SwiftUI

/// Limits an effect to the time one of the chosen apps is in front.
@MainActor
struct AppFilterEditor: View {
    @Binding var filter: AppFilter
    /// The effect's name as it appears in the middle of a sentence.
    let effect: String
    let effectIsOn: Bool
    let runningApps: [AppIdentity]
    let frontmostApp: AppIdentity?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $filter.isEnabled) {
                Text("Only in these apps")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            if filter.isEnabled {
                ForEach(filter.apps, content: row)
                note
                addMenu
            }
        }
    }

    private func row(for app: AppIdentity) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(app.name)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Remove \(app.name)", systemImage: "minus.circle") {
                filter.remove(app)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Remove \(app.name)")
        }
    }

    /// Says why nothing is showing. An effect that is on but invisible would otherwise look broken, or worse, be trusted.
    @ViewBuilder private var note: some View {
        if filter.apps.isEmpty {
            WarningNote(
                text: "The list is empty, so \(effect) never shows. Add an app, or switch off \"Only in these apps\"."
            )
        } else if effectIsOn && !filter.allows(frontmostApp) {
            Text("Not showing now, because \(frontmostApp?.name ?? "another app") is in front.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var addMenu: some View {
        Menu("Add app") {
            ForEach(appsToAdd) { app in
                Button(app.name) { filter.add(app) }
            }
            Divider()
            // The list can only offer what is running, so say how to get at everything else.
            Text("To see another app here, open it first.")
        }
        .controlSize(.small)
        .fixedSize()
    }

    private var appsToAdd: [AppIdentity] {
        runningApps.filter { app in !filter.apps.contains { $0.id == app.id } }
    }
}
