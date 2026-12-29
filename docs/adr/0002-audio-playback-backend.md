# 0002. Use a minimal `AVAudioPlayer` Objective-C shim for macOS audio playback

- Status: Accepted
- Date: 2026-12-29
- Deciders: Bloodify maintainers

## Context

Blood ships `pkg/audio` (pure-Blood synthesis, DSP, and WAV codec) and
`pkg/flac` (RFC 9639 FLAC codec), but neither outputs sound to OS audio
hardware or decodes MP3, M4A, AAC, or ALAC.

A usable music player needs:
- Native playback of common local formats (MP3, M4A, AAC, WAV, AIFF, FLAC, CAF).
- Exact duration and elapsed playback position.
- Random-access seeking while playing or paused.
- Live volume changes without restarting the track.
- Reliable end-of-track detection for auto-advance.
- Real-time audio level metering for the visualizer.

On macOS, `pkg/ui` already requires Xcode Command Line Tools and `allow_ffi:
true` to compile `mac/*.m` Objective-C files with `-fobjc-arc`.

## Options

| Option | Formats | Seeking | Live volume | Metering | End-of-track | Extra code / complexity |
|---|---|---|---|---|---|---|
| Minimal `AVAudioPlayer` shim (`native/audio_mac.m`) | MP3, M4A, AAC, WAV, AIFF, FLAC, CAF | Exact (`currentTime`) | Smooth (`volume`) | Native (`averagePowerForChannel:`) | Delegate callback flag | ~140 lines Obj-C (ARC) + ~30-line non-macOS C stub |
| Spawn `/usr/bin/afplay` subprocess | MP3, M4A, AAC, WAV, AIFF, FLAC, ALAC | None (no start-offset flag) | None mid-track (must restart) | None | Process exit poll | ~60 lines Blood, fragile `SIGSTOP`/`SIGCONT` pause |
| Pure-Blood `pkg/flac` + `pkg/audio` only | WAV, FLAC only | In-memory only | Manual scaling | Manual RMS | In-memory only | Still requires a native audio output shim for speakers |
| External library (FFmpeg / miniaudio) | Broadest | Exact | Smooth | Manual RMS | Manual | New vendor dependency and build setup |

## Decision

We will implement a small macOS `AVFoundation` (`AVAudioPlayer`) shim in
`native/audio_mac.m` with a compact C ABI (`native/audio_abi.h`) and a
no-op/unsupported stub (`native/audio_stub.c`) for Linux and Windows builds.
All Blood code calls this backend exclusively through the `Playback` service.

## Consequences

- Real seeking, smooth live volume control, accurate position/duration reporting,
  end-of-track auto-advance, and real-time level metering work out of the box
  across MP3, M4A, AAC, WAV, AIFF, FLAC, and CAF with zero external packages.
- No child processes to leak or signal for pause/resume.
- Linux and Windows compile cleanly against `native/audio_stub.c`, but audio
  playback reports unsupported errors until platform backends are added.
- We maintain one small Objective-C file and declare `ffi.symbols:
  ["bloodify_audio_*"]` in `package.blood`.
