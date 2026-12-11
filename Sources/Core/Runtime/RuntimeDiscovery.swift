import Foundation

/// Discovers and validates Wine runtime installations on macOS.
public struct RuntimeDiscovery: Sendable {
    private let supervisor: ProcessSupervisor

    public init(supervisor: ProcessSupervisor = ProcessSupervisor()) {
        self.supervisor = supervisor
    }

    /// Standard search locations for Wine on macOS, ordered by preference.
    public static let defaultCandidatePaths: [String] = [
        "/Applications/Wine Stable.app/Contents/Resources/wine/bin/wine",
        "/Applications/Wine Devel.app/Contents/Resources/wine/bin/wine",
        "/Applications/Wine Staging.app/Contents/Resources/wine/bin/wine",
        "/opt/homebrew/bin/wine",
        "/usr/local/bin/wine"
    ]

    /// Discovers all valid Wine runtimes from `candidatePaths`.
    public func discoverRuntimes(candidatePaths: [String] = defaultCandidatePaths) async -> [RuntimeDescriptor] {
        var results: [RuntimeDescriptor] = []
        let fm = FileManager.default

        for path in candidatePaths {
            let wineURL = URL(fileURLWithPath: path).standardizedFileURL
            guard fm.isExecutableFile(atPath: wineURL.path) else { continue }

            let binDir = wineURL.deletingLastPathComponent()
            let wineserverURL = binDir.appendingPathComponent("wineserver")
            let winebootURL = binDir.appendingPathComponent("wineboot")

            let arch = await detectBinaryArchitecture(at: wineURL)
            let version = await detectWineVersion(at: wineURL)

            let descriptor = RuntimeDescriptor(
                id: "wine-\(arch.rawValue)-\(version)",
                name: "Wine",
                version: version,
                binaryArchitecture: arch,
                wineBinaryURL: wineURL,
                wineserverBinaryURL: fm.isExecutableFile(atPath: wineserverURL.path) ? wineserverURL : nil,
                winebootBinaryURL: fm.isExecutableFile(atPath: winebootURL.path) ? winebootURL : nil
            )
            results.append(descriptor)
        }

        return results
    }

    /// Inspects Mach-O architecture using `/usr/bin/file`.
    public func detectBinaryArchitecture(at url: URL) async -> RuntimeBinaryArchitecture {
        let fileTool = URL(fileURLWithPath: "/usr/bin/file")
        guard let result = try? await supervisor.run(
            executableURL: fileTool,
            arguments: ["-b", url.standardizedFileURL.path],
            timeout: 5.0
        ), result.succeeded else {
            return .unknown
        }

        let output = result.stdout.lowercased()
        if output.contains("universal binary") || (output.contains("arm64") && output.contains("x86_64")) {
            return .universal
        } else if output.contains("arm64") {
            return .arm64
        } else if output.contains("x86_64") {
            return .x86_64
        }
        return .unknown
    }

    /// Queries `wine --version`.
    public func detectWineVersion(at url: URL) async -> String {
        guard let result = try? await supervisor.run(
            executableURL: url,
            arguments: ["--version"],
            timeout: 10.0
        ), result.succeeded else {
            return "unknown"
        }
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
