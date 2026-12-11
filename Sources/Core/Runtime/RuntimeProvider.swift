import Foundation

/// Host CPU architecture of a compatibility runtime binary.
public enum RuntimeBinaryArchitecture: String, Sendable, Codable, Equatable {
    case arm64 = "arm64"
    case x86_64 = "x86_64"
    case universal = "universal"
    case unknown = "unknown"
}

/// Describes a discovered compatibility runtime installation.
public struct RuntimeDescriptor: Sendable, Equatable {
    public let id: String
    public let name: String
    public let version: String
    public let binaryArchitecture: RuntimeBinaryArchitecture
    public let wineBinaryURL: URL
    public let wineserverBinaryURL: URL?
    public let winebootBinaryURL: URL?

    public init(
        id: String,
        name: String,
        version: String,
        binaryArchitecture: RuntimeBinaryArchitecture,
        wineBinaryURL: URL,
        wineserverBinaryURL: URL?,
        winebootBinaryURL: URL?
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.binaryArchitecture = binaryArchitecture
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
