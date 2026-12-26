# Handoff: starting vibeOS development in Claude Code

Written 2026-12-18 from a research and feasibility session. This was the starting plan: the desktop has since been built (milestones 1-6 and more), so read `CLAUDE.md` for the current state. Commands marked **untested** were not run end to end.

## The setup: two places, one repo

| | Cloud session | Parallels VM on the Mac |
|---|---|---|
| Runs | Quickshell on a headless Sway | The real Hyprland + Quickshell desktop |
| Good for | All shell work: bar, launcher, widgets, wheel HUD | Compositor Lua, effects, final checks |
| Agent loop | Edit QML, reload, screenshot, inspect | Same, with Claude Code CLI inside the VM |
| Touches the Mac | Not at all | One window; snapshots are the undo |

Both pull the same git repo, which holds the desktop config. QML is not architecture-specific, so cloud (x86_64) and VM (aarch64) can share it.

## Step 0: create the repo

One new GitHub repo for the desktop config (suggested layout below). The cloud session and the VM both clone it.

```
shell/            Quickshell config (shell.qml and modules)
compositor/       Hyprland Lua config; later a niri/ sibling if needed
dev/              headless compositor config, screenshot helpers
INTEROP.md        moved here from this folder once the repo exists
```

## Step 1: cloud environment

Create a custom cloud environment for Claude Code cloud sessions.

**Network access:** Custom, keeping the default trusted domains, plus:

```
cache.nixos.org
channels.nixos.org
```

Both were blocked under the default rules on 2026-12-18. `conda.anaconda.org`, Ubuntu's apt mirrors and public GitHub clones were reachable by default.

**Setup script (untested as a whole):**

```sh
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
# Headless compositor + screenshot tool. Verified working in the sandbox on 2026-12-18.
apt-get install -y -qq sway grim wayland-protocols foot

# Quickshell via Nix. UNTESTED: needs the two Nix hosts above, and the nixpkgs
# flake fetch from GitHub may or may not pass the session's GitHub proxy.
nix profile install nixpkgs#quickshell || echo "nix install of quickshell failed; see HANDOFF.md fallback"
```

**If the Nix install fails**, the fallback is a source build. What was established:
- Ubuntu 24.04's own Qt is 6.4.2, too old (Quickshell needs 6.6+).
- conda-forge carries `qt6-main` and `qt6-wayland` 6.12.1 with the private headers Quickshell needs, plus `cmake`, `ninja`, `gxx_linux-64`, `cli11`, `libdrm`, `spirv-tools`, `wayland` (includes `wayland-scanner`), `libxkbcommon`, `libegl-devel`, `libgl-devel`. `wayland-protocols` comes from apt.
- This configure line succeeded against that toolchain; the build was stopped at 64 of 1101 steps, so a finished binary is **unproven**:

```sh
cmake -GNinja -B build -DCMAKE_BUILD_TYPE=Release \
  -DCRASH_HANDLER=OFF -DUSE_JEMALLOC=OFF -DX11=OFF \
  -DSERVICE_PIPEWIRE=OFF -DSERVICE_PAM=OFF -DSERVICE_POLKIT=OFF -DSCREENCOPY=OFF
```

  Source: `github.com/quickshell-mirror/quickshell` (commit 9b0f339, 2026-10-17). Set `CC`/`CXX` to the conda compilers, `CMAKE_PREFIX_PATH` to the conda env, and `PKG_CONFIG_PATH` to include both the env and `/usr/share/pkgconfig`.

## Step 2: the agent loop in the cloud

The sandbox has no GPU and no `/dev/dri`, 2 cores, about 7 GB RAM. Software rendering only.

Start a headless compositor (verified: a 1600x900 screenshot came back with the configured background colour):

