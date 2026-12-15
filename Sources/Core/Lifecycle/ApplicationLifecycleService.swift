import Foundation

/// Coordinates installation, registration, launching, and lifecycle management of Windows applications.
public actor ApplicationLifecycleService {
    private let prefixManager: PrefixManager
    private let installerService: InstallerService
    private let executableDiscovery: ExecutableDiscovery
    private let library: ApplicationLibrary

    public init(
        prefixManager: PrefixManager,
        installerService: InstallerService,
        executableDiscovery: ExecutableDiscovery = ExecutableDiscovery(),
        library: ApplicationLibrary
    ) {
        self.prefixManager = prefixManager
        self.installerService = installerService
        self.executableDiscovery = executableDiscovery
        self.library = library
    }

    /// Registers an already-installed executable inside an existing prefix into the SQLite library.
    public func registerApplication(
        displayName: String,
        sourcePath: String,
        executableURL: URL,
        prefixURL: URL,
        runtime: RuntimeDescriptor,
        graphicsBackend: GraphicsBackendKind = .wined3d,
        architecture: PEArchitecture
    ) throws -> InstalledApplication {
        let metadata = try prefixManager.loadMetadata(at: prefixURL)
        try prefixManager.validateCompatibility(at: prefixURL, with: runtime)

        let relPath = executableURL.standardizedFileURL.path
            .replacingOccurrences(of: prefixURL.standardizedFileURL.path + "/", with: "")

        let app = InstalledApplication(
            displayName: displayName,
            sourcePath: sourcePath,
            installedExecutablePath: relPath,
            prefixID: metadata.id,
            runtimeID: runtime.id,
            runtimeVersion: runtime.version,
            graphicsBackend: graphicsBackend,
            architecture: architecture,
            status: .installed
        )
        try library.upsert(app)
        return app
    }

    /// Revalidates prefix compatibility and launches a registered application.
    public func launch(
        applicationID: UUID,
        prefixURL: URL,
        using runtime: any RuntimeProvider,
        timeout: TimeInterval? = nil
    ) async throws -> ProcessResult {
        let apps = try library.listApplications()
        guard var app = apps.first(where: { $0.id == applicationID }) else {
            throw PrefixError.prefixNotFound("Application ID \(applicationID) not found in library")
        }

        try prefixManager.validateCompatibility(at: prefixURL, with: runtime.descriptor)

        let execURL = prefixURL.standardizedFileURL.appendingPathComponent(app.installedExecutablePath)

        do {
            let result = try await runtime.runExecutable(
                execURL,
                arguments: app.launchArguments,
                inPrefix: prefixURL,
                timeout: timeout
            )
            app.lastLaunchedAt = Date()
            app.status = result.exitCode == 0 ? .installed : .failed
            try library.upsert(app)
            return result
        } catch {
            app.status = .failed
            try? library.upsert(app)
            throw error
        }
    }

    /// Cleanly terminates all Wine processes inside the prefix for recovery or shutdown.
    public func terminatePrefix(
        at prefixURL: URL,
        using runtime: any RuntimeProvider
    ) async throws -> ProcessResult {
        try await runtime.shutdownPrefix(at: prefixURL)
    }

    /// Removes an application from the library without deleting its prefix.
    public func removeFromLibrary(applicationID: UUID) throws {
        try library.delete(id: applicationID)
    }

    /// Explicitly deletes a prefix directory (requires `confirmed: true`).
    public func deletePrefix(at prefixURL: URL, confirmed: Bool) throws {
        try prefixManager.deletePrefix(at: prefixURL, confirmed: confirmed)
    }
}
