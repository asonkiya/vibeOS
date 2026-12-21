# Port plan: desk (macOS keyboard layers) -> vibeOS wheel

Sources read: desk `README.md`, `CHEATSHEET.md`, `AGENTS.md` (there is no CLAUDE.md), `profiles/*.ts`, `utils.ts` (createHyperSubLayer(s)), `hammerspoon/apps.lua`, `hammerspoon/sublayers.json`, `hud/Sources/KarabinerHUD/{Theme,HUDController,Model}.swift`. vibeOS: `CLAUDE.md`, `shell/wheel/*`, `shell/compositor/*`, `compositor/hyprland.lua`, `research/hyprland-0.57.2-lua-api.md`, `vm/install-apps.sh`.
Paths: desk = `<scratchpad>/desk`. Not read in depth: `hammerspoon/init.lua` (the fallback Lua wheel), `hud/Wheel.swift`, `Icons.swift`, `activity.*`, `usage.ts`, `tmux/sessions.py`, `trivia/games.py`.
Unsure items are marked UNSURE.

---

## 1. How desk works

### 1.1 Architecture
- Karabiner-Elements does the keys. `rules.ts` -> `profiles/normal.ts` (the assembler) -> `karabiner.json`. One Karabiner profile only; "modes" are Karabiner variables (`programming`, `reading`, `trivia`, `vim_mode`), so switching is instant (AGENTS.md: `switchMode`, `whenMode`, `whenNormal`).
- `createHyperSubLayers(map, extraConditions)` (utils.ts:493) turns a declarative map into manipulators. Each sublayer key `X` becomes a manipulator (utils.ts:340-424) that, while Hyper is held and no other sublayer variable is set, sets `hyper_sublayer_X=1` on press and 0 on release, and posts HUD `show`/`hide` events. Commands inside it are conditioned on that variable. A sublayer key cannot bind a command to itself (throws, utils.ts:354).
- A separate Swift agent (`hud/`) draws the wheel. It reads `hammerspoon/sublayers.json`, which `cheatsheet.ts` generates from the same TS maps, so the wheel cannot drift from the real bindings. Karabiner sends it JSON datagrams `{hud:"show",layer}`, `{hud:"press",code}`, `{hud:"hide"}`.
- `CHEATSHEET.md` and `sublayers.json` are generated outputs. `checks.ts` fails the build on a duplicate key or a shadowed binding.
- Hammerspoon (`init.lua`, `apps.lua`) does per-app mode switching and helper functions (zoom, window centring). Per `apps.lua` only `Godot -> programming` is active; iTerm auto-switch is commented out. Reading/Kindle and the vim_mode apps are commented out.

### 1.2 Trigger
- **Hyper = Caps Lock** (normal.ts:39, "Caps Lock -> Hyper Key"): while held sets `hyper=1` and posts `{hud:"show", layer:"_top"}`; on release `hyper=0` + `hide`; **tapped alone = Escape** (`to_if_alone`). Hyper is a variable, not real modifiers; CHEATSHEET calls it Hyper (Ctrl+Alt+Shift+Cmd).
- Sublayer key = a key held while Hyper is held. The chord is Hyper held, sublayer key held, command key tapped.
- Naga mouse (Razer thumb grid): 12 buttons arrive as `1..9 0 - =`, matched by vendor id (normal.ts:18). Middle button held = Naga key wheel (`deviceWheelHold`, tap threshold 350 ms). Not portable; skip (see Gaps).
- Other bare-key triggers: Hyper+X tap = Cmd+Tab, hold (>150 ms) = holds Cmd so Tab cycles (normal.ts:414). Hyper+Enter = vim mode on. Hyper+Space held in Reading/Trivia re-shows the mode's key wheel (`keysWheelHold`).

