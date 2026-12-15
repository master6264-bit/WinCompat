import SwiftUI
import Core

struct LibraryView: View {
    @Bindable var appState: AppState
    @State private var searchText = ""
    @State private var isGridView = false

    private var filteredApps: [InstalledApplication] {
        if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            return appState.applications
        }
        return appState.applications.filter {
            $0.displayName.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var selectedApp: InstalledApplication? {
        appState.applications.first(where: { $0.id == appState.selectedApplicationID })
    }

    var body: some View {
        Group {
            if appState.applications.isEmpty {
                ContentUnavailableView {
                    Label("No Windows Applications", systemImage: "square.grid.2x2")
                } description: {
                    Text("Import a Windows installer (.exe, .msi) or archive (.zip) to get started.")
                } actions: {
                    Button("Install Application") {
                        appState.selectedSection = .install
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                HSplitView {
                    listOrGrid
                        .frame(minWidth: 280)
                    if let app = selectedApp {
                        ApplicationDetailView(appState: appState, app: app)
                            .frame(minWidth: 320)
                    } else {
                        ContentUnavailableView("Select an Application", systemImage: "app.dashed")
                            .frame(minWidth: 320)
                    }
                }
            }
        }
        .navigationTitle("Library")
        .searchable(text: $searchText, prompt: "Search applications")
        .toolbar {
            ToolbarItemGroup {
                Picker("View", selection: $isGridView) {
                    Label("List", systemImage: "list.bullet").tag(false)
                    Label("Grid", systemImage: "square.grid.2x2").tag(true)
                }
                .pickerStyle(.segmented)

                Button {
                    appState.selectedSection = .install
                } label: {
                    Label("Install", systemImage: "plus")
                }
            }
        }
    }

    @ViewBuilder
    private var listOrGrid: some View {
        if isGridView {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(filteredApps) { app in
                        Button {
                            appState.selectedApplicationID = app.id
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: "app.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.secondary)
                                Text(app.displayName)
                                    .font(.headline)
                                    .lineLimit(1)
                                Text(app.architecture.rawValue)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(appState.selectedApplicationID == app.id ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
        } else {
            List(filteredApps, selection: $appState.selectedApplicationID) { app in
                HStack {
                    Image(systemName: "app.fill")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.displayName)
                            .font(.headline)
                        Text("\(app.runtimeVersion) • \(app.architecture.rawValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if appState.runningAppIDs.contains(app.id) {
                        Text("Running")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.green.opacity(0.2)))
                    }
                }
                .tag(app.id)
            }
        }
    }
}

struct ApplicationDetailView: View {
    @Bindable var appState: AppState
    let app: InstalledApplication

    var isRunning: Bool { appState.runningAppIDs.contains(app.id) }

    var body: some View {
        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.displayName)
                            .font(.title2.bold())
                        Text(app.installedExecutablePath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer()
                    if isRunning {
                        Button("Terminate", role: .destructive) {
                            Task { await appState.terminateApplication(app) }
                        }
                    } else {
                        Button("Launch") {
                            Task { await appState.launchApplication(app) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }

            Section("Environment") {
                LabeledContent("Runtime", value: app.runtimeVersion)
                LabeledContent("Architecture", value: app.architecture.rawValue)
                LabeledContent("Graphics Backend", value: app.graphicsBackend.rawValue)
                LabeledContent("Status", value: app.status.rawValue.capitalized)
                if let last = app.lastLaunchedAt {
                    LabeledContent("Last Launched", value: last.formatted(date: .abbreviated, time: .shortened))
                }
            }

            if !appState.lastLaunchOutput.isEmpty {
                Section("Last Output") {
                    ScrollView {
                        Text(appState.lastLaunchOutput)
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 120)
                }
            }

            Section {
                Button("Remove from Library", role: .destructive) {
                    Task { await appState.removeFromLibrary(app) }
                }
            }
        }
        .formStyle(.grouped)
    }
}
