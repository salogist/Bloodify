# 0003. Use recursive filesystem scanning and filename metadata parsing

- Status: Accepted
- Date: 2026-12-29
- Deciders: Bloodify maintainers

## Context

Bloodify plays local audio folders selected by the user via the native folder
dialog, file picker, or command-line path arguments. For a minimal first release,
users need fast folder loading, deterministic track ordering, readable artist
and title labels, format badges, and instant search filtering.

We must avoid speculative complexity such as an embedded database or a custom
binary tag parser for ID3v1/ID3v2/MP4/Vorbis comments unless needed.

## Options

| Option | Complexity | Binary parsing surface | Deterministic testability | Startup latency |
|---|---|---|---|---|
| Recursive `std.sys.Fs` scan + filename parser | Low (~120 lines pure Blood) | None | Complete (`std.sys.MemFs`) | Immediate |
| Custom ID3v2 + MP4 atom + Vorbis tag parser | High (many malformed-input edge cases) | Large | Moderate | Moderate |
| Embedded SQLite index (`bsqlite`/`sql.sqlite`) | High (schema, migrations, cache invalidation) | Low | Moderate | Fast after initial index |

## Decision

We will scan selected directories recursively using `std.sys.Fs`, keep only
supported audio extensions (`mp3`, `m4a`, `aac`, `wav`, `aiff`, `aif`, `flac`,
`caf`), sort tracks deterministically by path, and parse display metadata from
filenames and parent directory names (`Artist - Title`, optional leading track
number stripping, uppercase format badge). Duration is populated by the
`Playback` backend when a track is loaded.

## Consequences

- Zero extra dependencies, zero schema migrations, and zero parser attack
  surface on untrusted binary tag headers.
- Library scanning and metadata parsing are 100% testable in memory with
  `std.sys.MemFs`.
- Files without `Artist - Title` naming fall back to the parent folder name as
  the artist label (or `Unknown Artist`), and embedded tags such as album art,
  year, or ID3 titles are not displayed.
- Track durations are probed via `Playback.probe_duration` when a folder or file
  is added (using `AVAudioFile` on macOS without decoding audio samples), and
  fall back to `--:--` only when the backend returns zero or unsupported. If
  users later need full tag indexing or persistent playlists, a follow-up ADR
  can introduce tag parsing or a JSON index without changing the UI contract.