```sh
export XDG_RUNTIME_DIR=/tmp/run; mkdir -p $XDG_RUNTIME_DIR; chmod 700 $XDG_RUNTIME_DIR
cat > /tmp/sway.conf <<'CONF'
output HEADLESS-1 resolution 1600x900 bg #1e1e2e solid_color
CONF
WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
  sway -c /tmp/sway.conf --unsupported-gpu &
export WAYLAND_DISPLAY=wayland-1    # check: ls $XDG_RUNTIME_DIR
```

Run the shell and look at it (**untested** past this point):

```sh
QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software qs -p shell/shell.qml &
grim /tmp/shot.png        # then read the image
qs ipc show               # what the running shell exposes
```

Loop: edit QML, let Quickshell reload on save, `grim`, inspect, commit.

Limits of the cloud side:
- `QT_QUICK_BACKEND=software` means no shaders or blur. Check those in the VM.
- Sway stands in for Hyprland, so anything using Hyprland-specific Quickshell modules must be checked in the VM.
- Background processes may be stopped when a turn ends. Restart the compositor at the start of each working turn.

## Step 3: the VM (can wait until the shell has something to show)

- Parallels on the Mac, Omarchy ARM image. In the one direct comparison found (Nov 2026, M4 Mac, Omarchy 4.5 RC2), Parallels 27 ran Hyprland with a Qt Quick shell with no tweaks; UTM 5 needed hardware OpenGL enabled; VMware Fusion black-screened the shell unless it was software-rendered. Single source.
- Snapshot before each agent session.
- Install Claude Code CLI in the VM, clone the repo, point Quickshell at `shell/`.
- Agent-control MCP servers for Hyprland exist (hypruse, hyprcu). They drive apps and take screenshots; they do not author UI. Evaluate before trusting.

## First milestones

1. Prove the loop: a one-line bar renders on headless Sway and shows up in a screenshot.
2. A bar with clock and workspaces, then the same content as a floating widget, switched by editing one file. This is the "search bar becomes a widget" test.
3. A launcher/search surface.
4. The wheel HUD from `karabiner-config`, ported to Quickshell, fed by the data format in `INTEROP.md`.
5. Bring up the VM, run the same shell on Hyprland, add the Lua compositor config.
6. First cross-project link: the shell shows actions for a page kind reported by the browser extension.

Measure edit-to-visible time at milestone 1 and write it down. No source has a number.

## Findings, 2026-12-18 (first build session)

The cloud session was skipped: Docker on the Mac runs the same loop locally on arm64, which also matches the future VM. Everything is under `dev/`; `dev/vibe` is the driver.

