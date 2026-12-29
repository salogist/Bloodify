# 0006. Integrate macOS menu bar, MediaPlayer controls, and `.app` bundle

- Status: Accepted
- Date: 2026-12-29
- Deciders: Bloodify maintainers

## Context

Bloodify v0.2.0 should feel like a native macOS citizen:
- A menu bar status item (`NSStatusItem`) showing Bloodify and quick playback
  controls (Play/Pause, Next, Previous, Shuffle, Repeat, Show Window, Quit).
- Hardware media keys (F7/F8/F9), Control Center, and Lock Screen metadata via
  `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`.
- A crisp application icon visible both in the Dock/Cmd+Tab (even when launched
  from the terminal) and inside a standalone `Bloodify.app` bundle with audio
  file-type associations (`Open With -> Bloodify`).

All state changes must continue to flow through `state.blood`'s `update`
reducer so tests stay deterministic with `Playback.Memory`.

## Options

| Option | Media keys & Control Center | Menu bar item | Testability | Complexity |
|---|---|---|---|---|
| Extend `native/audio_mac.m` with `NSStatusItem` + `MediaPlayer` + thread-safe command queue polled by `Playback.poll_remote_cmd` | Full native (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`) | Native SF Symbol template icon + `NSMenu` | High (mock queue in `Playback.Memory`) | Low (~180 lines Obj-C) |
| Separate Swift/AppKit helper process | Full | Full | Moderate (IPC required) | High |
| Carbon hotkeys only | Limited (no Now Playing metadata or Control Center card) | None | Moderate | Medium |

## Decision

We will host the `NSStatusItem` menu bar icon, `MPNowPlayingInfoCenter`,
`MPRemoteCommandCenter`, window activation helper, and runtime Dock icon in
`native/audio_mac.m` behind `Playback` service operations. Remote callbacks push
compact command integers into an `@synchronized` queue drained on the UI loop
and routed through `update`. Headless runs (`--headless-render`) skip status
item and `MediaPlayer` registration.

We will provide `assets/Bloodify.icns` and `scripts/bundle-macos.sh` to assemble
an ad-hoc signed `Bloodify.app` bundle with `Info.plist` audio document types.

## Consequences

- Media keys, Control Center, Lock Screen artwork, menu bar controls, and Dock
  icon all work natively with zero extra processes or external libraries.
- `Playback.Memory` can inject simulated menu bar and media key events in
  `blood test`.
- `package.blood` links the system `MediaPlayer` and `ImageIO` frameworks on
  macOS; non-macOS builds remain no-ops via `native/audio_stub.c`.
- Because `Bloodify.app` is ad-hoc signed (no Apple Developer notarization),
  users downloading a prebuilt archive may need to right-click Open or run
  `xattr -dr com.apple.quarantine Bloodify.app` on first launch.
