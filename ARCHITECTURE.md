# Architecture — WinCompat (Phase 4)

## Design Principles

1. **Runtime Isolation:** All Wine and Windows processes run in supervised `Foundation.Process` subprocesses managed by `ProcessSupervisor` (an `actor`), completely decoupled from any future SwiftUI interface.
2. **No Shell Interpolation:** Subprocesses are invoked with explicit `executableURL` and `[String]` argument arrays.
3. **Strict Prefix Isolation:** Each prefix stores `.wincompat-prefix.json` recording `runtimeID`, `runtimeVersion`, and `runtimeArchitecture`. `PrefixManager.validateCompatibility` blocks launching a prefix with a mismatched runtime.
4. **ARM64-First Runtime Selection:** `RuntimeDiscovery` prioritizes modern WineHQ macOS builds (`/Applications/Wine Stable.app/Contents/Resources/wine/bin/wine`, LGPL-2.1, free and open-source) over legacy `x86_64` Wine 7.7.

## Module Layout

- `Sources/Core/Runtime/`: `RuntimeProvider`, `WineRuntime`, `RuntimeDiscovery`
- `Sources/Core/Process/`: `ProcessSupervisor`, `ProcessResult`, `ProcessLogger`
- `Sources/Core/Prefix/`: `PrefixManager`, `PrefixMetadata`
- `Sources/Core/Diagnostics/`: `PEArchitectureInspector`, `EnvironmentAudit`
- `Tests/CoreTests/`: Unit tests for PE parsing, prefix isolation, and `ProcessSupervisor`
- `Tests/RuntimeIntegrationTests/`: End-to-end runtime discovery, `wineboot --init`, `cmd.exe` execution, `wineserver -k`, and repeated initialization tests.
