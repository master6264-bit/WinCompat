import Foundation
import Testing
@testable import Core

@Suite("Runtime Integration Tests", .serialized)
struct RuntimeIntegrationTests {
    private func withTempRoot(_ body: (URL) async throws -> Void) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("WinCompatIntegration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try await body(tempRoot)
    }

    /// TEST 1 — Runtime discovery
    @Test("TEST 1: Runtime discovery")
    func test01RuntimeDiscovery() async throws {
        let discovery = RuntimeDiscovery()
        let runtimes = await discovery.discoverRuntimes()
        #expect(!runtimes.isEmpty, "Expected at least one Wine runtime installed")

        guard let primary = runtimes.first else { return }
        print("[TEST 1] Discovered runtime: id=\(primary.id), version=\(primary.version), arch=\(primary.binaryArchitecture.rawValue), path=\(primary.wineBinaryURL.path)")
        #expect(primary.version != "unknown")
        #expect(primary.binaryArchitecture != .unknown)
    }

    /// TEST 2, 3, 4, 5, 6 — Prefix creation, wineboot --init, Windows .exe execution, and clean termination
    @Test("TEST 2-6: Prefix lifecycle, Windows execution, and clean termination")
    func test02To05PrefixLifecycleAndWindowsExecution() async throws {
        try await withTempRoot { tempRoot in
            let discovery = RuntimeDiscovery()
            let runtimes = await discovery.discoverRuntimes()
            let descriptor = try #require(runtimes.first, "No Wine runtime available")

            let supervisor = ProcessSupervisor()
            let runtime = WineRuntime(descriptor: descriptor, supervisor: supervisor)
            let prefixManager = PrefixManager(rootDirectory: tempRoot)

            // TEST 2: Prefix creation
            let prefixURL = try prefixManager.createPrefix(named: "poc-prefix", for: descriptor)
            try prefixManager.validateCompatibility(at: prefixURL, with: descriptor)
            print("[TEST 2] Created isolated prefix at \(prefixURL.path)")

            // TEST 3: Prefix initialization (wineboot --init)
            let bootResult = try await runtime.initializePrefix(at: prefixURL, timeout: 60.0)
            print("[TEST 3] wineboot --init exitCode=\(bootResult.exitCode) duration=\(String(format: "%.2fs", bootResult.duration))")
            #expect(bootResult.exitCode == 0, "wineboot --init failed: \(bootResult.stderr)")

            // TEST 4: Windows executable execution (cmd.exe /c echo)
            let cmdExe = prefixURL.appendingPathComponent("drive_c/windows/system32/cmd.exe")
            #expect(FileManager.default.fileExists(atPath: cmdExe.path), "cmd.exe should exist after wineboot --init")

            // TEST 6: Verify PE architecture inspection on real Windows binary
            let inspector = PEArchitectureInspector()
            let cmdArch = try inspector.inspect(fileAt: cmdExe)
            print("[TEST 4/6] cmd.exe PE architecture: \(cmdArch.rawValue)")
            #expect([PEArchitecture.x64, .x86, .arm64].contains(cmdArch))

            let execResult = try await runtime.runExecutable(
                cmdExe,
                arguments: ["/c", "echo", "WINCOMPAT_POC_OK"],
                inPrefix: prefixURL,
                timeout: 30.0
            )
            print("[TEST 4] cmd.exe exitCode=\(execResult.exitCode) stdout='\(execResult.stdout.trimmingCharacters(in: .whitespacesAndNewlines))'")
            #expect(execResult.exitCode == 0)
            #expect(execResult.stdout.contains("WINCOMPAT_POC_OK"))

            // TEST 5: Process termination (wineserver -k)
            let shutdownResult = try await runtime.shutdownPrefix(at: prefixURL)
            print("[TEST 5] wineserver -k exitCode=\(shutdownResult.exitCode)")
            #expect(shutdownResult.exitCode == 0)
            let activeCount = await supervisor.activeProcessCount
            #expect(activeCount == 0)

            try prefixManager.deletePrefix(at: prefixURL, confirmed: true)
        }
    }

    /// TEST 7 — Repeated initialization (2 iterations to verify determinism)
    @Test("TEST 7: Repeated initialization")
    func test07RepeatedInitialization() async throws {
        try await withTempRoot { tempRoot in
            let discovery = RuntimeDiscovery()
            let runtimes = await discovery.discoverRuntimes()
            let descriptor = try #require(runtimes.first, "No Wine runtime available")

            let supervisor = ProcessSupervisor()
            let runtime = WineRuntime(descriptor: descriptor, supervisor: supervisor)
            let prefixManager = PrefixManager(rootDirectory: tempRoot)

            for iteration in 1...2 {
                let prefixURL = try prefixManager.createPrefix(named: "repeat-\(iteration)", for: descriptor)
                let bootResult = try await runtime.initializePrefix(at: prefixURL, timeout: 60.0)
                #expect(bootResult.exitCode == 0, "Iteration \(iteration) wineboot failed")
                _ = try await runtime.shutdownPrefix(at: prefixURL)
                try prefixManager.deletePrefix(at: prefixURL, confirmed: true)
                print("[TEST 7] Iteration \(iteration) succeeded in \(String(format: "%.2fs", bootResult.duration))")
            }
        }
    }
}
