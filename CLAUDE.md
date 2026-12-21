# vibeOS

A Linux desktop whose look, layout and behaviour can be reworked on the spot, by editing code that reloads live. Status as of 2026-12-21: milestones 1-6 done, then a macOS-style dark desktop (owner's taste: Mac-like, dark only, small dense UI) built and verified in the VM. Bar, launcher, wheel HUD and the bus to adaptive-ui (mock surface) were built in a local Docker dev box (headless Sway) and now run on real Hyprland 0.57.2 in a Parallels VM (Omarchy 4.6.1 ARM, see "VM" below). See "Dev loop" and "Map" below and the findings at the end of `HANDOFF.md`.

Read in this order (`INTEROP-desk.md` is the activity-log contract with desk, the owner's macOS setup):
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
| `shell/Config.qml`, `~/.config/vibeos/settings.json` | Switches with defaults in Config.qml, the owner's choices in `~/.config/vibeos/settings.json`, **outside the repo** so syncs and updates never reset them (System Settings, Super+, writes it via `Config.set`; the vibe agent gets `--add-dir` for it): `look` mac/vibe, `barMode`, `wallpaper`, `dock`, `dockIcon`, `dockMagnify`, `hotCorners`, `idleLockMinutes`, `wheelMode` | New setting = a `pref("key", default)` line here, plus a row in `system/Settings.qml` |
| `shell/Theme.qml`, `shell/wheel/WheelTheme.qml` | Every colour, size and time | Edit values; the wheel's mirror karabiner-config's `hud/Theme.swift` |
| `shell/layouts/` | Where the bar sits (PanelBar, FloatingBar), the Wallpaper and the Dock | New placement = new file + a `Config` value; `Config.wallpaper`, `Config.dock`; pinned dock apps in `~/.config/vibeos/dock.json` (Keep in Dock), defaults in `layouts/dock.json` |
| `shell/modules/` | Bar pieces. `MacBarContent.qml` (look "mac"): ✦ menu, app name + app menu, battery, Control Center, search, clock (opens Notification Center). `BarContent.qml` (look "vibe"): pills, search pill | Add to the content file for the look |
| `shell/switcher/` | App switcher, Super+Tab (MRU, tap flips; gesture tracked in hyprland.lua) | `Theme.switcher*` |
| `shell/notify/` | Notification daemon, banners, Notification Center + calendar, Do Not Disturb | `Theme.notify*` |
| `shell/control/` | Control Center (Super+C), volume OSD, Audio/Media singletons | Tiles in `ControlCenter.qml` |
| `shell/system/` | ✦ menu, power confirmations (60 s, like macOS), About, shortcut sheet (Super+/), `Menu.qml` (popup menus) | `SystemState.actions`; keep `Shortcuts.qml` in step with hyprland.lua |
| `shell/clipboard/` | Clipboard history, Super+Shift+V (in memory only; pastes Ctrl+V or Ctrl+Shift+V in terminals) | |
| `shell/overview/` | Mission Control (Super+Up): desktops strip, live window thumbnails | Hyprland-specific |
| `lock/` | Lock screen, a **separate** Quickshell config (never live-reloaded); `compositor/lock.sh`, Super+Ctrl+Q | Test with a pam_permit config via `VIBEOS_LOCK_PAM`/`_DIR`; `allow_session_lock_restore` recovers a dead lock |
| `shell/launcher/Providers.qml` | What search finds: page actions, commands, workspaces, apps (frecency via `Recents.qml`), plus calculator, web search and Ask vibe | Add a list of `{title, subtitle, tag, run, icon?, glyph?, boost?}` and include it in `all` |
| `shell/wheel/wheel.json` | Wheel layers and items, sublayers.json shape | Items take `run`, `workspace`, `compositor`, or `group` (+`layer`) |
| `shell/bus/kinds.json` | Labels and keys for each record kind's actions | Add a kind here; the wheel `_page` layer and launcher pick it up |
| `shell/vibe/`, `agent/vibe-agent` | The vibe HUD (Super+A): ask for a change, watch Claude Code make it, undo it. The agent runs detached and writes `$XDG_RUNTIME_DIR/vibeos/agent.jsonl`, which the HUD watches; each run commits the files it touched (`vibe: ...`) | Look in `Hud.qml`/`Thread.qml`; `VIBEOS_AGENT_FAKE=1` (or `=edit`) runs without Claude |
| `shell/compositor/` | The only compositor-specific QML (Sway, Hyprland backends; `Snap.qml` window tiling, Super+Ctrl arrows/UIJK/F/C/R) | A new compositor = a new backend implementing the 5 functions |
| `compositor/hyprland.lua` | Hyprland: monitor, look, keys to shell IPC; `style = "desktop"` (floating windows, shadows, title bars) or `"tiling"` | `dev/hypr verify` |
| `compositor/screenshot.sh`, `lock.sh`, `restart-shell.sh` | Screenshots (Super+Shift+S, Print, Super+Print); start the lock; restart a stuck shell (Super+Ctrl+Shift+R, outside the QML on purpose) | |
| `compositor/gtk.css` | GTK 4 window buttons as macOS traffic lights (linked to `~/.config/gtk-4.0/gtk.css`; gsettings button-layout `close,minimize,maximize:`) | Apps read it at start |
| `compositor/build-hyprbars.sh` | Builds the hyprbars title-bar plugin for the running Hyprland (no hyprpm on Omarchy ARM) into `~/.local/share/vibeos/`, where hyprland.lua loads it, guarded | Run in the VM by the owner (the agent may not build downloaded code) |
| `mods/`, `bin/vibe`, `browser/`, `apps/` | Past the app boundary. **Mods**: `mods/<host>.css|.js` change a site (every Chrome tab and web-app window, subdomains too), `mods/app/<desktop id>.css|.js` an Electron app; live on save (~60 ms), undone on the next save or delete. Scripts get `vibeos` (`bus/mod-runtime.js`): `vibeos.adapter({kind, actions, record})` makes the page a typed surface whose actions show in the app menu, the wheel's Page layer (Super+W, .) and Spotlight; `vibeos.onCleanup(fn)`; `vibeos.chapter({...})` makes a reading site a `chapter` surface with the shared dark reading style (defaults guess the text and next/prev links; novellunar, royalroad done); `vibeos.chat({...})` makes a messaging app a `chat` surface (`read`, `chats`, `open`, `nextUnread`, `compose`, `draft`, `look`; **never sends**: draft fills the box, the owner presses Enter; record carries names and counts, no message text): Discord and WhatsApp verified signed in (Slack not yet signed in, selectors unchecked). Chat apps share one look: the palette is `CHAT_CSS` in `bus/mod-runtime.js` (the shell's Theme colours, keep in step), each app's `mods/<host>.css` maps its colour variables onto `--vibe-*` under `html.vibeos-chat` (set on every element with `!important`: both apps define their variables on nested/generated classes); `look` toggles it. YouTube (`mods/youtube.com.js`) has transcript, chapters, speed. Every page/window is a bus surface even without a mod (kind `page`). **`bin/vibe`**: `ls`, `focused`, `get`, `do ID ACTION [JSON]`, `eval ID 'JS'`, `windows`, `activity`, `shell`; IDs can be bare names (`youtube.com`): the LLM's direct handle (the vibe agent may run it). Plumbing: `bus/vibeos-mods` pushes mods (INTEROP `style`/`script`); `browser/extension` (MV3, ID `ifmglamlhbcdjjcciaonapoamcdbbkeh`, userScripts API, needs "Allow User Scripts" on, which is set) applies them in Chrome and answers invoke/eval; installed by `browser/install-extension.sh` (ExtensionInstallForcelist policy: Omarchy owns ExtensionSettings, and Chrome doesn't merge one policy across files; signing key `~/.local/share/vibeos/extension.pem` in the VM, `~/.config/vibeos-dev/extension.pem` on the Mac, never in the repo; a new version installs only after removing and restoring the policy, see that script). `apps/install-electron.sh` gives every Electron app a desktop override with `--remote-debugging-port` (`X-VibeOS-Port`; skips Claude desktop, which refuses); `apps/vibeos-electron` applies mods over CDP. `apps/vibeos-native`: every GTK/Qt/LibreOffice window is a surface through AT-SPI (kind `native`: `tree`, `text`, `click`, `type`, `focus`, `key`, any app, no per-app code; Qt needs `QT_LINUX_ACCESSIBILITY_ALWAYS_ON`, set in hyprland.lua, not for the shell). `apps/vibeos-tmux`: every tmux session is a surface (`tmux:<session>`, kind `terminal`: `read`, `run` (types a command, returns its output once the shell is back), `type`, `keys`, `panes`, `window`, plus next/prev/new/split/zoom/interrupt for the wheel); focused when a terminal in front runs a client of it (process ancestry, then tmux's focused flag), which also fills the activity log's surface column; one instance (flock). Actions marked `"menu": false` in kinds.json stay out of the wheel, app menu and Spotlight. `browser/dev-chrome`: a throwaway profile for testing | New site or app behaviour: a file in `mods/`. Inspect first with `bin/vibe eval` |
| `shell/system/Activity.qml` | The activity log (`INTEROP-desk.md`, desk's format): what was in front and when, to `~/.local/state/desk/activity.tsv`. Personal data, never in the repo; `vibe activity [hours]` reads it | Contract changes go through `INTEROP-desk.md` |
| `bus/` | INTEROP v0 bus daemon, browser native host, mock surface, test | Contract changes go through `INTEROP.md` |

Other behaviour worth knowing: desktop style is click-to-focus; Super+M minimizes to `special:minimized` and the dock lists minimized windows (compositor interface: `minimized/minimize/unminimize`); dragging a window to a screen edge tiles it (two non-consuming mouse binds in hyprland.lua); Spotlight also finds files (`launcher/FileSearch.qml`, fd).

IPC targets (`qs -p shell ipc show`): `dev` (reload, barMode), `launcher`, `wheel`, `bus`, `vibe`, `switcher` (step/commit/cancel with gesture numbers), `notifications` (toggleCenter/setDnd/clear/state), `control`, `audio`, `media`, `system` (menu/about/shortcuts/ask/cancel/state; `ask` only shows a confirmation), `overview`, `windows` (snap), `clipboard`, `compositor` (minimize/minimized). A singleton that only answers IPC must be referenced (see `ipcOnly` in shell.qml) or it never loads.

## VM (real Hyprland)

Parallels VM `vibeos`, made by `vm/make-vm.sh` (unattended Omarchy install from a cidata disk, deferred provisioning: no credentials in the repo). User `ahriman`, `ssh ahriman@10.211.55.9` with the Mac's key; repo at `~/vibeOS`. Passwordless sudo (`vm/grant-sudo`, `/etc/sudoers.d/90-vibeos-agent`). If Hyprland crashes, its watchdog restarts it in safe mode (fallback config, no shell): click **Load config** in its dialog, then start the shell with `hyprctl dispatch 'hl.dsp.exec_cmd("qs -p ~/vibeOS/shell")'` and load hyprbars (`build-hyprbars.sh` does it); `hyprland.start` doesn't run again. Logging out needs the owner's password (greetd autologins once per boot). Display 2560x1600 at scale 1.6 (`~/.config/hypr/local.lua`, from `vm/local.lua`): a 1600x1000 logical desktop.

**Use `vm/vm`** (run it with no args for help): `look NAME` (screenshot at logical size + state), `zoom X Y W H`, `state` (windows, layers, IPC state, Hyprland config errors, shell warnings since reload), `click/move/drag/scroll` (a real mouse via `vm/vpointer`, Wayland virtual pointer), `key super+tab` (real keys via prlctl; XFree86 codes, arrows differ from evdev+8), `type`, `ipc`, `sh`, `push` (copy the working tree, reloads), `sync` (ship commits; stashes VM-side changes), `check [--fresh] [--reload]` (pass/fail per part of the session, from the shell's own `health state` IPC and Hyprland; run it after any change that touches startup), `measure` (edit-to-visible: ~180 ms on real Hyprland, 2026-12-21). Quickshell's own watch misses some saves that replace the file, so `compositor/reload-watch.sh` (inotify, started with the shell by `restart-shell.sh`) reloads the shell on every .qml/.js save and Hyprland on hyprland.lua saves; Quickshell's watch is off while it runs (`VIBEOS_POLL_RELOAD=1`). Killing these by pattern over SSH: `pkill -f` matches its own `bash -c` command line, so restart through `restart-shell.sh` instead. Snapshots (`prlctl snapshot-list vibeos`): "fresh install", "bootstrapped", "vibeOS running", "vibe HUD", "vibe HUD live", "desktop style", "mac look", "night 1". Omarchy's idle suspend froze the VM once (guest clock stopped, SSH "host is down"); `omarchy-toggle-idle stay-awake` is set, and switching to a snapshot recovers. To sync the VM repo, `git bundle create` + scp + `git fetch`/reset there; it commits as "vibe agent".

Verified there (2026-12-20/21, with real keys and the virtual mouse): autostart after a reboot (bus, shell, hyprbars over IPC; the dock needed to depend on `DesktopEntries.applications` since lookups at login run before the app scan; Omarchy's `owed` wallpaper service drew over ours and is disabled by install.sh), title bars (hyprbars built by the owner; loaded over IPC after start because `hl.plugin.load` inside a config reload hung Hyprland; bars off for apps that draw their own: Chrome, GNOME apps; minimize button works), System Settings (wallpaper grid, dock size, live), menu-bar tray (Chrome's menu, activate), click-to-focus, minimize + dock restore, drag-to-edge tiling, GTK traffic lights (red/green work), clipboard history paste, file search, hot corners, restart-shell hatch; Mac look (menu bar, Spotlight with icons, calculator, web search), dock magnification/right-click menu/keep-remove, app switcher (tap and hold), wheel release via the raw key handler, notifications (banners, timeout, Center, click to dismiss), Control Center (volume slider, battery, power modes), volume OSD, ✦ menu, About, shortcut sheet, power confirmation (shown and cancelled only), window tiling, Mission Control (live thumbnails, click to focus), screenshots, lock screen (wrong password, crash recovery, unlock with a test PAM config). Hyprland gotchas found: a modifier's release bind never fires once another key was pressed while it was held (use `hl.on("input.keyboard.key")`, args keycode/time/state); a submap with no binds is dropped; an IPC function named `show` is unreachable. Earlier: desktop style (wallpaper, dock with real icons and running dots, new windows floating and centred with shadows; dock clicks and hover need a mouse, untested; title bars need hyprbars built); vibe HUD end to end with real Claude Code (~/.local/bin/claude, signed in): Super+A, a request, live edit, commit, undo, the agent screenshotting with grim to check its work. Quickshell's file watch misses Claude Code's saves (it replaces the file), so vibe-agent calls `dev reload` after each shell/ edit; edits from other tools that replace files may need the same. Shell dispatch (workspace, focus, fullscreen); Super+W/Space/Return binds; wheel hold/tap/fast with real keys (needs the `vibeos-wheel` submap, see `compositor/hyprland.lua`); launcher typing and launching; Hyprland auto-reload on atomic save through the symlink; Quickshell reload on save.

Activity and reading (2026-12-21): the activity writer (focus lines with the surface, `start` once per shell process not per reload, `stop` from restart-shell.sh, `idle` after 180 s stamped back, resume on input, nothing while locked via IPC); YouTube transcript (via the page's own transcript panel; the captions endpoint answers empty without the player's token), chapters, speed; the reader on novellunar (Cloudflare check passes by itself after a few seconds; never click it) and royalroad. Native apps through AT-SPI: Nautilus (read, open a folder, back, search), LibreOffice Calc (cells, formulas, values read back), calibre's viewer (Qt). tmux: `run`/`read`/`interrupt` from `vibe`, the wheel's Terminal page in a foot window attached to a session (Ghostty doesn't open in the VM; foot does). Chat (Discord, WhatsApp web apps, signed in): read, chats, open, draft, checked without printing message text. Rich editors keep their own model: Discord's (Slate) ignores `execCommand('insertText')` (the box shows text the editor doesn't have), so `draft` sends a `beforeinput` insertText first; WhatsApp ignores a bare click on a chat row, so `open` clicks what is drawn at the row's centre with pointer events. Clearing a box from page code doesn't work in either; real keys do (wtype ctrl+a, BackSpace). Opening an unread WhatsApp chat sends read receipts: don't test `open`/`nextUnread` on unread chats. GTK 4 rows/icons have no AT-SPI action (click = focus + Return) and GTK 4 fields take no text over AT-SPI (type = focus the window + wtype). Hyprland gotcha: after wtype types, `send_shortcut` answers "key not found" (it uses wtype's keymap) until a real key is pressed; the shell and vibeos-native fall back to wtype. `vm/vm push` now also ships mods/, bus/, bin/, apps/, browser/ (daemons need restart-shell.sh to pick up their own code).

Browser and apps (2026-12-21, `research/app-customization.md`): mods verified end to end: example.com (adapter, live update, cleanup), YouTube (video adapter driven from `vibe`, the wheel's Page layer and the app menu), VS Code (editor adapter, wheel), and the vibe agent writing a YouTube mod (hide comments and Shorts, a theater action) from one request, checking it with `vibe` and a screenshot. site CSS verified in the owner's Chrome (installed by policy) and `browser/dev-chrome` (tab and `--app` window, ~60 ms, removal, survives `browser/styles` being deleted by git); Electron app CSS verified in VS Code (live ~60 ms, survives a window reload) and Obsidian. Branded Chrome 159 ignores `--load-extension`. Omarchy web apps are `--app` windows of the owner's default Chrome profile, so the extension covers them. Electron: VS Code and Obsidian accept `--remote-debugging-port` (launched through Hyprland's env; CSS injected live into VS Code over CDP); Claude desktop refuses to start with any debugging switch. Launched from SSH without the session env, Electron apps start with no window.

## Unverified, check before relying on it

- Wi-Fi, Bluetooth and brightness UI: the VM has none of that hardware.
- Idle lock (`idleLockMinutes`, off by default), battery alerts, Now Playing (no player ran), XF86 media keys (prlctl can't send them).
- Snapshots/`vm/vm sync`: git deletes and rewrites files, which once left Hyprland showing "cannot open hyprland.lua"; sync and the agent's undo now reload Hyprland afterwards.
- `hyprctl eval` / `hyprctl repl`, per the v0.57.2 source, not run.
- Whether Quickshell installs via Nix in a *cloud* session (it does in local Docker on arm64).
- Edit-to-visible on real Hyprland in the VM. Measured only in Docker (see `HANDOFF.md`).

## Sibling project

`../adaptive-ui` is the browser side of the same idea: per-site adapters turn a web page into a typed record plus named actions, and views and key bindings are written against the record type. Its design brief is `../adaptive-ui/SPEC.md`. Both projects speak the contract in `INTEROP.md`.

Related repos: `asonkiya/novel-chrome-extension` (adapter half), `asonkiya/karabiner-config` (macOS key layers and the wheel HUD that the vibeOS shell should eventually reproduce in Quickshell).
