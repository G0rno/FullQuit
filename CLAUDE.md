# FullQuit

A lightweight native macOS menu bar utility that automatically quits an application when its last window is closed.

## Commands

- Run tests: `swift run FullQuitCoreTests`
- Build app bundle: `./build.sh` (creates `FullQuit.app`)
- Install to Applications: `cp -R FullQuit.app /Applications/FullQuit.app`

## Architecture

- `Sources/FullQuitCore/QuitPolicy.swift`: Pure, unit-tested decision rules for which apps and windows count.
- `Sources/FullQuit/WindowMonitor.swift`: Event-driven Accessibility (`AXObserver`) monitor that watches regular GUI apps and calls `NSRunningApplication.terminate()` after a 200ms debounce when the last window closes.
- `Sources/FullQuit/LoginItemManager.swift`: Manages Start at Login via `SMAppService.mainApp` (enabled automatically on first launch).
- `Sources/FullQuit/AppDelegate.swift`: Menu bar status item (`LSUIElement`), Accessibility permission prompt/polling, and toggles.
