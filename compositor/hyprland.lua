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
local term  = os.getenv("TERMINAL") or "foot"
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

-- The bus first (the shell retries until it appears), then the shell.
hl.on("hyprland.start", function()
    hl.exec_cmd(repo .. "/bus/vibeos-bus serve")
    hl.exec_cmd(qs)
end)

-- Colours follow shell/Theme.qml.
hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 10,
        border_size = desktop and 1 or 2,
        col = {
            active_border = desktop and "rgba(cdd6f433)" or "rgba(89b4faee)",
            inactive_border = desktop and "rgba(cdd6f41a)" or "rgba(45475aaa)",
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
    },
    input = {
        kb_layout = "us",
        follow_mouse = 1,
    },
})

-- Windows open, move and close with a little motion (the reference config's curves).
hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5}, {0.75, 1} } })
hl.curve("easy",         { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })
hl.animation({ leaf = "windows",    enabled = true, speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 4.1,  spring = "easy", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "almostLinear", style = "popin 87%" })
hl.animation({ leaf = "fade",       enabled = true, speed = 3.03, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })

if desktop then
    -- Every window floats, centred where it opens.
    hl.window_rule({ name = "vibeos-float", match = { class = ".*" }, float = true, center = true })
end

-- Title bars with macOS-style buttons, from the hyprbars plugin once
-- compositor/build-hyprbars.sh has built it; without it windows have no bars.
-- Guarded: a plugin problem must not take the rest of this config with it.
local bars = home .. "/.local/share/vibeos/hyprbars.so"
if desktop and io.open(bars) then
    local ok, err = pcall(function()
        local loaded = false
        for _, p in ipairs(hl.get_loaded_plugins()) do
            if p.name == "hyprbars" then loaded = true end
        end
        if not loaded then hl.plugin.load(bars) end
        if not hl.plugin.hyprbars then return end
        hl.config({ plugin = { hyprbars = {
            bar_height = 30,
            bar_color = "rgba(1e1e2ef0)",
            ["col.text"] = "rgba(cdd6f4cc)",
            bar_text_font = "JetBrains Mono",
            bar_text_size = 11,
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
        -- Chrome draws its own title bar (with the tabs in it).
        hl.window_rule({ name = "vibeos-chrome-nobar", match = { class = "^(google-chrome|chromium)$" }, ["hyprbars:no_bar"] = true })
    end)
    if not ok then print("vibeOS: hyprbars: " .. tostring(err)) end
end

-- Shell surfaces (Quickshell sets these namespaces). The wheel and launcher
-- animate themselves, so Hyprland's layer animations would double up.
hl.layer_rule({ name = "vibeos-wheel", match = { namespace = "^vibeos-wheel$" }, no_anim = true })
hl.layer_rule({ name = "vibeos-hud", match = { namespace = "^vibeos-hud$" }, no_anim = true })
-- The bar and dock are see-through; blur what's behind them, not their empty margins.
hl.layer_rule({ name = "vibeos-bar", match = { namespace = "^vibeos-bar$" }, blur = true, ignore_alpha = 0.1 })
hl.layer_rule({ name = "vibeos-dock", match = { namespace = "^vibeos-dock$" }, blur = true, ignore_alpha = 0.1 })
hl.layer_rule({ name = "vibeos-launcher", match = { namespace = "^vibeos-launcher$" }, no_anim = true, blur = true, ignore_alpha = 0.3 })

-- Keys. Shell features are IPC calls; the wheel and launcher take the
-- keyboard themselves once open.
hl.bind(mod .. " + SPACE",  hl.dsp.exec_cmd(qs .. " ipc call launcher toggle"))
hl.bind(mod .. " + W",      hl.dsp.exec_cmd(qs .. " ipc call wheel open _top"))
hl.bind(mod .. " + A",      hl.dsp.exec_cmd(qs .. " ipc call vibe toggle"))
hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd(term))
hl.bind(mod .. " + Q",      hl.dsp.window.close())
hl.bind(mod .. " + F",      hl.dsp.window.fullscreen())
hl.bind(mod .. " + V",      hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + SHIFT + R", hl.dsp.reload_config())

-- While the wheel is open the shell puts Hyprland in this submap: with Super
-- held, Super+key binds above would otherwise take the wheel's keys. Nothing
-- is bound here but Super's release, which the wheel cannot see (Super went
-- down before it had the keyboard); everything else reaches the wheel.
hl.define_submap("vibeos-wheel", function()
    hl.bind(mod .. " + SUPER_L", hl.dsp.exec_cmd(qs .. " ipc call wheel release"), { release = true })
    hl.bind(mod .. " + SUPER_R", hl.dsp.exec_cmd(qs .. " ipc call wheel release"), { release = true })
end)

for key, dir in pairs({ H = "left", J = "down", K = "up", L = "right" }) do
    hl.bind(mod .. " + " .. key, hl.dsp.focus({ direction = dir }))
end

for i = 1, 9 do
    hl.bind(mod .. " + " .. i,             hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. i,     hl.dsp.window.move({ workspace = i }))
end

hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
