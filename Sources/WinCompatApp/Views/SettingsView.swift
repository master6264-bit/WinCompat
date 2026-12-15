import SwiftUI
import Core

struct SettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        Form {
            Section("Defaults") {
                Picker("Default Runtime", selection: $appState.selectedRuntimeID) {
                    ForEach(appState.availableRuntimes, id: \.id) { runtime in
                        Text("\(runtime.version) (\(runtime.binaryArchitecture.rawValue))")
                            .tag(Optional(runtime.id))
                    }
                }

                Picker("Default Graphics Backend", selection: $appState.defaultGraphicsBackend) {
                    ForEach(appState.graphicsBackends.filter { $0.status == .available }, id: \.kind) { backend in
                        Text(backend.displayName).tag(backend.kind)
                    }
                }
            }

            Section("Storage") {
                LabeledContent("Application Support", value: appState.appSupportDirectory.path)
                LabeledContent("Prefixes Directory", value: appState.prefixesDirectory.path)
                LabeledContent("Library Database", value: appState.databaseURL.path)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }
}
