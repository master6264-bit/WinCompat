import Foundation

/// Result of a supervised subprocess execution.
public struct ProcessResult: Sendable, Equatable {
    public let executablePath: String
    public let arguments: [String]
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
    public let duration: TimeInterval
    public let wasTerminated: Bool

    public var succeeded: Bool {
        exitCode == 0 && !wasTerminated
    }

    public init(
        executablePath: String,
        arguments: [String],
        exitCode: Int32,
        stdout: String,
        stderr: String,
        duration: TimeInterval,
        wasTerminated: Bool = false
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.duration = duration
        self.wasTerminated = wasTerminated
    }
}
