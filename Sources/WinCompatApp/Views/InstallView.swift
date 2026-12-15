import SwiftUI
import UniformTypeIdentifiers
import Core

struct InstallView: View {
    @Bindable var appState: AppState
    @State private var isTargeted = false
    @State private var showFileImporter = false
    @State private var appDisplayName = ""

    var body: some View {
        Form {
            Section("1. Select Installer or Archive") {
                HStack {
                    Button("Choose File…") {
                        showFileImporter = true
                    }
                    .buttonStyle(.borderedProminent)

                    Spacer()
                    Text("Supports .exe, .msi, .zip")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                    guard let provider = providers.first else { return false }
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in
                        if let url {
                            Task { @MainActor in
                                appState.inspectInstaller(at: url)
                            }
                        }
                    }
                    return true
                }
            }

            switch appState.installPhase {
            case .idle:
                EmptyView()
            case .classified(let classification):
                Section("2. Inspection") {
                    LabeledContent("File", value: classification.fileURL.lastPathComponent)
                    LabeledContent("Format", value: classification.kind.rawValue.uppercased())
                    if let arch = classification.peArchitecture {
                        LabeledContent("PE Architecture", value: arch.rawValue)
                    }
                    TextField("Optional installer arguments (e.g. /S)", text: $appState.installerArgumentsText)
                    HStack {
                        Button("Install") {
                            appDisplayName = classification.fileURL.deletingPathExtension().lastPathComponent
                            appState.startInstallation(from: classification)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(appState.selectedRuntime == nil)
                    }
                }
            case .preparingPrefix:
                Section("Installing") {
                    ProgressView("Preparing isolated prefix…")
                    Button("Cancel", role: .cancel) { appState.cancelInstallation() }
                }
            case .extractingArchive:
                Section("Installing") {
                    ProgressView("Extracting archive safely…")
                    Button("Cancel", role: .cancel) { appState.cancelInstallation() }
                }
            case .runningInstaller:
                Section("Installing") {
                    ProgressView("Running installer…")
                    Button("Cancel", role: .cancel) { appState.cancelInstallation() }
                }
            case .selectingExecutable(let candidates, let prefixURL, let runtime):
                Section("3. Select Application Executable") {
                    TextField("Application Name", text: $appDisplayName)
                    if candidates.isEmpty {
                        Text("No application executables were automatically detected in Program Files.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(candidates, id: \.relativePath) { candidate in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(candidate.url.lastPathComponent).font(.headline)
                                    Text(candidate.relativePath).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Register") {
                                    Task {
                                        await appState.registerCandidate(
                                            candidate,
                                            displayName: appDisplayName.isEmpty ? candidate.url.deletingPathExtension().lastPathComponent : appDisplayName,
                                            sourcePath: "",
                                            prefixURL: prefixURL,
                                            runtime: runtime
                                        )
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
            case .completed(let app):
                Section("Installed") {
                    Label("\(app.displayName) added to Library", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Button("Open in Library") {
                        appState.selectedApplicationID = app.id
                        appState.selectedSection = .library
                        appState.installPhase = .idle
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .failed(let message):
                Section("Installation Failed") {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Button("Reset") { appState.installPhase = .idle }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Install")
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.exe, .zip, .item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                appState.inspectInstaller(at: url)
            }
        }
    }
}