- **Install.** `nixos/nix` + nixpkgs `1e69be9` gives Quickshell 0.3.2 on aarch64. Use `sway-unwrapped`; the wrapped `sway` derivation fails to build in the container.
- **Milestone 1** done: bar renders on headless Sway (pixman), shows in `grim`.
- **Milestone 2** done: workspaces (via `Quickshell.I3` on Sway) and clock; `shell/Config.qml` `barMode` switches between a full-width panel and a floating pill, by editing that one line. Screenshots in `dev/shots/` (gitignored).
- **Reload trap.** On the Docker Desktop bind mount, a host-side atomic save (temp file + rename; Claude's Edit tool does this) kills Quickshell's per-file inotify watch, so nothing reloads. A recursive *directory* inotify watch does see those saves. `dev/watch.sh` runs one and calls `qs ipc call dev reload`; the shell's own watcher is turned off there (`VIBEOS_POLL_RELOAD=1`). Not expected to matter in the VM, where files are local.
- **Edit-to-visible, measured** (`dev/vibe measure`, software rendering, 1600x900): ~120 ms from save until a screenshot differs, of which ~30 ms is the watcher and ~40 ms is grim. An earlier 50 ms polling watcher gave 100-155 ms and cost ~20-30 % idle CPU; the inotify one idles at 0 %.
- **Failed reload** (was unverified): the previous shell keeps running, and a popup shows the error chain down to file:line. If the *first* load fails, `qs` exits; `dev/session.sh` restarts it in a loop so the next save recovers.
- Quickshell shows a "Config reloaded" toast on every success; `shell/Dev.qml` suppresses it (it covers screenshots) and keeps the failure popup.
- The clock shows UTC because the container has no timezone set.

Next: milestone 3 (launcher/search surface).

## Findings, 2026-12-18 (second session: milestones 3, 4, 6 and Hyprland prep)

Status: milestones 1-4 and 6 done in Docker; 5 (VM) is next. `CLAUDE.md` has the map of the shell and the commands.

- **Launcher (M3).** `shell/launcher/`. Providers (page actions, commands, workspaces, desktop apps) and a fuzzy ranker. `Config.launcherMode` is `bar` (results drop down from the bar's search pill) or `spotlight`. Typing, arrows and Enter tested through `wtype`.
- **Wheel HUD (M4).** `shell/wheel/`, a port of karabiner-config's Swift wheel: same data shape as `sublayers.json`, same geometry and timing constants, same ring split. One change for Linux: the wheel takes the keyboard itself, so compositor bindings only call `wheel open <layer>`. A held modifier keeps it in the quiet state and its release closes it. A tap runs the item and closes. A key inside the 400 ms hold runs without the wheel ever showing. `_page` is a dynamic layer built from the focused bus surface.
- **Bus (M6, vibeOS side).** `bus/vibeos-bus` is a separate daemon, not the shell. The shell reloads constantly, and owning the socket would drop every adapter on each reload. The bus replays the last announce and record per surface on connect (this answers INTEROP's "get vs push" question for now) and emits `gone` when a surface's connection drops. Message shapes are unchanged, so `INTEROP.md` was not edited. (adaptive-ui, the planned other side, was since built here instead: see `research/adaptive-ui-spec.md`.) `bus/native-host` is the browser bridge; `bus/test_bus.py` passes on macOS and Linux. Bar, wheel and launcher all act on a mock `chapter` surface end to end.
- **Live editing.** The launcher and wheel keep their open state across reloads (`PersistentProperties`), so they can be restyled while on screen.
- **Hyprland cannot run in Docker on a Mac.** Aquamarine needs a DRM render node for its buffer allocator, both for the headless backend and nested in Sway. Hyprland's own CI uses a QEMU VM with virtio-gpu. `HYPRLAND_HEADLESS_ONLY` is read by nothing in 0.57.2. `--verify-config` does work, and it runs the Lua, so `dev/hypr verify` checks `compositor/hyprland.lua` and `dev/hypr probe` reads the API (`research/hyprland-0.57.2-lua-api.md`). Quirk: the first verify in a fresh container segfaults, and `error()` in a probed config segfaults too; the helper works around both.
- **Dispatch changed.** In 0.55+, dispatch is Lua: `hyprctl dispatch X` runs `return hl.dispatch(X)`. Quickshell's `Hyprland.dispatch` passes its string through, so `HyprlandBackend.qml` now sends `hl.dsp.focus({ workspace = 2 })` and similar. The names are checked against the binary; the runtime behaviour is not.
- **More Docker dev-box quirks,** all handled in `dev/watch.sh`:
  1. Directories created on the host aren't watched, so the watcher restarts when the tree changes.
  2. A file replaced by unlink + create (git checkout) reads as missing for ~0.5 s, so the watcher waits until it's readable.
  3. After a failed reload, Quickshell 0.3.2 ignores the next IPC reload, so the watcher restarts `qs` cold (~0.4 s).
  
  Normal edit-to-visible time is still ~120-150 ms.
- **`wtype`** drops the first key of every invocation (`dev/vibe type` adds the delay). `-M logo` sets modifier state without sending a Super key event; use `-P Super_L`/`-p Super_L` to simulate holding the key.

Next: the VM (M5). Install Omarchy ARM in Parallels, snapshot, clone the repo, run `./install.sh`, then check what has only been verified statically: Hyprland dispatch from the shell, the layer rules, the wheel's hold/release with a real keyboard, and auto-reload of the Lua config through the symlink.
