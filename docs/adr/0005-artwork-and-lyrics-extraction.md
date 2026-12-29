# 0005. Extract cover artwork and embedded lyrics via AVFoundation and CoreGraphics

- Status: Accepted
- Date: 2026-12-29
- Deciders: Bloodify maintainers

## Context

In v0.2.0, Bloodify needs to display album cover artwork (embedded in MP3/M4A/FLAC
or sidecar `cover.jpg`/`cover.png`/`folder.jpg`/`folder.png`/`artwork.*`/`front.*`)
and lyrics (time-synced `.lrc` sidecars, embedded lyrics, or `.txt` sidecars).

`pkg/ui`'s Metal renderer accepts raw `RGBA8` sRGB textures via
`Window.upload_image` (`MTLPixelFormatRGBA8Unorm_sRGB`). Decoding JPEG/PNG/HEIC
artwork and reading ID3v2 APIC / MP4 `covr` / FLAC PICTURE / USLT / `©lyr` tags
in pure Blood would require adding multiple binary parsers and image decoders.

## Options

| Option | Formats supported | Extra code / risk | Dependencies | macOS integration |
|---|---|---|---|---|
| `AVURLAsset` + `CoreGraphics`/`ImageIO` in `native/audio_mac.m` + pure-Blood `.lrc` parser | MP3, M4A, AAC, FLAC, AIFF + JPEG/PNG/HEIC sidecars + `.lrc`/`.txt` | Low (~120 lines Obj-C ARC + ~140 lines Blood) | None (macOS SDK) | Native |
| Pure-Blood ID3/MP4/FLAC tag parsers + `pkg/image` | Narrower tag coverage; no HEIC | High (large binary parsing surface) | Adds `pkg/image` | Indirect |
| Sidecar files only (`cover.png` + `.lrc`) | Misses most embedded covers/lyrics | Very low | None | Weak |

## Decision

We will extract embedded artwork and lyrics through `AVURLAsset` inside
`native/audio_mac.m`, falling back to common sidecar image files in the track
folder, and center-crop/resize artwork to square `448x448` `RGBA8` sRGB pixels
using `CoreGraphics`/`ImageIO`. Sidecar `.lrc` files take precedence over
embedded lyrics and plain `.txt` files so time-synced lyrics are always preferred.
LRC parsing remains pure Blood in `lyrics.blood`.

## Consequences

- Embedded covers and lyrics work across MP3, M4A, AAC, FLAC, and AIFF with zero
  third-party packages and minimal code.
- Sidecar `.lrc` parsing and active-line selection are 100% unit-testable in
  memory with `std.sys.MemFs`.
- Linux and Windows stubs return no artwork or embedded lyrics; sidecar `.lrc`
  and `.txt` files still parse on all platforms.
- Artwork decoding uses up to ~803 KB (`448 * 448 * 4`) of reusable scratch RGBA
  memory per loaded track.
