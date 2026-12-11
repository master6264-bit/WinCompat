import Foundation

/// Concrete `RuntimeProvider` backed by a Wine distribution.
public struct WineRuntime: RuntimeProvider {
    public let descriptor: RuntimeDescriptor
    private let supervisor: ProcessSupervisor

    public init(descriptor: RuntimeDescriptor, supervisor: ProcessSupervisor = ProcessSupervisor()) {
        self.descriptor = descriptor
        self.supervisor = supervisor
    }

    public func initializePrefix(at prefixURL: URL, timeout: TimeInterval = 60.0) async throws -> ProcessResult {
        let env = baseEnvironment(for: prefixURL)
        return try await supervisor.run(
            executableURL: descriptor.wineBinaryURL,
            arguments: ["wineboot", "--init"],
            environment: env,
            timeout: timeout
        )
    }

    public func runExecutable(
        _ executableURL: URL,
        arguments: [String] = [],
        inPrefix prefixURL: URL,
        timeout: TimeInterval? = nil
    ) async throws -> ProcessResult {
        let env = baseEnvironment(for: prefixURL)
        let allArgs = [executableURL.standardizedFileURL.path] + arguments
        return try await supervisor.run(
            executableURL: descriptor.wineBinaryURL,
            arguments: allArgs,
            environment: env,
            currentDirectoryURL: executableURL.deletingLastPathComponent(),
            timeout: timeout
        )
    }

    public func shutdownPrefix(at prefixURL: URL) async throws -> ProcessResult {
        guard let wineserver = descriptor.wineserverBinaryURL else {
            return ProcessResult(
                executablePath: "",
                arguments: ["-k"],
                exitCode: 0,
                stdout: "",
                stderr: "No wineserver binary configured.",
                duration: 0
            )
        }
        let env = baseEnvironment(for: prefixURL)
        return try await supervisor.run(
            executableURL: wineserver,
            arguments: ["-k"],
            environment: env,
            timeout: 15.0
        )
    }

    private func baseEnvironment(for prefixURL: URL) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["WINEPREFIX"] = prefixURL.standardizedFileURL.path
        // Suppress GUI crash dialogs and unnecessary debug noise during headless/PoC runs.
        env["WINEDEBUG"] = env["WINEDEBUG"] ?? "-all"
        env["DISPLAY"] = env["DISPLAY"] ?? ""
        return env
    }
}
