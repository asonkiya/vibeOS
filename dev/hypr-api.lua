(function()
  local function ks(t) local o = {} for k, v in pairs(t) do table.insert(o, k .. "=" .. type(v)) end table.sort(o) return table.concat(o, ",") end
  return "HL:" .. ks(hl) .. " DSP:" .. ks(hl.dsp) .. " WIN:" .. ks(hl.dsp.window) .. " WS:" .. ks(hl.dsp.workspace or {})
end)()
