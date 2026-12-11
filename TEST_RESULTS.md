# Phase 4.1 Test Results

**Command:** `SWIFT_BACKTRACE=enable=no swift run --build-system native WinCompatRunner`

## Unit Tests
- **PEArchitectureInspector:** **PASS** (`x86`, `x64`, `arm64`, malformed DOS/PE/size/machine rejection)
- **PrefixManager:** **PASS** (creation, runtime mismatch rejection, unconfirmed deletion rejection, confirmed deletion)
- **ProcessSupervisor:** **PASS** (stdout capture, missing executable error handling)

## Runtime Integration Tests (Tests 1–7) against `Wine Devel.app` (11.23)
- **Bundle Recovery (Phase 4.2A):** **PASS** — `/Applications/Wine Devel.app` restored via `brew reinstall --cask --no-binaries gcenx/wine/wine@devel`.
- **TEST 1 (Runtime discovery):** **PASS** — Discovered `/Applications/Wine Devel.app/Contents/Resources/wine/bin/wine` (`x86_64`). `version` reported `unknown` because Gatekeeper killed `wine --version`.
- **TEST 2 (Prefix creation):** **PASS** — Created isolated prefix with `.wincompat-prefix.json`.
- **TEST 3 (Prefix initialization / `wineboot --init`):** **BLOCKED** — `spctl --assess` reports `rejected (source=no usable signature)` with `com.apple.quarantine` set; awaiting user approval in System Settings → Privacy & Security.
- **TEST 4 (Windows executable execution):** **BLOCKED** (by TEST 3).
- **TEST 5 (Process termination):** **BLOCKED** (by TEST 3).
- **TEST 6 (PE architecture inspection):** **PASS** (synthetic PE unit tests); real `cmd.exe` inspection **BLOCKED** (by TEST 3).
- **TEST 7 (Repeated initialization):** **BLOCKED** (by TEST 3).
