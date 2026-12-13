# FullQuit

Lightweight macOS menu bar app that quits any app automatically when its last window closes.

## Features

- Quits apps gracefully (`terminate()`, same as `Cmd+Q`) when their last window closes.
- Event-driven via the macOS Accessibility API (`AXObserver`) with no background polling loop.
- Keeps Finder and FullQuit running, and respects minimized windows and open Save dialogs.
- Starts at login automatically on first launch (`SMAppService`).

## Build & Install

```zsh
./build.sh
cp -R FullQuit.app /Applications/FullQuit.app
open /Applications/FullQuit.app
```

On first launch, grant Accessibility permission in **System Settings > Privacy & Security > Accessibility**.
