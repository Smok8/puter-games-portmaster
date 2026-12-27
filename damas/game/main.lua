-- Damas de HeyPuter para PortMaster (v1, Smok).
-- Damas inglesas 8x8: captura obligatoria con saltos múltiples,
-- coronación termina el turno, dama mueve/captura una casilla.
-- Interfaz nueva en español 640x480; motor e IA traducidos a Lua desde
-- Checkers de HeyPuter (HeyPuter/everything, MIT). Fichas dibujadas por
-- código, sin assets. Ver LICENSE.md.
-- Controles (rótulos físicos H700, índices raw, una sola fuente):
--   Cruceta/stick cursor   A elegir ficha / destino / confirmar
--   B cancelar/atrás       X deshacer      Y girar tablero
--   Start pausa            Select+Start salir   L/R en menús cambiar
local engine = require("engine")
local ai = require("ai")
local relojes = require("relojes")
local pdn = require("pdn")
local lan = require("lan")
local Checkers = engine.Checkers

local W, H = 640, 480
local BOARD_X, BOARD_Y, SQ = 16, 16, 56
local PANEL_X = 480
local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9, SELECT = 10, START = 11 }
local fonts, sounds
local state = "menu" -- menu|game|pause|over|lanwait|lanjoin|ipedit|saved|replay|drawoffer
local menuItems, menuSel = {}, 1
local opts = { side = "b", level = "medium", mode = "ai", tc = "sin", variant = "inglesa",
  joinIp = "192.168.1.100", boardTheme = "madera", pieceStyle = "clasico" }
local function ritmo() return (relojes.porId(opts.tc)) end
local function conReloj() return relojes.conReloj(ritmo()) end
local game, humanColor, flipped = nil, "b", false
local cursor = { f = 1, r = 2 } -- casilla oscura inicial
local chain = nil        -- camino parcial elegido {sq,...} o nil
local chainTargets = {}  -- siguiente casilla -> true
local aiTimer, message = nil, ""
local clocks = { w = 0, b = 0 }
local gameResult, gameReason, pdnExported, lastPdnPath = nil, nil, false, nil
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanMyIp, lanStatus, lanRematchMine, lanRematchTheirs = nil, "", false, false
local ipOctets, ipSel = { 192, 168, 1, 100 }, 1
local savedList, savedSel = {}, 1
local replayPaths, replayPly = {}, 0
local hatPrev, repeatTimer, selectHeld = "c", 0, false
local LEVEL_ORDER = { "easy", "medium", "hard" }
local LEVEL_ES = { easy = "Fácil", medium = "Medio", hard = "Difícil" }

local BOARD_THEMES = {
  { id = "madera", label = "Madera", light = {0.93,0.85,0.70}, dark = {0.55,0.40,0.28}, border = {0.25,0.18,0.12} },
  { id = "verde", label = "Verde clásico", light = {0.93,0.93,0.82}, dark = {0.46,0.59,0.34}, border = {0.20,0.28,0.15} },
  { id = "azul", label = "Azul", light = {0.87,0.91,0.96}, dark = {0.35,0.50,0.72}, border = {0.15,0.24,0.40} },
  { id = "gris", label = "Gris oscuro", light = {0.78,0.78,0.80}, dark = {0.38,0.38,0.42}, border = {0.12,0.12,0.14} },
  { id = "contraste", label = "Alto contraste", light = {1,1,1}, dark = {0.10,0.10,0.10}, border = {0.95,0.80,0.20} },
  { id = "arena", label = "Arena y coral", light = {0.98,0.90,0.78}, dark = {0.85,0.50,0.38}, border = {0.45,0.25,0.18} },
}
local PIECE_STYLES = {
  { id = "clasico", label = "Clásico", w = {0.95,0.92,0.85}, b = {0.16,0.14,0.14} },
  { id = "rojo", label = "Rojo y negro", w = {0.85,0.22,0.20}, b = {0.16,0.14,0.14} },
  { id = "azul", label = "Azul y crema", w = {0.95,0.92,0.85}, b = {0.20,0.38,0.75} },
  { id = "dorado", label = "Dorado", w = {0.95,0.80,0.35}, b = {0.45,0.30,0.15} },
  { id = "hielo", label = "Hielo", w = {0.80,0.92,1}, b = {0.30,0.45,0.70} },
}
local function boardTheme()
  for _, t in ipairs(BOARD_THEMES) do if t.id == opts.boardTheme then return t end end
  return BOARD_THEMES[1]
end
local function pieceStyle()
  for _, t in ipairs(PIECE_STYLES) do if t.id == opts.pieceStyle then return t end end
  return PIECE_STYLES[1]
end
local function cycleIn(list, id, dir)
  local i = 1
  for j, t in ipairs(list) do if t.id == id then i = j end end
  return list[(i - 1 + dir) % #list + 1].id
end

local function makeTone(freq, dur, vol)
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * dur), rate, 16, 1)
  for i = 0, data:getSampleCount() - 1 do
    local env = 1 - i / data:getSampleCount()
    data:setSample(i, math.sin(2 * math.pi * freq * i / rate) * vol * env)
  end
  return love.audio.newSource(data, "static")
end
local function play(name)
  if sounds and sounds[name] then sounds[name]:stop(); sounds[name]:play() end
end

local function saveSettings()
  pcall(function() love.filesystem.write("ajustes.txt", table.concat({
    "side=" .. opts.side, "level=" .. opts.level, "tc=" .. opts.tc, "variant=" .. opts.variant,
    "join_ip=" .. opts.joinIp, "board_theme=" .. opts.boardTheme,
    "piece_style=" .. opts.pieceStyle }, "\n") .. "\n") end)
end
local function loadSettings()
  local content = love.filesystem.read("ajustes.txt")
  if not content then return end
  local kv = {}
  for k, v in content:gmatch("([%w_]+)=([^%n%r]+)") do kv[k] = v end
  if kv.side == "w" or kv.side == "b" then opts.side = kv.side end
  if LEVEL_ES[kv.level] then opts.level = kv.level end
  if kv.variant == "espanola" or kv.variant == "inglesa" then opts.variant = kv.variant end
  if kv.tc then opts.tc = (relojes.porId(kv.tc)).id end
  if kv.join_ip and kv.join_ip:match("^%d+%.%d+%.%d+%.%d+$") then opts.joinIp = kv.join_ip end
  for _, t in ipairs(BOARD_THEMES) do if t.id == kv.board_theme then opts.boardTheme = t.id end end
  for _, t in ipairs(PIECE_STYLES) do if t.id == kv.piece_style then opts.pieceStyle = t.id end end
