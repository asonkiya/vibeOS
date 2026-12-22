-- The vim engine: a headless Neovim that edits other programs' text fields.
-- Started by apps/vibeos-vim as `nvim --headless --clean -n -i NONE -S this`.
--
-- A page (bus/vim-page.js) sends, over the vibeOS bus:
--   { type: "vim", field, host|from, seq, op?, text?, cursor?, anchor?, keys? }
-- text/cursor: what the field holds now (sent on entering Normal mode and
-- whenever the field changed behind our back), cursor and anchor in UTF-16
-- units as the DOM counts them. keys: what was typed, in Neovim's notation.
-- Each field has its own buffer, so undo, marks and the change list are its own.
-- apps/vibeos-ime (native apps' fields) sends the same with reply = "bus" and
-- gets { type: "vim-state", to, state } back instead.
-- The answer goes back as an `eval` of __vibeosVim.state({...}) on the surface:
--   { field, seq, tick, text?, cursor, cursorEnd, sel?, mode, pending }
--
-- Nothing is kept: no swap, undo or shada files, and the buffers die with the
-- process. Text comes from web pages, so everything that could reach a shell,
-- a file or an expression is switched off (see "locked down" below) and only
-- known key names are accepted.

local uv, api = vim.uv, vim.api
local o = vim.o

-- Plain text in, plain text out: nothing reformats what was typed.
o.swapfile = false; o.undofile = false; o.shadafile = "NONE"; o.backup = false; o.writebackup = false
o.modeline = false; o.hidden = true; o.more = false; o.belloff = "all"; o.report = 99999
o.autoindent = false; o.smartindent = false; o.cindent = false; o.indentexpr = ""
o.textwidth = 0; o.wrapmargin = 0; o.formatoptions = ""; o.expandtab = false; o.softtabstop = 0; o.smarttab = false
o.ignorecase = true; o.smartcase = true; o.joinspaces = false; o.startofline = false; o.scrolloff = 0
o.timeout = true; o.timeoutlen = 300; o.ttimeout = false   -- the owner's own timeoutlen: keys arrive in real time
o.showcmd = true; o.showcmdloc = "statusline"
o.lines = 60; o.columns = 240; o.cmdheight = 20
o.shortmess = "aAFIWcCsSoOtT"
o.matchpairs = "(:),{:},[:],<:>"
o.clipboard = ""                            -- registers are vim's own, as in the owner's Neovim
vim.g.mapleader = " "

-- Locked down. No shell, no files, no command line, no expressions.
o.shell = "/bin/false"; o.path = ""; o.include = ""; o.keywordprg = ""; o.equalprg = ""; o.formatprg = ""
o.tags = ""; o.dictionary = ""; o.thesaurus = ""; o.exrc = false; o.secure = true
for _, k in ipairs({ ":", "/", "?", "!", "K", "Q", "gQ", "q:", "q/", "q?", "ZZ", "ZQ", "R", "gR", "gf", "gF", "gx",
                     "<C-z>", "<C-w>", "<C-]>", "g<C-]>", "<C-^>", "<C-o>", "<C-i>", "<C-t>", "<C-l>", "<C-g>",
                     "gh", "gH", "g<C-h>", "g&", "@:", "<F1>", "gO", "[i", "]i", "[I", "]I", "[d", "]d", "[D", "]D",
                     "[<C-i>", "]<C-i>", "[<C-d>", "]<C-d>", "<C-c>" }) do
  vim.keymap.set({ "n", "x", "o" }, k, "<Nop>")
end
for _, k in ipairs({ "<C-r>", "<C-o>", "<C-x>", "<C-k>", "<C-v>", "<C-q>", "<C-n>", "<C-p>", "<C-z>", "<C-]>", "<C-\\>" }) do
  vim.keymap.set("i", k, "<Nop>")
end
api.nvim_create_autocmd("CmdlineEnter", { callback = function() api.nvim_input("<C-c>") end })
api.nvim_create_autocmd("CmdwinEnter", { callback = function() vim.schedule(function() pcall(vim.cmd, "quit") end) end })

-- The owner's own Neovim, where it is about editing text (~/.config/nvim/init.lua):
-- c, C and x leave the registers alone, pasting over a selection keeps what was
-- yanked, and mini.ai's text objects (ciq, dina, va)) and mini.surround (saiw),
-- sd', sr)') are there when the plugins are installed on this machine.
vim.keymap.set({ "n", "x" }, "c", '"_c')
vim.keymap.set("n", "C", '"_C')
vim.keymap.set({ "n", "x" }, "x", '"_x')
vim.keymap.set("x", "p", "P")
for _, name in ipairs({ "mini.nvim", "mini.ai", "mini.surround" }) do
  local dir = vim.fn.stdpath("data") .. "/lazy/" .. name
  if uv.fs_stat(dir) then vim.opt.rtp:append(dir) end
