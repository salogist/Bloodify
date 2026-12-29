# 0001. Use Blood native GPU UI (`pkg/ui`) for the desktop interface

- Status: Accepted
- Date: 2026-12-29
- Deciders: Bloodify maintainers

## Context

Bloodify is a desktop music player built in Blood (`anomalyco/blood` v0.0.26).
The UI must support English copy, a dark studio layout, track queue scrolling,
seek and volume sliders, native open-folder/open-file dialogs, keyboard
shortcuts, a live audio level visualizer, and verifiable rendering without
requiring a display during automated checks.

Blood ships two UI toolkits in its standard package catalog:
- `pkg/ui` (plus `pkg/ui.desktop` and `ui.kit`): native GPU windows (Metal on
  macOS, wgpu/Vulkan on Linux, D3D12 on Windows), SF Symbols, vector canvas,
  spring animations, native file pickers, and `--headless-render out.png`.
- `pkg/tui`: whole-cell integer terminal UI with zero C sources.

## Options

| Option | Native feel & dialogs | Visualizer & sliders | macOS prerequisites | Linux/Windows prerequisites | Testability |
|---|---|---|---|---|---|
| `pkg/ui` + `ui.desktop` | High (AppKit/Metal, `NSOpenPanel`) | High (vector canvas, pixel sliders) | Xcode CLT 16.3+ (already present) | Linux needs `wgpu-native` v29, Vulkan, Wayland/XCB, FreeType/HarfBuzz; Windows experimental | Strong (`--headless-render` PNG + pure `on`/`draw` tests) |
| `pkg/tui` | None (terminal only, no native file picker) | Coarse (character cells only) | None beyond Blood | None beyond Blood | Strong (`tui.TestApp`) |
| Embedded web UI / HTTP server | Low (opens browser tab) | High | None beyond Blood | None beyond Blood | Moderate |

## Decision

We will build Bloodify on `pkg/ui` with `ui.kit` controls and `ui.desktop`
for native file and folder selection.

## Consequences

- Bloodify renders as a native macOS GPU desktop window with zero third-party
  dependencies beyond Xcode Command Line Tools and Blood's official packages.
- `--headless-render out.png` lets us capture and inspect real GPU-rendered
  frames from CI or the command line.
- `pkg/ui` requires `allow_ffi: true` and `allow_callbacks:
  ["blood_ui_live_relayout_cb"]` in `package.blood`.
- Building a native window on Linux requires installing `wgpu-native` v29 and
  system windowing/text headers; headless unit tests still run without them.
- Blood is pre-alpha (v0.0.26) with no backward-compatibility guarantee before
  1.0, so future Blood releases may require updating `pkg/ui` call sites with
  `blood rewrite` or manual edits.
