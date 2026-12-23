# Working on 休息休息

Read [the overview](README.en.md) and [privacy notes](docs/PRIVACY.md) before changing behavior. Keep user-facing UI in Simplified Chinese. The target is Apple silicon and macOS 14 or later, using Swift 5 language mode with AppKit and SwiftUI.

The product name is 休息休息. Use `Info.plist` for the display name and version. The GitHub repository is `HeiGeAi/rest`. Keep the `local.blake.XiaoXie` bundle and data identifier, `XiaoXieStatusItemV2` menu bar key and `xiaoxie-mimi` pet ID stable across upgrades.

## Where changes belong

- `Sources/RhythmEngine.swift` handles activity, breaks and timing. `Sources/DeskStore.swift` owns persistence and settings. Protect unreadable and newer journals from writes.
- `Sources/XiaoXieApp.swift` wires events, menu bar controls, timers and reminder windows. `Sources/DesktopMimi.swift` handles the desktop panel, dragging and screen placement.
- `Sources/MimiMovement.swift` and `Sources/MimiInteraction.swift` handle the cat’s poses and gestures. `Sources/MoonPond.swift` handles the fishing game.
- `Sources/Sensors.swift`, `Sources/MimiAgentLink.swift` and `Sources/MimiQuotaLink.swift` cover the independent integrations. Keep them opt-in, clear stale state and discard replies that arrive after a switch.

## Verify locally

Use a logged-in graphical session with standard motion settings. Tests use isolated stores and synthetic data. They must never take keyboard focus or inject global pointer events. Do not submit account responses, session files, recordings of personal desktops or local application data.

| Command | Result |
| --- | --- |
| `./build.sh` | Produces an ad hoc signed `build/休息休息.app`. Use a new directory for another build. |
| `./test.sh` | Compiles with warnings as errors, checks the pet pack and runs both Los Angeles and Shanghai suites, including offscreen AppKit tests. |
| `./test.sh --lifecycle` | Also measures a real reminder timer and a complete walk, preview, expiry and return in each time zone. |
| `./preview.sh` | Renders six synthetic demos into `Checks/`. Requires FFmpeg with libx264 and ffprobe. |
| `./makePetPack.sh` | Regenerates the bundled pet assets in place. Requires cwebp. Inspect the diff before committing. |
| `./package.sh` | Builds a verified DMG, ZIP and SHA-256 manifest under `dist/<version>/`. Pass a new directory to repeat. |

Before a release, compare the version in `Info.plist`, the settings page, demos and both READMEs. Review synthetic screenshots in light and dark modes. Check the archived app’s signature, license, architecture and contents, then compare each uploaded file with the local release. Keep generated packages outside Git.
