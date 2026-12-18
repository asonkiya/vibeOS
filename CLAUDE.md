# vibeOS

A Linux desktop whose look, layout and behaviour can be reworked on the spot, by editing code that reloads live. Status as of 2026-12-18: milestones 1 and 2 done in a local Docker dev box (headless Sway + Quickshell). See "Dev loop" below and the findings at the end of `HANDOFF.md`.

Read in this order:
1. `HANDOFF.md`: how to set up the development environment and the agent loop, and what to build first.
2. `INTEROP.md`: the contract shared with the sibling project `../adaptive-ui`. Do not change it on one side only.
3. `research/Live customizable Linux desktop stack.md`: why this stack was chosen, with sources and a list of unverified claims.

## Goal

Endless on-the-fly customizability. An agent (or the owner) edits a file, the change appears without restarting the session, and a bad change is cheap to undo.

Judge every decision on three things, in this order when they conflict:
1. **Speed**: edit-to-visible time. Having to restart things to see a change is a defect.
2. **Customizability**: any shell element can be rewritten, e.g. the top search bar restyled or turned into a floating widget.
3. **Reliability**: occasional crashes are tolerable, chronic ones are not.

## Not the goal

- Generating throwaway apps per request. Write adapters and views against stable typed interfaces instead (see `INTEROP.md`).
- Writing a compositor, a distro, or kernel code. Build on existing layers.
- Kernel work (sched_ext, eBPF) for now. Nothing the owner wants to customize lives there yet.

## Decided stack

| Layer | Choice | Fallback |
|---|---|---|
| Shell (bar, launcher, widgets, wheel HUD) | Quickshell 0.3.2 (QML, reloads on save) | none worth using today |
| Compositor | Hyprland 0.57+ (Lua config, Lua REPL) | niri, if Hyprland's churn becomes chronic |
| System | NixOS or the Omarchy ARM image in a VM | |

Most customization lives in the shell layer. Keep shell code compositor-agnostic where possible and isolate compositor-specific modules, so a move to niri only redoes those.

## Working rules

- **Verify visually.** After a UI change, take a screenshot and look at it before saying it works.
- **Pin the Hyprland version.** It replaced its config language in 2026 and removed `hyprland.conf` in 0.57. Assume remembered pre-0.55 syntax is wrong; check the current docs.
- **Keep the lock screen out of the live-edit loop.** Quickshell had session-lock crash fixes in three consecutive releases.
- **Quickshell IPC functions need explicit types**, take at most 10 arguments, and only string/int/bool/real/color. Pass structured data as one JSON string.
- **Small commits.** Git history and VM snapshots are the undo.
- **Restyling stops at the app boundary.** Shell and compositor change instantly; app interiors change at colour level and usually on relaunch. Reaching inside an app needs a per-app adapter.

## Dev loop (on the Mac, no VM needed)

```sh
docker build -t vibeos-dev dev   # once; nixpkgs pinned in dev/Dockerfile
dev/vibe up                      # headless Sway + Quickshell on shell/
dev/vibe shot NAME               # -> dev/shots/NAME.png, then look at it
dev/vibe log                     # Quickshell log (reload errors have file:line)
dev/vibe x qs -p /repo/shell ipc show
dev/vibe measure                 # edit-to-visible latency
```

Edit files under `shell/` and save; the shell reloads in ~80 ms. Shell modules reach the compositor only through `shell/compositor/Compositor.qml`.

## Unverified, check before relying on it

- `hyprctl eval` and runtime plugin loading (the Hyprland wiki was unreadable during research). Confirmed live commands: the `hyprctl` Lua REPL, `hyprctl config full-reload`, `hl.reload_config()`.
- Whether Hyprland runs at all in a GPU-less cloud container. Assume not until tested.
- Whether Quickshell installs via Nix in a *cloud* session (it does in local Docker on arm64).
- Edit-to-visible on real Hyprland in the VM. Measured only in Docker (see `HANDOFF.md`).
- `shell/compositor/HyprlandBackend.qml` has never run.

## Sibling project

`../adaptive-ui` is the browser side of the same idea: per-site adapters turn a web page into a typed record plus named actions, and views and key bindings are written against the record type. Its design brief is `../adaptive-ui/SPEC.md`. Both projects speak the contract in `INTEROP.md`.

Related repos: `asonkiya/novel-chrome-extension` (adapter half), `asonkiya/karabiner-config` (macOS key layers and the wheel HUD that the vibeOS shell should eventually reproduce in Quickshell).
