import Foundation

/// Persistent metadata stored inside each isolated Wine prefix to prevent cross-runtime corruption.
public struct PrefixMetadata: Sendable, Codable, Equatable {
    public let id: UUID
    public let name: String
    public let runtimeID: String
    public let runtimeVersion: String
    public let runtimeArchitecture: RuntimeBinaryArchitecture
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        runtimeID: String,
        runtimeVersion: String,
        runtimeArchitecture: RuntimeBinaryArchitecture,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.runtimeID = runtimeID
        self.runtimeVersion = runtimeVersion
        self.runtimeArchitecture = runtimeArchitecture
        self.createdAt = createdAt
    }
}
