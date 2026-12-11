import Foundation

/// Errors raised by `PrefixManager`.
public enum PrefixError: Error, LocalizedError, Equatable, Sendable {
    case invalidPrefixName(String)
    case prefixAlreadyExists(String)
    case prefixNotFound(String)
    case metadataMissing(String)
    case runtimeMismatch(expected: String, actual: String)
    case deletionNotConfirmed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPrefixName(let name):
            return "Invalid prefix name: '\(name)'."
        case .prefixAlreadyExists(let path):
            return "Prefix already exists at: \(path)"
        case .prefixNotFound(let path):
            return "Prefix not found at: \(path)"
        case .metadataMissing(let path):
            return "Prefix metadata missing at: \(path)"
        case .runtimeMismatch(let expected, let actual):
            return "Prefix runtime mismatch: expected '\(expected)', got '\(actual)'."
        case .deletionNotConfirmed(let path):
            return "Refusing to delete prefix at '\(path)' without explicit confirmation."
        }
    }
}

/// Manages isolated Wine prefixes and enforces runtime compatibility.
public struct PrefixManager: Sendable {
    private static let metadataFilename = ".wincompat-prefix.json"
    public let rootDirectory: URL

    public init(rootDirectory: URL) {
        self.rootDirectory = rootDirectory.standardizedFileURL
    }

    /// Creates a new isolated prefix directory and writes its `PrefixMetadata`.
    public func createPrefix(named name: String, for runtime: RuntimeDescriptor) throws -> URL {
        let sanitized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sanitized.isEmpty,
              !sanitized.contains("/"),
              !sanitized.contains("..") else {
            throw PrefixError.invalidPrefixName(name)
        }

        let prefixURL = rootDirectory.appendingPathComponent(sanitized, isDirectory: true)
        let fm = FileManager.default
        if fm.fileExists(atPath: prefixURL.path) {
            throw PrefixError.prefixAlreadyExists(prefixURL.path)
        }

        try fm.createDirectory(at: prefixURL, withIntermediateDirectories: true)

        let metadata = PrefixMetadata(
            name: sanitized,
            runtimeID: runtime.id,
            runtimeVersion: runtime.version,
            runtimeArchitecture: runtime.binaryArchitecture
        )
        let metadataURL = prefixURL.appendingPathComponent(Self.metadataFilename)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(metadata)
        try data.write(to: metadataURL, options: .atomic)

        return prefixURL
    }

    /// Reads `PrefixMetadata` from an existing prefix.
    public func loadMetadata(at prefixURL: URL) throws -> PrefixMetadata {
        let fm = FileManager.default
        guard fm.fileExists(atPath: prefixURL.path) else {
            throw PrefixError.prefixNotFound(prefixURL.path)
        }
        let metadataURL = prefixURL.appendingPathComponent(Self.metadataFilename)
        guard fm.fileExists(atPath: metadataURL.path) else {
            throw PrefixError.metadataMissing(metadataURL.path)
        }
        let data = try Data(contentsOf: metadataURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PrefixMetadata.self, from: data)
    }

    /// Validates that a prefix was created for the given runtime, preventing cross-runtime corruption.
    public func validateCompatibility(at prefixURL: URL, with runtime: RuntimeDescriptor) throws {
        let metadata = try loadMetadata(at: prefixURL)
        guard metadata.runtimeID == runtime.id else {
            throw PrefixError.runtimeMismatch(expected: metadata.runtimeID, actual: runtime.id)
        }
    }

    /// Deletes a prefix only when `confirmed` is explicitly `true`.
    public func deletePrefix(at prefixURL: URL, confirmed: Bool) throws {
        guard confirmed else {
            throw PrefixError.deletionNotConfirmed(prefixURL.path)
        }
        let fm = FileManager.default
        guard fm.fileExists(atPath: prefixURL.path) else {
            throw PrefixError.prefixNotFound(prefixURL.path)
        }
        try fm.removeItem(at: prefixURL)
    }
}