end
pcall(function() require("mini.ai").setup({ n_lines = 500 }) end)
pcall(function()
  require("mini.surround").setup({ custom_surroundings = {
    ["("] = { output = { left = "(", right = ")" } }, ["["] = { output = { left = "[", right = "]" } },
    ["{"] = { output = { left = "{", right = "}" } }, ["<"] = { output = { left = "<", right = ">" } },
  } })
end)

-- The system clipboard is explicit, the owner's own mappings.
vim.keymap.set({ "n", "x" }, "<leader>y", '"+y')
vim.keymap.set("n", "<leader>Y", '"+y$')
vim.keymap.set({ "n", "x" }, "<leader>p", '"+p')
vim.keymap.set({ "n", "x" }, "<leader>P", '"+P')

-- --- text positions: the DOM counts UTF-16 units, Neovim bytes -------------
local function u16len(s) return vim.str_utfindex(s, "utf-16") end
local function to_u16(s, byte) return vim.str_utfindex(s, "utf-16", math.min(byte, #s), false) end
local function to_byte(s, u) return vim.str_byteindex(s, "utf-16", math.min(u, u16len(s)), false) end

local function pos_of(lines, off)          -- offset -> row (1-based), column in UTF-16 units
  for i, l in ipairs(lines) do
    local n = u16len(l)
    if off <= n then return i, off end
    off = off - n - 1
  end
  return #lines, u16len(lines[#lines])
end
local function off_of(lines, row, byte)    -- row, byte column -> offset
  local off = 0
  for i = 1, row - 1 do off = off + u16len(lines[i]) + 1 end
  return off + to_u16(lines[row] or "", byte)
end
local function char_end(line, byte)        -- the byte after the character at `byte`
  if byte >= #line then return #line end
  return byte + vim.str_utf_end(line, byte + 1) + 1
end

-- --- fields ----------------------------------------------------------------
local fields, used, current = {}, 0, nil   -- key -> { buf, used, tick }
local function field(key)
  local st = fields[key]
  if not st then
    local n = 0
    for _ in pairs(fields) do n = n + 1 end
    if n >= 24 then                        -- forget the field used longest ago
      local old
      for k, f in pairs(fields) do if not old or f.used < fields[old].used then old = k end end
      pcall(api.nvim_buf_delete, fields[old].buf, { force = true }); fields[old] = nil
    end
    st = { buf = api.nvim_create_buf(false, true), fresh = true }
    vim.bo[st.buf].buftype = "nofile"; vim.bo[st.buf].undolevels = 1000
    fields[key] = st
  end
  used = used + 1; st.used = used
  return st
end

-- --- the bus ---------------------------------------------------------------
local pipe = uv.new_pipe(false)             -- replaced until the bus answers (connect, below)
local function send(msg)
  msg.v = 0
  pipe:write(vim.json.encode(msg) .. "\n")
end
local function answer(m, state)
  state.field = m.field; state.seq = m.seq
  if m.reply == "bus" then return send({ type = "vim-state", to = m.from, state = state }) end   -- apps/vibeos-ime
  send({ type = "eval", id = m.from or ("web:" .. (m.host or "")), req = "vim-" .. tostring(m.seq),
         code = "globalThis.__vibeosVim&&globalThis.__vibeosVim.state(" .. vim.json.encode(state) .. ")" })
end

-- What the field should look like now.
local function report(m)
  local st = fields[m.field]
  if not st or current ~= m.field or api.nvim_get_current_buf() ~= st.buf then return answer(m, { resync = true }) end
  local lines = api.nvim_buf_get_lines(st.buf, 0, -1, false)
  local mode = api.nvim_get_mode().mode
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local s = { mode = mode, cursor = off_of(lines, row, col), tick = api.nvim_buf_get_changedtick(st.buf) }
  s.cursorEnd = off_of(lines, row, char_end(lines[row], col))
  local k = mode:sub(1, 1)
  if k == "v" or k == "V" or k == "\22" then
    local v = vim.fn.getpos("v")
    local a, b = { v[2], v[3] - 1 }, { row, col }
    if a[1] > b[1] or (a[1] == b[1] and a[2] > b[2]) then a, b = b, a end
    if k == "V" then s.sel = { off_of(lines, a[1], 0), off_of(lines, b[1], #lines[b[1]]) }
    else s.sel = { off_of(lines, a[1], a[2]), off_of(lines, b[1], char_end(lines[b[1]], b[2])) } end
  end
  if st.tick ~= s.tick or m.text ~= nil then s.text = table.concat(lines, "\n"); st.tick = s.tick end
  local ok, sc = pcall(api.nvim_eval_statusline, "%S", {})
  s.pending = (ok and vim.trim(sc.str) ~= "" and vim.trim(sc.str)) or (mode:sub(1, 2) == "no" and "…") or nil
  answer(m, s)
end

-- Runs from the key queue (<Cmd>), so it happens in order with the keys
-- around it: make the field's buffer current and give it the field's text.
local waiting, nextid = {}, 0
function _G.VimSync(id)
  local m = waiting[id]; waiting[id] = nil
  if not m then return end
  local st = field(m.field)
  if api.nvim_get_current_buf() ~= st.buf then api.nvim_set_current_buf(st.buf) end
  current = m.field
  local lines = vim.split(m.text, "\n", { plain = true })
  if not vim.deep_equal(lines, api.nvim_buf_get_lines(st.buf, 0, -1, false)) then
    if st.fresh then vim.bo[st.buf].undolevels = -1 end     -- undo never goes back past the field as we found it
    api.nvim_buf_set_lines(st.buf, 0, -1, false, lines)
    if st.fresh then vim.bo[st.buf].undolevels = 1000 end
  end
  st.fresh = false
  if m.cursor == nil then return end
  local function place(off, back)
    local row, u = pos_of(lines, off)
    if back and u > 0 then u = u - 1 end
    api.nvim_win_set_cursor(0, { row, to_byte(lines[row], u) })
  end
  if m.anchor ~= nil and m.anchor ~= m.cursor then          -- a selection made with the mouse: Visual mode over it
    local a, b = math.min(m.anchor, m.cursor), math.max(m.anchor, m.cursor)
    place(a); vim.cmd("normal! v"); place(b, true)
  else
    place(m.cursor, m.op == "enter")                        -- as <Esc> does: one left, not past the line's start
  end
end

-- Keys a page may send: single characters and these names.
local NAMED = { lt = 1, BS = 1, CR = 1, Esc = 1, Space = 1, Tab = 1, Del = 1, Bar = 1, Bslash = 1,
                ["C-r"] = 1, ["C-d"] = 1, ["C-u"] = 1, ["C-e"] = 1, ["C-y"] = 1, ["C-a"] = 1, ["C-x"] = 1, ["C-v"] = 1 }
local function clean_keys(keys)
  if type(keys) ~= "string" or #keys > 64 or keys:find("[%z\1-\31\127]") then return "" end
  local ok = true
  local rest = keys:gsub("<([^<>]*)>", function(name) if not NAMED[name] then ok = false end return "" end)
  if not ok or rest:find("[<>]") then return "" end
  return keys
end

-- Text typed in the field while Neovim sat in Insert mode, if it is one run
-- typed at the cursor: then Neovim types it too, and `.` repeats the whole change.
local function typed(st, text)
  local lines = api.nvim_buf_get_lines(st.buf, 0, -1, false)
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local c = col
  for i = 1, row - 1 do c = c + #lines[i] + 1 end
  local old = table.concat(lines, "\n")
  if #text < #old or text:sub(1, c) ~= old:sub(1, c) or text:sub(#text - (#old - c) + 1) ~= old:sub(c + 1) then return nil end
  local ins = text:sub(c + 1, #text - (#old - c))
  if #ins > 4000 or ins:find("[%z\1-\8\11-\31\127]") then return nil end
  return (ins:gsub("<", "<lt>"):gsub("\n", "<CR>"):gsub("\t", "<Tab>"))
end

local newest = {}                           -- field -> the last seq fed: an older report would be stale
local function later(m)
  local done = false
  newest[m.field] = m.seq
  vim.schedule(function() done = true; if newest[m.field] ~= m.seq then return end; local ok, e = pcall(report, m); if not ok then answer(m, { resync = true, error = tostring(e) }) end end)
  -- Neovim waiting for the rest of a command (f, r, a register) may not run the
  -- line above until the next key: say so, so the page can show it.
  local t = uv.new_timer()
  t:start(30, 0, function()
    t:close()
    if not done and newest[m.field] == m.seq then answer(m, { waiting = true, mode = api.nvim_get_mode().mode, pending = "…" }) end
  end)
end

local function handle(m)                    -- not in a fast context
  local st = field(m.field)
  local keys, mode = "", api.nvim_get_mode().mode
  if type(m.text) == "string" then
    if #m.text > 400000 then return answer(m, { error = "too long" }) end
    local t = current == m.field and mode == "i" and m.op == "enter" and api.nvim_get_current_buf() == st.buf and typed(st, m.text)
    nextid = nextid + 1
    if t then
      waiting[nextid] = { field = m.field, text = m.text }            -- cursor: wherever <Esc> leaves it
      keys = t .. "<Esc>"
    else
      waiting[nextid] = m
      keys = "<Esc>"
    end
    keys = keys .. "<Cmd>lua VimSync(" .. nextid .. ")<CR>"
  elseif current ~= m.field then
    return answer(m, { resync = true })
  end
  api.nvim_input(keys .. clean_keys(m.keys))
  later(m)
end

local function on_line(line)                -- fast context: only what is allowed there
  if not line:find('"type":"vim"', 1, true) then return end
  local ok, m = pcall(vim.json.decode, line)
  if not ok or type(m) ~= "table" or m.type ~= "vim" or type(m.field) ~= "string" then return end
  if m.text == nil and current == m.field then
    api.nvim_input(clean_keys(m.keys))      -- straight in, even while Neovim waits for the rest of a command
    later(m)
  else
    if api.nvim_get_mode().blocking then api.nvim_input("<Esc>") end
    vim.schedule(function() local ok2, e = pcall(handle, m); if not ok2 then answer(m, { resync = true, error = tostring(e) }) end end)
  end
end

local path = (os.getenv("XDG_RUNTIME_DIR") or ("/run/user/" .. uv.getuid())) .. "/vibeos/bus.sock"
local function quit() vim.schedule(function() vim.cmd("qa!") end) end
local function connect()
  pipe:connect(path, function(err)
    if err then                               -- the bus starts alongside us: try again
      pipe:close(); pipe = uv.new_pipe(false)
      local t = uv.new_timer()
      return t:start(1000, 0, function() t:close(); connect() end)
    end
    local buf = ""
    pipe:read_start(function(e, chunk)
      if e or not chunk then return quit() end -- the bus went: restart-shell.sh starts us again with it
      buf = buf .. chunk
      while true do
        local i = buf:find("\n", 1, true)
        if not i then break end
        local line = buf:sub(1, i - 1); buf = buf:sub(i + 1)
        pcall(on_line, line)
      end
    end)
  end)
end
connect()
