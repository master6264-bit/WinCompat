# WinCompat

Native macOS (Apple Silicon) Windows application compatibility platform built with SwiftPM.

## Architecture
- **Core**: Runtime discovery (`RuntimeDiscovery`), prefix lifecycle (`PrefixManager`), process supervision (`ProcessSupervisor`), PE architecture inspection (`PEArchitectureInspector`), graphics backend discovery (`GraphicsBackendDiscovery`), SQLite application library (`ApplicationLibrary`), and installer/lifecycle services (`InstallerService`, `ApplicationLifecycleService`).
- **WinCompatRunner**: CLI test runner and JSON integration boundary (`runtimes`, `diagnostics`, `apps`).
- **WinCompatApp**: Native SwiftUI macOS application.

## Validated Host Baseline
- **OS / Hardware**: macOS on Apple Silicon (M4) with Rosetta 2 (`oahd`).
- **Wine Runtime**: `/opt/homebrew/bin/wine64` -> Apple Game Porting Toolkit 1.1 (`wine-7.7`, `x86_64` via Rosetta 2).
- **Graphics**: `GraphicsBackendDiscovery` probes `WineD3D` (built-in), `D3DMetal.framework` (Apple GPTK / Whisky), `DXMT`, `DXVK`/`MoltenVK`, and `vkd3d-proton`. Detection of a framework does not imply runtime DirectX compatibility; `D3DMetal.framework` is `x86_64` and requires an `x86_64` Wine host.

## Build & Test
```bash
swift build
swift test
swift test --filter CoreTests
```

## CLI JSON Interface
```bash
swift run WinCompatRunner runtimes
swift run WinCompatRunner diagnostics
swift run WinCompatRunner apps
```

## Security
- No proprietary Apple/GPTK binaries are bundled.
- Destructive prefix deletion requires explicit `confirmed: true`.
- `wineserver -k` targets only the prefix's `WINEPREFIX`.
