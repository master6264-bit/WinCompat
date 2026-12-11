# Phase 4 Test Results

**Command:** `SWIFT_BACKTRACE=enable=no swift run --build-system native WinCompatRunner`

## Unit Tests
- **PEArchitectureInspector:** PASSED (`x86`, `x64`, `arm64`, malformed DOS/PE/size/machine rejection)
- **PrefixManager:** PASSED (creation, runtime mismatch rejection, unconfirmed deletion rejection, confirmed deletion)
- **ProcessSupervisor:** PASSED (stdout capture, missing executable error handling)

## Runtime Integration Tests (Tests 1–7)
- **TEST 1 (Runtime discovery):** PASSED — Discovered `/Applications/Wine Stable.app/Contents/Resources/wine/bin/wine` (`x86_64`). `version` reported `unknown` due to Gatekeeper quarantine stalling `wine --version`.
- **TEST 2 (Prefix creation):** PASSED — Created isolated prefix with `.wincompat-prefix.json`.
- **TEST 3 (Prefix initialization / `wineboot --init`):** FAILED (`timedOut(60.0)`) — `/Applications/Wine Stable.app` has `com.apple.quarantine` set, causing macOS Gatekeeper to block/stall execution.
- **TEST 4 (Windows executable execution):** NOT RUN (blocked by TEST 3).
- **TEST 5 (Process termination):** NOT RUN (blocked by TEST 3).
- **TEST 6 (PE architecture inspection on real binary):** Synthetic PE tests PASSED; real `cmd.exe` inspection NOT RUN (blocked by TEST 3).
- **TEST 7 (Repeated initialization):** NOT RUN (blocked by TEST 3).