### 1.3 The HUD (what it shows and when)
- State machine (HUDController.swift header): `hidden --show--> pending --(400 ms)--> full --press--> quiet --hide--> hidden`. A press during `pending` is remembered and the wheel appears already "quiet". Fast chords never show it.
- Hold threshold: `Theme.holdMs = 400`. Sublayer `tap` threshold: `TAP_MS = 300` (utils.ts:148), shorter than the hold, so holding to read and letting go does nothing. Naga tap 350 ms.
- If a wheel is already up (Hyper wheel showing, then a sublayer key goes down), it switches instantly without the 400 ms.
- `full`: all wedges, hub (title + current mode name in accent). First command press lights its wedge (white lift 0.14 + 2 px accent edge, 100 ms) and the wheel steps back to `quiet` (scale 0.60, fill alpha 0.70, hub and vignette fade). In `quiet`, later presses flash their wedge for 100 ms.
- Release of the held key hides everything; a running 100 ms lit flash finishes first.
- Auto "keys wheel": entering Reading/Trivia (`ModeWatcher` -> `modeChanged`) shows that mode's `_keys` wheel (bare keys) with no hold, for 2500 ms (fade 200 ms), gone at the first bare key or next mode change.
- Rings: <=10 items one ring; <=12 and no groups one ring; groups present -> sublayers inner ring, direct commands outer; else digits inner and the rest outer (when each side <=14); else halve (Model.rings, Model.swift). Wedge = key letter + 2-line label (<=30 chars) + icon (SF symbol, app icon, bundle id, favicon by URL, or "default browser").
- Items with an `app` regex list are only drawn/active when the frontmost bundle id matches (`Model.visible`, first match per key wins).
- Dynamic menus: a `provider` shell command is run on every show and its JSON array becomes the items (Hyper+J tmux sessions).
- Geometry/colour: `Theme.swift` (size 0.70, hub 0.20, ring1 0.36, ring2 (0.28,0.64), accent #F5B26B, ink 0.11/0.11/0.13). Already mirrored 1:1 in `shell/wheel/WheelTheme.qml`.
- Material blur experiment exists but is off.

### 1.4 Modes (the "profiles")
There is one Karabiner profile ("Normal"); the four "modes" are variables. Switch: Hyper+M then `P`/`R`/`T` in Normal (normal.ts:234); inside a mode, bare Hyper+M returns to Normal. State is also mirrored to `/tmp/karabiner_mode_<name>` flag files (tmux status, SwiftBar, the HUD hub text). Godot focus auto-enables Programming.

### 1.5 Every binding

Hyper-direct and sublayer bindings. "Mode" column: N = Normal only, P = Programming only, A = all, !P = all except Programming.

**Hyper direct (top wheel outer ring)**

| Key | Mode | Action (macOS) |
|---|---|---|
| `;` | N | Raycast: zen-browser open-workspace |
| `Space` | N | Open Raycast (Reading/Trivia: hold = mode key wheel) |
| `H` `J` `K` | N | WhatsApp only: Cmd+1/2/3 |
| `Y` / `P` / `U` | N (Y,P also P) | Copy / Paste / Undo (Cmd+C/V/Z) |
| `/` | N | Cmd+F |
| `F` | N | Cmd+L |
| `Q` | N | Cmd+Q |
| `D` | N | Cmd+W |
| `N` | N | Cmd+T |
| `B` | A | iTerm only: Ctrl+B (tmux prefix) |
| `Enter` | A | Enter vim mode |
| `E` | A | Scratchpad: floating nvim in iTerm hotkey window, F18, centred (Hammerspoon) |
| `I` | A | Idea capture: floating nvim, F19, new timestamped idea file |
| `T` | A | Todo: floating nvim, F20, persistent todo.md |
| `=` / `-` | A | Zoom in/out: synthetic pinch gesture (Chromium: Cmd+=/Cmd+-) |
| `X` | A | tap = Cmd+Tab, hold = Cmd held, Tab cycles |
| `M` | P/R/T | Switch to Normal (N: it is the Modes sublayer) |
| `1`-`5` | P | Godot only: Ctrl+Cmd+1..5 |
| `R` / `B` | P | Godot only: Cmd+B / Cmd+R |

**`O` Open apps (A)**: `G` default browser; `E` Outlook; `D` Discord; `N` ZenNotes; `T` iTerm and switch to Programming; `Z` zoom.us; `F` Finder; `M` Messages; `P` iPhone Mirroring; `C` Screenshot app; `V` Surfshark; `W` WhatsApp. Programming adds `O T` = iTerm; the global block is spread after the mode fragments, so a mode's per-key override wins.
**`L` Lookup (A)**: `I` Instagram DM thread; `D` Photo Booth; `Y` youtube.com; `M` music.youtube.com; `T` mychtransit.org/map; `N` localhost:8080; `S` twitch.tv; `C` canvas.unc.edu; `G` github.com.
**`W` Window (A)**: `;` hide app (Cmd+H); `J`/`K` Ctrl+Left/Right (previous/next Space); `M` maximize (Raycast); `F` fullscreen (Ctrl+Cmd+F); `I`/`O` zoom in/out (Cmd+Shift+=/-); `U` Mission Control; `N` App Expose; `L` Cmd+Tab.
**`S` System (N)**: `I` vol+, `K` vol-, `M` mute, `U` bright+, `J` bright-, `P` play/pause, `C` Raycast camera, `H` AirPods noise control, `V` Option+Space (voice dictation).
**`V` Movement (N, no wheel `hud:false`)**: `H J K L` arrows; `M` Ctrl+F (Homerow click hints); `S` Ctrl+J (Homerow scroll); `D` Shift+Cmd+D; `W`/`B` word forward/back (Option+Right/Left); `]`/`[` PageDown/PageUp.
**`A` AI (N)**: `C` Claude app; `G` ChatGPT.
**`M` Modes (N)**: `P` Programming, `R` Reading, `T` Trivia.
**`R` Raycast (N)**: `C` Claude sessions list; `T` tmux sessions list; `P` Projects list (Desk Raycast extension).
**`C` Cmd passthrough (N, P)**: `0-9`, `A-Z` except C -> Cmd+key.
**`G` Games (!P)**: `1 2 3 4 5 6 7 0 S D Q W R` open the 13 daily games (Catfishing, Thrice, Wordle, Connections, Strands, FoodGuessr, TimeGuessr, GeoGuessr, Costcodle, Tradle, Pokedoku, Contexto, Worldle; URLs in `trivia/games.json`); `=` add current browser tab as a game; `-` then a game key removes it (a "step" sub-wheel).
**`J` Sessions (P anywhere, or iTerm in any mode)**: dynamic wheel of live tmux sessions, each with a permanent key (`session-keys.json`); `J` tap (<300 ms, nothing else) = `tmux switch-client -l`; `N` then a key = start that project's session from its `.envrc`.

Programming-mode replacements (gated on `programming`):
**`V` Movement/Vim (P)**: arrows `H J K L`; `M`,`S`,`D` as Normal; `U`/`I` PageDown/PageUp; `W`/`B` word; `;` `:w`; `Q` `:q`; `X` `:wq`; `N` `:q!`; `E` `:e!`; `O` types `nvim .` + Enter.
**`S` tmux windows (P)**: `H J K L` prefix+0..3; `N` prefix+c; `X` prefix+&; `-` kill-session typed into the tmux prompt.
**`G` Git (P)**: `S` status, `A` add ., `C` commit -m "" (cursor left of closing quote), `P` push, `L` log --oneline, `D` diff, `B` branch, `U` pull, `Z` stash, `R` stash pop. All typed into the focused terminal via osascript keystroke + Return.
**`K` Claude (P)**: `R` `/resume`, `I` `/init`, `C` `/clear`, `H` `/help`, `B` `/bug`, `P` `/plan`, `X` `exit`, `O` `claude`, `M` Shift+Tab.

**Bare-key modes (no Hyper)**:
- Reading (`_keys` wheel): `1` screenshot (Cmd+Shift+5) + Enter; `2` default browser; `3` drag the preview with cliclick to translate (hard-coded pixel coordinates); Right Arrow = "full translate cycle" (clicks at fixed coordinates, Vimium `f w`, screenshot, drag). Coordinates are display-specific.
- Trivia: the 13 game keys bare, `X` = Cmd+W (close tab).
- Vim mode (system-wide, toggled by Hyper+Enter, exit with `i`/Esc): `H J K L` arrows; `W`/`B` Option+arrows; `0`/`E` Cmd+Left/Right; `[`/`]` Cmd+Up/Down; `X` delete forward; `D` backspace; `U` undo; `Y` copy; `P` paste; `Shift+Y` duplicate line; `S` select word; `V` select line; `O`/`Shift+O` open line below/above (and exit); `I` exit.

### 1.6 App-specific behaviour
- iTerm2 only: `Hyper+B` (Ctrl+B), `Hyper+J` sessions wheel.
- WhatsApp only: `Hyper+H/J/K` = Cmd+1/2/3.
- Godot only: `Hyper+1..5`, `R`, `B` (and Godot focus auto-enters Programming).
- Zoom `=`/`-`: gesture-blind apps (Chromium/Electron) get Cmd+=/Cmd+- instead.
- The HUD filters items by frontmost bundle id (`app` regexes).

---

## 2. What vibeOS's wheel does today

Facts (file:line):
- **Trigger**: `Super+W` runs `qs ipc call wheel open _top` (`compositor/hyprland.lua:186`). There is no hold: the bind opens it, Super held is "the modifier". No Caps/Hyper remap exists anywhere in the repo (grep for `kb_options`, `keyd`, `caps` found only the empty `kb_options = ""` in the Hyprland reference config, `compositor/reference-default-0.57.2.lua:242`; `input` in `hyprland.lua:91-96` sets only `kb_layout` and `follow_mouse`).
- **Keyboard**: `WheelState.open` calls `Compositor.keyGrab("vibeos-wheel")` -> `hl.dsp.submap("vibeos-wheel")` (`WheelState.qml:49-52`, `HyprlandBackend.qml:37`). The wheel is an Overlay layer with `keyboardFocus: Exclusive` (`Wheel.qml:20`) and receives raw keys (`Wheel.qml:52-67`). The submap exists so Super+key binds don't steal keys; its one bind (`Super+Escape`) only keeps the submap alive (`hyprland.lua:227-229`, matching the CLAUDE.md "empty submaps are dropped" gotcha).
- **Super release**: caught by `hl.on("input.keyboard.key")` for keycodes 133/134 and forwarded as `wheel release` when the submap is `vibeos-wheel` (`hyprland.lua:257-266`, the documented workaround for release binds not firing).
- **States**: `hidden -> pending -> full -> quiet` exactly as desk (`WheelState.qml:5-6`, 100-102 hold timer 400 ms). `press` while `pending` and no modifier held runs and closes with no flash of the wheel (`WheelState.qml:60-71`). A tapped item (no modifier held) flashes then closes after `litMs+quietMs` (line 101). With a modifier held it goes `quiet` and stays until the modifier is released (`release()`, line 58). Release before any press leaves it open for a tap (comment at 54-56).
- **Groups**: an item with `group` opens `it.layer || it.code` and stays open in `full` (line 66). Esc closes (`Wheel.qml:55-56`).
- **Item effects** (`WheelState.qml:73-80`): `run` (sh -c, env `VIBEOS_SHELL`), `workspace`, `compositor` (verbs: `focus left|right|up|down`, `fullscreen`, `close`, `Compositor.qml:29-35`; `focus *` goes through a keyboard yield dance, lines 82-93), `invoke` (a bus action; items in the generated `_page` layer). `group` is not an effect but a navigation.
- **Data**: `shell/wheel/wheel.json`, `{ mode: { layer: { title, items:[{key, code, label, group?, <effect>}] } } }`, "shaped like karabiner-config's sublayers.json" (`WheelState.qml:11-14`). Hot-reloaded via `FileView watchChanges`. Only a `normal` mode exists, with `_top`, `o`, `w`, `s` (46 lines).
- **Mode**: `WheelState.mode` property and `wheel setMode <mode>` IPC exist (`WheelState.qml:112`), shown in the hub; nothing in the repo calls it and no mode other than `normal` has data.
- **Rings**: `rings.js` is a port of `Model.rings` (grouped inner/outer, digit split, halving).
- **Theme**: `WheelTheme.qml` mirrors `Theme.swift` value for value, except it has no icon fields (`symbolPt`, `appIconPt`, `iconLift`, `keysMs`, `material`).
- **Keycodes**: `Wheel.qml:35-41` maps Qt keys to Karabiner key_code names for letters, digits, `spacebar`, `return_or_enter`, `slash`, `hyphen`, `equal_sign`, `semicolon`, `comma`, `period`. Missing: brackets, quote, backslash, grave (desk uses `open_bracket`/`close_bracket` in Movement).
- **Wedge**: key letter + label only; no icons (`Wedge.qml:55-71`).

How close: the visual and state-machine port is essentially complete. The data format is compatible in the common subset. Missing against desk: Hyper trigger and tap/hold, sublayer-hold semantics, steps, dynamic providers, `app` gating, icons, `hud:false`, multiple modes and mode switching, bare-key modes, and the actual content (wheel.json has ~20 items, desk has ~250 bindings).

### sublayers.json compatibility
| desk field | vibeOS | Note |
|---|---|---|
| `title`, `items[].key/code/label/group` | supported | same |
| effect (shell/keys in Karabiner `to`) | replaced by `run`/`workspace`/`compositor`/`invoke` | desk's `sublayers.json` has no effect (the Karabiner rule does the work); vibeOS must carry the effect in the item. Needs a generator or hand-written data. |
| `app: [regex]` | **ignored** | needs active-window class (Quickshell `Hyprland.activeToplevel`; UNSURE of the exact property name, not verified) |
| `icon {symbol|app|bundle|url|browser}` | **ignored** | would map to freedesktop icon names / `.desktop` IDs |
| `provider` (shell cmd -> items) | **ignored** | straightforward: run, parse JSON |
| `<key>.<step>` layers (`g.hyphen`, `j.n`) | works by `group` + `layer:"g.hyphen"` | layer names are free strings |
| `_top` with `group` flag | works | |
| `_keys` (bare-key wheel) | no concept | |
| `hud:false` layers | n/a | Movement is not a wheel |

---

## 3. Binding-by-binding mapping

Conventions: the Linux wheel trigger is called **Hyper** below (see Gaps for how to get it). `run:` = `run` item (`sh -c`). `compositor:` = a new `Compositor.command` verb or a Lua dispatch via `Hyprland.dispatch`. Apps in the VM (from `vm/install-apps.sh`, `layouts/dock.json`): Nautilus (`org.gnome.Nautilus`), Ghostty (`com.mitchellh.ghostty`) or foot, Chrome (`google-chrome`), VS Code (`code`), Claude desktop (`claude-desktop` package; dock id `Claude`), Slack (web app id `Slack`), Obsidian, VLC, OBS, GIMP, Inkscape, Kdenlive, Godot, Discord/WhatsApp/Spotify/ChatGPT/Zoom as Omarchy web apps. Exact web-app launcher commands are UNSURE: Omarchy's are `omarchy-launch-webapp <url>` (I believe, not verified here); a generic `google-chrome --app=<url>` always works.

Launch helper (recommended): a `launch(appId, fallbackCmd)` shell script that focuses an existing window of that class (`hyprctl dispatch 'hl.dsp.focus({ window = "class:<id>" })'`; the `window = "class:..."` selector form is UNSURE for 0.57 Lua, verify with `dev/hypr probe`) else starts it. macOS `open -a` already has focus-or-launch semantics, so the port needs this to behave the same.

### 3.1 Hyper direct
| desk | Linux/vibeOS equivalent |
|---|---|
| `;` Raycast Zen workspace | no equivalent (Zen/Raycast). Substitute: `run: qs ipc call launcher open ''` or drop |
| `Space` Raycast | `run: qs -p "$VIBEOS_SHELL" ipc call launcher toggle` (already in wheel.json:10) |
| `H`/`J`/`K` WhatsApp Cmd+1/2/3 | WhatsApp is a web app (Omarchy): keys `Alt+1..3`? no equivalent known; needs per-app item + `send_shortcut`. Defer |
| `Y`/`P`/`U` copy/paste/undo | `hl.dsp.send_shortcut(...)` (exists, `research/hyprland-0.57.2-lua-api.md` list; its argument shape is NOT documented: UNSURE, probe first). Fallback: `wtype -M ctrl c -m ctrl` (wtype is in the dev box; whether it is installed in the VM is UNSURE). Terminals need Ctrl+Shift+C/V: the clipboard module already does this (`shell/clipboard`, per CLAUDE.md) so reuse its approach |
| `/` Cmd+F, `F` Cmd+L, `Q` Cmd+Q, `D` Cmd+W, `N` Cmd+T | `send_shortcut` Ctrl+F / Ctrl+L / Ctrl+Q / Ctrl+W / Ctrl+T. `Q` and `D` can instead be compositor verbs: `compositor: close` (exists) for `D`; `Q` quit-app = `hl.dsp.window.kill` or `close` (all windows of class: no direct dispatcher, UNSURE) |
| `B` iTerm only Ctrl+B | `app:` gate to `com.mitchellh.ghostty|foot`, `send_shortcut` Ctrl+B |
| `Enter` vim mode | a wheel `mode` switch plus a bare-key submap (3.8) |
| `E` scratchpad / `I` idea / `T` todo (floating nvim) | `run: ghostty --class=vibeos.scratch -e nvim ~/scratch.md` plus a Hyprland window rule (`hl.window_rule`, same style as `hyprland.lua:107`) to float/centre `class:vibeos.scratch`; toggling = `hl.dsp.workspace.toggle_special("scratch")` with a special-workspace rule. Mechanism is plausible, not tested. Note: `T` here collides with the existing wheel.json `T` = Terminal: rename |
| `=` / `-` zoom | Hyprland has no per-window pinch. For the desktop: `hl.dsp.cursor`/`zoom_factor` is a config (`cursor.zoom_factor`), UNSURE. For apps: `send_shortcut` Ctrl+= / Ctrl+- |
| `X` tap=Cmd+Tab hold=browse | already built: Super+Tab switcher (`hyprland.lua:236-266`). Put the Hyper version on the same IPC: `qs ipc call switcher step <gesture> <n>` (needs a gesture counter; the commit-on-release logic keys off Super at lines 259-266, which Hyper would not trigger without a change) |
| `M` (modes escape hatch) | mode switch (3.8) |
| Godot `1`-`5`,`R`,`B` | `app: ^Godot` gated `send_shortcut` Ctrl+Super+1..5 etc. Godot's Linux shortcuts differ: UNSURE, check the editor settings |

### 3.2 `O` Open apps
| key | desk | Linux |
|---|---|---|
| `G` | default browser | `run: xdg-open https://` is in wheel.json:23 (opens nothing useful); better `gtk-launch google-chrome` or `google-chrome-stable` |
| `E` | Outlook | Microsoft 365 web app: `google-chrome --app=https://outlook.office.com/mail` |
| `D` | Discord | Omarchy web app; `omarchy-launch-webapp https://discord.com/channels/@me` (UNSURE), or `--app=` |
| `N` | ZenNotes | Obsidian (`obsidian`) is the closest installed; no equivalent ZenNotes |
| `T` | iTerm + Programming mode | `ghostty` (or foot) + `ipc call wheel setMode programming` |
| `Z` | zoom.us | Omarchy Zoom (`zoom` / web app): UNSURE exact binary |
| `F` | Finder | `nautilus` (current wheel.json:24 uses a foot `ls`: replace) |
| `M` | Messages | no equivalent (iMessage); could be a web app (Google Messages): omit |
| `P` | iPhone Mirroring | no equivalent (KDE Connect is the nearest, not installed) |
| `C` | Screenshot app | `run: compositor/screenshot.sh region` (exists, `hyprland.lua:191`) |
| `V` | Surfshark | no equivalent (Tailscale is installed instead: `run: tailscale status` is a stretch; omit) |
| `W` | WhatsApp | Omarchy WhatsApp web app |
Proposed additions that fit the owner's Linux apps: `C` Chrome, `V` VS Code (`code`), `A` Claude desktop, `S` Slack, `L` VLC, `R` OBS, `I` Inkscape, `K` Kdenlive, `X` GIMP (several collide with macOS keys; pick after review).

### 3.3 `L` Lookup
All are URL opens: `run: xdg-open <url>` (or `google-chrome <url>`). Instagram DM thread, youtube.com, music.youtube.com, mychtransit.org/map, localhost:8080, twitch.tv, canvas.unc.edu, github.com: direct. `D` Photo Booth -> no equivalent (Cheese is not installed; skip). Note the vibeOS wheel has no `L` layer yet; the existing `W` layer uses `L` for focus right (Window layer), so no clash.

### 3.4 `W` Window
| desk | Linux |
|---|---|
| `;` hide (Cmd+H) | `compositor: minimize`: `Compositor.minimize("")` exists (`Compositor.qml:20`); not wired as a verb. Add `minimize` verb or `run: qs ipc call compositor minimize` (IPC exists, line 38-39) |
| `J`/`K` prev/next Space | `hl.dsp.focus({ workspace = "e-1" })` / `"e+1"` (used at `hyprland.lua:313-314`); `workspace:` item only takes a name, so add verbs `ws-prev`/`ws-next` or use `run: hyprctl dispatch 'hl.dsp.focus({ workspace = "e-1" })'` |
| `M` maximize | `run: qs ipc call windows snap fill` (exists) |
| `F` fullscreen | `compositor: fullscreen` (exists; already in wheel.json:34) |
| `I`/`O` window zoom | no equivalent |
| `U` Mission Control | `run: qs ipc call overview toggle` (exists) |
| `N` App Expose | no direct equivalent (overview filtered to the class would be new) |
| `L` app switcher | `qs ipc call switcher step ...` (see 3.1 X) |
Also free to add since `windows snap` exists: halves/quarters (`left right top bottom tl tr bl br fill center restore`) as `W` items.

### 3.5 `S` System
| desk | Linux |
|---|---|
| `I`/`K` vol +/- | `wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+` / `5%-` (as `hyprland.lua:205-207`); the shell OSD reacts automatically |
| `M` mute | `wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle` |
| `U`/`J` brightness | `brightnessctl -q set 5%+` / `5%-` (VM has no backlight: untestable) |
| `P` play/pause | `qs ipc call media toggle` (exists) |
| `C` camera | no equivalent (needs a camera app; skip) |
| `H` AirPods | `bluetoothctl` possible; VM has no Bluetooth: skip |
| `V` dictation | no equivalent |
| existing `R`/`L` | keep (reload, lock). Lock is a real action: `compositor/lock.sh` (`hyprland.lua:194`); wheel.json:42 is a stub `true` |

### 3.6 `V` Movement (no wheel)
- Arrow keys and PageUp/Down on `H J K L ] [`: the vibeOS wheel is modal and consumes keys. Movement needs to *emit* keys while Hyper+V is held, repeating. That cannot be a wheel item (the wheel doesn't repeat and holds the grab). Do it in a Hyprland submap or keyd layer: see 3.8/Gaps. Hyper+V+h/j/k/l -> arrow keys: **best done in keyd** (`[hyper+v]` layer or a nested layer), UNSURE of exact keyd syntax.
- `M`/`S` Homerow: no equivalent (Vimium-style hints; `hints`... none installed). Drop.
- `W`/`B` word: Ctrl+Left/Right (Option+Arrow on macOS = Ctrl+Arrow on Linux).

### 3.7 `A`, `M`, `R`, `C`, `G`, `J`
| desk | Linux |
|---|---|
| `A C` Claude | `claude-desktop` (pacman package; app id `Claude` in dock.json) |
| `A G` ChatGPT | Omarchy ChatGPT web app |
| `M P/R/T` | `ipc call wheel setMode <mode>` (needs a new persistent mode store; see Gaps) |
| `R C/T/P` Desk Raycast lists | no equivalent (needs the Desk extension); a vibeOS replacement is the launcher with a "projects" provider (`shell/launcher/Providers.qml`) |
| `C 0-9 A-Z` Cmd passthrough | Ctrl+key via `send_shortcut`. Works but is 35 items; do not hand-write, generate (see step 5). On Linux this layer is mostly pointless because Hyper+key already could be a `bind` straight to Ctrl+key; keep only if the owner wants it |
| `G` games | `run: xdg-open <url>` from a `games.json` (copy `trivia/games.json` as is). `=` add-tab / `-` remove need a Linux `games.py` that reads the browser URL (no cheap equivalent; CDP or the bus's browser native host `bus/native-host` could supply the current URL: plausible, untested) |
| `J` tmux sessions (dynamic, tap = last) | copy `tmux/sessions.py` unchanged (pure tmux + python), needs `provider` support in the wheel (not yet there) and the `app` gate changed to ghostty/foot |
| Programming `S` tmux windows | `send_shortcut` Ctrl+B then key; or `tmux send-keys`/`tmux select-window -t :N` directly via `run` (no key synthesis needed, more reliable) |
| Programming `G` git | `run: tmux send-keys 'git status' Enter` when in tmux; elsewhere `wtype 'git status' -k Return` (UNSURE wtype in VM). osascript has no Linux twin. Needs a "type into focused terminal" helper script |
| Programming `K` Claude `/resume` etc. | same typing helper |
| Programming `V :w :q ...` | same typing helper (nvim) |

### 3.8 Modes and bare keys
- Programming / Reading / Trivia / Vim: wheel data per mode (`data[mode][layer]`, already structured that way, `WheelState.qml:36`). Missing: persistence, setter, per-app auto-switch (Godot focus -> programming), HUD hub text works already.
- Trivia bare keys / Reading bare keys / Vim mode bare keys: see Gaps (need a keyboard remapper, not the wheel).
- Reading hard-coded cliclick coordinates: no equivalent (display-specific; use `ydotool` + new coordinates if wanted; not worth porting).
- Naga: no equivalent (no Razer Naga on the VM; a Linux per-device mapping would be keyd `[ids]` or Hyprland `hl.device`, but the device is physical hardware the VM lacks).

---

## 4. Gaps

1. **Hyper key / Caps Lock hold = Hyper, tap = Escape.**
   - Hyprland's input config alone cannot do it. `kb_options` is the only xkb hook (`reference-default-0.57.2.lua:242`; Hyprland Lua: `hl.config({ input = { kb_options = "..." } })`, mirroring the existing `kb_layout` at `hyprland.lua:92`). xkb options can make Caps a plain modifier (`caps:super`, `caps:hyper`, `ctrl:nocaps`, `caps:escape`); I recall `caps:hyper` exists in recent xkeyboard-config but have not verified it. xkb cannot give dual-role (tap=Esc, hold=Hyper).
   - Dual-role needs an evdev-level daemon: **keyd** (config `/etc/keyd/default.conf`, `capslock = overload(hyper, esc)`-style, with a `[hyper:C-A-S-M]` layer; syntax UNSURE, check the keyd man page) or kmonad. keyd needs root/systemd, so it is outside the repo's live-edit loop (like the lock screen) and belongs in `vm/`-style provisioning. Cost: one `sudo` step for the owner, unattended install impossible (matches "batch owner's hands-on steps").
   - Alternative that stays in Hyprland: bind a spare physical key (e.g. `Menu`, or Right Alt) as the trigger; no dual role needed. Zero root, same as Super+W today. Recommended first.
   - Hyprland side once a Hyper chord exists: `hl.bind("SUPER + CTRL + ALT + SHIFT + SPACE", ...)` for each wedge you want direct, but the existing model (one bind -> wheel takes the keyboard) already covers it. The wheel's "held modifier" check (`Wheel.qml:42-43` lists Super/Ctrl/Alt/Shift/Hyper keys, so a Hyper chord already counts as held). The release hook (`hyprland.lua:259-266`) only watches Super keycodes 133/134; it would need the keycodes of whatever keyd emits (xkb codes for Ctrl L/R are 37/105, Alt 64/108, Shift 50/62, Meta/Super 133/134 as evdev+8; verify with the existing handler logging).
2. **Hold-vs-tap semantics.** desk: hold shows, release hides, tap Caps = Esc, sublayer keys are held (not toggled), `J` tap = last session. vibeOS: modal (a group key enters a layer and stays), a modifier release closes only after a press (`WheelState.qml:58`). Close enough for discovery; to match muscle memory add: (a) sublayer-held mode where releasing the group key returns to `_top`; (b) `tap` on a group item (a `tap` effect field) fired if the key is released < 300 ms with no command pressed. Both are local to `WheelState`/`Wheel.qml` (needs Keys.onReleased for non-modifier keys; `Wheel.qml:63-67` ignores them).
3. **Modifier remaps / bare-key layers (Vim mode, Reading, Trivia, Naga).** The wheel cannot do these: it only acts after a chord. Options: (a) Hyprland submap with unmodified binds (`hl.define_submap("vim", ...)`; `hl.bind("h", hl.dsp.send_shortcut(...))`), enterable from the wheel via `hl.dsp.submap("vim")`; Hyprland-only, and I do not know whether unbound keys pass through to the client inside a submap (I believe they do, UNSURE: test). (b) keyd layers: robust, also per-device, but needs root and a mode toggle channel (keyd has `keyd-application-mapper`; its Wayland/Hyprland support is UNSURE). Recommended: Hyprland submap for Vim mode only, since the others (Trivia, Reading) are low value on Linux.
4. **Profiles/modes.** `WheelState.mode` exists but is a `PersistentProperties` field only (survives shell reload, not logout). Add: a `Modes.qml`/IPC `wheel setMode`, store in `settings.json` or `$XDG_RUNTIME_DIR/vibeos/mode`, and a bar indicator (desk uses SwiftBar/tmux). Per-app auto-switch needs the active window class from the compositor interface (new `Compositor.activeClass`; UNSURE which Quickshell property: `Hyprland.activeToplevel` is likely, not verified).
5. **Per-app layers (`app` regex gating).** Not implemented. Needs (a) active class, (b) `Model.visible`'s "first match per key" in QML. Small.
6. **Icons.** Not implemented. Map `icon.app` -> `Quickshell.iconPath(<desktop icon name>)`; SF symbols have no Linux equivalent: replace with freedesktop symbolic icon names in `wheel.json` (a new `icon` field value) or text glyphs (launcher already has `glyph?`, per CLAUDE.md Providers shape).
7. **Dynamic providers and steps.** Provider = run command, parse JSON array (desk `Model.provided`). Add `provider` to a layer in WheelState (async `Process`, since Quickshell shouldn't block). Steps already work as groups with `layer:"g.hyphen"`.
8. **Effects absent in the item format.** No `key` effect (send a shortcut), no `type` (type text into focused window), no multi-action sequences (desk `to` arrays). Add effects `keys: "ctrl+c"` (-> `hl.dsp.send_shortcut`, UNSURE signature) and `type: "git status"` (-> script with wtype/tmux). `run` can carry both meanwhile.
9. **Key coverage.** `codeOf` lacks brackets/quote/grave/backslash (`Wheel.qml:38-40`); desk Movement and Window layers use `open_bracket`, `close_bracket`, `semicolon` (has).
10. **Generator.** desk generates `sublayers.json` + `CHEATSHEET.md` from TS; vibeOS hand-edits `wheel.json`. Shortcut sheet `shell/system/Shortcuts.qml` must be kept in step (CLAUDE.md). A tiny script that renders `Shortcuts` from `wheel.json` would avoid drift: optional.
11. **Dependencies absent on the VM, UNSURE**: `wtype` or `ydotool` (typing), `brightnessctl` (referenced already), `playerctl` (not used, `media` IPC instead), `keyd`.
12. **No equivalents at all**: Raycast, Homerow, Messages, iPhone Mirroring, Photo Booth, Surfshark, ZenNotes, pinch gestures, Naga mouse, osascript-driven fixed-coordinate click automation, SwiftBar.
13. **Hyprland gotchas that apply**: release binds don't fire after another key (use the `input.keyboard.key` handler); empty submaps are dropped (keep a dummy bind); `Hyprland.dispatch` takes Lua; IPC names must avoid `show` and need explicit types. A `window = "class:..."` selector inside `hl.dsp.focus` is UNSURE; verify with `dev/hypr probe`.

---

## 5. Recommended implementation order

Each step should be verified with `vm/vm look`, real keys via `vm/vm key`, and committed small.

1. **Port the content, no new mechanics (smallest, most valuable).** Rewrite `shell/wheel/wheel.json` using only existing effects: `_top` with the desk top-level groups `O L W S A` (+ `Space`), then fill `O` (browser, Nautilus, ghostty, VS Code, Claude, Slack/Outlook/Discord/WhatsApp web apps), `L` (URLs via `xdg-open`), `W` (snap halves/quarters, fullscreen, overview, minimize, prev/next workspace), `S` (volume, mute, brightness, media, lock, reload). Remove the two stubs (`xdg-open https://`, `foot -e 'ls'`, lock `true`). Update `Shortcuts.qml` if keys change. Risk: low. Needs only `run` items. Keep `Super+W` as the trigger.
2. **Small QML additions to reach item parity**: new `compositor` verbs (`minimize`, `ws-prev`, `ws-next`, `kill`), `Wheel.qml` `codeOf` for brackets/quote/grave, an `app` field gate (needs `Compositor.activeClass`). One `launch-or-focus` helper script in `compositor/`.
3. **Games, projects, tmux (data + scripts)**: copy `trivia/games.json`, make a `G` layer; port `tmux/sessions.py` and add `provider` support to the wheel (async); gate `J` to terminal classes.
4. **Modes**: persistent `mode` (settings.json key or runtime file), `wheel setMode` already exists; add `M` layer (`P`/`R`/`T`/`N`), Programming layers (`G` git, `K` Claude, `S` tmux windows) with a "type into focused terminal" helper (tmux send-keys when possible, else wtype). Per-app auto-switch (Godot) via active class. Bar indicator.
5. **Effects `keys` and `type`**, then generate the `C` (Ctrl passthrough) layer and Copy/Paste/Undo, `/`, `F`, `D`, `N` from the macOS Cmd map. Verify `hl.dsp.send_shortcut` arguments first with `dev/hypr probe`, and check terminals' Ctrl+Shift+C/V.
6. **Icons**: wedge icon from `.desktop` (`Quickshell.iconPath`), freedesktop names in data. Adds the `appIconPt`, `iconLift` theme fields mirroring `Theme.swift`.
7. **Hold/tap semantics**: group-key-held returns to `_top` on release; `tap` effect; 300 ms threshold; keep the 400 ms wheel hold. Add key-release handling in `Wheel.qml`.
8. **Hyper trigger**: try Hyprland-only first (a spare key, or `hl.bind("SUPER+CTRL+ALT+SHIFT+SPACE")`), then keyd for Caps Lock (hold = Hyper, tap = Escape) as an owner-run provisioning step in `vm/` (root, outside live-edit; needs the owner at the VM). Update the key-release handler keycodes (`hyprland.lua:260`) for the chosen modifiers.
9. **Vim mode** as a Hyprland submap entered from the wheel (`Hyper+Enter`), exit on `i`/Esc. Verify unbound-key passthrough and the "empty submap dropped" rule first.
10. **Optional**: scratchpad/idea/todo floating nvim (special workspace + window rule), a generator for cheatsheet/Shortcuts from wheel.json, browser "add tab as game" via the bus native host.

### Summary of what to skip
Reading mode and its coordinate automation, Naga, Raycast integrations, pinch zoom, Homerow, Messages, iPhone Mirroring, Surfshark, Photo Booth.
