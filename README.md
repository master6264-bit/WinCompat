# WinCompat

**A native macOS Windows-application compatibility platform.**

WinCompat is a SwiftPM-based compatibility layer for discovering Wine runtimes, managing isolated prefixes, inspecting Windows executables, registering applications, and supervising application lifecycles on macOS.

It is an independent project. AXEN can invoke it through the `WinCompatRunner` CLI, but WinCompat does not depend on AXEN or Hermes.

## Components

- **Core:** runtime discovery, prefix management, process supervision, executable/PE inspection, graphics-backend diagnostics, SQLite application library, installers, and application lifecycle services.
- **WinCompatRunner:** command-line interface and structured JSON integration boundary.
- **WinCompatApp:** native SwiftUI macOS application.

## Validated host baseline

- **Hardware:** Apple Silicon (M4), macOS, Rosetta 2 available.
- **Runtime:** Apple Game Porting Toolkit 1.1 Wine 7.7, x86_64 through Rosetta 2, discovered at `/opt/homebrew/bin/wine64` on the validation host.
- **Graphics:** WineD3D is the known baseline. Detection of D3DMetal, DXMT, DXVK, MoltenVK, or vkd3d-proton does not by itself establish architecture compatibility, successful loading, DirectX feature support, or application-level correctness.

Graphics diagnostics should distinguish detected, installed, architecture-compatible, loadable, smoke-tested, and application-verified states. Do not describe a backend as supported based only on finding its files.

## Build and test

```bash
swift build
swift test
```

The last reported full suite on 15 December 2026 passed **7/7 tests**: 4 Core unit tests and 3 runtime integration tests.

## CLI

Build and invoke the runner:

```bash
swift build
.build/debug/WinCompatRunner runtimes
.build/debug/WinCompatRunner diagnostics
.build/debug/WinCompatRunner apps
```

Application lifecycle commands:

```bash
.build/debug/WinCompatRunner register "Test Application" "drive_c/path/to/app.exe"
.build/debug/WinCompatRunner app-info <application-uuid>
.build/debug/WinCompatRunner status <application-uuid>
.build/debug/WinCompatRunner launch <application-uuid>
.build/debug/WinCompatRunner terminate <application-uuid>
```

- `register` creates a dedicated prefix using a discovered runtime, initializes it, and registers the supplied executable.
- `app-info` returns the stored application metadata.
- `status` reports application metadata and prefix existence.
- `launch` starts the registered application through its configured prefix/runtime.
- `terminate` shuts down the application's prefix through the lifecycle service.

The runner emits structured JSON for machine integration. Check the command's exit status as well as its JSON result; a successful process exit alone is not proof that a Windows GUI application started.

## Live validation status

Last reported validation: **15 December 2026**.

- A disposable Wine Notepad application was registered in a dedicated prefix.
- `apps` and `app-info` returned the registered application.
- Two CLI launch/termination cycles were verified against the real process: each launch produced a process, and each termination removed that process.
- AXEN's `WinCompatClient` and Windows Apps UI are implemented and built. Interactive GUI launch/termination through AXEN was **not** live-tested.
- Hermes approval grant/deny is a separate AXEN/Hermes integration concern and is not a WinCompat responsibility.

The disposable validation application's UUID and prefix are intentionally not published here because they are local test data.

## Security and lifecycle guarantees

- Prefix deletion requires explicit `confirmed: true`.
- Process termination must be scoped to processes owned by the relevant WinCompat lifecycle/prefix.
- Never use broad process-kill commands to stop unrelated Wine applications.
- Pass executable paths and arguments as separate process arguments; do not interpolate user input into shell command strings.
- Validate application IDs, prefix paths, executable paths, runtime compatibility, and process ownership.
- Do not bundle proprietary Apple/Game Porting Toolkit binaries.
- Do not globally disable macOS Gatekeeper.

## AXEN integration

AXEN calls WinCompat across a CLI boundary rather than linking the compatibility runtime into its own process. This keeps the projects independently buildable and allows AXEN to report a recoverable integration error when WinCompat is unavailable.

## License

MIT. Preserve third-party licenses and attribution for bundled or referenced components.
