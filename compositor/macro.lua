-- Macros: writing down what the owner does, and pressing keys back.
--
-- Recording (VibeMacro.start/stop, Super+Shift+M through `vibe macro`): each key
-- pressed is a line "k<TAB>MODS<TAB>evdev code" in $XDG_RUNTIME_DIR/vibeos/macro.rec,
-- each change of window "f<TAB>class". `vibe macro stop` turns the file into a
-- bodge of `focus` and `keys` steps (plumb/pipe.py). Not written down: chords
-- with Super (the desktop's own shortcuts: what they did to the windows is,
-- as a change of window), anything while the shell says the window in front is
-- private (VibeMacro.private, set by shell/bodge/BodgeState.qml), the mouse.
--
-- Playing (VibeMacro.play("C #31;- #28")): the lines go to apps/vibeos-keys once
-- no real modifier is held: Hyprland adds the real keyboard's modifiers to the
-- second keyboard's keys, and a bodge run from a chord starts with them down.
local M = { on = false, hidden = false, n = 0 }
local dir = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/vibeos"
local MOD = { [50] = "S", [62] = "S", [37] = "C", [105] = "C", [64] = "A", [108] = "A", [133] = "M", [134] = "M" }
local held, queue = {}, {}

local function write(line)
    local f = io.open(dir .. "/macro.rec", "a")
    if f then f:write(line .. "\n"); f:close() end
end
local function flush()
    if #queue == 0 or next(held) then return end
    local f = io.open(dir .. "/keys", "a")
    if f then f:write(table.concat(queue, "\n") .. "\n"); f:close() end
    queue = {}
end

function M.start()
    local f = io.open(dir .. "/macro.rec", "w")
    if f then f:close() end
    M.on, M.n = true, 0
    local w = hl.get_active_window()
    if w and w.class then write("f\t" .. w.class) end
    return "ok"
end
function M.stop() M.on = false; return "ok" end
function M.private(yes) M.hidden = yes and true or false; return "ok" end
function M.play(lines)
    for line in string.gmatch(lines, "[^;]+") do
        if line:match("^[CSA-]+ #%d+$") then queue[#queue + 1] = line end
    end
    flush()
    return "ok"
end

hl.on("input.keyboard.key", function(code, _, state)
    if MOD[code] then
        held[code] = state == 1 or nil
        if state == 0 then flush() end
        return
    end
    if not M.on or M.hidden or state ~= 1 then return end
    local m = {}
    for c in pairs(held) do m[MOD[c]] = true end
    if m.M then return end                      -- a desktop shortcut
    write("k\t" .. ((m.C and "C" or "") .. (m.S and "S" or "") .. (m.A and "A" or "")):gsub("^$", "-") .. "\t" .. (code - 8))
end)
hl.on("window.active", function()
    local w = M.on and hl.get_active_window()
    if w and w.class and w.class ~= "" then write("f\t" .. w.class) end
end)

VibeMacro = M
