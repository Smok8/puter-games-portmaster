-- Exportación PDN traducida desde Checkers de HeyPuter (MIT):
-- siete etiquetas con Black antes que White (negras mueven primero)
-- y GameType 21 (damas inglesas 8x8).
local M = {}
local function tagValue(v)
  v = tostring(v or ""):gsub("[\r\n\t]+", " ")
  v = v:match("^%s*(.-)%s*$"):sub(1, 120)
  return (v:gsub('[\\"]', "\\%0"))
end
function M.build(opts, moves)
  local tags = {
    { "Event", opts.Event or "Partida casual" },
    { "Site", opts.Site or "PortMaster" },
    { "Date", opts.Date or os.date("%Y.%m.%d") },
    { "Round", "-" },
    { "Black", opts.Black or "Negras" },
    { "White", opts.White or "Blancas" },
    { "Result", opts.Result or "*" },
    { "GameType", opts.GameType or "21" },
    { "TimeControl", opts.TimeControl or "-" },
  }
  if opts.Variant then tags[#tags+1] = { "Variant", opts.Variant } end
  if opts.Termination and opts.Termination ~= "normal" then
    tags[#tags+1] = { "Termination", opts.Termination }
  end
  local lines = {}
  for _, t in ipairs(tags) do
    lines[#lines+1] = string.format('[%s "%s"]', t[1], tagValue(t[2]))
  end
  local tokens = {}
  for i, m in ipairs(moves) do
    if i % 2 == 1 then tokens[#tokens+1] = math.floor((i + 1) / 2) .. "." end
    tokens[#tokens+1] = m
  end
  tokens[#tokens+1] = opts.Result or "*"
  local body, line = {}, ""
  for _, tok in ipairs(tokens) do
    if line ~= "" and #line + 1 + #tok > 80 then
      body[#body+1] = line; line = tok
    else
      line = line == "" and tok or line .. " " .. tok
    end
  end
  if line ~= "" then body[#body+1] = line end
  return table.concat(lines, "\n") .. "\n\n" .. table.concat(body, "\n") .. "\n"
end
return M
