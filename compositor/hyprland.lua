-- vibeOS compositor config for Hyprland 0.57 (Lua; hyprland.conf is gone).
-- Installed by ./install.sh as a symlink ~/.config/hypr/hyprland.lua -> this
-- file (Hyprland's auto-reload follows symlinks), with the repo path in
-- ~/.config/hypr/vibeos-repo.
-- Check without a session: dev/hypr verify
-- API names: research/hyprland-0.57.2-lua-api.md. Syntax reference:
-- compositor/reference-default-0.57.2.lua. Do not trust remembered pre-0.55 syntax.
--
-- Kept small on purpose: the shell (Quickshell, shell/) owns everything the
-- owner customizes; this file only places windows and routes keys to it.

local function read(path)
    local f = io.open(path)
    if not f then return nil end
    local s = f:read("l"); f:close(); return s
end
local home  = os.getenv("HOME") or ""
local repo  = os.getenv("VIBEOS_REPO") or read(home .. "/.config/hypr/vibeos-repo") or (home .. "/vibeOS")
local qs    = "qs -p " .. repo .. "/shell"
-- Ghostty when installed (a GTK app: it draws its own title bar with the
-- traffic lights from compositor/gtk.css), else foot.
local term  = os.getenv("TERMINAL") or (io.open("/usr/bin/ghostty") and "ghostty" or "foot")
local mod   = "SUPER"
-- "desktop": windows float, with title bars (hyprbars, if built) and shadows,
-- over the wallpaper and dock. "tiling": windows tile side by side.
local style = "desktop"
local desktop = style == "desktop"

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- Per-machine settings that don't belong in the repo (monitor modes, mostly),
-- loaded after the defaults so they override. Optional.
local localcfg = home .. "/.config/hypr/local.lua"
if io.open(localcfg) then dofile(localcfg) end

-- The session environment apps expect (what Omarchy's envs.lua sets, since
-- this file replaces Omarchy's config): Wayland everywhere, cursor size, a
-- desktop name screen sharing recognises, Omarchy's commands on PATH.
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")
hl.env("OZONE_PLATFORM", "wayland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
-- Qt apps put their controls on the accessibility bus only when asked;
-- apps/vibeos-native reads them there (restart-shell.sh starts the shell
-- itself without it).
hl.env("QT_LINUX_ACCESSIBILITY_ALWAYS_ON", "1")
local omarchy = os.getenv("OMARCHY_PATH") or "/usr/share/omarchy"
if io.open(omarchy .. "/bin") then
    hl.env("OMARCHY_PATH", omarchy)
    hl.env("PATH", omarchy .. "/bin:" .. (os.getenv("PATH") or "/usr/local/bin:/usr/bin"))
end

-- Session services first (D-Bus activation needs the environment, or apps
-- start slowly and portals fail), then the bus (the shell retries until it
-- appears), then the shell.
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    -- The bus, the shell and the reload watcher (same script as Super+Ctrl+Shift+R).
    hl.exec_cmd(repo .. "/compositor/restart-shell.sh")
end)

-- Colours: the palette (shell/tokens.json, through design/apply), day or
-- night as the shell last wrote to ~/.cache/vibeos/appearance (it reloads
-- this config when that changes).
local okp, palette = pcall(dofile, repo .. "/compositor/palette.lua")
if not okp or type(palette) ~= "table" then palette = {} end
local look = palette[(read(home .. "/.cache/vibeos/appearance") or "night"):gsub("%s", "")] or palette.night
             or { bar = "rgba(10173af5)", text = "rgba(f3ead9cc)", border = "rgba(e0a76599)", border_inactive = "rgba(f3ead91f)" }
hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 10,
        border_size = desktop and 1 or 2,
        col = {
            active_border = look.border,           -- the window in front: an oak ring
            inactive_border = look.border_inactive,
        },
        layout = "dwindle",
        resize_on_border = true,         -- drag a window's edge to resize it
        extend_border_grab_area = 12,
    },
    decoration = {
        rounding = 12,
        blur = { enabled = true, size = 8, passes = 3, vibrancy = 0.17 },
        shadow = desktop and { enabled = true, range = 28, render_power = 3, offset = "0 8", color = 0x66000000,
                               color_inactive = 0x33000000 } or { enabled = false },
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        -- If the lock screen dies, a new one can take over the locked session
        -- (compositor/lock.sh again) instead of leaving it stuck.
        allow_session_lock_restore = true,
    },
    input = {
        kb_layout = "us",
        -- Desktop: click to focus, like macOS (2: hovering doesn't move the
        -- keyboard focus). Tiling: focus follows the mouse.
        follow_mouse = desktop and 2 or 1,
    },
    xwayland = { force_zero_scaling = true },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- Tiling: apps don't get to maximize themselves (the layout decides). The
-- desktop style lets them (the green button). XWayland's untitled floating
-- helper windows (drag icons and the like) must not steal focus.
if not desktop then
    hl.window_rule({ name = "vibeos-no-self-maximize", match = { class = ".*" }, suppress_event = "maximize" })
end
hl.window_rule({ name = "vibeos-xwayland-drags",
                 match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
                 no_focus = true })

-- Windows open, move and close with a little motion (the reference config's curves).
hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5}, {0.75, 1} } })
hl.curve("easy",         { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })
hl.animation({ leaf = "windows",    enabled = true, speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 4.1,  spring = "easy", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "almostLinear", style = "popin 87%" })
hl.animation({ leaf = "fade",       enabled = true, speed = 3.03, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "easeOutQuint", style = "slide" })

