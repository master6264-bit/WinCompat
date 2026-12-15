# Runtime Comparison (Phase 4.2B)

This document compares Wine and alternative compatibility runtimes for WinCompat on Apple Silicon (macOS 27.3, Apple M4, 16 GB unified memory, Rosetta 2 active).

Status labels:
- **VERIFIED**: Directly executed and tested on this machine.
- **DOCUMENTED**: Established from official documentation/source inspection, not locally executed.
- **UNVERIFIED**: Claimed or plausible, not tested on this machine.
- **UNSUPPORTED**: Not supported on macOS / Apple Silicon for the target workload.

## Comparison Table

| Runtime | Native Architecture | x86 PE | x64 PE | WoW64 | Maintenance | License |
|---|---|---|---|---|---|---|
| **Wine 7.7 (GPTK 1.1)** (`/opt/homebrew/bin/wine64`) | `x86_64` (Rosetta 2) | **VERIFIED** (`syswow64/cmd.exe`, `7z2409-x64.exe` PE32 installer) | **VERIFIED** (`system32/cmd.exe`, `7z.exe` PE32+) | **VERIFIED** (32-bit + 64-bit) | Frozen (Apple GPTK 1.1 base) | LGPL-2.1 (Wine); Apple GPTK EULA for D3DMetal |
| **Wine Devel 11.23** (`gcenx/wine/wine@devel`) | `x86_64` (Rosetta 2) | **BLOCKED** (Gatekeeper: `rejected (source=no usable signature)`) | **BLOCKED** (Gatekeeper) | **DOCUMENTED** (WoW64 mode in Wine 9+) | Active (`gcenx/macOS_Wine_builds`) | LGPL-2.1 |
| **Upstream Wine ARM64** | `arm64` (macOS) | **UNVERIFIED** (requires Box86/FEX/WoW64) | **UNVERIFIED** (no native x64→arm64 JIT in upstream Wine on macOS) | **DOCUMENTED** (ARM64EC / WoW64 in progress upstream, primarily Linux/Windows) | Active (WineHQ) | LGPL-2.1 |
| **WineCX / CrossOver** | `x86_64` (Rosetta 2) | **DOCUMENTED** | **DOCUMENTED** | **DOCUMENTED** | Active (CodeWeavers) | LGPL-2.1 (WineCX source); Proprietary (CrossOver UI/packaging) |
| **Whisky 2.3.5** (installed) | `arm64` SwiftUI wrapper + `x86_64` Wine/GPTK | **DOCUMENTED** (via bundled GPTK/Wine) | **DOCUMENTED** (via bundled GPTK/Wine) | **DOCUMENTED** | **Unmaintained / Archived** (upstream Whisky maintenance ceased) | GPL-3.0 (app); LGPL-2.1 (Wine) |
| **QEMU / UTM** | `arm64` | **DOCUMENTED** (slow TCG emulation for x86) | **DOCUMENTED** (slow TCG emulation for x64) | N/A (full Windows OS) | Active | GPL-2.0 (QEMU) / Apache-2.0 (UTM) |
| **Apple Virtualization.framework** | `arm64` | **DOCUMENTED** (via Windows 11 ARM64 Prism) | **DOCUMENTED** (via Windows 11 ARM64 Prism) | N/A (full Windows 11 ARM64) | Active (Apple) | Proprietary macOS SDK |

## Key Findings

1. **No production-ready ARM64-native Wine runtime currently executes x86/x64 Windows PE binaries on macOS without x86_64 translation.**
   - Upstream Wine ARM64 on macOS can target ARM64 PE binaries, but x86/x64 Windows applications still require either Rosetta 2 (running `x86_64` Wine) or an x86-to-ARM64 emulator (e.g., FEX/Box64, which is primarily Linux-focused).
2. **`x86_64` Wine under Rosetta 2 is proven on this machine.**
   - `/opt/homebrew/bin/wine64` (`wine-7.7 (Game Porting Toolkit 1.1)`) executed `wineboot --init`, 32-bit `cmd.exe`, 64-bit `cmd.exe`, the official 7-Zip x64 installer (`7z2409-x64.exe`), and installed `7z.exe` with exit code `0`.
3. **Code signing & Gatekeeper are hard blockers for distribution.**
   - `gcenx/wine/wine@devel` (`Wine Devel.app` 11.23) is unsigned (`code object is not signed at all`) and quarantined, causing `spctl --assess` to reject it and blocking execution.
4. **Virtualization (UTM / Virtualization.framework) is a fallback, not a default.**
   - Running Windows 11 ARM64 in a VM incurs multi-GB RAM overhead (4–8 GB on a 16 GB Mac) and lacks DirectX 11/12 parity for gaming, making it suitable only as a fallback for apps that require a full Windows kernel.
