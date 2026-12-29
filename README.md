# Bloodify

A native desktop music player written in [Blood](https://github.com/anomalyco/blood) (`v0.0.26`).

![Bloodify playing a local folder](docs/assets/preview.png)

> **Pre-alpha notice:** Blood itself is early pre-alpha with no backward-compatibility guarantee before 1.0. Bloodify targets `blood 0.0.26`.

## Features

- Native GPU desktop UI via `pkg/ui`, `ui.kit`, and `ui.canvas` (Metal on macOS)
- Native folder and file pickers via `pkg/ui.desktop`
- macOS audio playback via a minimal `AVFoundation` (`AVAudioPlayer`) shim supporting MP3, M4A, AAC, WAV, AIFF, FLAC, and CAF
- Real seeking, live volume control, mute memory, shuffle, and repeat (`Off` / `All` / `One`)
- Recursive folder scanning, deterministic sorting, duration probing, and instant search filtering
- Spinning vinyl progress ring and 24-bar level visualizer driven by `AVAudioPlayer` metering
- Effect-isolated `Playback` service (`Playback.Live` / `Playback.Memory`) for deterministic tests with `std.sys.MemFs` and `ui.desktop.Host.Memory`

## Prerequisites

- [Blood](https://github.com/anomalyco/blood) `0.0.26`
- **macOS (recommended):** Xcode Command Line Tools 16.3+ (provides Clang, AppKit, Metal, and AVFoundation)
- **Linux / Windows:** Headless checks and unit tests work with the non-macOS audio stub (`native/audio_stub.c`). Native audio playback is currently macOS-only; see [ADR 0001](docs/adr/0001-ui-framework.md) and [ADR 0002](docs/adr/0002-audio-playback-backend.md) for platform prerequisites.

## Build and Run

```sh
# Fetch official Blood v0.0.26 dependencies (generates package.lock)
blood pkg lock

# Run directly
blood run

# Or pass a music folder on startup
blood run -- /path/to/music

# Build a native binary
blood build bloodify.main -o bloodify
./bloodify /path/to/music

# Render a headless GPU frame (no display required)
./bloodify --headless-render preview.png --frames 4
```

## Checks and Tests

```sh
blood check
blood lint
blood test
```

All unit tests run deterministically in memory using `Playback.Memory`, `ui.desktop.Host.Memory`, and `std.sys.MemFs`.

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `Space` | Play / Pause |
| `Cmd+O` | Open music folder |
| `Cmd+Shift+O` | Add audio files |
| `Left` / `Right` | Seek -5s / +5s |
| `Cmd+Left` / `P` | Previous track (restarts if past 3s) |
| `Cmd+Right` / `N` | Next track |
| `Up` / `Down` | Volume +5% / -5% |
| `M` | Mute / Unmute |
| `S` | Toggle shuffle |
| `R` | Cycle repeat (`Off` / `All` / `One`) |
| `Esc` | Clear search |
| `Cmd+Q` | Quit |

## Architecture

- `package.blood` — package manifest, official `.Blood` dependencies, capabilities, and native FFI link rules
- `native/` — `audio_abi.h`, macOS `AVAudioPlayer` ARC shim (`audio_mac.m`), and non-macOS stub (`audio_stub.c`)
- `playback.blood` — `AudioSys` extern binding, `Playback` service, `Playback.Live`, and `Playback.Memory`
- `library.blood` — `Track`, recursive `std.sys.Fs` scanner, filename metadata parser, formatting, and shuffle/repeat logic
- `state.blood` — Elm-style `State`, `Msg`, and effect-isolated `update` reducer
- `ui_view.blood` — native GPU interface, canvas vinyl art, level visualizer, queue list, transport bar, and shortcuts
- `main.blood` — entry point wiring live platform providers
- `bloodify_tests.blood` — deterministic unit tests

Architecture decisions are recorded under [`docs/adr/`](docs/adr/):

- [0001 — Native GPU UI (`pkg/ui`)](docs/adr/0001-ui-framework.md)
- [0002 — Minimal `AVAudioPlayer` Objective-C shim](docs/adr/0002-audio-playback-backend.md)
- [0003 — Recursive filesystem scanning and filename metadata parsing](docs/adr/0003-metadata-and-library-scanning.md)
- [0004 — Elm-style state updates with injectable Blood effect services](docs/adr/0004-state-and-effect-architecture.md)

## License

[MIT](LICENSE)
