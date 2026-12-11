# WinCompat

Native Apple Silicon macOS compatibility layer for running Windows applications and games.

## Phase 4 Status: Runtime Proof of Concept

This repository currently implements **Phase 4 (Runtime Proof of Concept)**:
- `RuntimeDiscovery`: Locates Wine installations, detects Mach-O binary architecture (`arm64` / `x86_64` / `universal`), and queries Wine version.
- `ProcessSupervisor`: Launches isolated subprocesses without shell interpolation, captures stdout/stderr, enforces timeouts, and terminates process trees cleanly.
- `PrefixManager`: Creates isolated Wine prefixes with `.wincompat-prefix.json` metadata to prevent cross-runtime prefix corruption, and requires explicit confirmation for deletion.
- `PEArchitectureInspector`: Parses Windows PE headers (`MZ` / `PE\0\0` / `Machine`) to detect `x86`, `x86_64`, and `arm64` binaries safely.

## Building & Testing

```bash
swift build --build-system native
swift test --build-system native
```
