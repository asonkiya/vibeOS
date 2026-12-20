# vibeOS

A Linux desktop whose look, layout and behaviour can be reworked on the spot, by editing code that reloads live. Status as of 2026-12-20: milestones 1-6 done. Bar, launcher, wheel HUD and the bus to adaptive-ui (mock surface) were built in a local Docker dev box (headless Sway) and now run on real Hyprland 0.57.2 in a Parallels VM (Omarchy 4.6.1 ARM, see "VM" below). See "Dev loop" and "Map" below and the findings at the end of `HANDOFF.md`.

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
- **Pin the Hyprland version.** It replaced its config language in 2026 and removed `hyprland.conf` in 0.57. Assume remembered pre-0.55 syntax is wrong. Check names in `research/hyprland-0.57.2-lua-api.md`, syntax in `compositor/reference-default-0.57.2.lua`, and run `dev/hypr verify` after every edit to `compositor/hyprland.lua`.
- **Dispatch is Lua since 0.55**: `hyprctl dispatch 'hl.dsp.focus({ workspace = 2 })'`, and the same string through Quickshell's `Hyprland.dispatch`. The reload call is `hl.dsp.reload_config()` (dispatched); there is no `hl.reload_config`.
- **Keep the lock screen out of the live-edit loop.** Quickshell had session-lock crash fixes in three consecutive releases.
- **Quickshell IPC functions need explicit types**, take at most 10 arguments, and only string/int/bool/real/color. Pass structured data as one JSON string. Don't name one `show`: `qs ipc call T show x` collides with `qs ipc show`.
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

Edit files under `shell/` and save; the shell reloads in ~80 ms. Other commands: `dev/vibe type 'text' -k Return` (keyboard; wtype drops the first key without its built-in delay), `dev/hypr verify` / `dev/hypr probe 'EXPR'` (Hyprland 0.57.2 config checks; needs `docker build -t vibeos-hypr -f dev/Dockerfile.hyprland dev`), `python3 bus/test_bus.py`, `docker exec -d vibeos-dev python3 /repo/bus/mock-surface` (a fake browser chapter on the bus).

## Map

| Where | What | To customize |
|---|---|---|
| `shell/Config.qml` | Layout switches: `barMode` panel/floating, `launcherMode` bar/spotlight | Add a switch here, read it where it matters |
| `shell/Theme.qml`, `shell/wheel/WheelTheme.qml` | Every colour, size and time | Edit values; the wheel's mirror karabiner-config's `hud/Theme.swift` |
| `shell/layouts/` | Where the bar sits (PanelBar, FloatingBar), the Wallpaper and the Dock | New placement = new file + a `Config` value; `Config.wallpaper`, `Config.dock`; pinned dock apps in `layouts/dock.json` |
| `shell/modules/` | Bar pieces (Workspaces, Clock, SearchPill, SurfaceWidget) | Add to `BarContent.qml` |
| `shell/launcher/Providers.qml` | What search finds: page actions, commands, workspaces, apps | Add a list of `{title, subtitle, tag, run}` and include it in `all` |
| `shell/wheel/wheel.json` | Wheel layers and items, sublayers.json shape | Items take `run`, `workspace`, `compositor`, or `group` (+`layer`) |
| `shell/bus/kinds.json` | Labels and keys for each record kind's actions | Add a kind here; the wheel `_page` layer and launcher pick it up |
| `shell/vibe/`, `agent/vibe-agent` | The vibe HUD (Super+A): ask for a change, watch Claude Code make it, undo it. The agent runs detached and writes `$XDG_RUNTIME_DIR/vibeos/agent.jsonl`, which the HUD watches; each run commits the files it touched (`vibe: ...`) | Look in `Hud.qml`/`Thread.qml`; `VIBEOS_AGENT_FAKE=1` (or `=edit`) runs without Claude |
| `shell/compositor/` | The only compositor-specific QML (Sway, Hyprland backends) | A new compositor = a new backend implementing the 4 functions |
| `compositor/hyprland.lua` | Hyprland: monitor, look, keys to shell IPC; `style = "desktop"` (floating windows, shadows, title bars) or `"tiling"` | `dev/hypr verify` |
| `compositor/build-hyprbars.sh` | Builds the hyprbars title-bar plugin for the running Hyprland (no hyprpm on Omarchy ARM) into `~/.local/share/vibeos/`, where hyprland.lua loads it, guarded | Run in the VM by the owner (the agent may not build downloaded code) |
| `bus/` | INTEROP v0 bus daemon, browser native host, mock surface, test | Contract changes go through `INTEROP.md` |

