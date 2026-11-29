import AppKit
import SwiftUI

struct ModelsTab: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var preferences = app.preferences
        let folder = app.modelsFolder.path
        let target = defaultModelsFolder.path
        let commands = """
            hf download FluidInference/parakeet-tdt-0.6b-v3-coreml --local-dir "\(target)/parakeet-tdt-0.6b-v3"
            hf download FluidInference/parakeet-tdt-0.6b-v2-coreml --local-dir "\(target)/parakeet-tdt-0.6b-v2"
            """
        let emptyText =
            FileManager.default.fileExists(atPath: folder)
            ? "No models here. Each subfolder holding the Parakeet CoreML files is one model."
            : "This folder does not exist yet. The download commands below create it."

        Form {
            Section("Models folder") {
                Text(folder)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                HStack {
                    Button("Choose Folder…") { app.chooseModelsFolder() }
                    Button("Default") { app.useDefaultModelsFolder() }
                    Button("Open in Finder") { NSWorkspace.shared.open(app.modelsFolder) }
                    Spacer()
                    Button("Rescan") { app.rescanModels() }
                }
            }
            Section("Model") {
                if app.models.isEmpty {
                    Text(emptyText).foregroundStyle(.secondary)
                } else {
                    Picker("Model", selection: $preferences.selectedModel) {
                        ForEach(app.models, id: \.name) { model in
                            Text("\(model.name)  ·  \(model.kindLabel)").tag(String?.some(model.name))
                        }
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                    .onChange(of: preferences.selectedModel) { app.loadSelectedModel() }
                }
            }
            Section {
                Text(commands)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            } header: {
                Text("Download")
            } footer: {
                Text("Run in Terminal, then press Default: models go to the default folder. v3 is multilingual, v2 English only.")
            }
        }
        .formStyle(.grouped)
    }
}
