import Foundation

/// Represents a discovered Windows executable candidate inside an isolated prefix.
public struct ExecutableCandidate: Sendable, Equatable {
    public let url: URL
    public let relativePath: String
    public let architecture: PEArchitecture

    public init(url: URL, relativePath: String, architecture: PEArchitecture) {
        self.url = url
        self.relativePath = relativePath
        self.architecture = architecture
    }
}

/// Discovers likely application executables inside an isolated Wine prefix while excluding system/uninstaller binaries.
public struct ExecutableDiscovery: Sendable {
    private let peInspector: PEArchitectureInspector

    private static let excludedFilenames: Set<String> = [
        "uninstall.exe", "unins000.exe", "uninst.exe",
        "setup.exe", "install.exe", "crashhandler.exe",
        "crashreporter.exe", "vc_redist.x64.exe", "vc_redist.x86.exe"
    ]

    public init(peInspector: PEArchitectureInspector = PEArchitectureInspector()) {
        self.peInspector = peInspector
    }

    /// Searches `drive_c/Program Files` and `drive_c/Program Files (x86)` inside `prefixURL`.
    public func discoverCandidates(inPrefix prefixURL: URL) -> [ExecutableCandidate] {
        let driveC = prefixURL.standardizedFileURL.appendingPathComponent("drive_c", isDirectory: true)
        let searchRoots = [
            driveC.appendingPathComponent("Program Files", isDirectory: true),
            driveC.appendingPathComponent("Program Files (x86)", isDirectory: true)
        ]

        var candidates: [ExecutableCandidate] = []
        let fm = FileManager.default

        for root in searchRoots where fm.fileExists(atPath: root.path) {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for case let fileURL as URL in enumerator {
                guard fileURL.pathExtension.lowercased() == "exe" else { continue }
                let filename = fileURL.lastPathComponent.lowercased()
                if Self.excludedFilenames.contains(filename) { continue }
                if filename.contains("unins") || filename.contains("crash") { continue }

                guard let arch = try? peInspector.inspect(fileAt: fileURL) else { continue }
                let relPath = fileURL.path.replacingOccurrences(of: prefixURL.standardizedFileURL.path + "/", with: "")
                candidates.append(ExecutableCandidate(url: fileURL, relativePath: relPath, architecture: arch))
            }
        }

        return candidates.sorted { $0.relativePath < $1.relativePath }
    }
}
