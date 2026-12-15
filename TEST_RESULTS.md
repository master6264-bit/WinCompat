# WinCompat Test Results (Phase 4.2B)

**Host:** Apple M4 MacBook Air, 16 GB unified memory, macOS 27.3 (`26C5056a`), `arm64`, Rosetta 2 active, Swift 6.4.2 (Command Line Tools only, no Xcode.app).

## Build & Unit Test Results

| Check | Command | Status | Notes |
|---|---|---|---|
| SwiftPM default build | `swift build` | **FAIL** | `SessionFailedError: Unknown error parsing property list` (XCBuild backend issue without Xcode.app) |
| SwiftPM native build | `swift build --build-system native` | **PASS** | Compiles cleanly in 0.29s |
| SwiftPM `swift test` | `swift test --build-system native` | **FAIL** | `no such module 'Testing'` (Swift Testing framework not in CLT without Xcode.app) |
| `WinCompatRunner` unit tests | `swift run --build-system native WinCompatRunner --unit-only` | **PASS** | `PEArchitectureInspector`, `PrefixManager`, `ProcessSupervisor` all pass |

## Runtime Integration Test Results

### A. `/Applications/Wine Devel.app` (Wine 11.23, `gcenx/wine/wine@devel`)
- **Status:** **BLOCKED** (Gatekeeper)
- `codesign -dvvv`: `code object is not signed at all`
- `spctl --assess --verbose=4`: `rejected (source=no usable signature)`
- `xattr -l`: `com.apple.quarantine: 0181;6b1bc313;;82BA1AC6-41B0-4B52-8786-DE73F24D5D15`
- Executing `wine --version` hung/blocked awaiting macOS Gatekeeper approval.

### B. `/opt/homebrew/bin/wine64` (`wine-7.7 (Game Porting Toolkit 1.1)`)

| Test | Status | Result & Measurements |
|---|---|---|
| 1. Runtime execution (`wine64 --version`) | **PASS** | `wine-7.7 (Game Porting Toolkit 1.1)`, `x86_64` Mach-O |
| 2. Prefix initialization (`wineboot --init`) | **PASS** | Exit code `0`, duration `18.05s`, isolated prefix created (`dosdevices`, `drive_c`, `.update-timestamp`) |
| 3. Windows x64 PE (`system32/cmd.exe`) | **PASS** | `PE32+ x86-64`, exit code `0`, stdout `WINCOMPAT_WINE64_OK` |
| 4. Windows x86 PE (`syswow64/cmd.exe`) | **PASS** | `PE32 Intel 80386`, exit code `0`, stdout `X86_OK` |
| 5. Official Windows installer (`7z2409-x64.exe /S`) | **PASS** | PE32 GUI installer, exit code `0`, installed to `drive_c/Program Files/7-Zip/`, prefix size `338M` |
| 6. Installed application launch (`7z.exe`) | **PASS** | `7-Zip 24.09 (x64)`, exit code `0` |
| 7. Wineserver shutdown & cleanup (`wineserver -k`) | **PASS** | Clean shutdown and temporary prefix removal |