if desktop then
    -- Every window floats, centred where it opens, with sky left around it
    -- (web apps ask for nearly the whole screen, which once put their title
    -- bars off its top); Super+Ctrl+F fills the screen when that's wanted.
    -- (The size at opening is compositor/fit-window.sh, run by the shell: a
    -- max_size rule here would also stop the owner making a window bigger.)
    hl.window_rule({ name = "vibeos-float", match = { class = ".*" }, float = true, center = true })
end

-- Title bars with macOS-style buttons, from the hyprbars plugin once
-- compositor/build-hyprbars.sh has built it; without it windows have no bars.
-- Loaded over IPC once Hyprland is up (as hyprpm does), never from here:
-- hl.plugin.load during a config reload hung Hyprland (VM, 2026-12-21). The
-- reload after the load runs this file again, which then configures the bars.
-- Guarded: a plugin problem must not take the rest of this config with it.
local bars = home .. "/.local/share/vibeos/hyprbars.so"
if desktop and io.open(bars) then
    hl.on("hyprland.start", function()
        hl.exec_cmd("hyprctl plugin load " .. bars .. " && hyprctl dispatch 'hl.dsp.reload_config()'")
    end)
    local ok, err = pcall(function()
        if not hl.plugin.hyprbars then return end
        hl.config({ plugin = { hyprbars = {
            bar_height = 24,
            bar_color = look.bar,
            ["col.text"] = look.text,
            bar_text_font = palette.font or "Adwaita Sans",
            bar_text_size = 10,
            bar_buttons_alignment = "left",
            bar_padding = 14,
            bar_button_padding = 8,
            bar_precedence_over_border = true,
            on_double_click = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
        } } })
        -- Close, minimize (to a hidden workspace; the dock brings it back), zoom.
        for _, b in ipairs({
            { "rgb(ff5f57)", [[hyprctl dispatch 'hl.dsp.window.close()']] },
            { "rgb(febc2e)", [[hyprctl dispatch 'hl.dsp.window.move({ workspace = "special:minimized", follow = false })']] },
            { "rgb(28c840)", [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']] },
        }) do
            hl.plugin.hyprbars.add_button({ bg_color = b[1], fg_color = b[1], size = 13, icon = "", action = b[2] })
        end
        -- Apps that draw their own title bar: Chrome (tabs in it), VS Code and
        -- Obsidian (Electron, custom title bars) and GNOME's libadwaita apps
        -- (their own traffic lights, from compositor/gtk.css).
        hl.window_rule({ name = "vibeos-csd-nobar", match = { class = "^(google-chrome|chromium|org\\.gnome\\..*|nautilus|com\\.microsoft\\.VSCode|code|md\\.obsidian\\.Obsidian)$" }, ["hyprbars:no_bar"] = true })
    end)
    if not ok then print("vibeOS: hyprbars: " .. tostring(err)) end
end

-- Shell surfaces (Quickshell sets these namespaces). The wheel and launcher
-- animate themselves, so Hyprland's layer animations would double up.
hl.layer_rule({ name = "vibeos-wheel", match = { namespace = "^vibeos-wheel$" }, no_anim = true })
hl.layer_rule({ name = "vibeos-hud", match = { namespace = "^vibeos-hud$" }, no_anim = true, blur = true, ignore_alpha = 0.1 })
-- The bar and dock are see-through; blur what's behind them, not their empty margins.
hl.layer_rule({ name = "vibeos-bar", match = { namespace = "^vibeos-bar$" }, blur = true, ignore_alpha = 0.1 })
hl.layer_rule({ name = "vibeos-switcher", match = { namespace = "^vibeos-switcher$" }, blur = true, ignore_alpha = 0.1, no_anim = true })
hl.layer_rule({ name = "vibeos-notifications", match = { namespace = "^vibeos-notifications$" }, blur = true, ignore_alpha = 0.1, no_anim = true })
hl.layer_rule({ name = "vibeos-center", match = { namespace = "^vibeos-center$" }, blur = true, ignore_alpha = 0.1, no_anim = true })
hl.layer_rule({ name = "vibeos-control", match = { namespace = "^vibeos-control$" }, blur = true, ignore_alpha = 0.1, no_anim = true })
hl.layer_rule({ name = "vibeos-osd", match = { namespace = "^vibeos-osd$" }, blur = true, ignore_alpha = 0.1, no_anim = true })
for _, ns in ipairs({ "menu", "about", "confirm", "shortcuts", "overview", "clipboard", "settings" }) do
    hl.layer_rule({ name = "vibeos-" .. ns, match = { namespace = "^vibeos-" .. ns .. "$" }, blur = true, ignore_alpha = 0.1, no_anim = true })
end
hl.layer_rule({ name = "vibeos-dock", match = { namespace = "^vibeos-dock$" }, blur = true, ignore_alpha = 0.1 })
hl.layer_rule({ name = "vibeos-launcher", match = { namespace = "^vibeos-launcher$" }, no_anim = true, blur = true, ignore_alpha = 0.3 })

-- Keys. Shell features are IPC calls; the wheel and launcher take the
-- keyboard themselves once open.
hl.bind(mod .. " + SPACE",  hl.dsp.exec_cmd(qs .. " ipc call launcher toggle"))
hl.bind(mod .. " + W",      hl.dsp.exec_cmd(qs .. " ipc call wheel open _top"))
hl.bind(mod .. " + A",      hl.dsp.exec_cmd(qs .. " ipc call vibe toggle"))
hl.bind(mod .. " + E",      hl.dsp.exec_cmd(qs .. " ipc call launcher act"))   -- act on what is selected
-- The verbs every app shares (shell/bus/verbs.json says what each means where).
for key, verb in pairs({ bracketright = "next", bracketleft = "prev", S = "search", Y = "link", D = "later" }) do
    hl.bind(mod .. " + " .. key, hl.dsp.exec_cmd(qs .. " ipc call verbs run " .. verb))
end
hl.bind(mod .. " + ALT + A", hl.dsp.exec_cmd(qs .. " ipc call vibe pick"))     -- point at something first
hl.bind(mod .. " + N",      hl.dsp.exec_cmd(qs .. " ipc call notifications toggleCenter"))
hl.bind(mod .. " + C",      hl.dsp.exec_cmd(qs .. " ipc call control toggle"))
-- Screenshots (Super+Shift+digit is taken by moving windows to workspaces).
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd(repo .. "/compositor/screenshot.sh region"))
hl.bind("PRINT",               hl.dsp.exec_cmd(repo .. "/compositor/screenshot.sh region"))
hl.bind(mod .. " + PRINT",     hl.dsp.exec_cmd(repo .. "/compositor/screenshot.sh screen"))
hl.bind(mod .. " + CTRL + Q", hl.dsp.exec_cmd(repo .. "/compositor/lock.sh"))
-- The way out of a broken shell, outside anything the agent edits.
hl.bind(mod .. " + CTRL + SHIFT + R", hl.dsp.exec_cmd(repo .. "/compositor/restart-shell.sh"))
hl.bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd(qs .. " ipc call clipboard toggle"))
hl.bind(mod .. " + UP",     hl.dsp.exec_cmd(qs .. " ipc call overview toggle"))
-- Day / night by hand (stops the cycling); back to following the clock.
hl.bind(mod .. " + SHIFT + D", hl.dsp.exec_cmd(qs .. " ipc call appearance toggle"))
hl.bind(mod .. " + CTRL + D",  hl.dsp.exec_cmd(qs .. " ipc call appearance auto"))
hl.bind(mod .. " + COMMA",  hl.dsp.exec_cmd(qs .. " ipc call system settings"))
hl.bind(mod .. " + SLASH",  hl.dsp.exec_cmd(qs .. " ipc call system shortcuts"))
hl.bind(mod .. " + SHIFT + Q", hl.dsp.exec_cmd(qs .. " ipc call system ask logout"))

