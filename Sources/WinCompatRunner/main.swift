import Foundation
import Core

struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

func assert(_ condition: Bool, _ message: String) throws {
    if !condition {
        throw TestFailure(description: message)
    }
}

func makeSyntheticPE(machine: UInt16) -> Data {
    var data = Data(count: 128)
    data[0] = 0x4D
    data[1] = 0x5A
    data[0x3C] = 0x40
    data[64] = 0x50
    data[65] = 0x45
    data[66] = 0x00
    data[67] = 0x00
    data[68] = UInt8(machine & 0xFF)
    data[69] = UInt8((machine >> 8) & 0xFF)
    return data
}

func runUnitTests() async throws {
    print("=== Running Core Unit Tests ===")

    // PE Architecture Inspector
    let inspector = PEArchitectureInspector()
    try assert(try inspector.inspect(data: makeSyntheticPE(machine: 0x014C)) == .x86, "x86 PE failed")
    try assert(try inspector.inspect(data: makeSyntheticPE(machine: 0x8664)) == .x64, "x64 PE failed")
    try assert(try inspector.inspect(data: makeSyntheticPE(machine: 0xAA64)) == .arm64, "arm64 PE failed")

    do {
        _ = try inspector.inspect(data: Data([0x00, 0x01]))
        throw TestFailure(description: "Expected fileTooSmall")
    } catch PEInspectionError.fileTooSmall {}

    var badDOS = makeSyntheticPE(machine: 0x8664)
    badDOS[0] = 0x00
    do {
        _ = try inspector.inspect(data: badDOS)
        throw TestFailure(description: "Expected invalidDOSHeader")
    } catch PEInspectionError.invalidDOSHeader {}

    var badPE = makeSyntheticPE(machine: 0x8664)
    badPE[64] = 0x00
    do {
        _ = try inspector.inspect(data: badPE)
        throw TestFailure(description: "Expected invalidPESignature")
    } catch PEInspectionError.invalidPESignature {}

    do {
        _ = try inspector.inspect(data: makeSyntheticPE(machine: 0x1234))
        throw TestFailure(description: "Expected unsupportedMachine")
    } catch PEInspectionError.unsupportedMachine {}
    print("[PASS] PEArchitectureInspector unit tests")

    // PrefixManager
    let tempRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("WinCompatUnit-\(UUID().uuidString)", isDirectory: true)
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

    do {
        try manager.validateCompatibility(at: prefixURL, with: runtimeB)
        throw TestFailure(description: "Expected runtimeMismatch")
    } catch PrefixError.runtimeMismatch {}

    do {
        try manager.deletePrefix(at: prefixURL, confirmed: false)
        throw TestFailure(description: "Expected deletionNotConfirmed")
    } catch PrefixError.deletionNotConfirmed {}

    try manager.deletePrefix(at: prefixURL, confirmed: true)
    try assert(!FileManager.default.fileExists(atPath: prefixURL.path), "Prefix should be deleted")
    print("[PASS] PrefixManager unit tests")

    // ProcessSupervisor
    let supervisor = ProcessSupervisor()
    let echoResult = try await supervisor.run(
        executableURL: URL(fileURLWithPath: "/bin/echo"),
        arguments: ["hello-wincompat"]
    )
    try assert(echoResult.succeeded, "echo failed")
    try assert(echoResult.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "hello-wincompat", "echo stdout mismatch")

    do {
        _ = try await supervisor.run(executableURL: URL(fileURLWithPath: "/nonexistent/binary"))
        throw TestFailure(description: "Expected executableNotFound")
    } catch ProcessSupervisorError.executableNotFound {}
    print("[PASS] ProcessSupervisor unit tests")

    // RuntimeDiscovery validation
    let discovery = RuntimeDiscovery()
    let missingValidation = await discovery.validateRuntime(at: "/nonexistent/wine64")
    try assert(missingValidation.status == .missing, "Expected missing status")
    print("[PASS] RuntimeDiscovery validation unit tests")

    // GraphicsBackendDiscovery
    let graphicsBackends = GraphicsBackendDiscovery().discoverBackends()
    try assert(graphicsBackends.contains(where: { $0.kind == .wined3d && $0.status == .available }), "WineD3D should be available")
    print("[PASS] GraphicsBackendDiscovery unit tests")

    // InstallerService classification
    let installerRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("WinCompatInstallerUnit-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: installerRoot, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: installerRoot) }

    let installerService = InstallerService(prefixManager: PrefixManager(rootDirectory: installerRoot))
    let msiURL = installerRoot.appendingPathComponent("setup.msi")
    try Data([0x01, 0x02]).write(to: msiURL)
    let msiClass = try installerService.classify(fileAt: msiURL)
    try assert(msiClass.kind == .msi, "Expected .msi classification")

    let exeURL = installerRoot.appendingPathComponent("app.exe")
    try makeSyntheticPE(machine: 0x8664).write(to: exeURL)
    let exeClass = try installerService.classify(fileAt: exeURL)
    try assert(exeClass.kind == .exe && exeClass.peArchitecture == .x64, "Expected x64 .exe classification")
    print("[PASS] InstallerService classification unit tests")

    // ApplicationLibrary SQLite persistence & migrations
    let dbURL = installerRoot.appendingPathComponent("library.sqlite")
    let library = try ApplicationLibrary(databaseURL: dbURL)
    try assert(try library.currentSchemaVersion() == 1, "Expected schema version 1")
    let app = InstalledApplication(
        displayName: "7-Zip",
        sourcePath: "/tmp/7z2409-x64.exe",
        installedExecutablePath: "drive_c/Program Files/7-Zip/7z.exe",
        prefixID: UUID(),
        runtimeID: "wine-x86_64-wine-7.7",
        runtimeVersion: "wine-7.7",
        graphicsBackend: .wined3d,
        architecture: .x64
    )
    try library.upsert(app)
    let listed = try library.listApplications()
    try assert(listed.count == 1 && listed[0].displayName == "7-Zip", "Expected 7-Zip in library")
    try library.delete(id: app.id)
    try assert(try library.listApplications().isEmpty, "Expected empty library after delete")
    print("[PASS] ApplicationLibrary SQLite & migration unit tests")

    // ArchiveExtractor (corrupt archive + unsupported format)
    let extractor = ArchiveExtractor()
    let corruptZip = installerRoot.appendingPathComponent("corrupt.zip")
    try Data([0x50, 0x4B, 0x00, 0x00]).write(to: corruptZip)
    do {
        _ = try await extractor.extract(archiveAt: corruptZip, to: installerRoot.appendingPathComponent("out"))
        throw TestFailure(description: "Expected corruptArchive")
    } catch ArchiveError.corruptArchive {}
    print("[PASS] ArchiveExtractor unit tests")

    // ExecutableDiscovery
    let fakePrefix = installerRoot.appendingPathComponent("fake-prefix", isDirectory: true)
    let appDir = fakePrefix.appendingPathComponent("drive_c/Program Files/TestApp", isDirectory: true)
    try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
    try makeSyntheticPE(machine: 0x8664).write(to: appDir.appendingPathComponent("TestApp.exe"))
    try makeSyntheticPE(machine: 0x8664).write(to: appDir.appendingPathComponent("Uninstall.exe"))
    let discovered = ExecutableDiscovery().discoverCandidates(inPrefix: fakePrefix)
    try assert(discovered.count == 1 && discovered[0].url.lastPathComponent == "TestApp.exe", "Expected only TestApp.exe")
    print("[PASS] ExecutableDiscovery unit tests")
}

func runIntegrationTests() async throws {
    print("\n=== Running Runtime Integration Tests (Tests 1-7) ===")
    let tempRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("WinCompatIntegration-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempRoot) }

    // TEST 1: Runtime discovery
    let discovery = RuntimeDiscovery()
    let runtimes = await discovery.discoverRuntimes()
    try assert(!runtimes.isEmpty, "TEST 1 FAILED: No Wine runtime discovered")
    let descriptor = runtimes[0]
    print("[PASS] TEST 1: Runtime discovery -> id=\(descriptor.id), version=\(descriptor.version), arch=\(descriptor.binaryArchitecture.rawValue), path=\(descriptor.wineBinaryURL.path)")

    let supervisor = ProcessSupervisor()
    let runtime = WineRuntime(descriptor: descriptor, supervisor: supervisor)
    let prefixManager = PrefixManager(rootDirectory: tempRoot)

    // TEST 2: Prefix creation
    let prefixURL = try prefixManager.createPrefix(named: "poc-prefix", for: descriptor)
    try prefixManager.validateCompatibility(at: prefixURL, with: descriptor)
    print("[PASS] TEST 2: Prefix creation -> \(prefixURL.path)")

    // TEST 3: Prefix initialization
    let bootResult = try await runtime.initializePrefix(at: prefixURL, timeout: 60.0)
    try assert(bootResult.exitCode == 0, "TEST 3 FAILED: wineboot --init exited with \(bootResult.exitCode): \(bootResult.stderr)")
    print("[PASS] TEST 3: wineboot --init -> exitCode=0, duration=\(String(format: "%.2fs", bootResult.duration))")

    // TEST 4 & 6: Windows executable execution & PE inspection
    let cmdExe = prefixURL.appendingPathComponent("drive_c/windows/system32/cmd.exe")
    try assert(FileManager.default.fileExists(atPath: cmdExe.path), "cmd.exe missing after wineboot")
    let inspector = PEArchitectureInspector()
    let cmdArch = try inspector.inspect(fileAt: cmdExe)
    print("[PASS] TEST 6: cmd.exe PE architecture -> \(cmdArch.rawValue)")

    let execResult = try await runtime.runExecutable(
        cmdExe,
        arguments: ["/c", "echo", "WINCOMPAT_POC_OK"],
        inPrefix: prefixURL,
        timeout: 30.0
    )
    try assert(execResult.exitCode == 0, "TEST 4 FAILED: cmd.exe exited with \(execResult.exitCode)")
    try assert(execResult.stdout.contains("WINCOMPAT_POC_OK"), "TEST 4 FAILED: expected WINCOMPAT_POC_OK, got '\(execResult.stdout)'")
    print("[PASS] TEST 4: Windows cmd.exe execution -> exitCode=0, stdout='WINCOMPAT_POC_OK'")

    // TEST 5: Process termination
    let shutdownResult = try await runtime.shutdownPrefix(at: prefixURL)
    try assert(shutdownResult.exitCode == 0, "TEST 5 FAILED: wineserver -k exited with \(shutdownResult.exitCode)")
    let activeCount = await supervisor.activeProcessCount
    try assert(activeCount == 0, "TEST 5 FAILED: \(activeCount) active processes remain")
    try prefixManager.deletePrefix(at: prefixURL, confirmed: true)
    print("[PASS] TEST 5: wineserver -k clean shutdown & prefix cleanup")

    // TEST 7: Repeated initialization
    for iteration in 1...2 {
        let repURL = try prefixManager.createPrefix(named: "repeat-\(iteration)", for: descriptor)
        let repBoot = try await runtime.initializePrefix(at: repURL, timeout: 60.0)
        try assert(repBoot.exitCode == 0, "TEST 7 FAILED on iteration \(iteration)")
        _ = try await runtime.shutdownPrefix(at: repURL)
        try prefixManager.deletePrefix(at: repURL, confirmed: true)
        print("[PASS] TEST 7 (iteration \(iteration)): wineboot --init -> duration=\(String(format: "%.2fs", repBoot.duration))")
    }
}

func printJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(value)
    if let str = String(data: data, encoding: .utf8) {
        print(str)
    }
}

struct CLIDiagnosticsPayload: Encodable {
    let macOSVersion: String
    let hardwareArchitecture: String
    let physicalMemoryBytes: UInt64
    let availableDiskBytes: Int64
    let graphicsBackends: [GraphicsBackendDescriptor]
}

let args = Array(CommandLine.arguments.dropFirst())
if let subcommand = args.first(where: { !$0.hasPrefix("-") }) {
    do {
        switch subcommand {
        case "runtimes":
            let runtimes = await RuntimeDiscovery().discoverRuntimes()
            try printJSON(runtimes.map { [
                "id": $0.id,
                "name": $0.name,
                "version": $0.version,
                "arch": $0.binaryArchitecture.rawValue,
                "wineBinary": $0.wineBinaryURL.path
            ] })
        case "diagnostics":
            let env = EnvironmentAudit().collect()
            let backends = GraphicsBackendDiscovery().discoverBackends()
            try printJSON(CLIDiagnosticsPayload(
                macOSVersion: env.macOSVersion,
                hardwareArchitecture: env.hardwareArchitecture,
                physicalMemoryBytes: env.physicalMemoryBytes,
                availableDiskBytes: env.availableDiskBytes,
                graphicsBackends: backends
            ))
        case "apps":
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("WinCompat", isDirectory: true)
            let library = try ApplicationLibrary(databaseURL: appSupport.appendingPathComponent("library.sqlite"))
            let apps = try library.listApplications()
            try printJSON(apps)
        case "register":
            guard args.count >= 3 else {
                fputs("{\"error\":\"invalid_arguments\",\"message\":\"Usage: WinCompatRunner register <display-name> <relative-exe-path>\"}\n", stderr)
                exit(2)
            }
            let displayName = args[1]
            let relExePath = args[2]
            let runtimes = await RuntimeDiscovery().discoverRuntimes()
            guard let descriptor = runtimes.first else {
                fputs("{\"error\":\"runtime_missing\",\"message\":\"No compatible Wine runtime found\"}\n", stderr)
                exit(1)
            }
            let runtime = WineRuntime(descriptor: descriptor)
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("WinCompat", isDirectory: true)
            let prefixManager = PrefixManager(rootDirectory: appSupport.appendingPathComponent("Prefixes", isDirectory: true))
            let prefixURL = try prefixManager.createPrefix(named: "\(displayName)-Prefix", for: descriptor)
            _ = try await runtime.initializePrefix(at: prefixURL)
            let exeURL = prefixURL.appendingPathComponent(relExePath)
            guard FileManager.default.fileExists(atPath: exeURL.path) else {
                fputs("{\"error\":\"executable_missing\",\"message\":\"Executable not found at \(exeURL.path)\"}\n", stderr)
                exit(1)
            }
            let library = try ApplicationLibrary(databaseURL: appSupport.appendingPathComponent("library.sqlite"))
            let lifecycle = ApplicationLifecycleService(
                prefixManager: prefixManager,
                installerService: InstallerService(prefixManager: prefixManager),
                library: library
            )
            let app = try await lifecycle.registerApplication(
                displayName: displayName,
                sourcePath: exeURL.path,
                executableURL: exeURL,
                prefixURL: prefixURL,
                runtime: descriptor,
                graphicsBackend: .wined3d,
                architecture: .x64
            )
            try printJSON(app)
        case "app-info", "status", "launch", "terminate":
            guard args.count >= 2, let appID = UUID(uuidString: args[1]) else {
                fputs("{\"error\":\"invalid_arguments\",\"message\":\"Usage: WinCompatRunner \(subcommand) <application-uuid>\"}\n", stderr)
                exit(2)
            }
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("WinCompat", isDirectory: true)
            let library = try ApplicationLibrary(databaseURL: appSupport.appendingPathComponent("library.sqlite"))
            let apps = try library.listApplications()
            guard let app = apps.first(where: { $0.id == appID }) else {
                fputs("{\"error\":\"not_found\",\"message\":\"Application \(appID) not found\"}\n", stderr)
                exit(1)
            }
            if subcommand == "app-info" {
                try printJSON(app)
            } else if subcommand == "status" {
                let prefixManager = PrefixManager(rootDirectory: appSupport.appendingPathComponent("Prefixes", isDirectory: true))
                let prefixURL = resolvePrefixURL(for: app.prefixID, in: prefixManager.rootDirectory, manager: prefixManager)
                let prefixExists = FileManager.default.fileExists(atPath: prefixURL.path)
                try printJSON([
                    "applicationId": app.id.uuidString,
                    "status": app.status.rawValue,
                    "prefixExists": prefixExists ? "true" : "false"
                ])
            } else {
                let runtimes = await RuntimeDiscovery().discoverRuntimes()
                guard let descriptor = runtimes.first(where: { $0.id == app.runtimeID }) ?? runtimes.first else {
                    fputs("{\"error\":\"runtime_missing\",\"message\":\"No compatible Wine runtime found\"}\n", stderr)
                    exit(1)
                }
                let runtime = WineRuntime(descriptor: descriptor)
                let prefixManager = PrefixManager(rootDirectory: appSupport.appendingPathComponent("Prefixes", isDirectory: true))
                let prefixURL = resolvePrefixURL(for: app.prefixID, in: prefixManager.rootDirectory, manager: prefixManager)
                let lifecycle = ApplicationLifecycleService(
                    prefixManager: prefixManager,
                    installerService: InstallerService(prefixManager: prefixManager),
                    library: library
                )
                if subcommand == "launch" {
                    let result = try await lifecycle.launch(applicationID: appID, prefixURL: prefixURL, using: runtime, timeout: 60.0)
                    try printJSON([
                        "applicationId": appID.uuidString,
                        "exitCode": "\(result.exitCode)",
                        "status": result.exitCode == 0 ? "exited" : "failed"
                    ])
                } else {
                    let result = try await lifecycle.terminatePrefix(at: prefixURL, using: runtime)
                    try printJSON([
                        "applicationId": appID.uuidString,
                        "exitCode": "\(result.exitCode)",
                        "terminated": "true"
                    ])
                }
            }
        default:
            fputs("Unknown subcommand: \(subcommand). Supported: runtimes, diagnostics, apps, app-info, status, launch, terminate\n", stderr)
            exit(2)
        }
        exit(0)
    } catch {
        fputs("CLI ERROR: \(error)\n", stderr)
        exit(1)
    }
}

let unitOnly = CommandLine.arguments.contains("--unit-only")
do {
    try await runUnitTests()
    if !unitOnly {
        try await runIntegrationTests()
    }
    print("\nALL REQUESTED TESTS PASSED.")
} catch {
    fputs("TEST FAILURE: \(error)\n", stderr)
    exit(1)
}

private func resolvePrefixURL(for prefixID: UUID, in rootDirectory: URL, manager: PrefixManager) -> URL {
    let direct = rootDirectory.appendingPathComponent(prefixID.uuidString, isDirectory: true)
    if FileManager.default.fileExists(atPath: direct.path) {
        return direct
    }
    if let contents = try? FileManager.default.contentsOfDirectory(at: rootDirectory, includingPropertiesForKeys: nil) {
        for url in contents {
            if let meta = try? manager.loadMetadata(at: url), meta.id == prefixID {
                return url
            }
        }
    }
    return direct
}
