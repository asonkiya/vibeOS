-- Vim keys for native apps (Files, GTK and Qt windows, LibreOffice...), by
-- translating them into the keys every app already understands. Loaded by
-- hyprland.lua: `dofile(".../vim.lua").setup({ qs = ... })`.
--
-- Two ways, by what has the focus:
--   * a one-line text field (an entry, a search or rename box, an address
--     bar): real Neovim, through apps/vibeos-ime, our input method, which can
--     see the field's text and rewrite it. Everything works there: ciw, f/t,
--     dt), text objects, registers, . and undo. jk leaves Insert mode too.
--   * everything else (lists, multi-line views, where an input method is
--     only shown a few words around the cursor): the translation below.
--     hjkl become arrows, w/b Ctrl+arrows, d a selection that is cut, and so
--     on; what can't be known can't be done: f/t, text objects other than a
--     word, registers.
-- Web pages and Electron windows have their own layer (bus/vim-page.js).
--
-- Escape in a native window enters Normal mode for that window and is not
-- passed on; the mode stays with the window until i, a, A, I, o, s or c. In
-- Normal mode, Escape with nothing pending goes to the app (close the popover,
-- cancel the rename). Terminals, browsers and the Electron apps the page layer
-- covers are left alone (SKIP). Settings: vim, vimNative.
--
-- The keys are pressed by apps/vibeos-keys, a second keyboard. It can press
-- arrows, Home/End, Page keys, Backspace, Space, Escape, F2 and Ctrl with
-- x c v z f: never Delete, never Return (in a file list those trash and open),
-- so the worst a command does in the wrong place is move the selection.
-- Deleting is "select, then cut", or "select, type a space, Backspace" where
-- the clipboard should be left alone.
--
--   move      h j k l  w b e  0 ^ $  gg G  { }  Ctrl+d Ctrl+u   (counts: 5j, 3w)
--   places    H back, L forward, - up a folder, / find (Ctrl+F)
--   edit      x X s  D C S  dd cc yy  d/c/y + motion or iw/aw  r  J  p P  u Ctrl+r  .
--   select    v or V, then motions; y copies, d cuts, c or typing replaces
--   insert    i a I A  (o and O go to the line's end or start: Enter is yours to press)
-- The clipboard is the register: y is copy, d is cut, p is paste. As in the
-- owner's Neovim, x and c don't touch it.
--
-- Editing this file: Hyprland only runs it on a config reload
-- (compositor/reload-watch.sh does that on save; `hyprctl reload` by hand).
local M = { modes = {}, ctx = {}, typed = {}, field = false, estatus = nil, addr = nil, win = nil, covered = nil, back = nil, count = "", op = nil, g = false, obj = nil, visual = false, last = nil, rec = nil, one = false }

-- File managers and file dialogs. Nothing outside an app can tell whether the
-- focus is in a list of files or in a text field, and dd must not mean "select
-- every file and cut it". So in these windows the keys act on files (dd cuts
-- the selected ones, yy copies, p pastes, cw renames, and the keys that only
-- make sense in text do nothing) until you have typed in a field: after i, a,
-- / or cw and then Escape, they edit that text, until Return or a second
-- Escape closes the field.
local FILES = { "nautilus", "thunar", "dolphin", "nemo", "pcmanfm", "portal", "filechooser", "org%.gnome%.files" }

-- Window classes that keep their own keys.
local SKIP = { "foot", "ghostty", "kitty", "alacritty", "wezterm", "^chrom", "chrome", "brave", "firefox", "zen",
               "^code", "obsidian", "discord", "slack", "neovide", "emacs", "quickshell" }

local function read(path)
    local f = io.open(path)
    if not f then return nil end
    local s = f:read("a"); f:close()
    return s
end

