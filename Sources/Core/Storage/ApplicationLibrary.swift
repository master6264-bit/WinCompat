import Foundation
import SQLite3

/// Lifecycle status of an installed Windows application in the WinCompat library.
public enum ApplicationStatus: String, Sendable, Codable, Equatable {
    case installed = "installed"
    case failed = "failed"
    case uninstalled = "uninstalled"
}

/// Persistent record of an application managed by WinCompat.
public struct InstalledApplication: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public var displayName: String
    public var sourcePath: String
    public var installedExecutablePath: String
    public var prefixID: UUID
    public var runtimeID: String
    public var runtimeVersion: String
    public var graphicsBackend: GraphicsBackendKind
    public let installedAt: Date
    public var lastLaunchedAt: Date?
    public var architecture: PEArchitecture
    public var launchArguments: [String]
    public var environmentOverrides: [String: String]
    public var status: ApplicationStatus

    public init(
        id: UUID = UUID(),
        displayName: String,
        sourcePath: String,
        installedExecutablePath: String,
        prefixID: UUID,
        runtimeID: String,
        runtimeVersion: String,
        graphicsBackend: GraphicsBackendKind = .wined3d,
        installedAt: Date = Date(),
        lastLaunchedAt: Date? = nil,
        architecture: PEArchitecture,
        launchArguments: [String] = [],
        environmentOverrides: [String: String] = [:],
        status: ApplicationStatus = .installed
    ) {
        self.id = id
        self.displayName = displayName
        self.sourcePath = sourcePath
        self.installedExecutablePath = installedExecutablePath
        self.prefixID = prefixID
        self.runtimeID = runtimeID
        self.runtimeVersion = runtimeVersion
        self.graphicsBackend = graphicsBackend
        self.installedAt = installedAt
        self.lastLaunchedAt = lastLaunchedAt
        self.architecture = architecture
        self.launchArguments = launchArguments
        self.environmentOverrides = environmentOverrides
        self.status = status
    }
}

/// Errors raised by `ApplicationLibrary`.
public enum LibraryDatabaseError: Error, LocalizedError, Sendable {
    case openFailed(String)
    case executionFailed(String)
    case prepareFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "Failed to open SQLite database: \(msg)"
        case .executionFailed(let msg): return "SQLite execution error: \(msg)"
        case .prepareFailed(let msg): return "SQLite prepare error: \(msg)"
        }
    }
}

/// SQLite-backed persistent application library with schema versioning and migrations.
public final class ApplicationLibrary: @unchecked Sendable {
    private var db: OpaquePointer?
    private let lock = NSLock()
    private static let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public init(databaseURL: URL) throws {
        let dir = databaseURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var handle: OpaquePointer?
        if sqlite3_open(databaseURL.path, &handle) != SQLITE_OK {
            let err = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(handle)
            throw LibraryDatabaseError.openFailed(err)
        }
        self.db = handle
        try migrate()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    /// Returns the current schema version recorded in `schema_migrations`.
    public func currentSchemaVersion() throws -> Int {
        try withLock {
            let sql = "SELECT COALESCE(MAX(version), 0) FROM schema_migrations;"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
                throw LibraryDatabaseError.prepareFailed(lastErrorMessage())
            }
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_step(stmt) == SQLITE_ROW else {
                return 0
            }
            return Int(sqlite3_column_int(stmt, 0))
        }
    }

