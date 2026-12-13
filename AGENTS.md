# AGENTS.md

Instructions for AI coding agents working in the `FullQuit` repository.

## Project Purpose

`FullQuit` is a lightweight native macOS menu bar utility (Swift, AppKit, Accessibility API, ServiceManagement) that automatically quits regular GUI applications when their last window closes.

## Commands

- Run unit tests: `swift run FullQuitCoreTests`
- Build release app bundle: `./build.sh` (outputs `FullQuit.app`)
- Install locally: `cp -R FullQuit.app /Applications/FullQuit.app`

## Architecture

- `Sources/FullQuitCore/QuitPolicy.swift`: Pure, unit-tested decision logic (`AppSnapshot`, `WindowSnapshot`, `QuitPolicy`). Keep all window-counting and app-filtering rules here so they stay testable without live Accessibility permissions.
- `Sources/FullQuit/WindowMonitor.swift`: Event-driven `AXObserver` monitor. Debounces window destruction events (`200ms`) and calls `NSRunningApplication.terminate()` (graceful quit, never `forceTerminate()`).
- `Sources/FullQuit/LoginItemManager.swift`: Manages Start at Login via `SMAppService.mainApp`.
- `Sources/FullQuit/AppDelegate.swift`: Menu bar UI (`LSUIElement`), Accessibility permission prompt/polling, and `UserDefaults` persistence.
- `Tests/FullQuitCoreTests/QuitPolicyTests.swift`: Zero-dependency Swift test runner (works with macOS Command Line Tools without Xcode).

## Rules

- Run `swift run FullQuitCoreTests` and `./build.sh` before committing changes.
- Add a regression test in `Tests/FullQuitCoreTests/QuitPolicyTests.swift` for every bug fix in `QuitPolicy`.
- Keep `com.apple.finder` and `com.g0rno.FullQuit` in `QuitPolicy.protectedBundleIdentifiers`.
- Do not add network calls, telemetry, or external dependencies without explicit approval.
- Never commit personal information, local home directory paths, `.env*` files, or built `.app` bundles.
