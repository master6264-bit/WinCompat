# Production Architecture Decision (Phase 4.2B)

## Recommendation: Provider-Based Hybrid Architecture

WinCompat should adopt a **provider-based runtime architecture** with:
1. **Default Runtime**: `x86_64` Wine running under Rosetta 2 (proven in Phase 4.2B via `wine-7.7 (Game Porting Toolkit 1.1)`).
2. **Pluggable `RuntimeProvider`s**: Support multiple independently installable Wine distributions (Wine Stable/Devel, WineCX/CrossOver-derived, GPTK) without hardcoding a single binary path.
3. **Pluggable `GraphicsBackend`s**: Allow per-prefix selection between WineD3D (built-in), DXMT (open-source D3D10/11→Metal), DXVK+MoltenVK (open-source D3D8–11→Vulkan→Metal), and D3DMetal (user-supplied GPTK).
4. **Optional VM Fallback**: Reserve Apple `Virtualization.framework` (Windows 11 ARM64) as an explicit fallback for software incompatible with Wine, never as the default.

## What Is Proven vs. Speculative

- **Proven**:
  - `x86_64` Wine (`wine-7.7 (Game Porting Toolkit 1.1)`) executes on macOS 27.3 Apple Silicon via Rosetta 2.
  - Isolated prefix creation (`wineboot --init`, ~18s, ~338 MB disk), x86 PE (`syswow64/cmd.exe`), x64 PE (`system32/cmd.exe`), official Windows installer (`7z2409-x64.exe /S`), installed x64 app (`7z.exe`), and clean `wineserver -k` shutdown all succeed with exit code `0`.
  - `ProcessSupervisor` safely executes subprocesses with argument arrays, timeouts, and zero leaked processes.
- **Speculative / Unverified**:
  - `Wine Devel.app` 11.23 execution (blocked by Gatekeeper: unsigned + quarantined).
  - 3D/DirectX game rendering and frame-time benchmarks under DXMT, DXVK, or D3DMetal.
  - ARM64-native Wine executing x86/x64 PE binaries on macOS.