    /// Inserts or updates an application record.
    public func upsert(_ app: InstalledApplication) throws {
        try withLock {
            let sql = """
            INSERT INTO applications (
                id, display_name, source_path, installed_executable_path, prefix_id,
                runtime_id, runtime_version, graphics_backend, installed_at, last_launched_at,
                architecture, launch_arguments_json, environment_overrides_json, status
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                display_name = excluded.display_name,
                source_path = excluded.source_path,
                installed_executable_path = excluded.installed_executable_path,
                prefix_id = excluded.prefix_id,
                runtime_id = excluded.runtime_id,
                runtime_version = excluded.runtime_version,
                graphics_backend = excluded.graphics_backend,
                last_launched_at = excluded.last_launched_at,
                architecture = excluded.architecture,
                launch_arguments_json = excluded.launch_arguments_json,
                environment_overrides_json = excluded.environment_overrides_json,
                status = excluded.status;
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
                throw LibraryDatabaseError.prepareFailed(lastErrorMessage())
            }
            defer { sqlite3_finalize(stmt) }

            let argsData = try JSONEncoder().encode(app.launchArguments)
            let argsJSON = String(data: argsData, encoding: .utf8) ?? "[]"
            let envData = try JSONEncoder().encode(app.environmentOverrides)
            let envJSON = String(data: envData, encoding: .utf8) ?? "{}"

            bindText(stmt, 1, app.id.uuidString)
            bindText(stmt, 2, app.displayName)
            bindText(stmt, 3, app.sourcePath)
            bindText(stmt, 4, app.installedExecutablePath)
            bindText(stmt, 5, app.prefixID.uuidString)
            bindText(stmt, 6, app.runtimeID)
            bindText(stmt, 7, app.runtimeVersion)
            bindText(stmt, 8, app.graphicsBackend.rawValue)
            sqlite3_bind_double(stmt, 9, app.installedAt.timeIntervalSince1970)
            if let last = app.lastLaunchedAt {
                sqlite3_bind_double(stmt, 10, last.timeIntervalSince1970)
            } else {
                sqlite3_bind_null(stmt, 10)
            }
            bindText(stmt, 11, app.architecture.rawValue)
            bindText(stmt, 12, argsJSON)
            bindText(stmt, 13, envJSON)
            bindText(stmt, 14, app.status.rawValue)

            guard sqlite3_step(stmt) == SQLITE_DONE else {
                throw LibraryDatabaseError.executionFailed(lastErrorMessage())
            }
        }
    }

    /// Lists all applications ordered by installation date descending.
    public func listApplications() throws -> [InstalledApplication] {
        try withLock {
            let sql = """
            SELECT id, display_name, source_path, installed_executable_path, prefix_id,
                   runtime_id, runtime_version, graphics_backend, installed_at, last_launched_at,
                   architecture, launch_arguments_json, environment_overrides_json, status
            FROM applications
            ORDER BY installed_at DESC;
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
                throw LibraryDatabaseError.prepareFailed(lastErrorMessage())
            }
            defer { sqlite3_finalize(stmt) }

            var results: [InstalledApplication] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let idStr = columnText(stmt, 0), let id = UUID(uuidString: idStr),
                      let prefixStr = columnText(stmt, 4), let prefixID = UUID(uuidString: prefixStr) else {
                    continue
                }
                let argsJSON = columnText(stmt, 11) ?? "[]"
                let envJSON = columnText(stmt, 12) ?? "{}"
                let args = (try? JSONDecoder().decode([String].self, from: Data(argsJSON.utf8))) ?? []
                let env = (try? JSONDecoder().decode([String: String].self, from: Data(envJSON.utf8))) ?? [:]
                let lastLaunched: Date? = sqlite3_column_type(stmt, 9) == SQLITE_NULL
                    ? nil
                    : Date(timeIntervalSince1970: sqlite3_column_double(stmt, 9))

                let app = InstalledApplication(
                    id: id,
                    displayName: columnText(stmt, 1) ?? "",
                    sourcePath: columnText(stmt, 2) ?? "",
                    installedExecutablePath: columnText(stmt, 3) ?? "",
                    prefixID: prefixID,
                    runtimeID: columnText(stmt, 5) ?? "",
                    runtimeVersion: columnText(stmt, 6) ?? "",
                    graphicsBackend: GraphicsBackendKind(rawValue: columnText(stmt, 7) ?? "wined3d") ?? .wined3d,
                    installedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 8)),
                    lastLaunchedAt: lastLaunched,
                    architecture: PEArchitecture(rawValue: columnText(stmt, 10) ?? "unknown") ?? .unknown,
                    launchArguments: args,
                    environmentOverrides: env,
                    status: ApplicationStatus(rawValue: columnText(stmt, 13) ?? "installed") ?? .installed
                )
                results.append(app)
            }
            return results
        }
    }

    /// Deletes an application record by ID.
    public func delete(id: UUID) throws {
        try withLock {
            let sql = "DELETE FROM applications WHERE id = ?;"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
                throw LibraryDatabaseError.prepareFailed(lastErrorMessage())
            }
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, 1, id.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else {
                throw LibraryDatabaseError.executionFailed(lastErrorMessage())
            }
        }
    }

    private func migrate() throws {
        try execute("""
        CREATE TABLE IF NOT EXISTS schema_migrations (
            version INTEGER PRIMARY KEY,
            applied_at REAL NOT NULL
        );
        """)

        let current = try currentSchemaVersion()
        if current < 1 {
            try execute("""
            CREATE TABLE IF NOT EXISTS applications (
                id TEXT PRIMARY KEY,
                display_name TEXT NOT NULL,
                source_path TEXT NOT NULL,
                installed_executable_path TEXT NOT NULL,
                prefix_id TEXT NOT NULL,
                runtime_id TEXT NOT NULL,
                runtime_version TEXT NOT NULL,
                graphics_backend TEXT NOT NULL,
                installed_at REAL NOT NULL,
                last_launched_at REAL,
                architecture TEXT NOT NULL,
                launch_arguments_json TEXT NOT NULL,
                environment_overrides_json TEXT NOT NULL,
                status TEXT NOT NULL
            );
            """)
            try execute("INSERT INTO schema_migrations (version, applied_at) VALUES (1, \(Date().timeIntervalSince1970));")
        }
    }

    private func execute(_ sql: String) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? lastErrorMessage()
            sqlite3_free(errMsg)
            throw LibraryDatabaseError.executionFailed(msg)
        }
    }

    private func bindText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String) {
        sqlite3_bind_text(stmt, index, value, -1, Self.sqliteTransient)
    }

    private func columnText(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        guard let cStr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: cStr)
    }

    private func lastErrorMessage() -> String {
        db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
    }

    private func withLock<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
