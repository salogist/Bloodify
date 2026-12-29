# 0007. Drive the UI loop explicitly for GPU cover uploads and remote commands

- Status: Accepted
- Date: 2026-12-29
- Deciders: Bloodify maintainers

## Context

In v0.1.0, `main.blood` delegated its event loop to `ui.Window.run_with`.
That helper owns `ui.Window` internally and passes only `(State, Cmds)` into
`update`. In v0.2.0, the event loop also needs to:
- Upload, replace, and release Metal cover artwork textures on `ui.Window`
  (`upload_image`, `replace_image`, `release_image`) when the active track
  changes.
- Poll macOS menu bar / media key commands from `Playback.poll_remote_cmd` and
  dispatch them through `update`.
- Synchronize `MPNowPlayingInfoCenter`, menu bar labels, and the Dock badge
  when playback state or track changes.
- Call `sh.set_visible(true)` when the user clicks "Show Bloodify" from the
  menu bar.

`pkg/ui` already exports `Window.poll_inputs_with`, `Scene.step_host_with`,
and `Window.present`, the exact same public primitives used by
`pkg/ui/examples/smoke.blood`.

## Options

| Option | GPU image upload | Remote command drain | Uses public API only | Code size |
|---|---|---|---|---|
| Explicit loop with `poll_inputs_with` + `step_host_with` + `present` in `main.blood` | Direct (`sh.upload_image`/`replace_image`) | Direct before every poll | Yes | ~35 lines |
| Keep `Window.run_with` and pass `ui.Window` handle via global/C shim | Fragile (bypasses `Window` slot bookkeeping) | Awkward (only fires during `Tick` or input) | No | Medium |
| Fork `pkg/ui` locally | Works | Works | No (breaks `.Blood` upstream dep) | High |

## Decision

We will replace `ui.Window.run_with` in `main.blood` with an explicit event
loop over `Window.poll_inputs_with`, `Scene.step_host_with`, and
`Window.present`. Before each poll, `main.blood` drains pending remote
commands, synchronizes cover artwork GPU textures when `artwork_rev` changes,
and updates macOS Now Playing metadata and the Dock badge.

## Consequences

- Clean, leak-free `ImageId` lifecycle (`upload_image` once, `replace_image` on
  subsequent covers, `release_image` on shutdown) using only public `pkg/ui` APIs.
- Menu bar and media key actions respond even when playback is paused and no
  `Tick` timer is armed.
- `main.blood` owns ~35 lines of event-loop orchestration instead of 1 call to
  `Window.run_with`.
- `Window.poll_inputs_with` is passed `ui.OutlineText {}` alongside
  `Scene.step_host_with` (host text measurement) — the same pattern used by
  `pkg/ui`'s internal `RunDriver`.
