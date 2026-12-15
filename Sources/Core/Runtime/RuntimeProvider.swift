import Foundation

/// Host CPU architecture of a compatibility runtime binary.
public enum RuntimeBinaryArchitecture: String, Sendable, Codable, Equatable {
    case arm64 = "arm64"
    case x86_64 = "x86_64"
    case universal = "universal"
    case unknown = "unknown"
}

/// Validation state of a discovered runtime installation.
public enum RuntimeValidationStatus: String, Sendable, Codable, Equatable {
    case available = "available"
    case missing = "missing"
    case invalid = "invalid"
    case blocked = "blocked"
    case incompatible = "incompatible"
    case requiresAttention = "requires_attention"
}

/// Structured validation result for a runtime candidate.
public struct RuntimeValidationResult: Sendable, Equatable {
    public let descriptor: RuntimeDescriptor?
    public let candidatePath: String
    public let resolvedPath: String
    public let status: RuntimeValidationStatus
    public let requiresRosetta: Bool
    public let missingDependencies: [String]
    public let reason: String

    public init(
        descriptor: RuntimeDescriptor?,
        candidatePath: String,
        resolvedPath: String,
        status: RuntimeValidationStatus,
        requiresRosetta: Bool,
        missingDependencies: [String] = [],
        reason: String
    ) {
        self.descriptor = descriptor
        self.candidatePath = candidatePath
        self.resolvedPath = resolvedPath
        self.status = status
        self.requiresRosetta = requiresRosetta
        self.missingDependencies = missingDependencies
        self.reason = reason
    }
}

/// Describes a discovered compatibility runtime installation.
public struct RuntimeDescriptor: Sendable, Equatable {
    public let id: String
    public let name: String
    public let version: String
    public let binaryArchitecture: RuntimeBinaryArchitecture
    public let supportedPEArchitectures: [PEArchitecture]
    public let requiresRosetta: Bool
    public let wineBinaryURL: URL
    public let wineserverBinaryURL: URL?
    public let winebootBinaryURL: URL?

    public init(
        id: String,
        name: String,
        version: String,
        binaryArchitecture: RuntimeBinaryArchitecture,
        supportedPEArchitectures: [PEArchitecture] = [.x86, .x64],
        requiresRosetta: Bool = false,
        wineBinaryURL: URL,
        wineserverBinaryURL: URL?,
        winebootBinaryURL: URL?
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.binaryArchitecture = binaryArchitecture
        self.supportedPEArchitectures = supportedPEArchitectures
        self.requiresRosetta = requiresRosetta
        self.wineBinaryURL = wineBinaryURL
        self.wineserverBinaryURL = wineserverBinaryURL
        self.winebootBinaryURL = winebootBinaryURL
    }
}

/// Abstraction over a Windows compatibility runtime.
public protocol RuntimeProvider: Sendable {
    var descriptor: RuntimeDescriptor { get }

    /// Initializes a new or existing prefix directory.
    func initializePrefix(at prefixURL: URL, timeout: TimeInterval) async throws -> ProcessResult

    /// Executes a Windows binary inside the specified prefix.
    func runExecutable(
        _ executableURL: URL,
        arguments: [String],
        inPrefix prefixURL: URL,
        timeout: TimeInterval?
    ) async throws -> ProcessResult

    /// Cleanly shuts down the runtime's background server for the specified prefix.
    func shutdownPrefix(at prefixURL: URL) async throws -> ProcessResult
}
