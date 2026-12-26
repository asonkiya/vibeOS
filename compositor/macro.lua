-- Macros: writing down what the owner does, and pressing keys back.
--
-- Recording (VibeMacro.start/stop, Super+Shift+M through `vibe macro`): each key
-- pressed is a line "k<TAB>MODS<TAB>evdev code" in $XDG_RUNTIME_DIR/vibeos/macro.rec,
-- each change of window "f<TAB>class". `vibe macro stop` turns the file into a
-- each click "c<TAB>X Y [right|middle] [screen]" and each drag "d<TAB>X1 Y1 X2 Y2
-- [screen]": measured from the corner of the window in front when inside it (a
-- window is rarely where it was), from the screen's otherwise. `vibe macro stop`
-- turns the file into a bodge of `focus`, `keys`, `click` and `drag` steps
-- (plumb/pipe.py). Not written down: chords with Super (the desktop's own
-- shortcuts: what they did to the windows is, as a change of window), anything
-- while the shell says the window in front is private (VibeMacro.private, set
-- by shell/bodge/BodgeState.qml), where the pointer went between clicks, the
-- wheel, which modifiers were held during a click.
--
-- Playing (VibeMacro.play("C #31;- #28;P 272 400 300")): the lines go to apps/vibeos-keys once
-- no real modifier is held: Hyprland adds the real keyboard's modifiers to the
-- second keyboard's keys, and a bodge run from a chord starts with them down.
-- A last "N <token>" line is for apps/vibeos-keys to answer (keys.done) once it
-- has pressed what came before: pipe.py waits for that before its next step, and
-- calls VibeMacro.drop() when it gives up waiting, so nothing goes out late.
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
        if line:match("^[CSA-]+ #%d+$") or line:match("^P %d+ %d+ %d+$") or line:match("^D %d+ %d+ %d+ %d+$") or line:match("^N %x+$") then queue[#queue + 1] = line end
    end
    flush()
    return "ok"
end
function M.drop() queue = {}; return "ok" end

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
-- The mouse: binds that don't take the click away from the app.
local down = nil
local function xy(v) if type(v) == "table" then return v.x or v[1], v.y or v[2] end end
local function rect()
    local w = hl.get_active_window()
    local x, y = xy(w and w.at)
    local sw, sh = xy(w and w.size)
    if x and sw then return { x = x, y = y, w = sw, h = sh } end
end
-- Measured from window r's corner when (px, py) is inside it.
local function spot(px, py, r)
    local x, y, sw, sh = r and r.x, r and r.y, r and r.w, r and r.h
    if x and sw and px >= x and px <= x + sw and py >= y and py <= y + sh then
        return math.floor(px - x + 0.5), math.floor(py - y + 0.5), true
    end
    return math.floor(px + 0.5), math.floor(py + 0.5), false
end
for btn, word in pairs({ [272] = "", [273] = " right", [274] = " middle" }) do
    hl.bind("mouse:" .. btn, function()
        local c, super = hl.get_cursor_pos(), held[133] or held[134]
        -- The window as it is at the press: a drag can move it (a title bar), and the
        -- replay measures both ends from where the window is before it starts.
        down = M.on and not M.hidden and not super and c and { x = c.x, y = c.y, r = rect() } or nil
    end, { non_consuming = true, ignore_mods = true })
    hl.bind("mouse:" .. btn, function()
        local c, d = hl.get_cursor_pos(), down
        down = nil
        if not (M.on and not M.hidden and c and d) then return end
        -- Pressed outside the window that was in front: the click itself may have brought
        -- another one forward, so that one, as it is now.
        local r = d.r
        if not select(3, spot(d.x, d.y, r)) then r = rect() end
        local x1, y1, in1 = spot(d.x, d.y, r)
        if btn == 272 and (math.abs(c.x - d.x) > 8 or math.abs(c.y - d.y) > 8) then
            local x2, y2, in2 = spot(c.x, c.y, r)
            if in1 and in2 then write(("d\t%d %d %d %d"):format(x1, y1, x2, y2))
            else write(("d\t%d %d %d %d screen"):format(math.floor(d.x + 0.5), math.floor(d.y + 0.5), math.floor(c.x + 0.5), math.floor(c.y + 0.5))) end
        else
            write(("c\t%d %d%s%s"):format(x1, y1, word, in1 and "" or " screen"))
        end
    end, { release = true, non_consuming = true, ignore_mods = true })
end

hl.on("window.active", function()
    local w = M.on and hl.get_active_window()
    if w and w.class and w.class ~= "" then write("f\t" .. w.class) end
end)

VibeMacro = M
