import Foundation
import OSLog

/// Unified Logging wrapper for supervised Wine/runtime subprocesses.
public struct ProcessLogger: Sendable {
    private let logger: Logger

    public init(subsystem: String = "com.wincompat.core", category: String = "ProcessSupervisor") {
        self.logger = Logger(subsystem: subsystem, category: category)
    }

    public func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    public func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }
}
