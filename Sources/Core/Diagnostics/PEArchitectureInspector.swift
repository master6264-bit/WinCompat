import Foundation

/// Represents the CPU architecture of a Windows Portable Executable (PE) binary.
public enum PEArchitecture: String, Sendable, Codable, Equatable {
    case x86 = "x86"
    case x64 = "x86_64"
    case arm64 = "arm64"
    case unknown = "unknown"
}

/// Errors raised when inspecting a Windows PE binary.
public enum PEInspectionError: Error, LocalizedError, Equatable, Sendable {
    case fileNotFound(String)
    case unreadableFile(String)
    case fileTooSmall(Int)
    case invalidDOSHeader
    case invalidPEOffset(UInt32)
    case invalidPESignature
    case unsupportedMachine(UInt16)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "PE file not found at path: \(path)"
        case .unreadableFile(let path):
            return "Unable to read PE file at path: \(path)"
        case .fileTooSmall(let size):
            return "File is too small (\(size) bytes) to be a valid PE binary."
        case .invalidDOSHeader:
            return "Missing 'MZ' DOS header signature."
        case .invalidPEOffset(let offset):
            return "Invalid PE header offset: \(offset)."
        case .invalidPESignature:
            return "Missing 'PE\\0\\0' signature at PE header offset."
        case .unsupportedMachine(let machine):
            return String(format: "Unsupported or unknown PE machine type: 0x%04X", machine)
        }
    }
}

/// Inspects Windows PE headers to determine target CPU architecture without executing the binary.
public struct PEArchitectureInspector: Sendable {
    private static let dosSignature: UInt16 = 0x5A4D      // "MZ"
    private static let peSignature: UInt32 = 0x00004550   // "PE\0\0"
    private static let machineI386: UInt16 = 0x014C
    private static let machineAMD64: UInt16 = 0x8664
    private static let machineARM64: UInt16 = 0xAA64

    public init() {}

    /// Inspects a file at `url` and returns its detected `PEArchitecture`.
    public func inspect(fileAt url: URL) throws -> PEArchitecture {
        let path = url.standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: path) else {
            throw PEInspectionError.fileNotFound(path)
        }

        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw PEInspectionError.unreadableFile(path)
        }
        defer { try? handle.close() }

        // Read up to 4096 bytes, which covers DOS header and typical PE header offsets.
        guard let data = try? handle.read(upToCount: 4096) else {
            throw PEInspectionError.unreadableFile(path)
        }

        return try inspect(data: data)
    }

    /// Inspects raw binary `Data` and returns its detected `PEArchitecture`.
    public func inspect(data: Data) throws -> PEArchitecture {
        // Minimum DOS header is 64 bytes (e_lfanew at offset 0x3C).
        guard data.count >= 64 else {
            throw PEInspectionError.fileTooSmall(data.count)
        }

        let mz = readUInt16LE(data, offset: 0)
        guard mz == Self.dosSignature else {
            throw PEInspectionError.invalidDOSHeader
        }

        let peOffset = readUInt32LE(data, offset: 0x3C)
        // Need at least 4 bytes for "PE\0\0" + 2 bytes for Machine field.
        guard UInt64(peOffset) + 6 <= UInt64(data.count) else {
            throw PEInspectionError.invalidPEOffset(peOffset)
        }

        let offset = Int(peOffset)
        let peSig = readUInt32LE(data, offset: offset)
        guard peSig == Self.peSignature else {
            throw PEInspectionError.invalidPESignature
        }

        let machine = readUInt16LE(data, offset: offset + 4)
        switch machine {
        case Self.machineI386:
            return .x86
        case Self.machineAMD64:
            return .x64
        case Self.machineARM64:
            return .arm64
        default:
            throw PEInspectionError.unsupportedMachine(machine)
        }
    }

    private func readUInt16LE(_ data: Data, offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private func readUInt32LE(_ data: Data, offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
