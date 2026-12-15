import Foundation

/// DirectX API levels that a graphics backend can translate.
public enum GraphicsAPI: String, Sendable, Codable, Equatable, CaseIterable {
    case dx8 = "dx8"
    case dx9 = "dx9"
    case dx10 = "dx10"
    case dx11 = "dx11"
    case dx12 = "dx12"
}

/// Supported graphics translation backend identifiers.
public enum GraphicsBackendKind: String, Sendable, Codable, Equatable, CaseIterable {
    case wined3d = "wined3d"
    case dxmt = "dxmt"
    case dxvk = "dxvk"
    case vkd3dProton = "vkd3d_proton"
    case d3dMetal = "d3dmetal"
}

/// Availability status of a graphics backend on the current host.
public enum GraphicsBackendStatus: String, Sendable, Codable, Equatable {
    case available = "available"
    case missing = "missing"
    case unsupported = "unsupported"
}

/// Metadata and availability for a graphics translation backend.
public struct GraphicsBackendDescriptor: Sendable, Codable, Equatable {
    public let kind: GraphicsBackendKind
    public let displayName: String
    public let supportedAPIs: [GraphicsAPI]
    public let status: GraphicsBackendStatus
    public let libraryPath: String?
    public let license: String
    public let notes: String

    public init(
        kind: GraphicsBackendKind,
        displayName: String,
        supportedAPIs: [GraphicsAPI],
        status: GraphicsBackendStatus,
        libraryPath: String?,
        license: String,
        notes: String
    ) {
        self.kind = kind
        self.displayName = displayName
        self.supportedAPIs = supportedAPIs
        self.status = status
        self.libraryPath = libraryPath
        self.license = license
        self.notes = notes
    }
}

/// Discovers installed graphics translation backends without modifying prefixes or bundling proprietary components.
public struct GraphicsBackendDiscovery: Sendable {
    public init() {}

    public func discoverBackends() -> [GraphicsBackendDescriptor] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path

        let d3dMetalPath = firstExistingPath([
            "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/external/D3DMetal.framework",
            "\(home)/Library/Application Support/com.isaacmarovitz.Whisky/Libraries/Wine/lib/external/D3DMetal.framework"
        ], fm: fm)

        let dxmtPath = firstExistingPath([
            "/opt/homebrew/opt/dxmt",
            "/usr/local/opt/dxmt",
            "\(home)/Library/Application Support/com.isaacmarovitz.Whisky/Libraries/DXMT"
        ], fm: fm)

        let dxvkPath = firstExistingPath([
            "/opt/homebrew/opt/dxvk",
            "/opt/homebrew/lib/libMoltenVK.dylib",
            "\(home)/Library/Application Support/com.isaacmarovitz.Whisky/Libraries/DXVK"
        ], fm: fm)

        let vkd3dPath = firstExistingPath([
            "/opt/homebrew/opt/vkd3d",
            "\(home)/Library/Application Support/com.isaacmarovitz.Whisky/Libraries/vkd3d-proton"
        ], fm: fm)

        return [
            GraphicsBackendDescriptor(
                kind: .wined3d,
                displayName: "WineD3D (Built-in)",
                supportedAPIs: [.dx8, .dx9, .dx10, .dx11],
                status: .available,
                libraryPath: nil,
                license: "LGPL-2.1",
                notes: "Built-in Wine OpenGL/Vulkan fallback. Safe default for non-3D apps."
            ),
            GraphicsBackendDescriptor(
                kind: .d3dMetal,
                displayName: "D3DMetal (Apple GPTK)",
                supportedAPIs: [.dx11, .dx12],
                status: d3dMetalPath != nil ? .available : .missing,
                libraryPath: d3dMetalPath,
                license: "Apple GPTK EULA (Proprietary)",
                notes: "User-installed Apple GPTK DirectX 11/12 to Metal translator."
            ),
            GraphicsBackendDescriptor(
                kind: .dxmt,
                displayName: "DXMT",
                supportedAPIs: [.dx10, .dx11],
                status: dxmtPath != nil ? .available : .missing,
                libraryPath: dxmtPath,
                license: "Open Source",
                notes: "Open-source Direct3D 10/11 to Metal translator (not bundled)."
            ),
            GraphicsBackendDescriptor(
                kind: .dxvk,
                displayName: "DXVK (via MoltenVK)",
                supportedAPIs: [.dx8, .dx9, .dx10, .dx11],
                status: dxvkPath != nil ? .available : .missing,
                libraryPath: dxvkPath,
                license: "zlib/libpng",
                notes: "DirectX 8-11 to Vulkan translation layer."
            ),
            GraphicsBackendDescriptor(
                kind: .vkd3dProton,
                displayName: "vkd3d-proton",
                supportedAPIs: [.dx12],
                status: vkd3dPath != nil ? .available : .missing,
                libraryPath: vkd3dPath,
                license: "LGPL-2.1",
                notes: "DirectX 12 to Vulkan translation layer."
            )
        ]
    }

    private func firstExistingPath(_ candidates: [String], fm: FileManager) -> String? {
        candidates.first { fm.fileExists(atPath: $0) }
    }
}