-- Media keys work on the lock screen too (locked) and repeat when held.
-- The shell's OSD shows any volume change, whoever makes it.
local vol = "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ "
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(vol .. "5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(vol .. "5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -q set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -q set 5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(qs .. " ipc call media toggle"),   { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(qs .. " ipc call media next"),     { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(qs .. " ipc call media previous"), { locked = true })
hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd(term))
-- Apps, macOS-style: Super+Q quits the app in front (all its windows),
-- Super+` steps through its windows, Super+Alt+H hides it (its dock icon
-- brings it back). One window: Super+Shift+W (Super+W is the wheel).
hl.bind(mod .. " + Q",           hl.dsp.exec_cmd(qs .. " ipc call compositor quit"))
hl.bind(mod .. " + SHIFT + W",   hl.dsp.window.close())
hl.bind(mod .. " + GRAVE",       hl.dsp.exec_cmd(qs .. " ipc call compositor cycle"))
hl.bind(mod .. " + ALT + H",     hl.dsp.exec_cmd(qs .. " ipc call compositor hide"))
hl.bind(mod .. " + F",      hl.dsp.window.fullscreen())
-- Minimize: put the window away; the dock shows it and brings it back.
hl.bind(mod .. " + M",      hl.dsp.window.move({ workspace = "special:minimized", follow = false }))
hl.bind(mod .. " + V",      hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + SHIFT + R", hl.dsp.reload_config())

-- While the wheel is open the shell puts Hyprland in this submap: with Super
-- held, Super+key binds above would otherwise take the wheel's keys. Super's
-- release, which the wheel cannot see (Super went down before it had the
-- keyboard), is caught by the key handler further down. The bind here only
-- keeps the submap in existence: Hyprland drops one with no binds.
hl.define_submap("vibeos-wheel", function()
    hl.bind(mod .. " + ESCAPE", hl.dsp.exec_cmd(qs .. " ipc call wheel close"))
end)

-- App switcher, macOS-style. The gesture lives here: Super+Tab and
-- Super+Shift+Tab count steps, Super going up commits (see the key handler
-- below). Each message to the shell carries the gesture number and the step
-- count, so a quick tap can't lose the commit to a slower "show".
local switcher = { gesture = 0, steps = 0 }
local function switchStep(dir)
    return function()
        if switcher.steps == 0 then switcher.gesture = switcher.gesture + 1 end
        switcher.steps = switcher.steps + dir
        hl.exec_cmd(string.format("%s ipc call switcher step %d %d", qs, switcher.gesture, switcher.steps))
    end
end
hl.bind(mod .. " + TAB",         switchStep(1))
hl.bind(mod .. " + SHIFT + TAB", switchStep(-1))
hl.bind(mod .. " + ESCAPE", function()
    if switcher.steps ~= 0 then
        switcher.steps = 0
        hl.exec_cmd(string.format("%s ipc call switcher cancel %d", qs, switcher.gesture))
    end
end)

-- Super going up ends the switcher's gesture and the wheel's session. A release bind
-- can't see it: Hyprland skips a modifier's release bind once another key was
-- pressed while it was held, which is always the case here. Raw key events
-- arrive as (xkb keycode, time, state); Super_L/R are 133/134.
local submap = ""
hl.on("keybinds.submap", function(name) submap = name or "" end)
hl.on("input.keyboard.key", function(code, _, state)
    if state ~= 0 or (code ~= 133 and code ~= 134) then return end
    if switcher.steps ~= 0 then
        hl.exec_cmd(string.format("%s ipc call switcher commit %d %d", qs, switcher.gesture, switcher.steps))
        switcher.steps = 0
    end
    if submap == "vibeos-wheel" then hl.exec_cmd(qs .. " ipc call wheel release") end
end)

-- Window tiling, macOS-style (the shell's Snap does the geometry): Super+Ctrl
-- with arrows for halves, U I J K for quarters, F fill, C centre, R restore.
for key, where in pairs({ LEFT = "left", RIGHT = "right", UP = "top", DOWN = "bottom",
                          U = "tl", I = "tr", J = "bl", K = "br", F = "fill", C = "center", R = "restore" }) do
    hl.bind(mod .. " + CTRL + " .. key, hl.dsp.exec_cmd(qs .. " ipc call windows snap " .. where))
end

-- Drag a floating window to a screen edge to tile it, macOS Sequoia-style:
-- left/right edge a half, top edge fill, a corner a quarter. Decided when the
-- left button goes up (these binds don't consume the click): the focused
-- window must have moved during the press and the pointer be at an edge.
if desktop then
    local function xy(v) if type(v) == "table" then return v.x or v[1], v.y or v[2] end end
    local pressed = nil
    local function where(px, py)
        local m = hl.get_active_monitor()
        if not m then return nil end
        local w, h = m.width / m.scale, m.height / m.scale
        local e = 3
        local l, r, t, b = px <= m.x + e, px >= m.x + w - e, py <= m.y + e, py >= m.y + h - e
        if t and l then return "tl" elseif t and r then return "tr"
        elseif b and l then return "bl" elseif b and r then return "br"
        elseif l then return "left" elseif r then return "right" elseif t then return "fill" end
    end
    hl.bind("mouse:272", function()
        local w = hl.get_active_window()
        pressed = w and { addr = w.address, at = { xy(w.at) } } or nil
    end, { non_consuming = true, ignore_mods = true })
    hl.bind("mouse:272", function()
        local w, c = hl.get_active_window(), hl.get_cursor_pos()
        local before = pressed
        pressed = nil
        if not (w and c and w.floating and before and before.addr == w.address) then return end
        local x, y = xy(w.at)
        if x == before.at[1] and y == before.at[2] then return end   -- clicked, not dragged
        local spot = where(c.x, c.y)
        if spot then hl.exec_cmd(qs .. " ipc call windows snap " .. spot) end
    end, { release = true, non_consuming = true, ignore_mods = true })
end

for key, dir in pairs({ H = "left", J = "down", K = "up", L = "right" }) do
    hl.bind(mod .. " + " .. key, hl.dsp.focus({ direction = dir }))
end

-- Previous / next desktop, like swiping between macOS spaces: VibeDesk.step, below.
hl.bind(mod .. " + ALT + LEFT",  function() VibeDesk.step(-1) end)
hl.bind(mod .. " + ALT + RIGHT", function() VibeDesk.step(1) end)

for i = 1, 9 do
    hl.bind(mod .. " + " .. i,             hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. i,     hl.dsp.window.move({ workspace = i }))
end

-- The agent's desktop: a workspace of its own ("agent"; named, so it stays out
-- of the numbered desktops, Mission Control's strip and Super+digits). What an
-- agent opens goes there (`vibe open`) and its clicks and keys land there
-- (vm/vm refuses elsewhere), never in a window of the owner's. Super+Shift+A
-- goes to watch or take over, and again to come back; the menu bar shows it.
VibeDesk = { name = "agent", last = nil }
function VibeDesk.on()
    local w = hl.get_active_workspace()
    return w ~= nil and w.name == VibeDesk.name
end
function VibeDesk.show()
    if VibeDesk.on() then return end
    local w = hl.get_active_workspace()
    VibeDesk.last = w and w.id or 1
    hl.dispatch(hl.dsp.focus({ workspace = "name:" .. VibeDesk.name }))
end
function VibeDesk.back()
    if not VibeDesk.on() then return end
    local last = VibeDesk.last
    if not last or last < 1 then last = 1 end
    hl.dispatch(hl.dsp.focus({ workspace = last }))
end
function VibeDesk.toggle()
    if VibeDesk.on() then VibeDesk.back() else VibeDesk.show() end
end
hl.bind(mod .. " + SHIFT + A", VibeDesk.toggle)
-- The next desktop among the numbered ones that exist (Hyprland's own "e+1"
-- would stop at the agent's on the way round).
function VibeDesk.step(by)
    if VibeDesk.on() then return VibeDesk.back() end
    local cur, ids, at = hl.get_active_workspace(), {}, 1
    for _, w in pairs(hl.get_workspaces()) do
        if w.id and w.id > 0 then ids[#ids + 1] = w.id end
    end
    if #ids < 2 then return end
    table.sort(ids)
    for i, id in ipairs(ids) do
        if cur and id == cur.id then at = i end
    end
    hl.dispatch(hl.dsp.focus({ workspace = ids[(at - 1 + by) % #ids + 1] }))
end

hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Keys for kept bodges (`vibe bodge` writes this file, beside kept-bodges.json where the agent can't write).
pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/vibeos-private/bodge-keys.lua")

-- Bodges (shell/bodge/): the window, and recording a macro (compositor/macro.lua,
-- which also presses a bodge's `keys` steps).
do
    local ok, err = pcall(dofile, repo .. "/compositor/macro.lua")
    if not ok then hl.notification.create({ text = "vibeOS: macros failed to load: " .. tostring(err), timeout = 8000 }) end
end
hl.bind(mod .. " + B", hl.dsp.exec_cmd(qs .. " ipc call bodges toggle"))
hl.bind(mod .. " + SHIFT + M", hl.dsp.exec_cmd(qs .. " ipc call bodges record"))

-- Vim keys for native apps (compositor/vim.lua). Guarded: a mistake there must
-- not take the rest of this file with it.
do
    local ok, vim = pcall(dofile, repo .. "/compositor/vim.lua")
    if ok and type(vim) == "table" then ok, vim = pcall(vim.setup, { qs = qs }) end
    if not ok then hl.notification.create({ text = "vibeOS: vim keys failed to load: " .. tostring(vim), timeout = 8000 }) end
end
