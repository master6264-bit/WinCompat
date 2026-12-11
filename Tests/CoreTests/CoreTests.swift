import Foundation
import Testing
@testable import Core

@Suite("Core Unit Tests")
struct CoreTests {
    // MARK: - TEST 6: PE Architecture Inspection

    private func makeSyntheticPE(machine: UInt16) -> Data {
        var data = Data(count: 128)
        data[0] = 0x4D // 'M'
        data[1] = 0x5A // 'Z'
        data[0x3C] = 0x40 // e_lfanew = 64
        data[64] = 0x50 // 'P'
        data[65] = 0x45 // 'E'
        data[66] = 0x00
        data[67] = 0x00
        data[68] = UInt8(machine & 0xFF)
        data[69] = UInt8((machine >> 8) & 0xFF)
        return data
    }

    @Test("PE Inspector detects x86, x64, and arm64")
    func peInspectorDetectsArchitectures() throws {
        let inspector = PEArchitectureInspector()
        #expect(try inspector.inspect(data: makeSyntheticPE(machine: 0x014C)) == .x86)
        #expect(try inspector.inspect(data: makeSyntheticPE(machine: 0x8664)) == .x64)
        #expect(try inspector.inspect(data: makeSyntheticPE(machine: 0xAA64)) == .arm64)
    }

    @Test("PE Inspector rejects malformed inputs")
    func peInspectorRejectsMalformedInputs() {
        let inspector = PEArchitectureInspector()

        #expect(throws: PEInspectionError.fileTooSmall(2)) {
            _ = try inspector.inspect(data: Data([0x00, 0x01]))
        }

        var badDOS = makeSyntheticPE(machine: 0x8664)
        badDOS[0] = 0x00
        #expect(throws: PEInspectionError.invalidDOSHeader) {
            _ = try inspector.inspect(data: badDOS)
        }

        var badPE = makeSyntheticPE(machine: 0x8664)
        badPE[64] = 0x00
        #expect(throws: PEInspectionError.invalidPESignature) {
            _ = try inspector.inspect(data: badPE)
        }

        #expect(throws: PEInspectionError.unsupportedMachine(0x1234)) {
            _ = try inspector.inspect(data: makeSyntheticPE(machine: 0x1234))
        }
    }

    // MARK: - Prefix Manager Unit Tests

    @Test("Prefix creation, runtime mismatch rejection, and confirmed deletion")
    func prefixCreationValidationAndConfirmedDeletion() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("WinCompatTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let manager = PrefixManager(rootDirectory: tempRoot)
        let runtimeA = RuntimeDescriptor(
            id: "wine-arm64-11.0",
            name: "Wine",
            version: "wine-11.0",
            binaryArchitecture: .arm64,
            wineBinaryURL: URL(fileURLWithPath: "/usr/bin/true"),
            wineserverBinaryURL: nil,
            winebootBinaryURL: nil
        )
        let runtimeB = RuntimeDescriptor(
            id: "wine-x86_64-7.7",
            name: "Wine",
            version: "wine-7.7",
            binaryArchitecture: .x86_64,
            wineBinaryURL: URL(fileURLWithPath: "/usr/bin/true"),
            wineserverBinaryURL: nil,
            winebootBinaryURL: nil
        )

        let prefixURL = try manager.createPrefix(named: "test-bottle", for: runtimeA)
        try manager.validateCompatibility(at: prefixURL, with: runtimeA)

        #expect(throws: PrefixError.runtimeMismatch(expected: runtimeA.id, actual: runtimeB.id)) {
            try manager.validateCompatibility(at: prefixURL, with: runtimeB)
        }

        #expect(throws: PrefixError.deletionNotConfirmed(prefixURL.path)) {
            try manager.deletePrefix(at: prefixURL, confirmed: false)
        }

        try manager.deletePrefix(at: prefixURL, confirmed: true)
        #expect(!FileManager.default.fileExists(atPath: prefixURL.path))
    }

    @Test("ProcessSupervisor captures output and handles missing executable")
    func processSupervisorCapturesOutput() async throws {
        let supervisor = ProcessSupervisor()
        let result = try await supervisor.run(
            executableURL: URL(fileURLWithPath: "/bin/echo"),
            arguments: ["hello-wincompat"]
        )
        #expect(result.succeeded)
        #expect(result.exitCode == 0)
        #expect(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "hello-wincompat")

        do {
            _ = try await supervisor.run(executableURL: URL(fileURLWithPath: "/nonexistent/binary"))
            Issue.record("Expected executableNotFound")
        } catch let error as ProcessSupervisorError {
            if case .executableNotFound = error {
                // Expected
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }
}
