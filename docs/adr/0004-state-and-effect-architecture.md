# 0004. Use Elm-style state updates with injectable Blood effect services

- Status: Accepted
- Date: 2026-12-29
- Deciders: Bloodify maintainers

## Context

`pkg/ui` models applications as `(State, draw, on)` with effect-polymorphic
`ui.run` (`from { on }`). If `on` called C FFI, `NSOpenPanel`, or the real
filesystem directly, state transitions (shuffle, repeat, seek clamping, mute
restoration, track-end auto-advance, search filtering, error handling) could
not be tested deterministically without audio hardware or GUI dialogs.

Blood provides compile-time resolved services (`needs { ... }` / `provide { ... }`)
with zero runtime virtual-dispatch overhead.

## Options

| Option | Deterministic unit tests | Runtime overhead | Idiomatic Blood | Coupling |
|---|---|---|---|---|
| Elm-style `State`/`Msg`/`update` + `Playback`, `ui.desktop.Host`, `std.sys.Fs` services | Full (swap `Playback.Memory`, `ui.desktop.Host.Memory`, `std.sys.MemFs`) | Zero (compile-time resolution) | Yes | Low |
| Direct FFI calls inside `on` | None (requires hardware/UI) | Zero | No | High |
| Runtime trait-object / callback table injection | Full | Indirect calls + boilerplate | No | Low |

## Decision

We will keep all player state in a single `State` struct mutated only by
`update(mut s, move msg, move cmds)` in `state.blood`. Side effects flow
exclusively through three Blood services: `Playback` (custom service with
`Playback.Live` and `Playback.Memory`), `ui.desktop.Host` (for native file and
folder dialogs), and `std.sys.Fs` (for directory scanning).

Polling ticks (`Msg.Tick`) are scheduled via `cmds.after(120ms, .Tick)` only
while playback is active, keeping the app idle at zero periodic wakeups when
paused or stopped.

## Consequences

- Every playback transition, error path, shuffle/repeat rule, and folder scan
  runs in `blood test` with zero audio hardware, zero windows, and zero disk
  side effects.
- `main.blood` is the only file that wires live platform providers
  (`ui.WindowHost`, `ui.desktop.Host.Live`, `std.sys.Host`, `Playback.Live`).
- Adding new side effects (such as playlist persistence or global media keys)
  requires either extending an existing service or introducing a new one so
  `update` stays testable.
- `State` and `Msg` remain centralized in one file; if the app grows beyond a
  single-window player, `Msg` can be split into sub-domains.
