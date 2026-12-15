import Foundation

/// Discovers and validates Wine runtime installations on macOS without launching blocked binaries.
public struct RuntimeDiscovery: Sendable {
    private let supervisor: ProcessSupervisor

    public init(supervisor: ProcessSupervisor = ProcessSupervisor()) {
        self.supervisor = supervisor
    }

    /// Standard search locations for Wine on macOS, ordered by preference.
    public static let defaultCandidatePaths: [String] = [
        "/opt/homebrew/bin/wine64",
        "/opt/homebrew/bin/wine",
        "/usr/local/bin/wine64",
        "/usr/local/bin/wine",
        "/Applications/Wine Stable.app/Contents/Resources/wine/bin/wine",
        "/Applications/Wine Devel.app/Contents/Resources/wine/bin/wine",
        "/Applications/Wine Staging.app/Contents/Resources/wine/bin/wine"
    ]

    /// Discovers and validates all candidate paths, returning structured validation results.
    public func validateRuntimes(candidatePaths: [String] = defaultCandidatePaths) async -> [RuntimeValidationResult] {
        var results: [RuntimeValidationResult] = []
        for path in candidatePaths {
            let validation = await validateRuntime(at: path)
            results.append(validation)
        }
        return results
    }

    /// Discovers only available, executable Wine runtimes.
    public func discoverRuntimes(candidatePaths: [String] = defaultCandidatePaths) async -> [RuntimeDescriptor] {
        let validations = await validateRuntimes(candidatePaths: candidatePaths)
        return validations.compactMap { $0.status == .available ? $0.descriptor : nil }
    }

    /// Validates a single runtime candidate path safely.
    public func validateRuntime(at candidatePath: String) async -> RuntimeValidationResult {
        let fm = FileManager.default
        let candidateURL = URL(fileURLWithPath: candidatePath).standardizedFileURL
        let resolvedURL = candidateURL.resolvingSymlinksInPath()

        guard fm.fileExists(atPath: resolvedURL.path) else {
            return RuntimeValidationResult(
                descriptor: nil,
                candidatePath: candidatePath,
                resolvedPath: resolvedURL.path,
                status: .missing,
                requiresRosetta: false,
                reason: "Executable not found at \(resolvedURL.path)"
            )
        }

        guard fm.isExecutableFile(atPath: resolvedURL.path) else {
            return RuntimeValidationResult(
                descriptor: nil,
                candidatePath: candidatePath,
                resolvedPath: resolvedURL.path,
                status: .invalid,
                requiresRosetta: false,
                reason: "File exists but is not executable: \(resolvedURL.path)"
            )
        }

        let arch = await detectBinaryArchitecture(at: resolvedURL)
        if arch == .unknown {
            return RuntimeValidationResult(
                descriptor: nil,
                candidatePath: candidatePath,
                resolvedPath: resolvedURL.path,
                status: .invalid,
                requiresRosetta: false,
                reason: "Unrecognized binary architecture at \(resolvedURL.path)"
            )
        }

        let requiresRosetta = (arch == .x86_64)
        let binDir = resolvedURL.deletingLastPathComponent()
        let wineserverURL = binDir.appendingPathComponent("wineserver")
        let winebootURL = binDir.appendingPathComponent("wineboot")

        var missingDeps: [String] = []
        if !fm.isExecutableFile(atPath: wineserverURL.path) {
            missingDeps.append("wineserver")
        }

        // Check Gatekeeper / quarantine on enclosing .app bundle BEFORE launching the binary.
        if let appBundleURL = enclosingAppBundle(for: resolvedURL) {
            if await isGatekeeperBlocked(appBundleURL: appBundleURL) {
                return RuntimeValidationResult(
                    descriptor: nil,
                    candidatePath: candidatePath,
                    resolvedPath: resolvedURL.path,
                    status: .blocked,
                    requiresRosetta: requiresRosetta,
                    missingDependencies: missingDeps,
                    reason: "Blocked by macOS Gatekeeper (unsigned or quarantined): \(appBundleURL.path)"
                )
            }
        }

        let version = await detectWineVersion(at: resolvedURL)
        if version == "unknown" {
            return RuntimeValidationResult(
                descriptor: nil,
                candidatePath: candidatePath,
                resolvedPath: resolvedURL.path,
                status: .requiresAttention,
                requiresRosetta: requiresRosetta,
                missingDependencies: missingDeps,
                reason: "Runtime failed to report version or timed out."
            )
        }

        let descriptor = RuntimeDescriptor(
            id: "wine-\(arch.rawValue)-\(sanitizedIDComponent(version))",
            name: "Wine",
            version: version,
            binaryArchitecture: arch,
            supportedPEArchitectures: [.x86, .x64],
            requiresRosetta: requiresRosetta,
            wineBinaryURL: resolvedURL,
            wineserverBinaryURL: fm.isExecutableFile(atPath: wineserverURL.path) ? wineserverURL : nil,
            winebootBinaryURL: fm.isExecutableFile(atPath: winebootURL.path) ? winebootURL : nil
        )

        return RuntimeValidationResult(
            descriptor: descriptor,
            candidatePath: candidatePath,
            resolvedPath: resolvedURL.path,
            status: .available,
            requiresRosetta: requiresRosetta,
            missingDependencies: missingDeps,
            reason: "Verified executable runtime (\(version))."
        )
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

    private func enclosingAppBundle(for url: URL) -> URL? {
        var current = url.deletingLastPathComponent()
        while current.path != "/" {
            if current.pathExtension == "app" {
                return current
            }
            current = current.deletingLastPathComponent()
        }
        return nil
    }

    private func isGatekeeperBlocked(appBundleURL: URL) async -> Bool {
        let spctl = URL(fileURLWithPath: "/usr/sbin/spctl")
        guard let result = try? await supervisor.run(
            executableURL: spctl,
            arguments: ["--assess", "--type", "execute", appBundleURL.path],
            timeout: 5.0
        ) else {
            return false
        }
        if result.exitCode != 0 {
            let combined = (result.stdout + "\n" + result.stderr).lowercased()
            if combined.contains("rejected") || combined.contains("no usable signature") {
                return true
            }
        }
        return false
    }

    private func sanitizedIDComponent(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        return value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }.reduce("", { $0 + String($1) })
    }
}
