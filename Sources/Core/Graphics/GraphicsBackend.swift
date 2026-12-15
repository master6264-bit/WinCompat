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
        let d3dMetalPath = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/external/D3DMetal.framework"
        let d3dMetalAvailable = fm.fileExists(atPath: d3dMetalPath)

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
                status: d3dMetalAvailable ? .available : .missing,
                libraryPath: d3dMetalAvailable ? d3dMetalPath : nil,
                license: "Apple GPTK EULA (Proprietary)",
                notes: "User-installed Apple GPTK DirectX 11/12 to Metal translator."
            ),
            GraphicsBackendDescriptor(
                kind: .dxmt,
                displayName: "DXMT",
                supportedAPIs: [.dx10, .dx11],
                status: .missing,
                libraryPath: nil,
                license: "Open Source",
                notes: "Open-source Direct3D 10/11 to Metal translator (not bundled)."
            ),
            GraphicsBackendDescriptor(
                kind: .dxvk,
                displayName: "DXVK (via MoltenVK)",
                supportedAPIs: [.dx8, .dx9, .dx10, .dx11],
                status: .missing,
                libraryPath: nil,
                license: "zlib/libpng",
                notes: "Direct3D 8-11 to Vulkan translator (requires MoltenVK)."
            ),
            GraphicsBackendDescriptor(
                kind: .vkd3dProton,
                displayName: "VKD3D-Proton",
                supportedAPIs: [.dx12],
                status: .unsupported,
                libraryPath: nil,
                license: "LGPL-2.1",
                notes: "Direct3D 12 to Vulkan; limited by MoltenVK extension coverage on macOS."
            )
        ]
    }
}
