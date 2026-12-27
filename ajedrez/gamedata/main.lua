-- Ajedrez de Puter para PortMaster (v1.2, Smok).
-- v1: reloj configurable con incremento, historial persistente,
-- exportación PGN a partidas/, lista de partidas con reproducción y
-- LAN entre dos consolas en la misma Wi-Fi (descubrimiento por
-- broadcast UDP + partida TCP, ver lan.lua).
-- Interfaz nueva en español para RG40XX H 640x480; motor e IA traducidos
-- a Lua desde Chess de Puter (HeyPuter/everything, MIT). Piezas Cburnett
-- CC BY-SA 3.0 rasterizadas a PNG. Ver LICENSE.md.
--
-- Controles (rótulos físicos H700, una sola fuente: índices raw del mando):
--   Cruceta/stick  mover cursor        A  elegir pieza / mover / confirmar
--   B  cancelar / atrás                X  deshacer (contra IA: tu turno)
--   Y  girar tablero                   Start  pausa
--   Select+Start  salir                L/R en menús: cambiar opción

local engine = require("engine")
local ai = require("ai")
local relojes = require("relojes")
local pgn = require("pgn")
local lan = require("lan")
local Chess = engine.Chess

local W, H = 640, 480
local BOARD_X, BOARD_Y, SQ = 16, 16, 56
local PANEL_X = 480

-- Índices raw probados en H700 (misma tabla que Duck Marines/Barajas).
local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9, SELECT = 10, START = 11 }

local fonts, pieces, sounds
local state = "menu" -- menu|game|promo|pause|over|lanwait|lanjoin|ipedit|saved|replay|drawoffer
local menuItems, menuSel = {}, 1
local opts = { side = "w", level = "medium", mode = "ai", tc = "10+0",
  joinIp = "192.168.1.100", boardTheme = "madera", pieceStyle = "clasico" }
local function ritmo() return (relojes.porId(opts.tc)) end
local function conReloj() return relojes.conReloj(ritmo()) end
local game, humanColor, flipped = nil, "w", false
local cursor = { f = 4, r = 6 } -- e2 en coordenadas de tablero (f 0..7, r 0..7 fila desde arriba)
local selected = nil           -- índice 0..63 o nil
local legalTargets = {}        -- to -> movimiento verbose
local promoFrom, promoTo, promoSel = nil, nil, 1
local aiTimer, message = nil, ""
local clocks = { w = 600, b = 600 }
local gameResult, gameReason, pgnExported = nil, nil, false
local lastPgnPath = nil
-- LAN
local lanRole, lanServer, lanConn, lanBuf = nil, nil, nil, ""
local lanUdp, lanAnnounceTimer, lanDiscovered = nil, 0, {}
local lanAnnounceWarned = false
local lanMyIp, lanStatus, lanRematchMine, lanRematchTheirs = nil, "", false, false
local ipOctets, ipSel = { 192, 168, 1, 100 }, 1
-- Partidas guardadas / reproducción
local savedList, savedSel = {}, 1
local replayUcis, replayPly, replayHeaders = {}, 0, {}
local capturedBy = { w = {}, b = {} }
local lastMoveSquares = nil
local hatPrev, axisPrev = "c", { 0, 0 }
local repeatTimer = 0
local selectHeld = false

local LEVEL_ORDER = { "easy", "medium", "hard" }
local LEVEL_ES = { easy = "Fácil", medium = "Medio", hard = "Difícil" }
local PIECE_ES = { p = "peón", n = "caballo", b = "alfil", r = "torre",
  q = "dama", k = "rey" }

-- Temas de tablero (colores propios del port) y estilos de piezas:
-- variantes de paleta/sombra sobre el set Cburnett CC BY-SA 3.0,
-- sin cambiar el diseño de las piezas. Ver LICENSE.md.
local BOARD_THEMES = {
  { id = "madera", label = "Madera", light = { 0.93, 0.85, 0.70 },
    dark = { 0.55, 0.40, 0.28 }, border = { 0.25, 0.18, 0.12 },
    coord = { 0, 0, 0 } },
  { id = "verde", label = "Verde clásico", light = { 0.93, 0.93, 0.82 },
    dark = { 0.46, 0.59, 0.34 }, border = { 0.20, 0.28, 0.15 },
    coord = { 0, 0, 0 } },
  { id = "azul", label = "Azul", light = { 0.87, 0.91, 0.96 },
    dark = { 0.35, 0.50, 0.72 }, border = { 0.15, 0.24, 0.40 },
    coord = { 0, 0, 0 } },
  { id = "gris", label = "Gris oscuro", light = { 0.78, 0.78, 0.80 },
    dark = { 0.38, 0.38, 0.42 }, border = { 0.12, 0.12, 0.14 },
    coord = { 0, 0, 0 } },
  { id = "contraste", label = "Alto contraste", light = { 1, 1, 1 },
    dark = { 0.10, 0.10, 0.10 }, border = { 0.95, 0.80, 0.20 },
    coord = { 0.45, 0.45, 0.45 } },
  { id = "arena", label = "Arena y coral", light = { 0.98, 0.90, 0.78 },
    dark = { 0.85, 0.50, 0.38 }, border = { 0.45, 0.25, 0.18 },
    coord = { 0, 0, 0 } },
}
local PIECE_STYLES = {
  { id = "clasico", label = "Clásico", w = { 1, 1, 1 }, b = { 1, 1, 1 },
    shadow = 0 },
  { id = "dorado", label = "Dorado", w = { 1, 0.86, 0.48 },
    b = { 0.72, 0.52, 0.30 }, shadow = 0.35 },
  { id = "hielo", label = "Hielo", w = { 0.78, 0.92, 1 },
    b = { 0.45, 0.62, 0.95 }, shadow = 0.35 },
  { id = "carmesi", label = "Carmesí", w = { 1, 0.82, 0.78 },
    b = { 0.95, 0.42, 0.40 }, shadow = 0.35 },
  { id = "sombra", label = "Sombra", w = { 1, 1, 1 }, b = { 1, 1, 1 },
    shadow = 0.55 },
}
local function boardTheme()
  for _, t in ipairs(BOARD_THEMES) do
    if t.id == opts.boardTheme then return t end
  end
  return BOARD_THEMES[1]
end
local function pieceStyle()
  for _, t in ipairs(PIECE_STYLES) do
    if t.id == opts.pieceStyle then return t end
  end
  return PIECE_STYLES[1]
