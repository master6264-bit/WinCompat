# Phase 4.1 Self-Audit & Investigation Report

## 1. Evidence-Based Diagnosis
- **Wine Binary Architecture:** Inspected `/Applications/Wine Devel.app/Contents/Resources/wine/bin/wine` (WineHQ-devel `11.23`) with `file` and `lipo -info`: it is a **non-fat `x86_64` Mach-O** executable (runs via Rosetta 2, not ARM64-native).
- **Root Cause of Execution Failure:** `xattr -l "/Applications/Wine Devel.app"` confirms `com.apple.quarantine` is set. Running `wineboot --init` exits immediately with **exit code `9` (`SIGKILL`)** from macOS Gatekeeper/AMFI, and `wine --version` fails for the same reason (causing `RuntimeDiscovery` to report `version=unknown`).
- **Security Compliance:** Gatekeeper quarantine was **not** removed or bypassed (`xattr -d` / `spctl --master-disable` / `sudo` were not used).

## 2. Runtime Comparison (Apple Silicon)
| Candidate | Arch | WoW64 | License | Status on Host |
| :--- | :--- | :--- | :--- | :--- |
| `gcenx/wine/wine@devel` (11.23) | `x86_64` (Rosetta 2) | Yes | LGPL-2.1 | Installed at `/Applications/Wine Devel.app` (awaiting Gatekeeper approval) |
| `gcenx/wine/wine-stable` (11.0_1) | `x86_64` (Rosetta 2) | Yes | LGPL-2.1 | Uninstalled (cask symlink conflict) |
| Legacy `wine-7.7` (GPTK 1.1) | `x86_64` (Rosetta 2) | No | Mixed | Preserved untouched at `/opt/homebrew/bin/wine64` |

## 3. Recommended Production Candidate
`gcenx/wine/wine@devel` (`11.23`) is the recommended initial candidate once approved by the user in **System Settings → Privacy & Security**, due to its modern WoW64 support, LGPL-2.1 licensing, and active maintenance.
