<p align="center">
  <img src="docs/assets/icon.png" alt="Bloodify Icon" width="112">
</p>

<h1 align="center">Bloodify</h1>

<p align="center">
  A native desktop music player written in <a href="https://github.com/anomalyco/blood">Blood</a> (<code>v0.0.26</code>).
</p>

![Bloodify queue view with album cover art](docs/assets/preview.png)

![Bloodify time-synced LRC lyrics view](docs/assets/preview-lyrics.png)

> **Pre-alpha notice:** Blood itself is early pre-alpha with no backward-compatibility guarantee before 1.0. Bloodify targets `blood 0.0.26`.

## Features

- Native GPU desktop UI via `pkg/ui`, `ui.kit`, `ui.canvas`, and `motion` (Metal on macOS)
- **Album cover artwork** extracted from embedded tags (`AVURLAsset`) or sidecar `cover`/`folder`/`artwork`/`front` images, center-cropped to `448x448` sRGB `RGBA8` textures (falls back to an animated crimson vinyl disc)
- **Time-synced LRC & plain lyrics** with sidecar `.lrc`/`.txt` support and embedded `AVURLAsset.lyrics` extraction; click any synced lyric line to seek directly to its timestamp
- **Spring animations** (`motion.SETTLE`, `motion.GLIDE`, `motion.REFLOW`) for artwork glow, play/pause breathing, and progress ring transitions
- **macOS native integration:** menu bar status item (`NSStatusItem`), hardware media keys & Control Center / Lock Screen Now Playing (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`), Dock badge, Reveal in Finder (`Cmd+Shift+R`), native open folder/file pickers, app icon (`assets/Bloodify.icns`), and `Bloodify.app` bundle script with audio file associations
- macOS audio playback via `AVFoundation` (`AVAudioPlayer`) supporting MP3, M4A, AAC, WAV, AIFF, FLAC, and CAF with seeking, live volume, mute memory, shuffle, and repeat (`Off` / `All` / `One`)
- Effect-isolated `Playback` service (`Playback.Live` / `Playback.Memory`) for deterministic tests with `std.sys.MemFs` and `ui.desktop.Host.Memory`

## Prerequisites

- [Blood](https://github.com/anomalyco/blood) `0.0.26`
- **macOS (recommended):** Xcode Command Line Tools 16.3+ (provides Clang, AppKit, Metal, AVFoundation, CoreGraphics, ImageIO, and MediaPlayer)
- **Linux / Windows:** Headless checks, LRC parsing, and unit tests work with `native/audio_stub.c`. Native playback and OS integration are currently macOS-only; see [ADR 0001](docs/adr/0001-ui-framework.md), [ADR 0002](docs/adr/0002-audio-playback-backend.md), and [ADR 0006](docs/adr/0006-macos-menu-bar-media-keys-and-bundle.md).

## Build, Bundle, and Run

```sh
# Fetch official Blood v0.0.26 dependencies (generates package.lock)
blood pkg lock

# Run directly
blood run

# Or pass a music folder on startup (add --lyrics to start on the Lyrics tab)
blood run -- /path/to/music

# Build a native binary
blood build bloodify.main -o bloodify

# Package as a standalone macOS Bloodify.app bundle (ad-hoc signed)
./scripts/bundle-macos.sh ./bloodify build/Bloodify.app
open build/Bloodify.app

# Render headless GPU frames (no display or menu bar item created)
./bloodify --headless-render preview.png --frames 10 /path/to/music
./bloodify --headless-render preview-lyrics.png --frames 10 --lyrics /path/to/music
```

## Cover Art and Lyrics

- **Cover art:** Bloodify checks embedded artwork first, then sidecar images in the track's directory (`cover.{jpg,jpeg,png,webp,heic}`, `folder.*`, `artwork.*`, `front.*`, or `<track-stem>.{jpg,jpeg,png}`).
- **Lyrics:** Priority order is synced sidecar `.lrc`, synced embedded lyrics, plain sidecar `.txt`, then plain embedded lyrics. Supports `[mm:ss]`, `[mm:ss.xx]`, `[mm:ss.xxx]`, multi-timestamp lines, and `[offset:+/-ms]`.

## Checks and Tests

```sh
blood check
blood lint
blood test
```

All 12 unit tests run deterministically in memory using `Playback.Memory`, `ui.desktop.Host.Memory`, and `std.sys.MemFs`.

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `Space` | Play / Pause |
| `Cmd+O` | Open music folder |
| `Cmd+Shift+O` | Add audio files |
| `Cmd+Shift+R` | Reveal current track in Finder |
| `L` | Toggle Queue / Lyrics tab |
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

- `package.blood` — manifest, official `.Blood` deps, capabilities, and native FFI link rules
- `native/` — `audio_abi.h`, macOS `AVFoundation` / `MediaPlayer` / `NSStatusItem` ARC shim (`audio_mac.m`), and non-macOS stub (`audio_stub.c`)
- `playback.blood` — `AudioSys` extern binding, `Playback` service, `Playback.Live`, and `Playback.Memory`
- `lyrics.blood` — pure-Blood LRC/plain lyrics parser, active-line lookup, and sidecar loader
- `library.blood` — `Track`, recursive `std.sys.Fs` scanner, filename metadata parser, formatting, and shuffle/repeat logic
- `state.blood` — Elm-style `State`, `Msg`, `apply_remote_cmd`, and effect-isolated `update` reducer
- `ui_view.blood` — native GPU interface, album cover / vinyl art, spring motion, visualizer, Queue / Lyrics tabs, transport bar, and shortcuts
- `main.blood` — entry point and explicit event loop for GPU texture uploads and OS remote commands
- `assets/Bloodify.icns` & `scripts/bundle-macos.sh` — macOS app icon and bundle packager
- `bloodify_tests.blood` — deterministic unit tests

Architecture decisions live under [`docs/adr/`](docs/adr/):

- [0001 — Native GPU UI (`pkg/ui`)](docs/adr/0001-ui-framework.md)
- [0002 — Minimal `AVAudioPlayer` Objective-C shim](docs/adr/0002-audio-playback-backend.md)
- [0003 — Recursive filesystem scanning and filename metadata parsing](docs/adr/0003-metadata-and-library-scanning.md)
- [0004 — Elm-style state updates with injectable Blood effect services](docs/adr/0004-state-and-effect-architecture.md)
- [0005 — Extract cover artwork and embedded lyrics via AVFoundation and CoreGraphics](docs/adr/0005-artwork-and-lyrics-extraction.md)
- [0006 — Integrate macOS menu bar, MediaPlayer controls, and `.app` bundle](docs/adr/0006-macos-menu-bar-media-keys-and-bundle.md)
- [0007 — Drive the UI loop explicitly for GPU cover uploads and remote commands](docs/adr/0007-custom-event-loop-for-gpu-images.md)

## License

[MIT](LICENSE)
