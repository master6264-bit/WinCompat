import Foundation

/// Snapshot of host macOS environment capabilities relevant to Windows compatibility.
public struct HostEnvironmentReport: Sendable, Equatable {
    public let macOSVersion: String
    public let hardwareArchitecture: String
    public let physicalMemoryBytes: UInt64
    public let availableDiskBytes: Int64

    public init(
        macOSVersion: String,
        hardwareArchitecture: String,
        physicalMemoryBytes: UInt64,
        availableDiskBytes: Int64
    ) {
        self.macOSVersion = macOSVersion
        self.hardwareArchitecture = hardwareArchitecture
        self.physicalMemoryBytes = physicalMemoryBytes
        self.availableDiskBytes = availableDiskBytes
    }
}

/// Collects read-only host environment diagnostics.
public struct EnvironmentAudit: Sendable {
    public init() {}

    public func collect() -> HostEnvironmentReport {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let memory = ProcessInfo.processInfo.physicalMemory

        #if arch(arm64)
        let arch = "arm64"
        #elseif arch(x86_64)
        let arch = "x86_64"
        #else
        let arch = "unknown"
        #endif

        let availableDisk: Int64
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let free = attrs[.systemFreeSize] as? NSNumber {
            availableDisk = free.int64Value
        } else {
            availableDisk = -1
        }

        return HostEnvironmentReport(
            macOSVersion: osVersion,
            hardwareArchitecture: arch,
            physicalMemoryBytes: memory,
            availableDiskBytes: availableDisk
        )
    }
}