end
local function cycleIn(list, id, dir)
  local i = 1
  for j, t in ipairs(list) do if t.id == id then i = j end end
  return list[(i - 1 + dir) % #list + 1].id
end

local function idx(f, r) return r * 8 + f end
local function squareName(i) return engine.indexToSquare(i) end

local function makeTone(freq, dur, vol)
  local rate = 22050
  local data = love.sound.newSoundData(math.floor(rate * dur), rate, 16, 1)
  for i = 0, data:getSampleCount() - 1 do
    local t = i / rate
    local env = 1 - i / data:getSampleCount()
    data:setSample(i, math.sin(2 * math.pi * freq * t) * vol * env)
  end
  return love.audio.newSource(data, "static")
end

local function play(name)
  if sounds and sounds[name] then
    sounds[name]:stop()
    sounds[name]:play()
  end
end

local function saveSettings()
  local lines = {
    "side=" .. opts.side, "level=" .. opts.level, "tc=" .. opts.tc,
    "join_ip=" .. opts.joinIp,
    "board_theme=" .. opts.boardTheme,
    "piece_style=" .. opts.pieceStyle,
  }
  pcall(function()
    love.filesystem.write("ajustes.txt", table.concat(lines, "\n") .. "\n")
  end)
end

local function loadSettings()
  local content = love.filesystem.read("ajustes.txt")
  if not content then return end
  local kv = {}
  for k, v in content:gmatch("([%w_]+)=([^\n\r]+)") do kv[k] = v end
  if kv.side == "w" or kv.side == "b" then opts.side = kv.side end
  if LEVEL_ES[kv.level] then opts.level = kv.level end
  if kv.tc then opts.tc = (relojes.porId(kv.tc)).id end
  if kv.join_ip and kv.join_ip:match("^%d+%.%d+%.%d+%.%d+$") then
    opts.joinIp = kv.join_ip
  end
  if kv.board_theme then
    for _, t in ipairs(BOARD_THEMES) do
      if t.id == kv.board_theme then opts.boardTheme = t.id end
    end
  end
  if kv.piece_style then
    for _, t in ipairs(PIECE_STYLES) do
      if t.id == kv.piece_style then opts.pieceStyle = t.id end
    end
  end
end

local function historyUcis(g)
  local ucis = {}
  for _, m in ipairs(g:history()) do
    ucis[#ucis + 1] = m.from .. m.to .. (m.promotion or "")
  end
  return ucis
end

local function saveGame()
  if not game or opts.mode == "lan" then return end
  local lines = {
    "v2", game:fen(), opts.mode, opts.level, humanColor, opts.tc,
    string.format("%.2f", clocks.w), string.format("%.2f", clocks.b),
    table.concat(historyUcis(game), " "),
  }
  love.filesystem.write("partida.txt", table.concat(lines, "\n"))
end

local function loadSave()
  if not love.filesystem.getInfo("partida.txt") then return nil end
  local content = love.filesystem.read("partida.txt")
  if not content then return nil end
  local lines = {}
  for line in (content .. "\n"):gmatch("([^\n]*)\n") do
    lines[#lines + 1] = line
  end
  if lines[1] == "v2" and #lines >= 8 then
    -- Reconstruir repitiendo los UCI desde el inicio: así vuelven
    -- historial SAN, capturadas y conteo de triple repetición.
    local g = Chess.new()
    local ok = true
    for uci in (lines[9] or ""):gmatch("%S+") do
      local from, to, promo = pgn.parseUci(uci)
      if not from or not g:move(from, to, promo) then ok = false break end
    end
    if not ok or g:fen() ~= lines[2] then
      local okFen, gFen = pcall(Chess.new, lines[2])
      if not okFen then return nil end
      g = gFen
    end
    return {
      game = g, mode = lines[3], level = lines[4], human = lines[5],
      tc = (relojes.porId(lines[6])).id,
      clockW = tonumber(lines[7]) or 600, clockB = tonumber(lines[8]) or 600,
    }
  end
  -- Formato POC v1: FEN, modo, nivel, color, reloj sí/no, relojes, SAN.
  if #lines < 7 then return nil end
  local ok, g = pcall(Chess.new, lines[1])
  if not ok then return nil end
  return {
    game = g, mode = lines[2], level = lines[3], human = lines[4],
    tc = lines[5] == "1" and "10+0" or "sin",
    clockW = tonumber(lines[6]) or 600, clockB = tonumber(lines[7]) or 600,
  }
end

local function playerNames()
  if opts.mode == "ai" then
    local maquina = "Máquina (" .. LEVEL_ES[opts.level]:lower() .. ")"
    if humanColor == "w" then return "Smok", maquina end
    return maquina, "Smok"
  elseif opts.mode == "lan" then
    if humanColor == "w" then return "Smok", "Rival LAN" end
    return "Rival LAN", "Smok"
  end
  return "Jugador 1", "Jugador 2"
end

-- Exporta la partida a partidas/ (carpeta del juego y espejo en el
-- guardado de LÖVE, de donde se lista para reproducir).
local function exportPgn()
  if not game or pgnExported or #game:history() == 0 then return nil end
  pgnExported = true
  local sans = {}
  for _, m in ipairs(game:history()) do sans[#sans + 1] = m.san end
  local white, black = playerNames()
  local text = pgn.build({
    Event = "Ajedrez de Puter",
    Site = opts.mode == "lan" and "PortMaster LAN" or "PortMaster",
    Date = os.date("%Y.%m.%d"),
    White = white, Black = black,
    Result = gameResult or "*",
    TimeControl = relojes.pgnTimeControl(ritmo()),
  }, sans)
  local stamp = os.date("%Y-%m-%d-%H%M%S")
  local name = "partida-" .. stamp .. ".pgn"
  pcall(function() love.filesystem.createDirectory("partidas") end)
  pcall(function() love.filesystem.write("partidas/" .. name, text) end)
  local shown = "partidas/" .. name
  local src = love.filesystem.getSource()
  if src then
    local dir = src .. "/../partidas"
    pcall(function() os.execute('mkdir -p "' .. dir .. '"') end)
    local f = io.open(dir .. "/" .. name, "w")
    if f then
      f:write(text); f:close()
      shown = "puterchess/partidas/" .. name
    end
  end
  lastPgnPath = shown
  return shown
end

local function refreshCaptured()
  capturedBy = { w = {}, b = {} }
  if not game then return end
  for _, m in ipairs(game:history()) do
    if m.captured then
      local list = capturedBy[m.color]
      list[#list + 1] = m.captured
    end
  end
  local order = { q = 1, r = 2, b = 3, n = 4, p = 5 }
  for _, color in ipairs({ "w", "b" }) do
    table.sort(capturedBy[color], function(a, b)
      return order[a:lower()] < order[b:lower()]
    end)
  end
end

local function statusMessage()
  if not game then return "" end
  local st = game:status()
  if st.over then
    if st.reason == "checkmate" then
      return "Jaque mate. Ganan " .. (st.result == "1-0" and "blancas" or "negras")
    elseif st.reason == "stalemate" then
      return "Rey ahogado: tablas"
    elseif st.reason == "insufficient material" then
      return "Tablas: material insuficiente"
    elseif st.reason == "fifty-move rule" then
      return "Tablas: regla de los cincuenta"
    elseif st.reason == "threefold repetition" then
      return "Tablas: triple repetición"
    end
    return "Fin de la partida"
  end
  local turn = game:turn() == "w" and "Blancas" or "Negras"
  if opts.mode == "ai" and game:turn() ~= humanColor then
    return "Pensando…"
  end
  if opts.mode == "lan" and game:turn() ~= humanColor then
    return "Turno del rival…"
  end
  return "Mueven " .. turn:lower() .. (st.check and " · ¡jaque!" or "")
end

local lanSend -- definida más abajo (LAN)

local function endGame(result, reason, msg)
  gameResult, gameReason = result, reason
  message = msg
  state = "over"
  if opts.mode ~= "lan" then love.filesystem.remove("partida.txt") end
  exportPgn()
  play("over")
end

-- source: "local" | "ai" | "remote" | "undo"
local function afterMove(source)
  selected, legalTargets = nil, {}
  local last = game:lastMove()
  lastMoveSquares = last and {
    engine.squareToIndex(last.from), engine.squareToIndex(last.to),
  } or nil
  refreshCaptured()
  message = statusMessage()
  local st = game:status()
  if st.over then
    endGame(st.result, st.reason, message)
  else
    state = "game"
    saveGame()
    if opts.mode == "ai" and game:turn() ~= humanColor then
      aiTimer = 0.45
    end
  end
  if opts.mode == "lan" and source == "local" and last and lanSend then
    lanSend(lan.encodeMove(
      last.from .. last.to .. (last.promotion or ""), clocks.w, clocks.b))
  end
end

-- Aplica un movimiento (con incremento de reloj) y actualiza estado.
local function applyMove(from, to, promo, source)
  local mover = game:turn()
  local mv = game:move(from, to, promo)
  if not mv then return nil end
  relojes.aplicarIncremento(clocks, ritmo(), mover)
  play(mv.captured and "capture" or "move")
  afterMove(source)
  return mv
end

local function startGame(fromSave)
  gameResult, gameReason, pgnExported, lastPgnPath = nil, nil, false, nil
  lanRematchMine, lanRematchTheirs = false, false
  if fromSave then
    game = fromSave.game
    opts.mode, opts.level = fromSave.mode, fromSave.level
    humanColor = fromSave.human
    opts.tc = fromSave.tc
    clocks = { w = fromSave.clockW, b = fromSave.clockB }
  else
    game = Chess.new()
    if opts.mode ~= "lan" then humanColor = opts.side end
    clocks = relojes.iniciales(ritmo())
  end
  flipped = (opts.mode == "ai" or opts.mode == "lan")
    and humanColor == "b"
  selected, legalTargets, aiTimer = nil, {}, nil
  cursor = flipped and { f = 4, r = 1 } or { f = 4, r = 6 }
  local last = game:lastMove()
  lastMoveSquares = last and {
    engine.squareToIndex(last.from), engine.squareToIndex(last.to),
  } or nil
  refreshCaptured()
  message = statusMessage()
  state = game:status().over and "over" or "game"
  if state == "game" and opts.mode == "ai" and game:turn() ~= humanColor then
    aiTimer = 0.45
  end
  if not fromSave then saveGame() end
end

local function buildMenu()
  menuItems = {}
  local save = loadSave()
  if save then
    menuItems[#menuItems + 1] = { label = "Continuar partida", action = "continue" }
  end
  menuItems[#menuItems + 1] = { label = "Contra la máquina", action = "ai" }
  menuItems[#menuItems + 1] = { label = "Dos jugadores (local)", action = "2p" }
  menuItems[#menuItems + 1] = { label = "LAN: crear partida", action = "lancreate" }
  menuItems[#menuItems + 1] = { label = "LAN: unirse", action = "lanjoin" }
  menuItems[#menuItems + 1] = { label = "Partidas guardadas", action = "saved" }
  menuItems[#menuItems + 1] = { label = "Tu color: "
    .. (opts.side == "w" and "Blancas" or "Negras"), action = "side" }
  menuItems[#menuItems + 1] = { label = "Nivel: " .. LEVEL_ES[opts.level],
    action = "level" }
  menuItems[#menuItems + 1] = { label = "Reloj: " .. ritmo().label,
    action = "clock" }
  menuItems[#menuItems + 1] = { label = "Tablero: " .. boardTheme().label,
    action = "boardtheme" }
  menuItems[#menuItems + 1] = { label = "Piezas: " .. pieceStyle().label,
    action = "piecestyle" }
  menuItems[#menuItems + 1] = { label = "Salir", action = "quit" }
  if menuSel > #menuItems then menuSel = #menuItems end
  if menuSel < 1 then menuSel = 1 end
end

local function cycleClock(dir)
  local _, i = relojes.porId(opts.tc)
  i = (i - 1 + dir) % #relojes.RITMOS + 1
  opts.tc = relojes.RITMOS[i].id
  saveSettings()
end

local function cycleLevel(dir)
  local i = 1
  for j, l in ipairs(LEVEL_ORDER) do if l == opts.level then i = j end end
  i = (i - 1 + dir) % 3 + 1
  opts.level = LEVEL_ORDER[i]
end

local lanCreate, lanJoinScreen, openSaved -- definidas más abajo

local function menuActivate()
  local item = menuItems[menuSel]
  if not item then return end
  play("click")
  if item.action == "continue" then
    startGame(loadSave())
  elseif item.action == "ai" then
    opts.mode = "ai"; startGame()
  elseif item.action == "2p" then
    opts.mode = "2p"; startGame()
  elseif item.action == "lancreate" then
    lanCreate()
  elseif item.action == "lanjoin" then
    lanJoinScreen()
  elseif item.action == "saved" then
    openSaved()
  elseif item.action == "side" then
    opts.side = opts.side == "w" and "b" or "w"
    saveSettings(); buildMenu()
  elseif item.action == "level" then
    cycleLevel(1); saveSettings(); buildMenu()
  elseif item.action == "clock" then
    cycleClock(1); buildMenu()
  elseif item.action == "boardtheme" then
    opts.boardTheme = cycleIn(BOARD_THEMES, opts.boardTheme, 1)
    saveSettings(); buildMenu()
  elseif item.action == "piecestyle" then
    opts.pieceStyle = cycleIn(PIECE_STYLES, opts.pieceStyle, 1)
    saveSettings(); buildMenu()
  elseif item.action == "quit" then
    love.event.quit()
  end
end

local function humanTurn()
  if state ~= "game" or not game then return false end
  if opts.mode == "2p" then return true end
  return game:turn() == humanColor and aiTimer == nil
end

local function selectSquare(i)
  local piece = game._board[i]
  if piece and engine.colorOf(piece) == game:turn() then
    selected = i
    legalTargets = {}
    for _, m in ipairs(game:moves(squareName(i))) do
      legalTargets[engine.squareToIndex(m.to)] = m
    end
    play("click")
    return true
  end
  return false
end

local function tryMoveTo(i)
  local target = legalTargets[i]
  if not target then return false end
  -- ¿Coronación? Hay 4 movimientos al mismo destino.
  local promos = 0
  for _, m in ipairs(game:moves(squareName(selected))) do
    if engine.squareToIndex(m.to) == i and m.promotion then promos = promos + 1 end
  end
  if promos > 0 then
    promoFrom, promoTo, promoSel = selected, i, 1
    state = "promo"
    play("click")
    return true
  end
  local mv = applyMove(squareName(selected), squareName(i), nil, "local")
  if mv then
    cursor = { f = i % 8, r = math.floor(i / 8) }
    return true
  end
  return false
end

local savedActivate, lanJoinActivate, lanClose, rematchPressed

local function pressA()
  if state == "menu" then
    menuActivate()
  elseif state == "promo" then
    local promos = { "q", "r", "b", "n" }
    applyMove(squareName(promoFrom), squareName(promoTo),
      promos[promoSel], "local")
  elseif state == "pause" then
    -- Volver al menú (en LAN abandona la partida).
    if opts.mode == "lan" then
      if lanSend then lanSend("RESIGN") end
      lanClose()
    end
    state = "menu"; buildMenu()
  elseif state == "over" then
    if opts.mode == "lan" and lanConn then
      rematchPressed()
    else
      state = "menu"; buildMenu()
    end
  elseif state == "saved" then
    savedActivate()
  elseif state == "lanjoin" then
    lanJoinActivate()
  elseif state == "ipedit" then
    opts.joinIp = table.concat(ipOctets, ".")
    saveSettings()
    lanJoinScreen(true)
  elseif state == "drawoffer" then
    if lanSend then lanSend("DRAWACCEPT") end
    endGame("1/2-1/2", "draw agreement", "Tablas acordadas")
  elseif humanTurn() then
    local i = idx(cursor.f, cursor.r)
    if selected ~= nil then
      if i == selected then
        selected, legalTargets = nil, {}
        play("click")
      elseif not tryMoveTo(i) then
        if not selectSquare(i) then play("error") end
      end
    else
      if not selectSquare(i) then play("error") end
    end
  end
end

local function pressB()
  if state == "promo" then
    state = "game"; play("click")
  elseif state == "pause" then
    state = "game"; play("click")
  elseif state == "game" and selected ~= nil then
    selected, legalTargets = nil, {}
    play("click")
  elseif state == "over" then
    if opts.mode == "lan" then lanClose() end
    state = "menu"; buildMenu()
  elseif state == "lanwait" or state == "lanjoin" then
    lanClose()
    state = "menu"; buildMenu()
  elseif state == "ipedit" then
    lanJoinScreen(true)
  elseif state == "saved" or state == "replay" then
    state = state == "replay" and "saved" or "menu"
    if state == "menu" then buildMenu() end
    play("click")
  elseif state == "drawoffer" then
    if lanSend then lanSend("DRAWDECLINE") end
    state = "game"; message = "Tablas rechazadas"; play("click")
  end
end

local function pressX() -- deshacer / rendirse en pausa LAN
  if state == "pause" and opts.mode == "lan" then
    if lanSend then lanSend("RESIGN") end
    endGame(humanColor == "w" and "0-1" or "1-0", "resignation",
      "Te has rendido. Ganan "
      .. (humanColor == "w" and "negras" or "blancas"))
    return
  end
  if state ~= "game" or not game or opts.mode == "lan" then return end
  if opts.mode == "ai" then
    if game:turn() ~= humanColor then return end
    game:undo(); game:undo()
  else
    game:undo()
  end
  play("click")
  gameResult, pgnExported = nil, false
  afterMove("undo")
  if state == "over" then state = "game" end
  message = statusMessage()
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
      menuSel = (menuSel - 1 + dr) % #menuItems + 1
      play("click")
    elseif df ~= 0 then
      local item = menuItems[menuSel]
      if item and item.action == "side" then
        opts.side = opts.side == "w" and "b" or "w"
        saveSettings(); buildMenu(); play("click")
      elseif item and item.action == "level" then
        cycleLevel(df); saveSettings(); buildMenu(); play("click")
      elseif item and item.action == "clock" then
        cycleClock(df); buildMenu(); play("click")
      elseif item and item.action == "boardtheme" then
        opts.boardTheme = cycleIn(BOARD_THEMES, opts.boardTheme, df)
        saveSettings(); buildMenu(); play("click")
      elseif item and item.action == "piecestyle" then
        opts.pieceStyle = cycleIn(PIECE_STYLES, opts.pieceStyle, df)
        saveSettings(); buildMenu(); play("click")
      end
    end
    return
  end
  if state == "promo" then
    if df ~= 0 then
      promoSel = (promoSel - 1 + df) % 4 + 1
      play("click")
    end
    return
  end
  if state == "lanjoin" then
    local total = #lanDiscovered + 2 -- + IP guardada + editar IP
    if dr ~= 0 then
      savedSel = (savedSel - 1 + dr) % total + 1
      play("click")
    end
    return
  end
  if state == "saved" then
    if dr ~= 0 and #savedList > 0 then
      savedSel = (savedSel - 1 + dr) % #savedList + 1
      play("click")
    end
    return
  end
  if state == "replay" then
    if df ~= 0 then replayStep(df) end
    return
  end
  if state == "ipedit" then
    if df ~= 0 then
      ipSel = (ipSel - 1 + df) % 4 + 1
      play("click")
    elseif dr ~= 0 then
      ipOctets[ipSel] = (ipOctets[ipSel] - dr) % 256
      play("click")
    end
    return
  end
  if state ~= "game" then return end
  local sf, sr = df, dr
  if flipped then sf, sr = -df, -dr end
  cursor.f = math.max(0, math.min(7, cursor.f + sf))
  cursor.r = math.max(0, math.min(7, cursor.r + sr))
end

-- Partidas guardadas y reproducción ----------------------------------------
function openSaved()
  savedList = {}
  local items = love.filesystem.getDirectoryItems("partidas") or {}
  for _, name in ipairs(items) do
    if name:match("%.pgn$") then savedList[#savedList + 1] = name end
  end
  table.sort(savedList, function(a, b) return a > b end)
  savedSel = 1
  state = "saved"
end

local function buildReplayGame(ply)
  local g = Chess.new()
  for i = 1, ply do
    local from, to, promo = pgn.parseUci(replayUcis[i])
    if from then g:move(from, to, promo) end
  end
  return g
end

function savedActivate()
  local name = savedList[savedSel]
  if not name then return end
  local text = love.filesystem.read("partidas/" .. name)
  if not text then play("error") return end
  local headers, sans = pgn.parse(text)
  local ucis = pgn.sanToUci(engine, sans)
  if not ucis then play("error") return end
  replayHeaders, replayUcis = headers, ucis
  replayPly = #ucis
  game = buildReplayGame(replayPly)
  flipped = false
  selected, legalTargets = nil, {}
  local last = game:lastMove()
  lastMoveSquares = last and {
    engine.squareToIndex(last.from), engine.squareToIndex(last.to),
  } or nil
  refreshCaptured()
  message = "Reproduciendo"
  state = "replay"
  play("click")
end

function replayStep(dir)
  local ply = math.max(0, math.min(#replayUcis, replayPly + dir))
  if ply == replayPly then return end
  replayPly = ply
  game = buildReplayGame(replayPly)
  local last = game:lastMove()
  lastMoveSquares = last and {
    engine.squareToIndex(last.from), engine.squareToIndex(last.to),
  } or nil
  refreshCaptured()
  play("click")
end

-- LAN ----------------------------------------------------------------------
function lanClose()
  if lanConn then pcall(function() lanConn:close() end) end
  if lanServer then pcall(function() lanServer:close() end) end
  if lanUdp then pcall(function() lanUdp:close() end) end
  lanConn, lanServer, lanUdp, lanRole, lanBuf = nil, nil, nil, nil, ""
  lanDiscovered = {}
end

function lanSend(line)
  if lanConn then
    pcall(function() lanConn:send(line .. "\n") end)
  end
end

function lanCreate()
  lanClose()
  local socket = lan.socket()
  if not socket then
    lanStatus = "Sin LuaSocket en este runtime"
    state = "lanwait"; return
  end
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
    udp:settimeout(0)
    lanUdp = udp
  end
  lanAnnounceTimer = 0
  print("[puterchess] LAN host ip=" .. tostring(lanMyIp)
    .. " tcp=" .. lan.TCP_PORT .. " tc=" .. opts.tc)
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
      local bound = udp:setsockname("*", lan.UDP_PORT)
      if bound then
        udp:settimeout(0)
        lanUdp = udp
      else
        udp:close()
      end
    end
  end
  lanMyIp = lan.localIp()
  savedSel = 1
  state = "lanjoin"
end

local function lanConnect(ip, port)
  local socket = lan.socket()
  if not socket then return end
  local conn, err = socket.connect(ip, port or lan.TCP_PORT)
  if not conn then
    lanStatus = "Sin respuesta en " .. ip
    play("error")
    return
  end
  conn:settimeout(0)
  if lanUdp then pcall(function() lanUdp:close() end) lanUdp = nil end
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
    for octet in opts.joinIp:gmatch("%d+") do
      ipOctets[#ipOctets + 1] = tonumber(octet)
    end
    while #ipOctets < 4 do ipOctets[#ipOctets + 1] = 0 end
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
    lanSend(string.format("START color=%s tc=%s", guestColor, opts.tc))
    startGame()
    message = "Rival conectado. " .. statusMessage()
  elseif msg.type == "start" and lanRole == "guest" then
    humanColor = msg.color
    opts.tc = (relojes.porId(msg.tc)).id
    opts.mode = "lan"
    startGame()
    message = "Partida LAN. " .. statusMessage()
  elseif msg.type == "move" then
    if state ~= "game" and state ~= "promo" and state ~= "pause" then return end
    local from, to, promo = pgn.parseUci(msg.uci)
    if not from or game:turn() == humanColor then
      message = "Movimiento rival inválido; conexión cortada"
      lanClose()
      state = "over"
      return
    end
    if msg.clockW then clocks.w, clocks.b = msg.clockW, msg.clockB end
    -- applyMove sumaría el incremento otra vez: los relojes recibidos
    -- ya lo llevan, así que se resta antes y se deja el valor exacto.
    local mover = game:turn()
    if conReloj() then clocks[mover] = clocks[mover] - ritmo().inc end
    local mv = applyMove(from, to, promo, "remote")
    if not mv then
      message = "Movimiento rival ilegal; conexión cortada"
      lanClose()
      state = "over"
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
      local msgText = msg.reason == "timeout"
        and "Tiempo agotado" or "Fin de la partida"
      endGame(msg.result, msg.reason, msgText)
    end
  end
end

local function lanPoll(dt)
  -- Anuncio del anfitrión.
  if lanRole == "host" and lanServer and not lanConn then
    lanAnnounceTimer = lanAnnounceTimer - dt
    if lanAnnounceTimer <= 0 and lanUdp and lanMyIp then
      lanAnnounceTimer = 1
      local packet = lan.encodeAnnounce(lanMyIp, lan.TCP_PORT,
        opts.tc, opts.side)
      local ok1, err1 = lanUdp:sendto(packet, "255.255.255.255",
        lan.UDP_PORT)
      local ok2, err2 = lanUdp:sendto(packet, lan.broadcastOf(lanMyIp),
        lan.UDP_PORT)
      if not ok1 and not ok2 and not lanAnnounceWarned then
        lanAnnounceWarned = true
        print("[puterchess] LAN anuncio fallo: " .. tostring(err1)
          .. " / " .. tostring(err2))
      end
    end
    local conn = lanServer:accept()
    if conn then
      conn:settimeout(0)
      lanConn, lanBuf = conn, ""
      lanStatus = "Rival conectado…"
      if lanUdp then pcall(function() lanUdp:close() end) lanUdp = nil end
    end
  end
  -- Descubrimiento al unirse.
  if state == "lanjoin" and lanUdp then
    for _ = 1, 16 do
      local data, ip = lanUdp:receivefrom()
      if not data then break end
      local ann = lan.decodeAnnounce(data)
      if ann and ann.ip ~= lanMyIp then
        local found = nil
        for _, d in ipairs(lanDiscovered) do
          if d.ip == ann.ip and d.port == ann.port then found = d end
        end
        if found then
          found.seen = love.timer.getTime()
          found.tc, found.hostColor = ann.tc, ann.hostColor
        else
          print("[puterchess] LAN descubierta " .. ann.ip)
          lanDiscovered[#lanDiscovered + 1] = {
            ip = ann.ip, port = ann.port, tc = ann.tc,
            hostColor = ann.hostColor, seen = love.timer.getTime(),
          }
          play("click")
        end
      end
    end
    local now = love.timer.getTime()
    for i = #lanDiscovered, 1, -1 do
      if now - lanDiscovered[i].seen > 4 then
        table.remove(lanDiscovered, i)
      end
    end
  end
  -- Líneas TCP de la partida.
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
        if state == "game" or state == "pause" or state == "promo" then
          endGame("*", "disconnection", "Rival desconectado")
        elseif state == "lanwait" then
          lanStatus = "Conexión cerrada"
        end
        lanConn = nil
        break
      elseif not data then
        break
      end
    end
  end
end

function love.load()
  love.graphics.setDefaultFilter("linear", "linear")
  fonts = {
    title = love.graphics.newFont(34),
    big = love.graphics.newFont(22),
    mid = love.graphics.newFont(17),
    small = love.graphics.newFont(14),
    tiny = love.graphics.newFont(12),
  }
  pieces = {}
  for _, c in ipairs({ "w", "b" }) do
    for _, t in ipairs({ "K", "Q", "R", "B", "N", "P" }) do
      pieces[c .. t] = love.graphics.newImage("pieces/" .. c .. t .. ".png")
    end
  end
  local ok, snd = pcall(function()
    return {
      click = makeTone(660, 0.05, 0.25),
      move = makeTone(440, 0.09, 0.3),
      capture = makeTone(220, 0.14, 0.35),
      error = makeTone(160, 0.12, 0.25),
      over = makeTone(523, 0.3, 0.3),
    }
  end)
  sounds = ok and snd or {}
  math.randomseed(os.time())
  loadSettings()
  buildMenu()
  -- Ganchos solo para el harness de pruebas LAN en Oracle/localhost.
  if arg then
    for _, a in ipairs(arg) do
      if a == "--puter-test-host" then
        opts.side, opts.tc = "w", "3+2"
        lanCreate()
      elseif a == "--puter-test-join" then
        lanJoinScreen()
        lanConnect("127.0.0.1", lan.TCP_PORT)
      end
    end
  end
end

function love.joystickpressed(joystick, button)
  if button == BTN.SELECT then selectHeld = true end
  if button == BTN.START and selectHeld then
    love.event.quit()
    return
  end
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

-- Teclado solo para pruebas en escritorio; el mando es la vía principal.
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
  -- Cruceta y stick con repetición.
  local joysticks = love.joystick.getJoysticks()
  local joy = joysticks[1]
  if joy then
    local hat = joy:getHatCount() > 0 and joy:getHat(1) or "c"
    local ax, ay = joy:getAxis(1) or 0, joy:getAxis(2) or 0
    local df, dr = 0, 0
    if hat:find("l") or ax < -0.5 then df = -1 end
    if hat:find("r") or ax > 0.5 then df = 1 end
    if hat:find("u") or ay < -0.5 then dr = -1 end
    if hat:find("d") or ay > 0.5 then dr = 1 end
    local key = df .. "," .. dr
    if df == 0 and dr == 0 then
      hatPrev, repeatTimer = "c", 0
    elseif key ~= hatPrev then
      hatPrev, repeatTimer = key, 0.35
      moveCursor(df, dr)
    else
      repeatTimer = repeatTimer - dt
      if repeatTimer <= 0 then
        repeatTimer = 0.14
        moveCursor(df, dr)
      end
    end
  end

  if state == "game" and game and conReloj()
    and not game:status().over then
    local turn = game:turn()
    clocks[turn] = clocks[turn] - dt
    if clocks[turn] <= 0 then
      clocks[turn] = 0
      local winner = turn == "w" and "b" or "w"
      local result, msg
      if game:hasMatingMaterial(winner) then
        result = winner == "w" and "1-0" or "0-1"
        msg = "Tiempo agotado. Ganan "
          .. (winner == "w" and "blancas" or "negras")
      else
        result, msg = "1/2-1/2",
          "Tiempo agotado: tablas (sin material de mate)"
      end
      if opts.mode == "lan" and lanSend then
        lanSend("END " .. result .. " timeout")
      end
      endGame(result, "timeout", msg)
    end
  end

  if aiTimer ~= nil and state == "game" then
    aiTimer = aiTimer - dt
    if aiTimer <= 0 then
      aiTimer = nil
      local mv = ai.findBestMove(game, opts.level)
      if mv then
        applyMove(mv.from, mv.to, mv.promotion, "ai")
      else
        afterMove("ai")
      end
    end
  end
end

local function drawPiece(img, color, x, y, scale)
  local style = pieceStyle()
  if style.shadow > 0 then
    love.graphics.setColor(0, 0, 0, style.shadow)
    love.graphics.draw(img, x + 2, y + 3, 0, scale, scale)
  end
  local tint = color == "w" and style.w or style.b
  love.graphics.setColor(tint[1], tint[2], tint[3])
  love.graphics.draw(img, x, y, 0, scale, scale)
end

local function drawBoard()
  local theme = boardTheme()
  local light, dark = theme.light, theme.dark
  for sr = 0, 7 do
    for sf = 0, 7 do
      local f = flipped and 7 - sf or sf
      local r = flipped and 7 - sr or sr
      local i = idx(f, r)
      local x, y = BOARD_X + sf * SQ, BOARD_Y + sr * SQ
      local col = (f + r) % 2 == 0 and light or dark
      love.graphics.setColor(col)
      love.graphics.rectangle("fill", x, y, SQ, SQ)
      if lastMoveSquares
        and (i == lastMoveSquares[1] or i == lastMoveSquares[2]) then
        love.graphics.setColor(0.95, 0.85, 0.30, 0.45)
        love.graphics.rectangle("fill", x, y, SQ, SQ)
      end
      if game and game:inCheck() then
        local kingIdx = game:turn() == "w" and game._kw or game._kb
        if i == kingIdx then
          love.graphics.setColor(0.90, 0.25, 0.20, 0.55)
          love.graphics.rectangle("fill", x, y, SQ, SQ)
        end
      end
      if selected == i then
        love.graphics.setColor(0.30, 0.70, 0.35, 0.55)
        love.graphics.rectangle("fill", x, y, SQ, SQ)
      end
      if legalTargets[i] then
        if game._board[i] then
          love.graphics.setColor(0.85, 0.30, 0.25, 0.9)
          love.graphics.setLineWidth(4)
          love.graphics.circle("line", x + SQ / 2, y + SQ / 2, SQ / 2 - 4)
          love.graphics.setLineWidth(1)
        else
          love.graphics.setColor(0.25, 0.45, 0.25, 0.75)
          love.graphics.circle("fill", x + SQ / 2, y + SQ / 2, 8)
        end
      end
      -- coordenadas en los bordes
      love.graphics.setFont(fonts.tiny)
      love.graphics.setColor(theme.coord[1], theme.coord[2], theme.coord[3], 0.65)
      if sf == 0 and SQ >= 40 then
        love.graphics.print(tostring(8 - r), x + 3, y + 2)
      end
      if sr == 7 and SQ >= 40 then
        love.graphics.print(("abcdefgh"):sub(f + 1, f + 1), x + SQ - 12, y + SQ - 16)
      end
      local piece = game and game._board[i]
      if piece then
        local img = pieces[(engine.colorOf(piece)) .. piece:upper()]
        local scale = (SQ - 6) / img:getWidth()
        drawPiece(img, engine.colorOf(piece), x + 3, y + 3, scale)
      end
      if cursor.f == f and cursor.r == r
        and (state == "game" or state == "promo") then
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

local function clockText(sec) return relojes.texto(sec) end

local function drawCaptured(color, x, y)
  local list = capturedBy[color]
  for i, piece in ipairs(list) do
    local pc = color == "w" and "b" or "w"
    local img = pieces[pc .. piece:upper()]
    local scale = 22 / img:getWidth()
    drawPiece(img, pc, x + (i - 1) * 17, y, scale)
  end
end

local function materialDiff()
  local values = { p = 1, n = 3, b = 3, r = 5, q = 9 }
  local diff = 0
  for _, p in ipairs(capturedBy.w) do diff = diff + values[p:lower()] end
  for _, p in ipairs(capturedBy.b) do diff = diff - values[p:lower()] end
  return diff
end

local function drawPanel()
  local x = PANEL_X
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.big)
  love.graphics.print("Ajedrez", x, 14)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 0.72, 0.68)
  love.graphics.print("de Puter", x, 42)

  local topColor = flipped and "w" or "b"
  local botColor = flipped and "b" or "w"
  love.graphics.setFont(fonts.mid)
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.print(topColor == "w" and "Blancas" or "Negras", x, 74)
  if conReloj() then
    love.graphics.print(clockText(clocks[topColor]), x + 96, 74)
  end
  drawCaptured(topColor, x, 98)
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.print(botColor == "w" and "Blancas" or "Negras", x, 128)
  if conReloj() then
    love.graphics.print(clockText(clocks[botColor]), x + 96, 128)
  end
  drawCaptured(botColor, x, 152)

  local diff = materialDiff()
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.80, 0.78, 0.74)
  if diff ~= 0 then
    love.graphics.print((diff > 0 and "Blancas +" or "Negras +")
      .. math.abs(diff), x, 182)
  end
  if opts.mode == "ai" then
    love.graphics.print("Nivel: " .. LEVEL_ES[opts.level], x, 202)
    love.graphics.print("Tú: " .. (humanColor == "w" and "blancas" or "negras"),
      x, 222)
  elseif opts.mode == "lan" then
    love.graphics.print("LAN · Tú: "
      .. (humanColor == "w" and "blancas" or "negras"), x, 202)
    love.graphics.print("Reloj: " .. ritmo().label, x, 222)
  elseif state == "replay" then
    love.graphics.print("Jugada " .. replayPly .. "/" .. #replayUcis, x, 202)
    love.graphics.print("Cruceta izq/der: paso", x, 222)
  else
    love.graphics.print("Dos jugadores", x, 202)
    love.graphics.print("Reloj: " .. ritmo().label, x, 222)
  end

  -- historial SAN, últimas jugadas
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.mid)
  love.graphics.print("Jugadas", x, 252)
  love.graphics.setFont(fonts.small)
  local hist = game and game:history() or {}
  local lines = {}
  for i = 1, #hist, 2 do
    local n = math.floor(i / 2) + 1
    local line = n .. ". " .. hist[i].san
    if hist[i + 1] then line = line .. "  " .. hist[i + 1].san end
    lines[#lines + 1] = line
  end
  local start = math.max(1, #lines - 6)
  local y = 278
  for i = start, #lines do
    love.graphics.setColor(i == #lines and { 1, 0.9, 0.5 }
      or { 0.82, 0.80, 0.76 })
    love.graphics.print(lines[i], x, y)
    y = y + 19
  end

  love.graphics.setColor(1, 0.9, 0.5)
  love.graphics.setFont(fonts.mid)
  love.graphics.printf(message, x, 418, 148, "left")
end

local function drawMenu()
  love.graphics.setColor(0.13, 0.16, 0.20)
  love.graphics.rectangle("fill", 0, 0, W, H)
  -- Vista previa del tema elegido a la derecha (tablero + piezas).
  local deco = Chess.new()
  local savedGame, savedFlipped = game, flipped
  local savedSel, savedLast = selected, lastMoveSquares
  game, flipped, selected, lastMoveSquares = deco, false, nil, nil
  local bx, by, sq = BOARD_X, BOARD_Y, SQ
  BOARD_X, BOARD_Y, SQ = 372, 64, 30
  drawBoard()
  BOARD_X, BOARD_Y, SQ = bx, by, sq
  game, flipped, selected, lastMoveSquares =
    savedGame, savedFlipped, savedSel, savedLast
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.80, 0.82, 0.86)
  love.graphics.printf(boardTheme().label .. " · " .. pieceStyle().label,
    372, 312, 240, "center")
  love.graphics.printf("Vista previa: cambia Tablero\ny Piezas con L/R",
    372, 336, 240, "center")

  -- Título compacto, sin descripción que robe hueco (v1.2).
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.title)
  love.graphics.print("Ajedrez de Puter", 36, 18)
  -- 12 filas de 28 px: de y=66 a y=402, pie fijo en 448 sin solapes.
  local y = 66
  for i, item in ipairs(menuItems) do
    if i == menuSel then
      love.graphics.setColor(0.20, 0.45, 0.75)
      love.graphics.rectangle("fill", 30, y - 2, 322, 27, 6, 6)
      love.graphics.setColor(1, 1, 1)
    else
      love.graphics.setColor(0.88, 0.86, 0.82)
    end
    love.graphics.setFont(fonts.big)
    love.graphics.print(item.label, 44, y)
    y = y + 28
  end
  love.graphics.setColor(0.20, 0.23, 0.28)
  love.graphics.rectangle("fill", 0, 436, W, 44)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.85, 0.87, 0.90)
  love.graphics.print("Cruceta elegir · A confirmar · L/R cambiar opción",
    36, 448)
end

local function drawOverlay(title, lines)
  love.graphics.setColor(0, 0, 0, 0.62)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.16, 0.19, 0.24)
  love.graphics.rectangle("fill", 150, 140, 340, 200, 10, 10)
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.big)
  love.graphics.printf(title, 150, 162, 340, "center")
  love.graphics.setFont(fonts.mid)
  local y = 206
  for _, line in ipairs(lines) do
    love.graphics.printf(line, 166, y, 308, "center")
    y = y + 26
  end
end

local function drawPromo()
  love.graphics.setColor(0, 0, 0, 0.62)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.16, 0.19, 0.24)
  love.graphics.rectangle("fill", 170, 150, 300, 170, 10, 10)
  love.graphics.setColor(0.96, 0.93, 0.88)
  love.graphics.setFont(fonts.big)
  love.graphics.printf("Coronar a…", 170, 166, 300, "center")
  local promos = { "q", "r", "b", "n" }
  local color = game:turn()
  for i, p in ipairs(promos) do
    local x = 196 + (i - 1) * 64
    if i == promoSel then
      love.graphics.setColor(0.20, 0.45, 0.75)
      love.graphics.rectangle("fill", x - 4, 204, 60, 72, 8, 8)
    end
    local img = pieces[color .. p:upper()]
    local scale = 52 / img:getWidth()
    drawPiece(img, color, x, 206, scale)
    love.graphics.setFont(fonts.tiny)
    love.graphics.printf(PIECE_ES[p], x - 4, 262, 60, "center")
  end
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.80, 0.82, 0.86)
  love.graphics.printf("Cruceta elegir · A coronar · B atrás",
    170, 292, 300, "center")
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
    else
      love.graphics.setColor(0.88, 0.86, 0.82)
    end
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
  local lines = {
    lanStatus,
    "",
    "Tu IP: " .. (lanMyIp or "sin Wi-Fi detectada"),
    "Color: " .. (opts.side == "w" and "blancas" or "negras")
      .. " · Reloj: " .. ritmo().label,
    "",
    "En la otra consola: LAN: unirse,",
    "misma Wi-Fi en las dos.",
    "",
    "B: cancelar",
  }
  drawListScreen("LAN: crear partida",
    "Anunciando la partida en tu red local…", lines, 0,
    "B cancelar · Select+Start salir")
end

local function drawLanJoin()
  local rows = {}
  for _, d in ipairs(lanDiscovered) do
    rows[#rows + 1] = d.ip .. " · reloj " .. d.tc
      .. " · juegas " .. (d.hostColor == "w" and "negras" or "blancas")
  end
  rows[#rows + 1] = "Conectar a IP guardada: " .. opts.joinIp
  rows[#rows + 1] = "Editar IP…"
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
  love.graphics.print("La IP se ve en la consola que crea la partida.",
    36, 112)
  for i = 1, 4 do
    local x = 90 + (i - 1) * 118
    if i == ipSel then
      love.graphics.setColor(0.20, 0.45, 0.75)
      love.graphics.rectangle("fill", x - 8, 190, 96, 64, 8, 8)
      love.graphics.setColor(1, 1, 1)
    else
      love.graphics.setColor(0.88, 0.86, 0.82)
    end
    love.graphics.setFont(fonts.title)
    love.graphics.printf(tostring(ipOctets[i]), x, 202, 80, "center")
    if i < 4 then
      love.graphics.setColor(0.88, 0.86, 0.82)
      love.graphics.print(".", x + 88, 202)
    end
  end
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.70, 0.72, 0.76)
  love.graphics.print(
    "Cruceta izq/der octeto, arriba/abajo valor · A guardar · B atrás", 36, 320)
end

local function drawSaved()
  local rows = {}
  if #savedList == 0 then
    rows[1] = "(sin partidas guardadas todavía)"
  else
    for i, name in ipairs(savedList) do
      if i <= 8 then rows[#rows + 1] = name end
    end
  end
  drawListScreen("Partidas guardadas",
    "PGN en puterchess/partidas/. A: reproducir jugada a jugada.",
    rows, #savedList > 0 and savedSel or 0,
    "Cruceta elegir · A reproducir · B atrás")
end

function love.draw()
  if state == "menu" then
    drawMenu()
    return
  elseif state == "lanwait" then
    drawLanWait()
    return
  elseif state == "lanjoin" then
    drawLanJoin()
    return
  elseif state == "ipedit" then
    drawIpEdit()
    return
  elseif state == "saved" then
    drawSaved()
    return
  end
  love.graphics.setColor(0.13, 0.16, 0.20)
  love.graphics.rectangle("fill", 0, 0, W, H)
  drawBoard()
  drawPanel()
  love.graphics.setFont(fonts.tiny)
  love.graphics.setColor(0.65, 0.68, 0.72)
  love.graphics.print(state == "replay"
    and "Cruceta izq/der jugada · Y girar · B atrás"
    or "A elegir/mover · B cancelar · X deshacer · Y girar · Start pausa",
    16, 466)
  if state == "promo" then
    drawPromo()
  elseif state == "pause" then
    if opts.mode == "lan" then
      drawOverlay("Pausa (LAN)", {
        "Start o B: seguir jugando",
        "Y: ofrecer tablas · X: rendirse",
        "A: abandonar y volver al menú",
      })
    else
      drawOverlay("Pausa", {
        "Start o B: seguir jugando",
        "A: volver al menú",
        "Select+Start: salir",
        "La partida se guarda sola.",
      })
    end
  elseif state == "drawoffer" then
    drawOverlay("¿Tablas?", {
      "El rival ofrece tablas.",
      "A: aceptar · B: rechazar",
    })
  elseif state == "over" then
    local lines = { message }
    if lastPgnPath then
      lines[#lines + 1] = "PGN: " .. lastPgnPath
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = (opts.mode == "lan" and lanConn)
      and "A: revancha · B: menú" or "A o B: volver al menú"
    drawOverlay("Fin de la partida", lines)
  end
end

-- Acceso para el harness de pruebas (no se usa en juego normal).
function love.getStateForTest()
  return {
    state = state, menuSel = menuSel,
    menu = menuItems[menuSel] and menuItems[menuSel].label,
    fen = game and game:fen() or nil,
    turn = game and game:turn() or nil,
    selected = selected, message = message,
    cursor = { f = cursor.f, r = cursor.r },
    history = game and #game:history() or 0,
    tc = opts.tc, clocks = { w = clocks.w, b = clocks.b },
    mode = opts.mode, human = humanColor, result = gameResult,
    lanRole = lanRole, discovered = #lanDiscovered,
    saved = #savedList, replayPly = replayPly,
    boardTheme = opts.boardTheme, pieceStyle = opts.pieceStyle,
    menuCount = #menuItems,
    replayTotal = #replayUcis, pgn = lastPgnPath,
  }
end
