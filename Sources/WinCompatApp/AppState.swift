import Foundation
import SwiftUI
import Core

public enum SidebarSection: String, CaseIterable, Identifiable {
    case library = "Library"
    case install = "Install"
    case runtime = "Runtime"
    case settings = "Settings"

    public var id: String { rawValue }
    public var systemImage: String {
        switch self {
        case .library: return "square.grid.2x2"
        case .install: return "plus.app"
        case .runtime: return "cpu"
        case .settings: return "gearshape"
        }
    }
}

public enum InstallPhase: Equatable {
    case idle
    case classified(InstallerClassification)
    case preparingPrefix
    case extractingArchive
    case runningInstaller
    case selectingExecutable([ExecutableCandidate], prefixURL: URL, runtime: RuntimeDescriptor)
    case completed(InstalledApplication)
    case failed(String)
}

@MainActor
@Observable
public final class AppState {
    public var selectedSection: SidebarSection = .library
    public var applications: [InstalledApplication] = []
    public var selectedApplicationID: UUID?
    public var runtimeValidations: [RuntimeValidationResult] = []
    public var selectedRuntimeID: String?
    public var graphicsBackends: [GraphicsBackendDescriptor] = []
    public var defaultGraphicsBackend: GraphicsBackendKind = .wined3d

    public var runningAppIDs: Set<UUID> = []
    public var lastLaunchOutput: String = ""
    public var errorMessage: String?

    public var installPhase: InstallPhase = .idle
    public var installerArgumentsText: String = ""
    private var activeInstallTask: Task<Void, Never>?

    public let appSupportDirectory: URL
    public let prefixesDirectory: URL
    public let databaseURL: URL

    private let supervisor = ProcessSupervisor()
    private let runtimeDiscovery: RuntimeDiscovery
    private let prefixManager: PrefixManager
    private let installerService: InstallerService
    private let archiveExtractor: ArchiveExtractor
    private let executableDiscovery = ExecutableDiscovery()
    private let graphicsDiscovery = GraphicsBackendDiscovery()
    private var library: ApplicationLibrary?
    private var lifecycle: ApplicationLifecycleService?

    public init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("WinCompat", isDirectory: true)
        self.appSupportDirectory = base
        self.prefixesDirectory = base.appendingPathComponent("Prefixes", isDirectory: true)
        self.databaseURL = base.appendingPathComponent("library.sqlite")

        self.runtimeDiscovery = RuntimeDiscovery(supervisor: supervisor)
        self.prefixManager = PrefixManager(rootDirectory: prefixesDirectory)
        self.installerService = InstallerService(prefixManager: prefixManager)
        self.archiveExtractor = ArchiveExtractor(supervisor: supervisor)

        do {
            let lib = try ApplicationLibrary(databaseURL: databaseURL)
            self.library = lib
            self.lifecycle = ApplicationLifecycleService(
                prefixManager: prefixManager,
                installerService: installerService,
                executableDiscovery: executableDiscovery,
                library: lib
            )
            self.applications = try lib.listApplications()
        } catch {
            self.errorMessage = "Failed to initialize library database: \(error.localizedDescription)"
        }

