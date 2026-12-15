import Foundation

/// Supported installer or package input formats.
public enum InstallerKind: String, Sendable, Codable, Equatable {
    case exe = "exe"
    case msi = "msi"
    case zip = "zip"
    case sevenZip = "7z"
    case unknown = "unknown"
}

/// Classification result for a user-selected installer or archive.
public struct InstallerClassification: Sendable, Equatable {
    public let fileURL: URL
    public let kind: InstallerKind
    public let peArchitecture: PEArchitecture?

    public init(fileURL: URL, kind: InstallerKind, peArchitecture: PEArchitecture?) {
        self.fileURL = fileURL
        self.kind = kind
        self.peArchitecture = peArchitecture
    }
}

/// Result of an installer execution.
public struct InstallerExecutionResult: Sendable, Equatable {
    public let prefixURL: URL
    public let processResult: ProcessResult

    public init(prefixURL: URL, processResult: ProcessResult) {
        self.prefixURL = prefixURL
        self.processResult = processResult
    }
}

/// Errors raised by `InstallerService`.
public enum InstallerError: Error, LocalizedError, Equatable, Sendable {
    case inputNotFound(String)
    case unsupportedInstallerKind(String)

    public var errorDescription: String? {
        switch self {
        case .inputNotFound(let path):
            return "Installer input file not found: \(path)"
        case .unsupportedInstallerKind(let ext):
            return "Unsupported installer format: '\(ext)'."
        }
    }
}

/// Inspects and executes Windows installers inside isolated prefixes using `ProcessSupervisor`.
public struct InstallerService: Sendable {
    private let peInspector: PEArchitectureInspector
    private let prefixManager: PrefixManager

    public init(
        peInspector: PEArchitectureInspector = PEArchitectureInspector(),
        prefixManager: PrefixManager
    ) {
        self.peInspector = peInspector
        self.prefixManager = prefixManager
    }

    /// Classifies an installer file without executing it.
    public func classify(fileAt url: URL) throws -> InstallerClassification {
        let standardized = url.standardizedFileURL
        guard FileManager.default.fileExists(atPath: standardized.path) else {
            throw InstallerError.inputNotFound(standardized.path)
        }

        let ext = standardized.pathExtension.lowercased()
        switch ext {
        case "exe":
            let arch = try? peInspector.inspect(fileAt: standardized)
            return InstallerClassification(fileURL: standardized, kind: .exe, peArchitecture: arch)
        case "msi":
            return InstallerClassification(fileURL: standardized, kind: .msi, peArchitecture: nil)
        case "zip":
            return InstallerClassification(fileURL: standardized, kind: .zip, peArchitecture: nil)
        case "7z":
            return InstallerClassification(fileURL: standardized, kind: .sevenZip, peArchitecture: nil)
        default:
            return InstallerClassification(fileURL: standardized, kind: .unknown, peArchitecture: nil)
        }
    }

    /// Explicitly runs an EXE or MSI installer in a newly created isolated prefix.
    public func runInstaller(
        at installerURL: URL,
        arguments: [String] = [],
        prefixName: String,
        using runtime: any RuntimeProvider,
        timeout: TimeInterval = 300.0
    ) async throws -> InstallerExecutionResult {
        let classification = try classify(fileAt: installerURL)
        guard classification.kind == .exe || classification.kind == .msi else {
            throw InstallerError.unsupportedInstallerKind(classification.kind.rawValue)
        }

        let prefixURL = try prefixManager.createPrefix(named: prefixName, for: runtime.descriptor)
        let bootResult = try await runtime.initializePrefix(at: prefixURL, timeout: 60.0)
        guard bootResult.succeeded else {
            return InstallerExecutionResult(prefixURL: prefixURL, processResult: bootResult)
        }

        let execResult: ProcessResult
        if classification.kind == .msi {
            let msiexecURL = prefixURL.appendingPathComponent("drive_c/windows/system32/msiexec.exe")
            let msiArgs = ["/i", classification.fileURL.path] + arguments
            execResult = try await runtime.runExecutable(
                msiexecURL,
                arguments: msiArgs,
                inPrefix: prefixURL,
                timeout: timeout
            )
        } else {
            execResult = try await runtime.runExecutable(
                classification.fileURL,
                arguments: arguments,
                inPrefix: prefixURL,
                timeout: timeout
            )
        }

        return InstallerExecutionResult(prefixURL: prefixURL, processResult: execResult)
    }
}
