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
        border_size = 2,
        col = {
            active_border = "rgba(89b4faee)",
            inactive_border = "rgba(45475aaa)",
        },
        layout = "dwindle",
    },
    decoration = {
        rounding = 10,
        blur = { enabled = true, size = 6, passes = 2 },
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

-- Shell surfaces (Quickshell sets these namespaces). The wheel and launcher
-- animate themselves, so Hyprland's layer animations would double up.
hl.layer_rule({ name = "vibeos-wheel", match = { namespace = "^vibeos-wheel$" }, no_anim = true })
hl.layer_rule({ name = "vibeos-hud", match = { namespace = "^vibeos-hud$" }, no_anim = true })
hl.layer_rule({ name = "vibeos-launcher", match = { namespace = "^vibeos-launcher$" }, no_anim = true })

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