function M.setup(o)
    local qs, home = o.qs, os.getenv("HOME") or ""
    local normal, esc = {}, nil
    local ask

    local function on()
        local s = read(home .. "/.config/vibeos/settings.json") or ""
        return not (s:find('"vim"%s*:%s*false') or s:find('"vimNative"%s*:%s*false'))
    end
    local function files(w)
        local c = w and w.class and w.class:lower() or ""
        for _, p in ipairs(FILES) do if c:find(p) then return true end end
        return false
    end
    -- apps/vibeos-ime, the input method: when it runs it says whether the focus
    -- is in a text field (VibeVim.field), and then that field's keys are its
    -- business, with real Neovim behind them, and a file manager's list is
    -- known to be a list. Without it, everything below is translated, and the
    -- file manager guess (FILES) stands in.
    local rundir = (os.getenv("XDG_RUNTIME_DIR") or "/run/user/1000") .. "/vibeos"
    local imeAt, imeUp = 0, false
    local function ime()
        local now = os.time()
        if now - imeAt >= 2 then
            imeAt = now
            local pid = (read(rundir .. "/ime.pid") or ""):gsub("%s", "")
            local f = pid ~= "" and io.open("/proc/" .. pid .. "/stat")
            if f then f:close() end
            imeUp = f ~= nil and f ~= false
        end
        return imeUp
    end
    local held, tokens = {}, {}                 -- real modifier keys that are down; keys waiting for them
    local function engineFlush()
        if #tokens == 0 or next(held) then return end
        local f = io.open(rundir .. "/vimkeys", "a")
        if f then f:write(table.concat(tokens, "\n") .. "\n"); f:close() end
        tokens = {}
    end
    local function engine(token)                -- a key for the field, in Neovim's notation
        tokens[#tokens + 1] = token             -- (it waits for Shift or Ctrl to come up, like the keys below:
        engineFlush()                           -- the cursor is moved with arrow keys, and Shift would make them select)
    end
    -- M.field: false (no text field has the focus), "text" (one has), "engine"
    -- (and the input method can see all of its text, so Neovim edits it).
    local function fielded() return M.field == "engine" and M.addr and M.modes[M.addr] and ime() end
    local function listy()
        if not M.addr then return false end
        if ime() then return files(hl.get_active_window()) and not M.field end
        return M.ctx[M.addr] == "list"
    end
    local function eligible(w)
        if not w or not w.class or w.class == "" then return false end
        local c = w.class:lower()
        for _, p in ipairs(SKIP) do if c:find(p) then return false end end
        return true
    end
    -- Sending keys: through apps/vibeos-keys, a real second keyboard, by
    -- appending "<mods> <key>" lines to a file it watches. Its keys skip key
    -- binds altogether (the device rule below): our own binds on x, c, v, z
    -- would otherwise take its Ctrl+X, since a bind doesn't see that keyboard's
    -- modifiers. Hyprland's send_shortcut is no use here either: sent from a
    -- bind, a letter's release never reaches the app (Ctrl+X became xxxxx).
    -- Hyprland names a virtual keyboard after its client's binary (the real file:
    -- python3 is python3.14). wtype gets the same rule: it builds its own keymap with
    -- the first typed character on keycode 9, Escape's, so typed text (vm/vm type,
    -- apps/vibeos-native, the wheel's text) set off the binds here ("mnop" became
    -- Escape and 1 2 3). Nothing sends wtype keys to reach a desktop shortcut.
    for _, cmd in ipairs({ "python3", "wtype" }) do
        local p = io.popen('basename "$(readlink -f "$(command -v ' .. cmd .. ')")" 2>/dev/null')
        local exe = p and (p:read("l") or "") or ""
        if p then p:close() end
        if exe ~= "" then hl.device({ name = "hl-virtual-keyboard-" .. exe:lower(), keybinds = false }) end
    end
    local dir = (os.getenv("XDG_RUNTIME_DIR") or "/run/user/1000") .. "/vibeos"
    local out = {}
    local function send(mods, key)
        local m = (mods:find("CTRL") and "C" or "") .. (mods:find("SHIFT") and "S" or "") .. (mods:find("ALT") and "A" or "")
        out[#out + 1] = (m == "" and "-" or m) .. " " .. key
    end
    -- Hyprland adds the modifiers held on the real keyboard to every key the
    -- second one presses, so with Shift still down from typing G, Ctrl+End
    -- would arrive as Ctrl+Shift+End and select. Keys wait for the real
    -- modifiers to come up.
    local MODKEY = { [50] = true, [62] = true, [37] = true, [105] = true, [64] = true, [108] = true, [133] = true, [134] = true }
    -- And a key we pass on as itself (Escape, Space) waits for the real one to come
    -- up: pressed on the second keyboard while the same key was still down on the
    -- first (its press taken by our bind), it left Hyprland's key state out of step,
    -- and the next real press of that key was lost, in whatever had the focus.
    local SAME = { [9] = "- Escape", [65] = "- space" }
    local downAt = {}
    local mods = held
    local function go()
        if #out == 0 or next(mods) then return end
        local f = io.open(dir .. "/keys", "a")
        if f then f:write(table.concat(out, "\n") .. "\n"); f:close() end
        out = {}
    end
    local function hands()                      -- is the keyboard there to press them?
        local pid = (read(dir .. "/keys.pid") or ""):gsub("%s", "")
        local f = pid ~= "" and io.open("/proc/" .. pid .. "/stat")
        if f then f:close() end
        return f ~= nil and f ~= false
    end
    local function pending()
        return (M.count ~= "" and M.count or "") .. (M.op or "") .. (M.obj or "") .. (M.g and "g" or "") .. (M.one and "r" or "")
    end
    -- The badge is drawn by the shell (shell/vim/VimBadge.qml).
    local shown, want = "", ""
    local function paint()
        if want ~= shown then shown = want; hl.exec_cmd(qs .. " ipc call vim mode " .. want) end
    end
    local function badge()
        local w, mode = hl.get_active_window(), "insert"
        local shownPending = nil
        if w and M.addr == w.address and M.modes[w.address] then    -- not while a panel has the keys (M.addr is nil then)
            if fielded() then mode = M.estatus and M.estatus[1] or "normal"; shownPending = M.estatus and M.estatus[2] or ""
            else mode = M.visual and "visual" or (listy() and "files" or "normal") end
        end
        local x, y = 0, 0
        if w and w.at and w.size then
            x = math.floor((w.at.x or w.at[1] or 0) + (w.size.x or w.size[1] or 0))
            y = math.floor((w.at.y or w.at[2] or 0) + (w.size.y or w.size[2] or 0))
            local mon = hl.get_active_monitor()       -- the shell places it on the screen, from the screen's corner
            if mon then x = x - math.floor(mon.x or 0); y = y - math.floor(mon.y or 0) end
        end
        want = string.format("%s '%s' %d %d", mode, (shownPending or pending()):gsub("'", ""), x, y)
        paint()
    end
    local function enable(yes) for _, h in ipairs(normal) do h:set_enabled(yes) end end
    M.enable = enable
    local function clear() M.count = ""; M.op = nil; M.g = false; M.obj = nil; M.rec = nil end
    local function leave()                    -- back to typing
        if M.addr then M.modes[M.addr] = nil; M.typed[M.addr] = true end
        if M.field and ime() then engine("@typing") end
        M.visual = false; clear(); enable(false); badge()
    end
    local insert = leave

    -- Motions: the key an app already has for it. In Visual mode, and under an
    -- operator, the same key with Shift.
    local MOVE = {
        h = { "", "Left" }, l = { "", "Right" }, j = { "", "Down" }, k = { "", "Up" },
        b = { "CTRL", "Left" },                              -- w and e are below: the app's Ctrl+Right stops after a word's end
        w = "w", e = "e", ["0"] = { "", "Home" }, ["^"] = { "", "Home" }, ["$"] = { "", "End" },
        gg = { "CTRL", "Home" }, G = { "CTRL", "End" }, ["{"] = { "CTRL", "Up" }, ["}"] = { "CTRL", "Down" },
        ["<C-d>"] = { "", "Next" }, ["<C-u>"] = { "", "Prior" },
    }
    local function move(m, n, select)
        if m == "w" then      -- to the start of the next word: past its end, then back to its start
            local c = select and "CTRL SHIFT" or "CTRL"
            for _ = 1, math.min(n, 200) + 1 do send(c, "Right") end
            return send(c, "Left")
        elseif m == "e" then  -- onto a word's last letter: off the letter we are on, to the end, one back
            local s = select and "SHIFT" or ""
            send(s, "Right")
            for _ = 1, math.min(n, 200) do send(select and "CTRL SHIFT" or "CTRL", "Right") end
            if not select then send("", "Left") end
            return
        end
        local mods = m[1]
        if select then mods = (mods == "" and "SHIFT") or (mods .. " SHIFT") end
        for _ = 1, math.min(n, 200) do send(mods, m[2]) end
    end
    local function erase() send("", "space"); send("", "BackSpace") end   -- the selection goes, the clipboard stays; nothing selected, nothing happens
    local function cut() send("CTRL", "x") end
    local function copy() send("CTRL", "c") end
    local function finish(op)                 -- the operator, on what is now selected
        if op == "d" then cut()
        elseif op == "y" then copy(); send("", "Left")
        elseif op == "c" then erase(); insert() end
    end
    local function word(around)               -- the word under the cursor, selected
        send("CTRL", "Right"); send("CTRL", "Left"); send("CTRL SHIFT", "Right")
        if around then send("SHIFT", "Right") end
    end

    local function press(name)
        if not M.addr or not M.modes[M.addr] then return end
        local rec = M.rec or {}
        rec[#rec + 1] = name; M.rec = rec
        local function changed() M.last = rec end       -- a finished change: what . repeats

        if name:match("^%d$") and not (name == "0" and M.count == "") and not M.obj then
            M.count = M.count .. name; return badge()
        end
        local n = tonumber(M.count) or 1
        local had = M.count ~= ""
        if M.g then
            M.g = false
            if name ~= "g" then clear(); return badge() end
            name = "gg"
        elseif name == "g" then M.g = true; return badge() end

        local op, m = M.op, MOVE[name]
        if listy() then                                 -- a list of files (see FILES)
            if op then
                if name == op then
                    if op == "d" then cut() elseif op == "y" then copy() else send("", "F2"); clear(); return insert() end
                elseif op == "c" and name == "w" then send("", "F2"); clear(); return insert() end
                clear(); return badge()
            end
            if name == "gg" then send("", "Home")
            elseif name == "G" then send("", "End")
            elseif m and name ~= "w" and name ~= "e" and name ~= "b" then move(m, n, M.visual)
            elseif name == "d" or name == "y" then
                if M.visual then if name == "d" then cut() else copy() end; M.visual = false else M.op = name; return badge() end
            elseif name == "c" then M.op = name; return badge()
            elseif name == "v" or name == "V" then M.visual = not M.visual
            elseif name == "p" or name == "P" then send("CTRL", "v")
            elseif name == "u" then send("CTRL", "z")
            elseif name == "<C-r>" then send("CTRL SHIFT", "z")
            elseif name == "i" or name == "a" or name == "I" or name == "A" then return insert()
            elseif name == "/" then send("CTRL", "f"); return insert()
            elseif name == "H" then send("ALT", "Left")
            elseif name == "L" then send("ALT", "Right")
            elseif name == "-" then send("ALT", "Up")
            elseif name == "<Space>" then send("", "space")
            end
            clear(); return badge()
        end
        if op then
            if M.obj then                               -- diw, caw, yiw
                if name == "w" then word(M.obj == "a"); finish(op); if op ~= "c" then changed() end end
            elseif name == "i" or name == "a" then M.obj = name; return badge()
            elseif name == op then                      -- dd, cc, yy: whole lines
                send("", "Home")
                if n > 1 then move(MOVE.j, n - 1, true) end
                send("SHIFT", "End")
                if op == "d" then send("SHIFT", "Right") end      -- and its line break, where there is a line below
                finish(op); if op ~= "c" then changed() end
            elseif m then
                if op == "c" and m == "w" then m = "e" end      -- cw changes the word, not the space after it
                move(m, n, true); finish(op); if op ~= "c" then changed() end
            end
            clear(); return badge()
        end

        if m then
            if name == "G" and had then send("CTRL", "Home"); move(MOVE.j, n - 1, M.visual)
            else move(m, n, M.visual) end
        elseif name == "d" or name == "c" or name == "y" then
            if M.visual then
                if name == "c" then insert(); return end        -- typing replaces the selection
                finish(name); M.visual = false
            else M.op = name; return badge() end
        elseif name == "v" or name == "V" then
            if M.visual then send("", "Left") elseif name == "V" then send("", "Home"); send("SHIFT", "End") end
            M.visual = not M.visual
        elseif name == "x" then
            if M.visual then erase(); M.visual = false else move(MOVE.l, n, true); erase() end; changed()
        elseif name == "X" then for _ = 1, math.min(n, 200) do send("", "BackSpace") end; changed()
        elseif name == "s" then move(MOVE.l, n, true); erase(); insert(); return
        elseif name == "D" then send("SHIFT", "End"); cut(); changed()
        elseif name == "C" then send("SHIFT", "End"); erase(); insert(); return
        elseif name == "S" then send("", "Home"); send("SHIFT", "End"); erase(); insert(); return
        elseif name == "Y" then send("SHIFT", "End"); copy(); send("", "Left")
        elseif name == "J" then send("", "End"); send("SHIFT", "Right"); send("", "space"); changed()
        elseif name == "r" then                 -- the next key typed replaces the character
            move(MOVE.l, 1, true); M.one = true; enable(false); clear(); return badge()
        elseif name == "p" or name == "P" then
            for _ = 1, math.min(n, 50) do send("CTRL", "v") end
            send("", "Left"); M.visual = false; changed()       -- onto the last character pasted, as vim leaves it
        elseif name == "u" then for _ = 1, math.min(n, 50) do send("CTRL", "z") end
        elseif name == "<C-r>" then for _ = 1, math.min(n, 50) do send("CTRL SHIFT", "z") end
        elseif name == "." then
            local last = M.last
            if last then M.rec = nil; for _, k in ipairs(last) do press(k) end; M.last = last end
        elseif name == "i" then insert(); return
        elseif name == "a" then if not M.visual then send("", "Right") end; insert(); return
        elseif name == "I" then send("", "Home"); insert(); return
        elseif name == "A" then send("", "End"); insert(); return
        elseif name == "o" then send("", "End"); insert(); return     -- no Return from here: press Enter yourself
        elseif name == "O" then send("", "Home"); insert(); return
        elseif name == "/" then send("CTRL", "f"); insert(); return
        elseif name == "H" then send("ALT", "Left")
        elseif name == "L" then send("ALT", "Right")
        elseif name == "-" then send("ALT", "Up")
        elseif name == "<Space>" then send("", "space")         -- the app's own Space (select, preview)
        end
        clear(); badge()
    end
    M.press = press

    -- A shell panel that has the keyboard (Spotlight, the HUD, Bodges...) is not the
    -- window under it: while one is up, none of the binds here may take its keys.
    -- keyboard_interactivity is the layer-shell protocol's: 0 none, 1 exclusive (the
    -- layer keeps the keyboard), 2 on demand (it has it until something else is
    -- clicked). Hyprland says nothing about which surface has the keyboard, so an
    -- on-demand layer covers until a click lands outside every layer that takes
    -- keys (M.back), and a new on-demand layer covers again. The shell's own
    -- on-demand panels fill the screen and close on a click outside, so for them
    -- this is simply "while open"; it matters for other clients' smaller ones.
    local function get(o, k) local ok, v = pcall(function() return o[k] end); if ok then return v end end
    local function grabs(l)
        local k = get(l, "keyboard_interactivity")
        if k == nil or k == 0 or k == false or k == "none" then return 0 end
        if k == 2 or k == "on_demand" or k == "ondemand" then return 2 end
        return 1
    end
    local function xy(v) if type(v) == "table" then return v.x or v[1], v.y or v[2] end end
    local function inside(l, px, py)          -- a layer whose box can't be read is everywhere
        local x, y = xy(get(l, "at"))
        local w, h = xy(get(l, "size"))
        if not (x and w) then x, y, w, h = get(l, "x"), get(l, "y"), get(l, "w") or get(l, "width"), get(l, "h") or get(l, "height") end
        if type(x) ~= "number" or type(y) ~= "number" or type(w) ~= "number" or type(h) ~= "number" then return true end
        return px >= x and px < x + w and py >= y and py < y + h
    end
    local function covered()
        for _, l in ipairs(hl.get_layers() or {}) do
            local g = grabs(l)
            if g == 1 or (g == 2 and not M.back) then return true end
        end
        return false
    end
    local seen = {}
    local function demand()                    -- an on-demand layer that wasn't there before has the keyboard
        local now, new = {}, false
        for _, l in ipairs(hl.get_layers() or {}) do
            if grabs(l) == 2 then
                local id = tostring(get(l, "address") or l)
                now[id] = true
                if not seen[id] then new = true end
            end
        end
        seen = now
        if new then M.back = false end
    end
    local focus

    local TOKEN = { ["<"] = "<lt>", ["|"] = "<Bar>", ["\\"] = "<Bslash>" }
    local function bind(keys, name, opts)
        local h = hl.bind(keys, function()
            if covered() then return focus() end                          -- a panel came up a moment ago: focus() lets go of the keys
            if M.wait then M.wait[#M.wait + 1] = name; return end        -- until we know whose keys these are
            if fielded() then return engine(TOKEN[name] or name) end     -- a text field: Neovim's
            press(name); go()
        end, opts)
        h:set_enabled(false); normal[#normal + 1] = h
    end
    local rep = { repeating = true }
    local REPEAT = { h = 1, j = 1, k = 1, l = 1, w = 1, b = 1, e = 1, x = 1, u = 1, p = 1 }
    for c in ("abcdefghijklmnopqrstuvwxyz"):gmatch(".") do
        bind(c:upper(), c, REPEAT[c] and rep or nil)
        bind("SHIFT + " .. c:upper(), c:upper(), c == "x" and rep or nil)
    end
    for d = 0, 9 do bind(tostring(d), tostring(d)) end
    bind("SHIFT + 4", "$"); bind("SHIFT + 6", "^"); bind("SLASH", "/"); bind("PERIOD", "."); bind("MINUS", "-")
    bind("SHIFT + BRACKETLEFT", "{", rep); bind("SHIFT + BRACKETRIGHT", "}", rep)
    bind("CTRL + D", "<C-d>", rep); bind("CTRL + U", "<C-u>", rep); bind("CTRL + R", "<C-r>")
    bind("BACKSPACE", "h", rep)
    -- The rest of the typing keys: Neovim's in a text field, nothing elsewhere (rather than type).
    for k, name in pairs({ ["SHIFT + 1"] = "!", ["SHIFT + 2"] = "@", ["SHIFT + 3"] = "#", ["SHIFT + 5"] = "%", ["SHIFT + 7"] = "&",
                           ["SHIFT + 8"] = "*", ["SHIFT + 9"] = "(", ["SHIFT + 0"] = ")", EQUAL = "=", ["SHIFT + EQUAL"] = "+",
                           ["SHIFT + MINUS"] = "_", BRACKETLEFT = "[", BRACKETRIGHT = "]", BACKSLASH = "\\", ["SHIFT + BACKSLASH"] = "|",
                           SEMICOLON = ";", ["SHIFT + SEMICOLON"] = ":", APOSTROPHE = "'", ["SHIFT + APOSTROPHE"] = '"', COMMA = ",",
                           ["SHIFT + COMMA"] = "<", ["SHIFT + PERIOD"] = ">", ["SHIFT + SLASH"] = "?", GRAVE = "`", ["SHIFT + GRAVE"] = "~" }) do
        bind(k, name)
    end
    bind("SPACE", "<Space>")

    -- Which window the keys are for. Only another window ends what was under way
    -- (Visual, r, d or a count, a wait); a panel coming and going leaves it, and
    -- the window gets its mode back as it was when the panel goes.
    focus = function()
        local w = hl.get_active_window()
        local addr = w and w.address or nil
        local was = M.covered
        M.covered = covered()
        if addr ~= M.win then M.win = addr; M.visual = false; M.one = false; M.oneBack = false; M.wait = nil; clear() end
        if M.covered and not was and M.one then M.one = false; M.oneBack = true end   -- a panel ends an r: the character stays selected until it goes
        local ok = (w and eligible(w) and on() and not M.covered) and true or false
        M.addr = ok and addr or nil
        if ok and M.ctx[addr] == nil then M.ctx[addr] = files(w) and "list" or "text" end
        if esc then esc:set_enabled(ok) end
        enable(ok and M.modes[addr] == true and not M.one)        -- after r the next key is the app's
        local jk = M.addr and "1" or "0"                            -- may apps/vibeos-ime take jk back out of a field? Not in a panel's,
        if jk ~= M.jk then                                           -- nor in a window this file leaves alone (SKIP), nor with vim off
            local f = io.open(rundir .. "/vim-jk", "w")
            if f then f:write(jk); f:close(); M.jk = jk end
        end
        if ok and was and M.oneBack then                            -- back from the panel that ended an r: let go of its character
            M.oneBack = false; send("", "Left"); go(); return badge()
        end
        if ok and was and M.modes[addr] and M.field and not M.wait and ime() then return ask() end   -- back in its field: offer it to Neovim again
        badge()
    end
    local function refresh()                   -- a layer came or went, or a click: only a change of who has the keys matters
        demand()
        if covered() ~= M.covered then focus() end
    end
    -- Entering Normal mode with a text field focused: the input method is asked
    -- whether it can see the field's whole text ("@enter"; it answers with
    -- VibeVim.probe). Keys typed before the answer wait for it.
    ask = function()
        if M.field == "engine" then engine("@enter"); return badge() end
        M.wait = {}
        engine("@enter")
        hl.timer(function() if M.wait then VibeVim.probe(false) end end, { timeout = 600, type = "oneshot" })
        badge()
    end
    esc = hl.bind("ESCAPE", function()
        if covered() then                         -- a panel has the keys (it came up a moment ago): its Escape, passed on
            focus()
            if hands() then send("", "Escape"); go() end
            return
        end
        if not M.addr then return end
        if not M.modes[M.addr] then               -- into Normal mode; the app doesn't see this one
            if not hands() then                    -- no keyboard to press keys with: Escape stays Escape
                return hl.dispatch(hl.dsp.send_shortcut({ mods = "", key = "Escape", window = "activewindow" }))
            end
            M.modes[M.addr] = true; M.visual = false; M.estatus = nil; clear(); enable(true)
            if M.field and ime() then return ask() end                      -- a text field: can Neovim have it?
            local w = hl.get_active_window()
            if files(w) then M.ctx[M.addr] = M.typed[M.addr] and "text" or "list" end     -- back from typing: it was in a field
            M.typed[M.addr] = nil
            return badge()
        end
        if M.wait then return end
        if fielded() then return engine("@esc") end       -- pending: Neovim's Escape; otherwise the app's
        if M.one then M.one = false; enable(true); send("", "Left"); go(); return badge() end
        if M.visual then M.visual = false; send("", "Left"); go(); clear(); return badge() end
        if pending() ~= "" then clear(); return badge() end
        send("", "Escape"); go()                  -- nothing pending: the app's Escape
        if files(hl.get_active_window()) then M.ctx[M.addr] = "list"; badge() end           -- which closes the field
    end)
    esc:set_enabled(false)

    -- What apps/vibeos-ime tells us (it runs these through Hyprland's socket).
    local function settle(yes)                 -- the answer to ask(): the keys typed meanwhile go where they belong
        local q = M.wait
        M.wait = nil
        if yes then M.field = "engine" end
        for _, name in ipairs(q or {}) do
            if yes then engine(TOKEN[name] or name) else press(name) end
        end
        if not yes then go() end
        badge()
    end
    VibeVim = {
        keys = function(m, key) send(m or "", key); go() end,   -- press a chord for someone else (the shell's shared verbs)
        field = function(kind)                 -- the focus is in a text field ("text"), or isn't (false)
            if covered() then return end       -- a panel's own field (Spotlight's): not the window's, and not ours to offer Neovim
            M.field = kind or false
            M.estatus = nil
            if M.wait and not M.field then settle(false) end
            if M.wait and M.field then engine("@enter") end   -- a field came while asking (back from a panel): ask about this one
            if M.field and M.addr and M.modes[M.addr] and not M.wait then ask() end   -- already in Normal mode: offer it the field
            badge()
        end,
        probe = function(yes) settle(yes and true or false) end,   -- it can (or can't) see the whole text
        insert = function() leave() end,       -- Neovim went to Insert mode (i, a, cw...): typing is the app's
        normal = function()                    -- jk was typed in a field: as Escape there
            if not M.addr or M.modes[M.addr] or covered() then return end
            M.modes[M.addr] = true; M.visual = false; M.estatus = nil; clear(); enable(true)
            ask()
        end,
        status = function(mode, keys) M.estatus = { mode, keys or "" }; badge() end,
    }

    hl.on("window.active", function() focus() end)
    local function layers() refresh(); hl.timer(refresh, { timeout = 40, type = "oneshot" }) end   -- now, and once the layer is in the list
    hl.on("layer.opened", layers); hl.on("layer.closed", layers)
    -- A click outside every layer that takes keys gives an on-demand one's keyboard
    -- back to the windows; one inside such a layer gives it to the layer.
    for _, btn in ipairs({ 272, 273, 274 }) do
        hl.bind("mouse:" .. btn, function()
            local c = hl.get_cursor_pos()
            if not c then return end
            local back = true
            for _, l in ipairs(hl.get_layers() or {}) do
                if grabs(l) ~= 0 and inside(l, c.x, c.y) then back = false; break end
            end
            if back ~= M.back then M.back = back; hl.timer(refresh, { timeout = 40, type = "oneshot" }) end
        end, { non_consuming = true, ignore_mods = true })
    end
    -- A window that is gone takes its mode with it (addresses get used again).
    local function forget()
        hl.timer(function()
            local live = {}
            local ctx = {}
            for _, w in ipairs(hl.get_windows() or {}) do live[w.address] = M.modes[w.address]; ctx[w.address] = M.ctx[w.address] end
            M.modes = live; M.ctx = ctx
            focus()                              -- the window in front may be another now, or none
        end, { timeout = 60, type = "oneshot" })
    end
    hl.on("window.destroy", forget); hl.on("window.close", forget)
    -- r: one key goes to the app, then Normal mode again.
    hl.on("input.keyboard.key", function(code, _, state)
        if code == 36 and state == 1 and M.addr and M.ctx[M.addr] == "text" and files(hl.get_active_window()) then
            M.ctx[M.addr] = "list"; M.typed[M.addr] = nil       -- Return: the field (rename, search, path) is done
        end
        if MODKEY[code] or SAME[code] then
            mods[code] = state == 1 or nil
            if state == 0 then go(); engineFlush()
            elseif SAME[code] then
                -- Held past 1.5 s it is no tap: its pass-on is dropped, never sent while the
                -- key is still down, and the other keys go on (a release that never came
                -- must not hold them back for good either).
                local n = (downAt[code] or 0) + 1
                downAt[code] = n
                hl.timer(function()
                    if not mods[code] or downAt[code] ~= n then return end
                    local keep, ktok = {}, {}
                    for _, l in ipairs(out) do if l ~= SAME[code] then keep[#keep + 1] = l end end
                    for _, t in ipairs(tokens) do if not (code == 9 and t == "@esc") then ktok[#ktok + 1] = t end end
                    out = keep; tokens = ktok
                    mods[code] = nil; go(); engineFlush()
                end, { timeout = 1500, type = "oneshot" })
            end
        end
        if not M.one or state ~= 1 or not M.addr then return end
        if held[133] or held[134] then return end                     -- a desktop shortcut (Super+Space), not the replacement
        if code == 50 or code == 62 or code == 37 or code == 105 or code == 64 or code == 108 or code == 133 or code == 134 or code == 9 then return end   -- modifiers, Escape
        if code == 113 or code == 114 or code == 111 or code == 116 or code == 110 or code == 115 then return end   -- the arrows we press ourselves
        M.one = false
        hl.timer(function() if M.addr and M.modes[M.addr] then enable(true); send("", "Left"); go(); badge() end end, { timeout = 40, type = "oneshot" })
    end)
    focus()
end

return M
