import Foundation

/// Errors raised during safe archive inspection and extraction.
public enum ArchiveError: Error, LocalizedError, Equatable, Sendable {
    case archiveNotFound(String)
    case unsupportedFormat(String)
    case toolNotAvailable(String)
    case corruptArchive(String)
    case pathTraversalDetected(String)
    case symlinkNotAllowed(String)
    case fileCountLimitExceeded(limit: Int, actual: Int)
    case totalSizeLimitExceeded(limitBytes: UInt64, actualBytes: UInt64)
    case extractionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .archiveNotFound(let path):
            return "Archive not found: \(path)"
        case .unsupportedFormat(let ext):
            return "Unsupported archive format: '\(ext)'."
        case .toolNotAvailable(let tool):
            return "Required archive tool not installed: \(tool)."
        case .corruptArchive(let reason):
            return "Corrupt or unreadable archive: \(reason)"
        case .pathTraversalDetected(let entry):
            return "Path traversal detected in archive entry: '\(entry)'."
        case .symlinkNotAllowed(let entry):
            return "Symbolic link not allowed in archive: '\(entry)'."
        case .fileCountLimitExceeded(let limit, let actual):
            return "Archive file count (\(actual)) exceeds limit (\(limit))."
        case .totalSizeLimitExceeded(let limitBytes, let actualBytes):
            return "Archive uncompressed size (\(actualBytes) bytes) exceeds limit (\(limitBytes) bytes)."
        case .extractionFailed(let reason):
            return "Archive extraction failed: \(reason)"
        }
    }
}

/// Configuration limits for safe archive extraction.
public struct ArchiveExtractionLimits: Sendable, Equatable {
    public let maxFileCount: Int
    public let maxTotalBytes: UInt64
    public let timeout: TimeInterval

    public init(
        maxFileCount: Int = 5_000,
        maxTotalBytes: UInt64 = 2 * 1024 * 1024 * 1024, // 2 GB
        timeout: TimeInterval = 120.0
    ) {
        self.maxFileCount = maxFileCount
        self.maxTotalBytes = maxTotalBytes
        self.timeout = timeout
    }
}

/// Safely inspects and extracts ZIP (and 7Z when `7zz`/`7z` is installed) into an isolated directory.
public struct ArchiveExtractor: Sendable {
    private let supervisor: ProcessSupervisor

    public init(supervisor: ProcessSupervisor = ProcessSupervisor()) {
        self.supervisor = supervisor
    }

    public func extract(
        archiveAt archiveURL: URL,
        to destinationURL: URL,
        limits: ArchiveExtractionLimits = ArchiveExtractionLimits()
    ) async throws -> [URL] {
        let standardizedArchive = archiveURL.standardizedFileURL
        guard FileManager.default.fileExists(atPath: standardizedArchive.path) else {
            throw ArchiveError.archiveNotFound(standardizedArchive.path)
        }

        let ext = standardizedArchive.pathExtension.lowercased()
        switch ext {
        case "zip":
            try await validateZip(at: standardizedArchive, limits: limits)
            try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)
            let result = try await supervisor.run(
                executableURL: URL(fileURLWithPath: "/usr/bin/unzip"),
                arguments: ["-q", "-o", standardizedArchive.path, "-d", destinationURL.standardizedFileURL.path],
                timeout: limits.timeout
            )
            guard result.succeeded else {
                throw ArchiveError.extractionFailed(result.stderr.isEmpty ? "exit \(result.exitCode)" : result.stderr)
            }
            return try listExtractedFiles(in: destinationURL)
        case "7z":
            guard let sevenZipURL = findSevenZipBinary() else {
                throw ArchiveError.toolNotAvailable("7zz or 7z")
            }
            try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)
            let result = try await supervisor.run(
                executableURL: sevenZipURL,
                arguments: ["x", "-y", "-o\(destinationURL.standardizedFileURL.path)", standardizedArchive.path],
                timeout: limits.timeout
            )
            guard result.succeeded else {
                throw ArchiveError.extractionFailed(result.stderr.isEmpty ? "exit \(result.exitCode)" : result.stderr)
            }
            return try listExtractedFiles(in: destinationURL)
        default:
            throw ArchiveError.unsupportedFormat(ext)
        }
    }

    /// Validates ZIP entries using `/usr/bin/zipinfo` before extraction.
    public func validateZip(at archiveURL: URL, limits: ArchiveExtractionLimits) async throws {
        let result = try await supervisor.run(
            executableURL: URL(fileURLWithPath: "/usr/bin/zipinfo"),
            arguments: [archiveURL.path],
            timeout: 30.0
        )
        guard result.succeeded else {
            throw ArchiveError.corruptArchive(result.stderr.isEmpty ? "zipinfo failed" : result.stderr)
        }

        var fileCount = 0
        var totalBytes: UInt64 = 0

        for rawLine in result.stdout.split(separator: "\n") {
            let line = String(rawLine)
            // Skip zipinfo header/summary lines; entry lines start with permissions (e.g. "-rw-r--r--" or "lrwxr-xr-x" or "drwxr-xr-x").
            guard line.hasPrefix("-") || line.hasPrefix("d") || line.hasPrefix("l") else { continue }
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 9 else { continue }

            let perms = String(parts[0])
            let size = UInt64(parts[3]) ?? 0
            let entryName = parts[8...].joined(separator: " ")

            if perms.hasPrefix("l") {
                throw ArchiveError.symlinkNotAllowed(entryName)
            }
            if isUnsafePath(entryName) {
                throw ArchiveError.pathTraversalDetected(entryName)
            }

            fileCount += 1
            totalBytes += size

            if fileCount > limits.maxFileCount {
                throw ArchiveError.fileCountLimitExceeded(limit: limits.maxFileCount, actual: fileCount)
            }
            if totalBytes > limits.maxTotalBytes {
                throw ArchiveError.totalSizeLimitExceeded(limitBytes: limits.maxTotalBytes, actualBytes: totalBytes)
            }
        }
    }

    private func isUnsafePath(_ entry: String) -> Bool {
        if entry.hasPrefix("/") || entry.hasPrefix("\\") {
            return true
        }
        let components = entry.split(whereSeparator: { $0 == "/" || $0 == "\\" })
        return components.contains("..")
    }

    private func findSevenZipBinary() -> URL? {
        let candidates = ["/opt/homebrew/bin/7zz", "/opt/homebrew/bin/7z", "/usr/local/bin/7zz", "/usr/local/bin/7z"]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    private func listExtractedFiles(in directory: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var files: [URL] = []
        for case let url as URL in enumerator {
            if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                files.append(url)
            }
        }
        return files
    }
}
