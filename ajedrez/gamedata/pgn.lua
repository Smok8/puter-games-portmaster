-- PGN: construir, parsear y convertir SAN a UCI usando el motor.
-- Módulo puro (solo depende de engine.lua), testeable sin LÖVE.
local M = {}

local function esc(s)
  return (tostring(s or "?"):gsub('[\\"]', "\\%0"))
end

-- headers: tabla con Event, Site, Date, White, Black, Result,
-- TimeControl (opcional). sans: lista de jugadas SAN en orden.
function M.build(headers, sans)
  local order = { "Event", "Site", "Date", "White", "Black", "Result",
    "TimeControl" }
  local out = {}
  for _, k in ipairs(order) do
    if headers[k] ~= nil then
      out[#out + 1] = string.format('[%s "%s"]', k, esc(headers[k]))
    end
  end
  out[#out + 1] = ""
  local tokens = {}
  for i, san in ipairs(sans) do
    if i % 2 == 1 then tokens[#tokens + 1] = math.floor(i / 2) + 1 .. "." end
    tokens[#tokens + 1] = san
  end
  tokens[#tokens + 1] = headers.Result or "*"
  -- Ajuste de línea a 80 columnas.
  local line = ""
  for _, tok in ipairs(tokens) do
    if #line > 0 and #line + 1 + #tok > 80 then
      out[#out + 1] = line
      line = tok
    elseif #line > 0 then
      line = line .. " " .. tok
    else
      line = tok
    end
  end
  if #line > 0 then out[#out + 1] = line end
  return table.concat(out, "\n") .. "\n"
end

-- Extrae cabeceras y lista SAN de un texto PGN (sin variantes ni
-- comentarios; suficiente para los PGN que genera este juego).
function M.parse(text)
  local headers = {}
  for k, v in text:gmatch('%[(%w+)%s+"([^"]*)"%]') do headers[k] = v end
  local body = text:gsub('%[[^%]]*%]', " ")
  body = body:gsub("{[^}]*}", " "):gsub("%([^)]*%)", " ")
  local sans, result = {}, nil
  for tok in body:gmatch("%S+") do
    tok = tok:gsub("^%d+%.%.%.", ""):gsub("^%d+%.", "")
    if tok == "1-0" or tok == "0-1" or tok == "1/2-1/2" or tok == "*" then
      result = tok
    elseif tok ~= "" and not tok:match("^%$") then
      sans[#sans + 1] = tok
    end
  end
  return headers, sans, result or headers.Result or "*"
end

-- Convierte una lista SAN a UCI validándola con el motor.
-- Devuelve lista UCI o nil, índice de la jugada inválida.
function M.sanToUci(engine, sans)
  local game = engine.Chess.new()
  local ucis = {}
  for i, san in ipairs(sans) do
    local legal = game:_legalMoves()
    local found = nil
    for _, m in ipairs(legal) do
      if game:_moveToSan(m, legal) == san then found = m break end
    end
    if not found then return nil, i end
    local from = engine.indexToSquare(found.from)
    local to = engine.indexToSquare(found.to)
    local mv = game:move(from, to, found.promotion)
    if not mv then return nil, i end
    ucis[#ucis + 1] = from .. to .. (found.promotion or "")
  end
  return ucis
end

-- UCI "e2e4" / "e7e8q" -> from, to, promotion (o nil si mal formado).
function M.parseUci(uci)
  if type(uci) ~= "string" then return nil end
  local from, to, promo = uci:match("^([a-h][1-8])([a-h][1-8])([qrbn]?)$")
  if not from then return nil end
  return from, to, promo ~= "" and promo or nil
end

return M
