import SwiftUI
import AppKit

@main
struct WinCompatApp: App {
    @State private var appState = AppState()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("WinCompat") {
            ContentView(appState: appState)
                .frame(minWidth: 860, minHeight: 560)
                .task {
                    await appState.refreshRuntimes()
                }
        }
        .commands {
            SidebarCommands()
        }
    }
}

struct ContentView: View {
    @Bindable var appState: AppState

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $appState.selectedSection) { section in
                Label(section.rawValue, systemImage: section.systemImage)
                    .tag(section)
            }
            .navigationTitle("WinCompat")
            .listStyle(.sidebar)
        } detail: {
            switch appState.selectedSection {
            case .library:
                LibraryView(appState: appState)
            case .install:
                InstallView(appState: appState)
            case .runtime:
                RuntimeView(appState: appState)
            case .settings:
                SettingsView(appState: appState)
            }
        }
        .alert("Error", isPresented: Binding(
            get: { appState.errorMessage != nil },
            set: { if !$0 { appState.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { appState.errorMessage = nil }
        } message: {
            Text(appState.errorMessage ?? "")
        }
    }
}
