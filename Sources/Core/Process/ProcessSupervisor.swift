import Foundation

/// Errors raised by `ProcessSupervisor`.
public enum ProcessSupervisorError: Error, LocalizedError, Sendable {
    case executableNotFound(String)
    case launchFailed(String)
    case timedOut(TimeInterval)

    public var errorDescription: String? {
        switch self {
        case .executableNotFound(let path):
            return "Executable not found or not executable: \(path)"
        case .launchFailed(let reason):
            return "Failed to launch subprocess: \(reason)"
        case .timedOut(let seconds):
            return "Subprocess timed out after \(seconds) seconds."
        }
    }
}

/// Safely launches, monitors, and terminates isolated subprocesses without shell interpolation.
public actor ProcessSupervisor {
    private let logger: ProcessLogger
    private var activeProcesses: [Int32: Process] = [:]

    public init(logger: ProcessLogger = ProcessLogger()) {
        self.logger = logger
    }

    /// Runs an executable with explicit arguments and environment, capturing stdout/stderr.
    public func run(
        executableURL: URL,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        currentDirectoryURL: URL? = nil,
        timeout: TimeInterval? = nil
    ) async throws -> ProcessResult {
        let path = executableURL.standardizedFileURL.path
        guard FileManager.default.isExecutableFile(atPath: path) else {
            throw ProcessSupervisorError.executableNotFound(path)
        }

        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        if let environment {
            process.environment = environment
        }
        if let currentDirectoryURL {
            process.currentDirectoryURL = currentDirectoryURL
        }

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let startTime = Date()
        logger.info("Launching: \(path) \(arguments.joined(separator: " "))")

        do {
            try process.run()
        } catch {
            throw ProcessSupervisorError.launchFailed(error.localizedDescription)
        }

        let pid = process.processIdentifier
        activeProcesses[pid] = process

        let stdoutTask = Task.detached {
            stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        }
        let stderrTask = Task.detached {
            stderrPipe.fileHandleForReading.readDataToEndOfFile()
        }

        var wasTerminated = false

        let terminationTask = Task {
            await withCheckedContinuation { continuation in
                process.terminationHandler = { _ in
                    continuation.resume()
                }
            }
        }

        if let timeout {
            let timeoutTask = Task {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if process.isRunning {
                    wasTerminated = true
                    self.terminateProcess(process)
                }
            }
            await terminationTask.value
            timeoutTask.cancel()
        } else {
            await withTaskCancellationHandler {
                await terminationTask.value
            } onCancel: {
                wasTerminated = true
                if process.isRunning {
                    process.terminate()
                }
            }
        }

        activeProcesses.removeValue(forKey: pid)

        let stdoutData = await stdoutTask.value
        let stderrData = await stderrTask.value
        let stdoutString = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderrString = String(data: stderrData, encoding: .utf8) ?? ""
        let duration = Date().timeIntervalSince(startTime)

        logger.info("Exited pid=\(pid) code=\(process.terminationStatus) duration=\(String(format: "%.2fs", duration))")

        if wasTerminated && timeout != nil {
            throw ProcessSupervisorError.timedOut(timeout!)
        }

        return ProcessResult(
            executablePath: path,
            arguments: arguments,
            exitCode: process.terminationStatus,
            stdout: stdoutString,
            stderr: stderrString,
            duration: duration,
            wasTerminated: wasTerminated
        )
    }

    /// Terminates all currently tracked subprocesses.
    public func terminateAll() {
        for (_, process) in activeProcesses where process.isRunning {
            terminateProcess(process)
        }
        activeProcesses.removeAll()
    }

    public var activeProcessCount: Int {
        activeProcesses.count
    }

    private nonisolated func terminateProcess(_ process: Process) {
        process.terminate()
        let pid = process.processIdentifier
        // Give the process a brief grace period before SIGKILL.
        DispatchQueue.global().asyncAfter(deadline: .now() + 2.0) {
            if process.isRunning {
                kill(pid, SIGKILL)
            }
        }
    }
}