end

local function historyPaths(g)
  local out = {}
  for _, m in ipairs(g:history()) do out[#out+1] = m.pdn end
  return out
end
local function saveFile() return "partida-" .. opts.variant .. ".txt" end
local function saveGame()
  if not game or opts.mode == "lan" then return end
  love.filesystem.write(saveFile(), table.concat({
    "v1", game:fen(), opts.mode, opts.level, humanColor, opts.tc,
    string.format("%.2f", clocks.w), string.format("%.2f", clocks.b),
    table.concat(historyPaths(game), " ") }, "\n"))
end
local function loadSave()
  local content = love.filesystem.read(saveFile())
  if not content then return nil end
  local lines = {}
  for line in (content .. "\n"):gmatch("([^\n]*)\n") do lines[#lines+1] = line end
  if lines[1] ~= "v1" or #lines < 8 then return nil end
  local g = Checkers.new(nil, opts.variant)
  local ok = true
  for p in (lines[9] or ""):gmatch("%S+") do
    local path = lan.parsePath(p)
    if not path or not g:move(path) then ok = false break end
  end
  if not ok or g:fen() ~= lines[2] then
    local okFen, gFen = pcall(Checkers.new, lines[2], opts.variant)
    if not okFen then return nil end
    g = gFen
  end
  if g:status().over then return nil end
  return { game = g, mode = lines[3], level = lines[4], human = lines[5],
    tc = (relojes.porId(lines[6])).id,
    clockW = tonumber(lines[7]) or 0, clockB = tonumber(lines[8]) or 0 }
end

local function playerNames()
  if opts.mode == "ai" then
    local maquina = "Máquina (" .. LEVEL_ES[opts.level]:lower() .. ")"
    if humanColor == "b" then return "Smok", maquina end
    return maquina, "Smok"
  elseif opts.mode == "lan" then
    if humanColor == "b" then return "Smok", "Rival LAN" end
    return "Rival LAN", "Smok"
  end
  return "Jugador 1", "Jugador 2"
end
local function exportPdn()
  if not game or pdnExported or #game:history() == 0 then return nil end
  pdnExported = true
  local black, white = playerNames()
  local text = pdn.build({
    Event = "Damas de HeyPuter",
    Site = opts.mode == "lan" and "PortMaster LAN" or "PortMaster",
    Date = os.date("%Y.%m.%d"), Black = black, White = white,
    Result = gameResult or "*",
    TimeControl = relojes.pgnTimeControl(ritmo()),
    Variant = opts.variant == "espanola" and "Espanolas" or "Inglesas",
    GameType = opts.variant == "espanola" and "spanish" or "21",
  }, historyPaths(game))
  local name = "partida-" .. os.date("%Y-%m-%d-%H%M%S") .. ".pdn"
  pcall(function() love.filesystem.createDirectory("partidas") end)
  pcall(function() love.filesystem.write("partidas/" .. name, text) end)
  local shown = "partidas/" .. name
  local src = love.filesystem.getSource()
  if src then
    local dir = src .. "/../partidas"
    pcall(function() os.execute('mkdir -p "' .. dir .. '"') end)
    local f = io.open(dir .. "/" .. name, "w")
    if f then f:write(text); f:close(); shown = "putercheckers/partidas/" .. name end
  end
  lastPdnPath = shown
  return shown
end

local function statusMessage()
  if not game then return "" end
  local st = game:status()
  if st.over then
    if st.reason == "no moves" then
      return "Sin jugada. Ganan " .. (st.result == "1-0" and "blancas" or "negras")
    elseif st.reason == "threefold repetition" then
      return "Tablas: triple repetición"
    elseif st.reason == "40-move rule" then
      return "Tablas: regla de las 40"
    end
    return "Fin de la partida"
  end
  if opts.mode == "ai" and game:turn() ~= humanColor then return "Pensando…" end
  if opts.mode == "lan" and game:turn() ~= humanColor then return "Turno del rival…" end
  local turn = game:turn() == "w" and "blancas" or "negras"
  return "Mueven " .. turn .. (st.mustCapture and " · ¡captura!" or "")
end

local lanSend
local function endGame(result, reason, msg)
  gameResult, gameReason, message, state = result, reason, msg, "over"
  chain, chainTargets = nil, {}
  if opts.mode ~= "lan" then love.filesystem.remove(saveFile()) end
  exportPdn()
  play("over")
end
local function afterMove(source)
  chain, chainTargets = nil, {}
  message = statusMessage()
  local st = game:status()
  if st.over then
    endGame(st.result, st.reason, message)
  else
    state = "game"
    saveGame()
    if opts.mode == "ai" and game:turn() ~= humanColor then aiTimer = 0.45 end
  end
  local last = game:lastMove()
  if opts.mode == "lan" and source == "local" and last and lanSend then
    lanSend(lan.encodeMove(last.pdn, clocks.w, clocks.b))
  end
end
local function applyPath(path, source)
  local mover = game:turn()
  local mv = game:move(path)
  if not mv then return nil end
  relojes.aplicarIncremento(clocks, ritmo(), mover)
  play(#mv.captured > 0 and "capture" or "move")
  afterMove(source)
  return mv
end
local function startGame(fromSave)
  gameResult, gameReason, pdnExported, lastPdnPath = nil, nil, false, nil
  lanRematchMine, lanRematchTheirs = false, false
  if fromSave then
    game = fromSave.game
    opts.mode, opts.level, humanColor, opts.tc =
      fromSave.mode, fromSave.level, fromSave.human, fromSave.tc
    clocks = { w = fromSave.clockW, b = fromSave.clockB }
  else
    game = Checkers.new(nil, opts.variant)
    if opts.mode ~= "lan" then humanColor = opts.side end
    clocks = relojes.iniciales(ritmo())
  end
  flipped = humanColor == "b" and (opts.mode == "ai" or opts.mode == "lan")
  chain, chainTargets, aiTimer = nil, {}, nil
  cursor = humanColor == "w" and { f = 2, r = 5 } or { f = 5, r = 2 }
  message = statusMessage()
  state = game:status().over and "over" or "game"
  if state == "game" and opts.mode == "ai" and game:turn() ~= humanColor then
    aiTimer = 0.45
  end
  if not fromSave then saveGame() end
end

local function buildMenu()
  menuItems = {}
  if loadSave() then
    menuItems[#menuItems+1] = { label = "Continuar partida", action = "continue" }
  end
  menuItems[#menuItems+1] = { label = "Variante: "
    .. (opts.variant == "espanola" and "Españolas" or "Inglesas"), action = "variant" }
  menuItems[#menuItems+1] = { label = "Contra la máquina", action = "ai" }
  menuItems[#menuItems+1] = { label = "Dos jugadores (local)", action = "2p" }
  menuItems[#menuItems+1] = { label = "LAN: crear partida", action = "lancreate" }
  menuItems[#menuItems+1] = { label = "LAN: unirse", action = "lanjoin" }
  menuItems[#menuItems+1] = { label = "Partidas guardadas", action = "saved" }
  local firstColor = opts.variant == "espanola" and "w" or "b"
  menuItems[#menuItems+1] = { label = "Tu color: "
    .. (opts.side == "b" and "Negras" or "Blancas")
    .. (opts.side == firstColor and " (sales)" or ""), action = "side" }
  menuItems[#menuItems+1] = { label = "Nivel: " .. LEVEL_ES[opts.level], action = "level" }
  menuItems[#menuItems+1] = { label = "Reloj: " .. ritmo().label, action = "clock" }
  menuItems[#menuItems+1] = { label = "Tablero: " .. boardTheme().label, action = "boardtheme" }
  menuItems[#menuItems+1] = { label = "Fichas: " .. pieceStyle().label, action = "piecestyle" }
  menuItems[#menuItems+1] = { label = "Salir", action = "quit" }
  menuSel = math.max(1, math.min(menuSel, #menuItems))
end
local function cycleClock(dir)
  local _, i = relojes.porId(opts.tc)
  opts.tc = relojes.RITMOS[(i - 1 + dir) % #relojes.RITMOS + 1].id
  saveSettings()
end
local function cycleLevel(dir)
  local i = 1
  for j, l in ipairs(LEVEL_ORDER) do if l == opts.level then i = j end end
  opts.level = LEVEL_ORDER[(i - 1 + dir) % 3 + 1]
end
local lanCreate, lanJoinScreen, openSaved
local function menuActivate()
  local item = menuItems[menuSel]
  if not item then return end
  play("click")
  local a = item.action
  if a == "continue" then startGame(loadSave())
  elseif a == "ai" then opts.mode = "ai"; startGame()
  elseif a == "2p" then opts.mode = "2p"; startGame()
  elseif a == "lancreate" then lanCreate()
  elseif a == "lanjoin" then lanJoinScreen()
  elseif a == "saved" then openSaved()
  elseif a == "variant" then
    opts.variant = opts.variant == "espanola" and "inglesa" or "espanola"
    opts.side = opts.variant == "espanola" and "w" or "b"
    saveSettings(); buildMenu()
  elseif a == "side" then opts.side = opts.side == "b" and "w" or "b"; saveSettings(); buildMenu()
  elseif a == "level" then cycleLevel(1); saveSettings(); buildMenu()
  elseif a == "clock" then cycleClock(1); buildMenu()
  elseif a == "boardtheme" then opts.boardTheme = cycleIn(BOARD_THEMES, opts.boardTheme, 1); saveSettings(); buildMenu()
  elseif a == "piecestyle" then opts.pieceStyle = cycleIn(PIECE_STYLES, opts.pieceStyle, 1); saveSettings(); buildMenu()
  elseif a == "quit" then love.event.quit() end
end

local function humanTurn()
  if state ~= "game" or not game then return false end
  if opts.mode == "2p" then return true end
  return game:turn() == humanColor and aiTimer == nil
end
-- Destinos siguientes válidos dado el camino parcial elegido.
local function refreshTargets()
  chainTargets = {}
  if not chain then return end
  for _, m in ipairs(game:moves(chain[1])) do
    local prefix = true
    for i = 1, #chain do if m.path[i] ~= chain[i] then prefix = false break end end
    if prefix and m.path[#chain + 1] then chainTargets[m.path[#chain + 1]] = true end
  end
end
local function pressSquare(sq)
  if sq == 0 then play("error"); return end
  if not chain then
    local piece = game:get(sq)
    if piece and engine.colorOf(piece) == game:turn()
        and #game:moves(sq) > 0 then
      chain = { sq }; refreshTargets(); play("click")
    else play("error") end
    return
  end
  if sq == chain[#chain] and #chain == 1 then
    chain, chainTargets = nil, {}; play("click"); return
  end
  if chainTargets[sq] then
    chain[#chain+1] = sq
    -- ¿Camino completo? Debe ser jugada legal entera y sin continuación.
    local complete, continues = false, false
    for _, m in ipairs(game:moves(chain[1])) do
      local prefix = true
      for i = 1, #chain do if m.path[i] ~= chain[i] then prefix = false break end end
      if prefix then
        if #m.path == #chain then complete = true
        elseif #m.path > #chain then continues = true end
      end
    end
    if complete and not continues then
      local path = chain
      local row, col = engine.squareToRowCol(sq)
      cursor = { f = col, r = row }
      applyPath(path, "local")
    else
      refreshTargets(); play("capture")
      message = "Sigue saltando…"
    end
    return
  end
  -- Cambiar de ficha si aún no saltó.
  if #chain == 1 then
    local piece = game:get(sq)
    if piece and engine.colorOf(piece) == game:turn() and #game:moves(sq) > 0 then
      chain = { sq }; refreshTargets(); play("click"); return
    end
  end
  play("error")
end

local savedActivate, lanJoinActivate, lanClose, rematchPressed
local function pressA()
  if state == "menu" then menuActivate()
  elseif state == "pause" then
    if opts.mode == "lan" then
      if lanSend then lanSend("RESIGN") end
      lanClose()
    end
    state = "menu"; buildMenu()
  elseif state == "over" then
    if opts.mode == "lan" and lanConn then rematchPressed()
    else state = "menu"; buildMenu() end
  elseif state == "saved" then savedActivate()
  elseif state == "lanjoin" then lanJoinActivate()
  elseif state == "ipedit" then
    opts.joinIp = table.concat(ipOctets, ".")
    saveSettings(); lanJoinScreen(true)
  elseif state == "drawoffer" then
    if lanSend then lanSend("DRAWACCEPT") end
    endGame("1/2-1/2", "draw agreement", "Tablas acordadas")
  elseif humanTurn() then
    pressSquare(engine.rowColToSquare(cursor.r, cursor.f))
  end
end
local function pressB()
  if state == "pause" then state = "game"; play("click")
  elseif state == "game" and chain then
    if #chain > 1 then table.remove(chain); refreshTargets()
    else chain, chainTargets = nil, {} end
    play("click")
  elseif state == "over" then
    if opts.mode == "lan" then lanClose() end
    state = "menu"; buildMenu()
  elseif state == "lanwait" or state == "lanjoin" then
    lanClose(); state = "menu"; buildMenu()
  elseif state == "ipedit" then lanJoinScreen(true)
  elseif state == "saved" or state == "replay" then
    state = state == "replay" and "saved" or "menu"
    if state == "menu" then buildMenu() end
    play("click")
  elseif state == "drawoffer" then
    if lanSend then lanSend("DRAWDECLINE") end
    state = "game"; message = "Tablas rechazadas"; play("click")
  end
end
local function pressX()
  if state == "pause" and opts.mode == "lan" then
    if lanSend then lanSend("RESIGN") end
    endGame(humanColor == "w" and "0-1" or "1-0", "resignation",
      "Te has rendido. Ganan " .. (humanColor == "w" and "negras" or "blancas"))
    return
  end
  if state ~= "game" or not game or opts.mode == "lan" then return end
  if opts.mode == "ai" then
    if game:turn() ~= humanColor then return end
    game:undo(); game:undo()
  else game:undo() end
  play("click")
  gameResult, pdnExported = nil, false
  chain, chainTargets = nil, {}
  message = statusMessage()
  state = "game"
  saveGame()
end
local function pressY()
  if state == "pause" and opts.mode == "lan" then
    if lanSend then lanSend("DRAW") end
    state = "game"; message = "Tablas ofrecidas…"; play("click")
  elseif state == "game" or state == "over" or state == "replay" then
    flipped = not flipped; play("click")
  end
end
local replayStep
local function moveCursor(df, dr)
  if state == "menu" then
    if dr ~= 0 then
      menuSel = (menuSel - 1 + dr) % #menuItems + 1; play("click")
    elseif df ~= 0 then
      local item = menuItems[menuSel]
      if not item then return end
      local a = item.action
      if a == "variant" then
        opts.variant = opts.variant == "espanola" and "inglesa" or "espanola"
        opts.side = opts.variant == "espanola" and "w" or "b"
      elseif a == "side" then opts.side = opts.side == "b" and "w" or "b"
      elseif a == "level" then cycleLevel(df)
      elseif a == "clock" then cycleClock(df)
      elseif a == "boardtheme" then opts.boardTheme = cycleIn(BOARD_THEMES, opts.boardTheme, df)
      elseif a == "piecestyle" then opts.pieceStyle = cycleIn(PIECE_STYLES, opts.pieceStyle, df)
      else return end
      saveSettings(); buildMenu(); play("click")
    end
    return
  end
  if state == "lanjoin" then
    if dr ~= 0 then
      savedSel = (savedSel - 1 + dr) % (#lanDiscovered + 2) + 1; play("click")
    end
    return
  end
  if state == "saved" then
    if dr ~= 0 and #savedList > 0 then
      savedSel = (savedSel - 1 + dr) % #savedList + 1; play("click")
    end
    return
  end
  if state == "replay" then if df ~= 0 then replayStep(df) end return end
  if state == "ipedit" then
    if df ~= 0 then ipSel = (ipSel - 1 + df) % 4 + 1; play("click")
    elseif dr ~= 0 then ipOctets[ipSel] = (ipOctets[ipSel] - dr) % 256; play("click") end
    return
  end
  if state ~= "game" then return end
  local sf, sr = df, dr
  if flipped then sf, sr = -df, -dr end
  cursor.f = math.max(0, math.min(7, cursor.f + sf))
  cursor.r = math.max(0, math.min(7, cursor.r + sr))
end

function openSaved()
  savedList = {}
  for _, name in ipairs(love.filesystem.getDirectoryItems("partidas") or {}) do
    if name:match("%.pdn$") then savedList[#savedList+1] = name end
  end
  table.sort(savedList, function(a, b) return a > b end)
  savedSel = 1
  state = "saved"
end
local function buildReplayGame(ply)
  local g = Checkers.new(nil, opts.variant)
  for i = 1, ply do
    local path = lan.parsePath(replayPaths[i])
    if path then g:move(path) end
  end
  return g
end
function savedActivate()
  local name = savedList[savedSel]
  if not name then return end
  local text = love.filesystem.read("partidas/" .. name)
  if not text then play("error"); return end
  if text:find('Variant "Espanolas"', 1, true) then opts.variant = "espanola"
  elseif text:find('Variant "Inglesas"', 1, true) then opts.variant = "inglesa" end
  local body = text:match("\n\n(.*)$") or ""
  replayPaths = {}
  for tok in body:gmatch("%S+") do
    if lan.parsePath(tok) then replayPaths[#replayPaths+1] = tok end
  end
  replayPly = #replayPaths
  game = buildReplayGame(replayPly)
  flipped, chain, chainTargets = false, nil, {}
  message = "Reproduciendo"
  state = "replay"
  play("click")
end
function replayStep(dir)
  local ply = math.max(0, math.min(#replayPaths, replayPly + dir))
  if ply == replayPly then return end
  replayPly = ply
  game = buildReplayGame(replayPly)
  play("click")
end

-- LAN ---------------------------------------------------------------------
function lanClose()
  if lanConn then pcall(function() lanConn:close() end) end
  if lanServer then pcall(function() lanServer:close() end) end
  if lanUdp then pcall(function() lanUdp:close() end) end
  lanConn, lanServer, lanUdp, lanRole, lanBuf = nil, nil, nil, nil, ""
  lanDiscovered = {}
end
function lanSend(line)
  if lanConn then pcall(function() lanConn:send(line .. "\n") end) end
end
function lanCreate()
  lanClose()
  local socket = lan.socket()
  if not socket then lanStatus = "Sin LuaSocket en este runtime"; state = "lanwait"; return end
  lanMyIp = lan.localIp()
  local server, err = socket.bind("*", lan.TCP_PORT)
  if not server then
    lanStatus = "No se pudo abrir el puerto: " .. tostring(err)
    state = "lanwait"; return
  end
  server:settimeout(0)
  lanServer, lanRole = server, "host"
  local udp = socket.udp()
  if udp then
    pcall(function() udp:setoption("broadcast", true) end)
    udp:settimeout(0); lanUdp = udp
  end
  lanAnnounceTimer = 0
  print("[putercheckers] LAN host ip=" .. tostring(lanMyIp) .. " tc=" .. opts.tc)
  lanStatus = "Esperando rival…"
  state = "lanwait"
end
function lanJoinScreen(keepDiscovery)
  if not keepDiscovery then lanClose() end
  local socket = lan.socket()
  if socket and not lanUdp then
    local udp = socket.udp()
    if udp then
      pcall(function() udp:setoption("reuseaddr", true) end)
      if udp:setsockname("*", lan.UDP_PORT) then
        udp:settimeout(0); lanUdp = udp
      else udp:close() end
    end
  end
  lanMyIp = lan.localIp()
  savedSel = 1
  state = "lanjoin"
end
local function lanConnect(ip, port)
  local socket = lan.socket()
  if not socket then return end
  local conn = socket.connect(ip, port or lan.TCP_PORT)
  if not conn then lanStatus = "Sin respuesta en " .. ip; play("error"); return end
  conn:settimeout(0)
  if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
  lanConn, lanRole, lanBuf = conn, "guest", ""
  opts.joinIp = ip
  saveSettings()
  lanSend("HELLO 1")
  lanStatus = "Conectado, esperando inicio…"
  state = "lanwait"
end
function lanJoinActivate()
  local n = #lanDiscovered
  if savedSel <= n then
    local d = lanDiscovered[savedSel]
    lanConnect(d.ip, d.port)
  elseif savedSel == n + 1 then
    lanConnect(opts.joinIp, lan.TCP_PORT)
  else
    ipOctets = {}
    for octet in opts.joinIp:gmatch("%d+") do ipOctets[#ipOctets+1] = tonumber(octet) end
    while #ipOctets < 4 do ipOctets[#ipOctets+1] = 0 end
    ipSel = 1
    state = "ipedit"
  end
end
function rematchPressed()
  lanRematchMine = true
  lanSend("REMATCH")
  message = "Revancha pedida…"
  if lanRematchTheirs then
    humanColor = humanColor == "w" and "b" or "w"
    startGame()
  end
end
local function lanHandle(msg)
  if msg.type == "hello" and lanRole == "host" then
    local guestColor = opts.side == "w" and "b" or "w"
    humanColor = opts.side
    opts.mode = "lan"
    lanSend(string.format("START color=%s tc=%s variant=%s", guestColor, opts.tc, opts.variant))
    startGame()
    message = "Rival conectado. " .. statusMessage()
  elseif msg.type == "start" and lanRole == "guest" then
    humanColor = msg.color
    opts.variant = msg.variant or "inglesa"
    opts.tc = (relojes.porId(msg.tc)).id
    opts.mode = "lan"
    startGame()
    message = "Partida LAN. " .. statusMessage()
  elseif msg.type == "move" then
    if state ~= "game" and state ~= "pause" then return end
    if game:turn() == humanColor then
      message = "Movimiento rival inválido; conexión cortada"
      lanClose(); state = "over"; return
    end
    if msg.clockW then clocks.w, clocks.b = msg.clockW, msg.clockB end
    local mover = game:turn()
    if conReloj() then clocks[mover] = clocks[mover] - ritmo().inc end
    if not applyPath(msg.path, "remote") then
      message = "Movimiento rival ilegal; conexión cortada"
      lanClose(); state = "over"
    end
  elseif msg.type == "resign" then
    endGame(humanColor == "w" and "1-0" or "0-1", "resignation",
      "El rival se ha rendido. Ganas tú")
  elseif msg.type == "draw" then
    if state == "game" then state = "drawoffer" end
  elseif msg.type == "drawaccept" then
    endGame("1/2-1/2", "draw agreement", "Tablas acordadas")
  elseif msg.type == "drawdecline" then
    message = "El rival rechaza las tablas"
  elseif msg.type == "rematch" then
    lanRematchTheirs = true
    if state == "over" then
      message = "El rival quiere revancha (A: aceptar)"
      if lanRematchMine then
        humanColor = humanColor == "w" and "b" or "w"
        startGame()
      end
    end
  elseif msg.type == "end" then
    if state == "game" or state == "pause" then
      endGame(msg.result, msg.reason,
        msg.reason == "timeout" and "Tiempo agotado" or "Fin de la partida")
    end
  end
end
local function lanPoll(dt)
  if lanRole == "host" and lanServer and not lanConn then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = lan.encodeAnnounce(lanMyIp, lan.TCP_PORT, opts.tc, opts.side, opts.variant)
      lanUdp:sendto(packet, "255.255.255.255", lan.UDP_PORT)
      lanUdp:sendto(packet, lan.broadcastOf(lanMyIp), lan.UDP_PORT)
    end
    local conn = lanServer:accept()
    if conn then
      conn:settimeout(0)
      lanConn, lanBuf = conn, ""
      lanStatus = "Rival conectado…"
      if lanUdp then pcall(function() lanUdp:close() end); lanUdp = nil end
    end
  end
  if state == "lanjoin" and lanUdp then
    for _ = 1, 16 do
      local data = lanUdp:receivefrom()
      if not data then break end
      local ann = lan.decodeAnnounce(data)
      if ann and ann.ip ~= lanMyIp then
        local found = nil
        for _, d in ipairs(lanDiscovered) do
          if d.ip == ann.ip and d.port == ann.port then found = d end
        end
        if found then
          found.seen = love.timer.getTime()
          found.tc, found.hostColor, found.variant = ann.tc, ann.hostColor, ann.variant
        else
          lanDiscovered[#lanDiscovered+1] = { ip = ann.ip, port = ann.port,
            tc = ann.tc, hostColor = ann.hostColor, variant = ann.variant, seen = love.timer.getTime() }
          play("click")
        end
      end
    end
    local now = love.timer.getTime()
    for i = #lanDiscovered, 1, -1 do
      if now - lanDiscovered[i].seen > 4 then table.remove(lanDiscovered, i) end
    end
  end
  if lanConn then
    for _ = 1, 32 do
      local data, err, partial = lanConn:receive(1024)
      local chunk = data or partial
      if chunk and #chunk > 0 then
        lanBuf = lanBuf .. chunk
        while true do
          local nl = lanBuf:find("\n", 1, true)
          if not nl then break end
          local line = lanBuf:sub(1, nl - 1)
          lanBuf = lanBuf:sub(nl + 1)
          local msg = lan.decodeLine(line)
          if msg then lanHandle(msg) end
          if not lanConn then break end
        end
      end
      if err == "closed" then
        if state == "game" or state == "pause" then
          endGame("*", "disconnection", "Rival desconectado")
        elseif state == "lanwait" then lanStatus = "Conexión cerrada" end
        lanConn = nil
        break
      elseif not data then break end
    end
  end
end

function love.load()
  fonts = {
    title = love.graphics.newFont(34), big = love.graphics.newFont(22),
    mid = love.graphics.newFont(17), small = love.graphics.newFont(14),
    tiny = love.graphics.newFont(12),
  }
  local ok, snd = pcall(function() return {
    click = makeTone(660, 0.05, 0.25), move = makeTone(440, 0.09, 0.3),
    capture = makeTone(220, 0.14, 0.35), error = makeTone(160, 0.12, 0.25),
    over = makeTone(523, 0.3, 0.3) } end)
  sounds = ok and snd or {}
  math.randomseed(os.time())
  loadSettings()
  buildMenu()
  if arg then
    for _, a in ipairs(arg) do
      if a == "--puter-test-host" then
        opts.variant = os.getenv("PUTER_TEST_VARIANT") or opts.variant
        opts.side, opts.tc = opts.variant == "espanola" and "w" or "b", "3+2"; lanCreate()
      elseif a == "--puter-test-join" then
        lanJoinScreen(); lanConnect("127.0.0.1", lan.TCP_PORT)
      end
    end
  end
end
function love.joystickpressed(joystick, button)
  if button == BTN.SELECT then selectHeld = true end
  if button == BTN.START and selectHeld then love.event.quit(); return end
  if button == BTN.A then pressA()
  elseif button == BTN.B then pressB()
  elseif button == BTN.X then pressX()
  elseif button == BTN.Y then pressY()
  elseif button == BTN.START then
    if state == "game" then state = "pause"; play("click")
    elseif state == "pause" then state = "game"; play("click") end
  elseif button == BTN.L1 then moveCursor(-1, 0)
  elseif button == BTN.R1 then moveCursor(1, 0) end
end
function love.joystickreleased(joystick, button)
  if button == BTN.SELECT then selectHeld = false end
end
function love.keypressed(key)
  if key == "return" or key == "space" then pressA()
  elseif key == "escape" then pressB()
  elseif key == "up" then moveCursor(0, -1)
  elseif key == "down" then moveCursor(0, 1)
  elseif key == "left" then moveCursor(-1, 0)
  elseif key == "right" then moveCursor(1, 0)
  elseif key == "u" then pressX()
  elseif key == "f" then flipped = not flipped
  elseif key == "p" then
    if state == "game" then state = "pause"
    elseif state == "pause" then state = "game" end
  end
end
function love.update(dt)
  lanPoll(dt)
  local joy = love.joystick.getJoysticks()[1]
  if joy then
    local hat = joy:getHatCount() > 0 and joy:getHat(1) or "c"
    local ax, ay = joy:getAxis(1) or 0, joy:getAxis(2) or 0
    local df, dr = 0, 0
    if hat:find("l") or ax < -0.5 then df = -1 end
    if hat:find("r") or ax > 0.5 then df = 1 end
    if hat:find("u") or ay < -0.5 then dr = -1 end
    if hat:find("d") or ay > 0.5 then dr = 1 end
    local key = df .. "," .. dr
    if df == 0 and dr == 0 then hatPrev, repeatTimer = "c", 0
    elseif key ~= hatPrev then
      hatPrev, repeatTimer = key, 0.35; moveCursor(df, dr)
    else
      repeatTimer = repeatTimer - dt
      if repeatTimer <= 0 then repeatTimer = 0.14; moveCursor(df, dr) end
    end
  end
  if state == "game" and game and conReloj() and not game:status().over then
    local turn = game:turn()
    clocks[turn] = clocks[turn] - dt
    if clocks[turn] <= 0 then
      clocks[turn] = 0
      local winner = turn == "w" and "b" or "w"
      local result = winner == "w" and "1-0" or "0-1"
      if opts.mode == "lan" and lanSend then
        lanSend("END " .. result .. " timeout")
      end
      endGame(result, "timeout", "Tiempo agotado. Ganan "
        .. (winner == "w" and "blancas" or "negras"))
    end
  end
  if aiTimer ~= nil and state == "game" then
    aiTimer = aiTimer - dt
    if aiTimer <= 0 then
      aiTimer = nil
      local mv = ai.findBestMove(game, opts.level)
      if mv then applyPath(mv.path, "ai") else afterMove("ai") end
    end
  end
end

local function drawPiece(piece, cx, cy, r)
  local style = pieceStyle()
  local col = engine.colorOf(piece) == "w" and style.w or style.b
  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.circle("fill", cx + 2, cy + 3, r)
  love.graphics.setColor(col)
  love.graphics.circle("fill", cx, cy, r)
  love.graphics.setColor(0, 0, 0, 0.45)
  love.graphics.setLineWidth(2)
  love.graphics.circle("line", cx, cy, r - 1)
  love.graphics.circle("line", cx, cy, r * 0.62)
  love.graphics.setLineWidth(1)
  if engine.isKing(piece) then
    love.graphics.setColor(0.95, 0.80, 0.20)
    love.graphics.setFont(fonts.big)
    love.graphics.printf("D", cx - r, cy - 13, r * 2, "center")
  end
end
local function drawBoard()
  local theme = boardTheme()
  local board = game and game:boardCopy() or {}
  if game and chain and #chain > 1 then board = game:preview(chain) end
  local last = game and game:lastMove()
  local lastSet = {}
  if last then for _, sq in ipairs(last.path) do lastSet[sq] = true end end
  for sr = 0, 7 do
    for sf = 0, 7 do
      local f = flipped and 7 - sf or sf
      local r = flipped and 7 - sr or sr
      local sq = engine.rowColToSquare(r, f)
      local x, y = BOARD_X + sf * SQ, BOARD_Y + sr * SQ
      love.graphics.setColor((f + r) % 2 == 0 and theme.light or theme.dark)
      love.graphics.rectangle("fill", x, y, SQ, SQ)
      if sq ~= 0 and lastSet[sq] then
        love.graphics.setColor(0.95, 0.85, 0.30, 0.45)
        love.graphics.rectangle("fill", x, y, SQ, SQ)
      end
      if chain and sq == chain[#chain] then
        love.graphics.setColor(0.30, 0.70, 0.35, 0.55)
        love.graphics.rectangle("fill", x, y, SQ, SQ)
      end
      if sq ~= 0 and chainTargets[sq] then
        love.graphics.setColor(0.25, 0.55, 0.25, 0.85)
        love.graphics.circle("fill", x + SQ/2, y + SQ/2, 8)
      end
      if sq ~= 0 and SQ >= 40 then
        love.graphics.setFont(fonts.tiny)
        love.graphics.setColor(0, 0, 0, 0.55)
        love.graphics.print(tostring(sq), x + 3, y + 2)
      end
      local piece = sq ~= 0 and board[sq]
      if piece then drawPiece(piece, x + SQ/2, y + SQ/2, SQ * 0.38) end
      if cursor.f == f and cursor.r == r and state == "game" then
        love.graphics.setColor(0.15, 0.55, 0.95)
        love.graphics.setLineWidth(4)
        love.graphics.rectangle("line", x + 2, y + 2, SQ - 4, SQ - 4)
        love.graphics.setLineWidth(1)
      end
    end
  end
  love.graphics.setColor(theme.border)
  love.graphics.setLineWidth(3)
  love.graphics.rectangle("line", BOARD_X - 2, BOARD_Y - 2, SQ * 8 + 4, SQ * 8 + 4)
  love.graphics.setLineWidth(1)
end
local function capturedCount(color)
  -- Fichas del rival capturadas por color.
  local rival = color == "w" and "b" or "w"
  local n = 12
  if game then
    for sq = 1, 32 do
      local p = game:get(sq)
      if p and engine.colorOf(p) == rival then n = n - 1 end
    end
  end
  return n
end
local function drawPanel()
  local x = PANEL_X
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.big)
  love.graphics.print("Damas", x, 14)
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.75, 0.72, 0.68)
  love.graphics.print("de HeyPuter · " .. (opts.variant == "espanola" and "españolas" or "inglesas"), x, 42)
  local topColor = flipped and "w" or "b"
  local botColor = flipped and "b" or "w"
  local y = 74
  for _, color in ipairs({ topColor, botColor }) do
    love.graphics.setFont(fonts.mid)
    love.graphics.setColor(0.96, 0.93, 0.88)
    love.graphics.print(color == "w" and "Blancas" or "Negras", x, y)
    if conReloj() then love.graphics.print(relojes.texto(clocks[color]), x + 96, y) end
    local n = capturedCount(color)
    for i = 1, n do
      drawPiece(color == "w" and "b" or "w", x + 10 + (i - 1) * 13, y + 36, 6)
    end
    y = y + 54
  end
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.80, 0.78, 0.74)
  if opts.mode == "ai" then
    love.graphics.print("Nivel: " .. LEVEL_ES[opts.level], x, 196)
    love.graphics.print("Tú: " .. (humanColor == "w" and "blancas" or "negras"), x, 216)
  elseif opts.mode == "lan" then
    love.graphics.print("LAN · Tú: " .. (humanColor == "w" and "blancas" or "negras"), x, 196)
    love.graphics.print("Reloj: " .. ritmo().label, x, 216)
  elseif state == "replay" then
    love.graphics.print("Jugada " .. replayPly .. "/" .. #replayPaths, x, 196)
    love.graphics.print("Cruceta izq/der: paso", x, 216)
  else
    love.graphics.print("Dos jugadores", x, 196)
    love.graphics.print("Reloj: " .. ritmo().label, x, 216)
  end
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.mid)
  love.graphics.print("Jugadas", x, 246)
  love.graphics.setFont(fonts.small)
  local hist = game and game:history() or {}
  local lines = {}
  for i = 1, #hist, 2 do
    local line = (math.floor(i / 2) + 1) .. ". " .. hist[i].pdn
    if hist[i + 1] then line = line .. "  " .. hist[i + 1].pdn end
    lines[#lines+1] = line
  end
  local yy = 272
  for i = math.max(1, #lines - 6), #lines do
    love.graphics.setColor(i == #lines and {1, 0.9, 0.5} or {0.82, 0.80, 0.76})
    love.graphics.print(lines[i], x, yy)
    yy = yy + 19
  end
  love.graphics.setColor(1, 0.9, 0.5)
  love.graphics.setFont(fonts.mid)
  love.graphics.printf(message, x, 412, 148, "left")
end
local function drawMenu()
  love.graphics.setColor(0.13, 0.16, 0.20)
  love.graphics.rectangle("fill", 0, 0, W, H)
  local savedGame, savedFlipped = game, flipped
  local savedChain, savedTargets = chain, chainTargets
  game, flipped, chain, chainTargets = Checkers.new(nil, opts.variant), opts.variant == "inglesa", nil, {}
  local bx, by, sq = BOARD_X, BOARD_Y, SQ
  BOARD_X, BOARD_Y, SQ = 372, 64, 30
  drawBoard()
  BOARD_X, BOARD_Y, SQ = bx, by, sq
  game, flipped, chain, chainTargets = savedGame, savedFlipped, savedChain, savedTargets
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.80, 0.82, 0.86)
  love.graphics.printf(boardTheme().label .. " · " .. pieceStyle().label, 372, 312, 240, "center")
  love.graphics.printf("Vista previa: cambia Tablero\ny Fichas con L/R", 372, 336, 240, "center")
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.title)
  love.graphics.print("Damas de HeyPuter", 36, 18)
  local y = 62
  for i, item in ipairs(menuItems) do
    if i == menuSel then
      love.graphics.setColor(0.20, 0.45, 0.75)
      love.graphics.rectangle("fill", 30, y - 2, 322, 25, 6, 6)
      love.graphics.setColor(1, 1, 1)
    else love.graphics.setColor(0.88, 0.86, 0.82) end
    love.graphics.setFont(fonts.big)
    love.graphics.print(item.label, 44, y)
    y = y + 26
  end
  love.graphics.setColor(0.20, 0.23, 0.28)
  love.graphics.rectangle("fill", 0, 436, W, 44)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.85, 0.87, 0.90)
  love.graphics.print("Cruceta elegir · A confirmar · L/R cambiar opción", 36, 448)
end
local function drawOverlay(title, lines)
  love.graphics.setColor(0, 0, 0, 0.62)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.16, 0.19, 0.24)
  love.graphics.rectangle("fill", 140, 140, 360, 200, 10, 10)
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.big)
  love.graphics.printf(title, 140, 162, 360, "center")
  love.graphics.setFont(fonts.mid)
  local y = 206
  for _, line in ipairs(lines) do
    love.graphics.printf(line, 156, y, 328, "center")
    y = y + 26
  end
end
local function drawListScreen(title, subtitle, rows, sel, footer)
  love.graphics.setColor(0.13, 0.16, 0.20)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.title)
  love.graphics.print(title, 36, 30)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.80, 0.88)
  love.graphics.printf(subtitle, 36, 78, 568, "left")
  local y = 140
  for i, row in ipairs(rows) do
    if i == sel then
      love.graphics.setColor(0.20, 0.45, 0.75)
      love.graphics.rectangle("fill", 30, y - 3, 580, 32, 6, 6)
      love.graphics.setColor(1, 1, 1)
    else love.graphics.setColor(0.88, 0.86, 0.82) end
    love.graphics.setFont(fonts.big)
    love.graphics.print(row, 44, y)
    y = y + 38
    if y > 420 then break end
  end
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.70, 0.72, 0.76)
  love.graphics.print(footer, 36, 448)
end
local function drawLanWait()
  drawListScreen("LAN: crear partida", "Anunciando la partida en tu red local…", {
    lanStatus, "",
    "Tu IP: " .. (lanMyIp or "sin Wi-Fi detectada"),
    "Color: " .. (opts.side == "w" and "blancas" or "negras")
      .. " · " .. (opts.variant == "espanola" and "Españolas" or "Inglesas")
      .. " · Reloj: " .. ritmo().label,
    "", "En la otra consola: LAN: unirse,", "misma Wi-Fi en las dos.",
    "", "B: cancelar",
  }, 0, "B cancelar · Select+Start salir")
end
local function drawLanJoin()
  local rows = {}
  for _, d in ipairs(lanDiscovered) do
    rows[#rows+1] = d.ip .. " · " .. (d.variant == "espanola" and "españolas" or "inglesas")
      .. " · reloj " .. d.tc .. " · juegas "
      .. (d.hostColor == "w" and "negras" or "blancas")
  end
  rows[#rows+1] = "Conectar a IP guardada: " .. opts.joinIp
  rows[#rows+1] = "Editar IP…"
  drawListScreen("LAN: unirse",
    "Buscando en tu Wi-Fi (tu IP: " .. (lanMyIp or "?") .. ").",
    rows, savedSel, "Cruceta elegir · A conectar · B atrás")
end
local function drawIpEdit()
  love.graphics.setColor(0.13, 0.16, 0.20)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.title)
  love.graphics.print("IP del anfitrión", 36, 60)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.80, 0.88)
  love.graphics.print("La IP se ve en la consola que crea la partida.", 36, 112)
  for i = 1, 4 do
    local x = 90 + (i - 1) * 118
    if i == ipSel then
      love.graphics.setColor(0.20, 0.45, 0.75)
      love.graphics.rectangle("fill", x - 8, 190, 96, 64, 8, 8)
      love.graphics.setColor(1, 1, 1)
    else love.graphics.setColor(0.88, 0.86, 0.82) end
    love.graphics.setFont(fonts.title)
    love.graphics.printf(tostring(ipOctets[i]), x, 202, 80, "center")
    if i < 4 then
      love.graphics.setColor(0.88, 0.86, 0.82)
      love.graphics.print(".", x + 88, 202)
    end
  end
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.70, 0.72, 0.76)
  love.graphics.print("Cruceta izq/der octeto, arriba/abajo valor · A guardar · B atrás", 36, 320)
end
local function drawSaved()
  local rows = {}
  if #savedList == 0 then rows[1] = "(sin partidas guardadas todavía)"
  else for i, name in ipairs(savedList) do if i <= 8 then rows[#rows+1] = name end end end
  drawListScreen("Partidas guardadas",
    "PDN en putercheckers/partidas/. A: reproducir jugada a jugada.",
    rows, #savedList > 0 and savedSel or 0,
    "Cruceta elegir · A reproducir · B atrás")
end
function love.draw()
  if state == "menu" then drawMenu(); return
  elseif state == "lanwait" then drawLanWait(); return
  elseif state == "lanjoin" then drawLanJoin(); return
  elseif state == "ipedit" then drawIpEdit(); return
  elseif state == "saved" then drawSaved(); return end
  love.graphics.setColor(0.13, 0.16, 0.20)
  love.graphics.rectangle("fill", 0, 0, W, H)
  drawBoard()
  drawPanel()
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.65, 0.68, 0.72)
  love.graphics.print(state == "replay"
    and "Cruceta izq/der jugada · Y girar · B atrás"
    or "A elegir/mover · B cancelar · X deshacer · Y girar · Start pausa", 16, 466)
  if state == "pause" then
    if opts.mode == "lan" then
      drawOverlay("Pausa (LAN)", { "Start o B: seguir jugando",
        "Y: ofrecer tablas · X: rendirse", "A: abandonar y volver al menú" })
    else
      drawOverlay("Pausa", { "Start o B: seguir jugando",
        "A: volver al menú", "Select+Start: salir", "La partida se guarda sola." })
    end
  elseif state == "drawoffer" then
    drawOverlay("¿Tablas?", { "El rival ofrece tablas.", "A: aceptar · B: rechazar" })
  elseif state == "over" then
    local lines = { message }
    if lastPdnPath then lines[#lines+1] = "PDN: " .. lastPdnPath end
    lines[#lines+1] = ""
    lines[#lines+1] = (opts.mode == "lan" and lanConn)
      and "A: revancha · B: menú" or "A o B: volver al menú"
    drawOverlay("Fin de la partida", lines)
  end
end
function love.getStateForTest()
  return {
    state = state, menuSel = menuSel,
    menu = menuItems[menuSel] and menuItems[menuSel].label,
    fen = game and game:fen() or nil,
    turn = game and game:turn() or nil,
    chain = chain and table.concat(chain, "-") or nil,
    message = message, cursor = { f = cursor.f, r = cursor.r },
    history = game and #game:history() or 0,
    last = game and game:lastMove() and game:lastMove().pdn or nil,
    tc = opts.tc, clocks = { w = clocks.w, b = clocks.b },
    mode = opts.mode, human = humanColor, result = gameResult, flipped = flipped,
    lanRole = lanRole, discovered = #lanDiscovered,
    saved = #savedList, replayPly = replayPly, replayTotal = #replayPaths,
    boardTheme = opts.boardTheme, pieceStyle = opts.pieceStyle, variant = opts.variant,
    menuCount = #menuItems, pdn = lastPdnPath,
  }
end