        self.graphicsBackends = graphicsDiscovery.discoverBackends()
    }

    public var availableRuntimes: [RuntimeDescriptor] {
        runtimeValidations.compactMap { $0.status == .available ? $0.descriptor : nil }
    }

    public var selectedRuntime: RuntimeDescriptor? {
        if let id = selectedRuntimeID,
           let match = availableRuntimes.first(where: { $0.id == id }) {
            return match
        }
        return availableRuntimes.first
    }

    public func refreshRuntimes() async {
        let validations = await runtimeDiscovery.validateRuntimes()
        self.runtimeValidations = validations
        if selectedRuntimeID == nil {
            selectedRuntimeID = availableRuntimes.first?.id
        }
    }

    public func reloadLibrary() {
        guard let library else { return }
        do {
            applications = try library.listApplications()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func inspectInstaller(at url: URL) {
        do {
            let classification = try installerService.classify(fileAt: url)
            installPhase = .classified(classification)
        } catch {
            installPhase = .failed(error.localizedDescription)
        }
    }

    public func startInstallation(from classification: InstallerClassification) {
        guard let runtime = selectedRuntime else {
            installPhase = .failed("No available Wine runtime detected.")
            return
        }

        let args = installerArgumentsText
            .split(separator: " ")
            .map { String($0) }

        activeInstallTask?.cancel()
        activeInstallTask = Task {
            do {
                let prefixName = "\(classification.fileURL.deletingPathExtension().lastPathComponent)-\(UUID().uuidString.prefix(6))"
                let provider = WineRuntime(descriptor: runtime, supervisor: supervisor)

                if classification.kind == .zip || classification.kind == .sevenZip {
                    installPhase = .preparingPrefix
                    let prefixURL = try prefixManager.createPrefix(named: prefixName, for: runtime)
                    installPhase = .extractingArchive
                    let extractDest = prefixURL.appendingPathComponent("drive_c/Program Files/\(classification.fileURL.deletingPathExtension().lastPathComponent)", isDirectory: true)
                    _ = try await archiveExtractor.extract(archiveAt: classification.fileURL, to: extractDest)
                    let candidates = executableDiscovery.discoverCandidates(inPrefix: prefixURL)
                    installPhase = .selectingExecutable(candidates, prefixURL: prefixURL, runtime: runtime)
                } else {
                    installPhase = .runningInstaller
                    let result = try await installerService.runInstaller(
                        at: classification.fileURL,
                        arguments: args,
                        prefixName: prefixName,
                        using: provider
                    )
                    guard result.processResult.succeeded else {
                        installPhase = .failed("Installer exited with code \(result.processResult.exitCode): \(result.processResult.stderr)")
                        return
                    }
                    let candidates = executableDiscovery.discoverCandidates(inPrefix: result.prefixURL)
                    installPhase = .selectingExecutable(candidates, prefixURL: result.prefixURL, runtime: runtime)
                }
            } catch is CancellationError {
                installPhase = .failed("Installation cancelled.")
            } catch {
                installPhase = .failed(error.localizedDescription)
            }
        }
    }

    public func cancelInstallation() {
        activeInstallTask?.cancel()
        activeInstallTask = nil
    }

    public func registerCandidate(
        _ candidate: ExecutableCandidate,
        displayName: String,
        sourcePath: String,
        prefixURL: URL,
        runtime: RuntimeDescriptor
    ) async {
        guard let lifecycle else { return }
        do {
            let app = try await lifecycle.registerApplication(
                displayName: displayName,
                sourcePath: sourcePath,
                executableURL: candidate.url,
                prefixURL: prefixURL,
                runtime: runtime,
                graphicsBackend: defaultGraphicsBackend,
                architecture: candidate.architecture
            )
            reloadLibrary()
            selectedApplicationID = app.id
            installPhase = .completed(app)
        } catch {
            installPhase = .failed(error.localizedDescription)
        }
    }

    public func launchApplication(_ app: InstalledApplication) async {
        guard !runningAppIDs.contains(app.id) else { return }
        guard let lifecycle,
              let runtime = availableRuntimes.first(where: { $0.id == app.runtimeID }) ?? selectedRuntime else {
            errorMessage = "Required runtime '\(app.runtimeVersion)' is not available."
            return
        }

        let prefixURL = prefixURLFor(app: app)
        let provider = WineRuntime(descriptor: runtime, supervisor: supervisor)
        runningAppIDs.insert(app.id)
        defer { runningAppIDs.remove(app.id) }

        do {
            let result = try await lifecycle.launch(applicationID: app.id, prefixURL: prefixURL, using: provider)
            lastLaunchOutput = result.stdout.isEmpty ? result.stderr : result.stdout
            reloadLibrary()
            if !result.succeeded {
                errorMessage = "Application exited with code \(result.exitCode)."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func terminateApplication(_ app: InstalledApplication) async {
        guard let runtime = availableRuntimes.first(where: { $0.id == app.runtimeID }) ?? selectedRuntime else { return }
        let prefixURL = prefixURLFor(app: app)
        let provider = WineRuntime(descriptor: runtime, supervisor: supervisor)
        _ = try? await provider.shutdownPrefix(at: prefixURL)
        runningAppIDs.remove(app.id)
    }

    public func removeFromLibrary(_ app: InstalledApplication) async {
        guard let lifecycle else { return }
        do {
            try await lifecycle.removeFromLibrary(applicationID: app.id)
            if selectedApplicationID == app.id {
                selectedApplicationID = nil
            }
            reloadLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func prefixURLFor(app: InstalledApplication) -> URL {
        // Match prefix directory by PrefixMetadata.id if present, else fallback.
        if let contents = try? FileManager.default.contentsOfDirectory(at: prefixesDirectory, includingPropertiesForKeys: nil) {
            for dir in contents {
                if let meta = try? prefixManager.loadMetadata(at: dir), meta.id == app.prefixID {
                    return dir
                }
            }
        }
        return prefixesDirectory.appendingPathComponent(app.prefixID.uuidString, isDirectory: true)
    }
}
