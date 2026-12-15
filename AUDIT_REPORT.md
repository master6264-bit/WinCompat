# WinCompat Architecture & Security Audit (Phase 4.2B)

## Strengths
- **No shell interpolation**: `ProcessSupervisor` executes `Foundation.Process` with explicit `executableURL` and `arguments: [String]`.
- **Prefix isolation**: `PrefixManager` records `PrefixMetadata` (runtime ID, version, architecture) and rejects mismatched runtimes (`PrefixError.runtimeMismatch`).
- **Safe deletion**: `PrefixManager.deletePrefix` requires `confirmed: true`.

## Identified Weaknesses & Technical Debt
1. **`RuntimeDiscovery.defaultCandidatePaths` is incomplete**: Does not include `/opt/homebrew/bin/wine64` (GPTK 1.1).
2. **`RuntimeDiscovery` does not filter Gatekeeper-blocked runtimes**: If `wine --version` times out or is blocked by Gatekeeper, `discoverRuntimes()` still returns the descriptor with `version = "unknown"` instead of marking it invalid/blocked.
3. **SwiftPM `swift test` incompatibility with CLT-only hosts**: `CoreTests` and `RuntimeIntegrationTests` import `Testing`, which is unavailable without full `Xcode.app`. `WinCompatRunner` is required on CLT-only machines.
4. **No `GraphicsBackend` abstraction yet**: Graphics backend selection (WineD3D, DXMT, DXVK, D3DMetal) is not yet modeled in `Core`.
5. **No `InstallerService` / archive extraction**: Untrusted installer and archive handling is not yet implemented.
