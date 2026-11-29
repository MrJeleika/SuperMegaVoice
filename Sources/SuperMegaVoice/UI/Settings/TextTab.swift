import SwiftUI

struct TextTab: View {
    @Environment(AppState.self) private var app
    @State private var selection = Set<Replacement.ID>()

    var body: some View {
        @Bindable var preferences = app.preferences

        VStack(alignment: .leading, spacing: 12) {
            Toggle("Remove filler words (um, uh, эээ, ммм)", isOn: $preferences.removeFillers)
            Table($preferences.replacements, selection: $selection) {
                TableColumn("Replace") { $rule in TextField("heard", text: $rule.from) }
                TableColumn("With") { $rule in TextField("typed", text: $rule.to) }
            }
            HStack {
                Button("Add", systemImage: "plus") { preferences.replacements.append(Replacement()) }
                Button("Remove", systemImage: "minus") {
                    preferences.replacements.removeAll { selection.contains($0.id) }
                    selection = []
                }
                .disabled(selection.isEmpty)
                Spacer()
                Text("Whole words, case-insensitive").font(.callout).foregroundStyle(.secondary)
            }
            .labelStyle(.iconOnly)
        }
        .padding(20)
    }
}