IPC targets (`qs -p shell ipc show`): `dev` (reload, barMode), `launcher` (open/close/toggle/isOpen), `wheel` (open/press/close/setMode/state), `bus` (state, invoke), `vibe` (toggle/close/ask/undoLast/state).

## VM (real Hyprland)

Parallels VM `vibeos`, made by `vm/make-vm.sh` (unattended Omarchy install from a cidata disk, deferred provisioning: no credentials in the repo). User `ahriman`, `ssh ahriman@10.211.55.9` with the Mac's key; repo at `~/vibeOS`. In an SSH session run `. ~/.vibeos-env` first (Wayland/Hyprland env), then `hyprctl ...` and `qs -p ~/vibeOS/shell ipc ...` work. Push edits with `rsync -a shell compositor ahriman@10.211.55.9:vibeOS/`: both Quickshell and Hyprland reload on their own. Screenshot: `prlctl capture vibeos --file F.png`. Real key events: `prlctl send-key-event vibeos -k CODE -e press|release`, codes are evdev+8 (W=25, 2=11, Return=36, Space=65) except Super = 115. Snapshots: "fresh install", "bootstrapped", "vibeOS running", "vibe HUD" (`prlctl snapshot-list vibeos`). Omarchy's idle suspend froze the VM once (guest clock stopped, SSH "host is down"); `omarchy-toggle-idle stay-awake` is set, and switching to a snapshot recovers. To sync the VM repo, `git bundle create` + scp + `git fetch`/reset there; it commits as "vibe agent".

Verified there (2026-12-20): desktop style (wallpaper, dock with real icons and running dots, new windows floating and centred with shadows; dock clicks and hover need a mouse, untested; title bars need hyprbars built); vibe HUD end to end with real Claude Code (~/.local/bin/claude, signed in): Super+A, a request, live edit, commit, undo, the agent screenshotting with grim to check its work. Quickshell's file watch misses Claude Code's saves (it replaces the file), so vibe-agent calls `dev reload` after each shell/ edit; edits from other tools that replace files may need the same. Shell dispatch (workspace, focus, fullscreen); Super+W/Space/Return binds; wheel hold/tap/fast with real keys (needs the `vibeos-wheel` submap, see `compositor/hyprland.lua`); launcher typing and launching; Hyprland auto-reload on atomic save through the symlink; Quickshell reload on save.

## Unverified, check before relying on it

- Autostart: `hl.on("hyprland.start")` starting the bus and shell at login. In the VM they were started by hand into a session that began on Omarchy's config, which also autostarts Omarchy's own Quickshell shell (`/usr/share/omarchy/bin/omarchy-launch-shell`) and may still do so at the next login.
- `hyprctl eval` / `hyprctl repl`, per the v0.57.2 source, not run.
- Whether Quickshell installs via Nix in a *cloud* session (it does in local Docker on arm64).
- Edit-to-visible on real Hyprland in the VM. Measured only in Docker (see `HANDOFF.md`).

## Sibling project

`../adaptive-ui` is the browser side of the same idea: per-site adapters turn a web page into a typed record plus named actions, and views and key bindings are written against the record type. Its design brief is `../adaptive-ui/SPEC.md`. Both projects speak the contract in `INTEROP.md`.

Related repos: `asonkiya/novel-chrome-extension` (adapter half), `asonkiya/karabiner-config` (macOS key layers and the wheel HUD that the vibeOS shell should eventually reproduce in Quickshell).
