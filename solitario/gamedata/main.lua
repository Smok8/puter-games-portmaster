-- Solitario de Puter para PortMaster (Smok).
-- Interfaz nativa LÖVE en español; lógica en logic.lua traducida del
-- original de HeyPuter/everything (MIT). Cartas dibujadas por código
-- con índice de esquina legible; ver LICENSE.md.
local logic = require("logic")

local BTN = { A = 4, B = 5, Y = 6, X = 7, L1 = 8, R1 = 9,
  SELECT = 10, START = 11 }
local W, H = 640, 480

local TAPETES = {
  { name = "Verde", bg = { 0.10, 0.42, 0.24 },
    dark = { 0.07, 0.32, 0.18 } },
  { name = "Azul", bg = { 0.12, 0.28, 0.52 },
    dark = { 0.08, 0.20, 0.40 } },
  { name = "Rojo", bg = { 0.52, 0.16, 0.18 },
    dark = { 0.40, 0.11, 0.13 } },
  { name = "Gris", bg = { 0.30, 0.32, 0.36 },
    dark = { 0.22, 0.24, 0.27 } },
  { name = "Morado", bg = { 0.34, 0.20, 0.50 },
    dark = { 0.26, 0.15, 0.39 } },
}
local DORSOS = {
  { name = "Azul", c = { 0.15, 0.32, 0.78 } },
  { name = "Rojo", c = { 0.78, 0.18, 0.20 } },
  { name = "Verde", c = { 0.14, 0.55, 0.30 } },
  { name = "Morado", c = { 0.48, 0.24, 0.72 } },
  { name = "Negro", c = { 0.16, 0.16, 0.20 } },
}

local fonts, sounds
local state = "menu" -- menu|game|pause|stats|win
local settings = { tapete = 1, dorso = 1 }
local stats = {} -- [modeKey] = {played, won, best}
local vegasBank = 0
local game, modeKey, seconds = nil, nil, 0
local cursor = { zone = "tab", index = 1, card = 1 }
local held = nil -- {from={...}, cards={...}}
local message, messageTimer = "", 0
local hint = nil -- {fromZone, fromIndex, toZone, toIndex, timer}
local menuItems, menuSel = {}, 1
local pauseSel = 1
local cascade = {}
local selectHeld = false
local hatPrev, repeatTimer = "c", 0
local countedWin = false

local function play(name)
  local s = sounds and sounds[name]
  if s then pcall(function() s:stop(); s:play() end) end
end

local function say(text)
  message, messageTimer = text, 3.5
end

-- Persistencia ------------------------------------------------------------
local function saveSettings()
  love.filesystem.write("ajustes.txt", string.format(
    "tapete=%d\ndorso=%d\n", settings.tapete, settings.dorso))
end
local function loadSettings()
  local text = love.filesystem.read("ajustes.txt")
  if not text then return end
  local t = tonumber(text:match("tapete=(%d+)"))
  local d = tonumber(text:match("dorso=(%d+)"))
  if t and TAPETES[t] then settings.tapete = t end
  if d and DORSOS[d] then settings.dorso = d end
end

local function saveStats()
  local lines = { "bank=" .. vegasBank }
  for _, m in ipairs(logic.MODES) do
    local s = stats[m.key]
    if s then
      lines[#lines + 1] = string.format("%s=%d,%d,%d",
        m.key, s.played, s.won, s.best or 0)
    end
  end
  love.filesystem.write("estadisticas.txt",
    table.concat(lines, "\n") .. "\n")
end
local function loadStats()
  local text = love.filesystem.read("estadisticas.txt")
  if not text then return end
  vegasBank = tonumber(text:match("bank=(%-?%d+)")) or 0
  for key, p, w, b in text:gmatch("([%w%-]+)=(%d+),(%d+),(%d+)") do
    stats[key] = { played = tonumber(p), won = tonumber(w),
      best = tonumber(b) > 0 and tonumber(b) or nil }
  end
end
local function statFor(key)
  if not stats[key] then
    stats[key] = { played = 0, won = 0, best = nil }
  end
  return stats[key]
end

local function saveGame()
  if game and state ~= "win" then
    love.filesystem.write("partida.txt",
      logic.serialize(game, modeKey, seconds))
  end
end
local function clearSave()
  if love.filesystem.getInfo("partida.txt") then
    love.filesystem.remove("partida.txt")
  end
end
local function hasSave()
  return love.filesystem.getInfo("partida.txt") ~= nil
end

-- Geometría ---------------------------------------------------------------
local function layout()
  if game and game.kind == "spider" then
    return { cw = 56, ch = 78, gap = 6, x0 = 13, topY = 52,
      tabY = 150, cols = 10 }
  end
  return { cw = 76, ch = 106, gap = 8, x0 = 30, topY = 52,
    tabY = 178, cols = 7 }
end
local function colX(lay, i)
  return lay.x0 + (i - 1) * (lay.cw + lay.gap)
end
local function overlapFor(lay, col)
  local n = #col
  if n <= 1 then return 0 end
  local avail = (H - 34) - lay.tabY - lay.ch
  local up = game.kind == "spider" and 22 or 27
  local down = 13
  local total = 0
  for i = 1, n - 1 do
    total = total + (col[i].faceUp and up or down)
  end
  if total <= avail then return nil, up, down end
  local scale = avail / total
  return nil, math.max(11, up * scale), math.max(6, down * scale)
end
local function cardY(lay, col, idx)
  local _, up, down = overlapFor(lay, col)
  local y = lay.tabY
  for i = 1, idx - 1 do
    y = y + (col[i].faceUp and up or down)
  end
  return y
end

-- Zonas del cursor --------------------------------------------------------
local function zonesTop()
  if game.kind == "spider" then return { { zone = "stock", index = 1 } } end
  local z = { { zone = "stock", index = 1 },
    { zone = "waste", index = 1 } }
  for i = 1, 4 do z[#z + 1] = { zone = "found", index = i } end
  return z
end
local function pileOf(zone, index)
  if zone == "stock" then return game.stock
  elseif zone == "waste" then return game.waste
  elseif zone == "found" then return game.foundations[index]
  else return game.tableau[index] end
end
local function clampCursor()
  local lay = layout()
  if cursor.zone == "tab" then
    cursor.index = math.max(1, math.min(lay.cols, cursor.index))
    local col = game.tableau[cursor.index]
    cursor.card = math.max(1, math.min(math.max(1, #col), cursor.card))
  end
end

local function moveCursor(dx, dy)
  if state == "menu" then
    if dy ~= 0 then
      menuSel = ((menuSel - 1 + dy) % #menuItems) + 1
      play("click")
    elseif dx ~= 0 then
      local item = menuItems[menuSel]
      if item and item.cycle then item.cycle(dx); play("click") end
    end
    return
  end
  if state == "pause" then
    if dy ~= 0 then
      pauseSel = ((pauseSel - 1 + dy) % 4) + 1
      play("click")
    end
    return
  end
  if state ~= "game" then return end
  local lay = layout()
  if cursor.zone == "tab" then
    if dx ~= 0 then
      cursor.index = math.max(1,
        math.min(lay.cols, cursor.index + dx))
      local col = game.tableau[cursor.index]
      cursor.card = math.max(1, #col)
      play("click")
    elseif dy < 0 then
      if cursor.card > 1 then
        cursor.card = cursor.card - 1
        play("click")
      else
        -- subir a la fila superior, zona más cercana en x
        local cx = colX(lay, cursor.index)
        local best, bestD = nil, 1e9
        for _, z in ipairs(zonesTop()) do
          local zx
          if z.zone == "stock" then zx = colX(lay, 1)
          elseif z.zone == "waste" then zx = colX(lay, 2)
          else zx = colX(lay, z.index + 3) end
          local d = math.abs(zx - cx)
          if d < bestD then best, bestD = z, d end
        end
        cursor.zone, cursor.index, cursor.card =
          best.zone, best.index, 1
        play("click")
      end
    elseif dy > 0 then
      local col = game.tableau[cursor.index]
      if cursor.card < #col then
        cursor.card = cursor.card + 1
        play("click")
      end
    end
  else
    -- fila superior
    local tops = zonesTop()
    local pos = 1
    for i, z in ipairs(tops) do
      if z.zone == cursor.zone and z.index == cursor.index then
        pos = i
      end
    end
    if dx ~= 0 then
      pos = math.max(1, math.min(#tops, pos + dx))
      cursor.zone, cursor.index = tops[pos].zone, tops[pos].index
      play("click")
    elseif dy > 0 then
      local colIdx
      if cursor.zone == "stock" then colIdx = 1
      elseif cursor.zone == "waste" then colIdx = 2
      else colIdx = cursor.index + 3 end
      cursor.zone = "tab"
      cursor.index = math.max(1, math.min(lay.cols, colIdx))
      cursor.card = math.max(1, #game.tableau[cursor.index])
      play("click")
    end
  end
  clampCursor()
end

-- Acciones de juego -------------------------------------------------------
local function fromCursor()
  if cursor.zone == "tab" then
    return { from = "tableau", fromIndex = cursor.index,
      cardIndex = cursor.card }
  elseif cursor.zone == "waste" then
    return { from = "waste" }
  elseif cursor.zone == "found" then
    return { from = "foundation", fromIndex = cursor.index }
  end
  return nil
end

local function movableCards(from)
  if not from then return {} end
  if game.kind == "spider" then
    if from.from ~= "tableau" then return {} end
    local cards = logic.sliceFrom(
      game.tableau[from.fromIndex], from.cardIndex)
    if logic.isRun(cards) then return cards end
    return {}
  end
  local cards = logic.movingKlondike(game, from)
  if #cards == 0 or not cards[1].faceUp then return {} end
  -- secuencia de tableau debe ser válida para cogerla entera
  if from.from == "tableau" then
    for i = 2, #cards do
      if not cards[i].faceUp
        or cards[i].color == cards[i - 1].color
        or logic.RANK_VAL[cards[i - 1].rank]
          ~= logic.RANK_VAL[cards[i].rank] + 1 then
        return {}
      end
    end
  end
  return cards
end

local function canDropHere(cards, from)
  if cursor.zone == "tab" then
    local to = { kind = "tableau", index = cursor.index }
    if game.kind == "spider" then
      return logic.canDropSpider(game, cards, from, to)
    end
    return logic.canDropKlondike(game, cards, from, to)
  elseif cursor.zone == "found" and game.kind == "klondike" then
    return logic.canDropKlondike(game, cards, from,
      { kind = "foundation", index = cursor.index })
  end
  return false
end

local function checkWin()
  local won
  if game.kind == "spider" then won = logic.isWonSpider(game)
  else won = logic.isWonKlondike(game) end
  if won and not countedWin then
    countedWin = true
    local s = statFor(modeKey)
    s.won = s.won + 1
    if not s.best or game.moves < s.best then s.best = game.moves end
    if game.scoring == "vegas" then
      vegasBank = vegasBank + game.score
    end
    saveStats()
    clearSave()
    startCascade()
    state = "win"
    play("win")
  end
  return won
end

local function afterAction()
  held = nil
  hint = nil
  clampCursor()
  if cursor.zone == "tab" then
    local col = game.tableau[cursor.index]
    if cursor.card > #col then cursor.card = math.max(1, #col) end
  end
  if not checkWin() then saveGame() end
end

local function doDraw()
  if game.kind == "spider" then
    local r = logic.dealRowSpider(game)
    if r.ok then
      play("deal")
      if #r.completed > 0 then say("¡Escalera completada!") end
      afterAction()
    elseif r.reason == "empty-column" then
      say("No se puede repartir con una columna vacía")
      play("error")
    else
      say("No quedan cartas en el mazo")
      play("error")
    end
  else
    local r = logic.drawFromStock(game)
    if r.ok then
      play("deal")
      if r.recycled then say("Mazo reciclado") end
      afterAction()
    elseif r.reason == "no-redeals" then
      say("Vegas: no quedan pasadas por el mazo")
      play("error")
    else
      say("No quedan cartas")
      play("error")
    end
  end
end

local function tryDrop()
  local to
  if cursor.zone == "tab" then
    to = { kind = "tableau", index = cursor.index }
  elseif cursor.zone == "found" then
    to = { kind = "foundation", index = cursor.index }
  else
    return false
  end
  local r
  if game.kind == "spider" then
    r = logic.applyMoveSpider(game, held.from, to, held.cards)
  else
    r = logic.applyMoveKlondike(game, held.from, to, held.cards)
  end
  if r.ok then
    play("move")
    if r.completed and #r.completed > 0 then
      say("¡Escalera completada!")
    end
    afterAction()
    return true
  end
  play("error")
  say("Ahí no puede ir")
  return false
end

local function autoMove()
  local from, cards
  if held then
    from, cards = held.from, held.cards
  else
    from = fromCursor()
    cards = movableCards(from)
  end
  if #cards == 0 then
    play("error"); say("Nada que mover ahí"); return
  end
  if game.kind == "klondike" then
    if #cards == 1 then
      for i = 1, 4 do
        local to = { kind = "foundation", index = i }
        if logic.canDropKlondike(game, cards, from, to) then
          logic.applyMoveKlondike(game, from, to, cards)
          play("move"); afterAction(); return
        end
      end
    end
    -- si no, mejor columna (no vacía primero)
    for pass = 1, 2 do
      for i = 1, 7 do
        local to = { kind = "tableau", index = i }
        local empty = #game.tableau[i] == 0
        if (pass == 1) ~= empty
          and logic.canDropKlondike(game, cards, from, to) then
          -- evitar mover K de columna entera a hueco sin sentido
          if not (empty and from.from == "tableau"
            and from.cardIndex == 1) then
            logic.applyMoveKlondike(game, from, to, cards)
            play("move"); afterAction(); return
          end
        end
      end
    end
    play("error"); say("Sin destino para esa carta")
  else
    local targets = logic.autoTargetsSpider(game, from, cards)
    if #targets > 0 then
      local r = logic.applyMoveSpider(game, from, targets[1], cards)
      if r.ok then
        play("move")
        if #r.completed > 0 then say("¡Escalera completada!") end
        afterAction(); return
      end
    end
    play("error"); say("Sin destino para esa secuencia")
  end
end

local function findHint()
  -- busca un movimiento útil; devuelve texto y resalta origen/destino
  if game.kind == "klondike" then
    local sources = {}
    if #game.waste > 0 then sources[#sources + 1] = { from = "waste" } end
    for i = 1, 7 do
      local col = game.tableau[i]
      for ci = 1, #col do
        if col[ci].faceUp then
          sources[#sources + 1] = { from = "tableau",
            fromIndex = i, cardIndex = ci }
          break
        end
      end
    end
    for _, from in ipairs(sources) do
      local cards = movableCards(from)
      if #cards > 0 then
        if #cards == 1 then
          for i = 1, 4 do
            if logic.canDropKlondike(game, cards, from,
              { kind = "foundation", index = i }) then
              return from, { zone = "found", index = i },
                "Sube el " .. cards[1].rank .. " a la fundación"
            end
          end
        end
        for i = 1, 7 do
          if #game.tableau[i] > 0
            and logic.canDropKlondike(game, cards, from,
              { kind = "tableau", index = i }) then
            return from, { zone = "tab", index = i },
              "Mueve el " .. cards[1].rank .. " a la columna " .. i
          end
        end
      end
    end
    if #game.stock > 0 or (#game.waste > 0 and logic.canRedeal(game)) then
      return { from = "stock" }, { zone = "stock", index = 1 },
        "Roba del mazo"
    end
    return nil, nil, "Sin movimientos: partida bloqueada"
  else
    for i = 1, 10 do
      local col = game.tableau[i]
      for ci = 1, #col do
        local from = { from = "tableau", fromIndex = i, cardIndex = ci }
        local cards = movableCards(from)
        if #cards > 0 then
          local targets = logic.autoTargetsSpider(game, from, cards)
          for _, t in ipairs(targets) do
            if #game.tableau[t.index] > 0 then
              return from, { zone = "tab", index = t.index },
                "Mueve el " .. cards[1].rank
                  .. " a la columna " .. t.index
            end
          end
        end
      end
    end
    if #game.stock > 0 then
      local empty = false
      for i = 1, 10 do
        if #game.tableau[i] == 0 then empty = true end
      end
      if empty then
        return nil, nil, "Rellena el hueco antes de repartir"
      end
      return { from = "stock" }, { zone = "stock", index = 1 },
        "Reparte una fila del mazo"
    end
    return nil, nil, "Sin movimientos: partida bloqueada"
  end
end

local function pressA()
  if state == "menu" then
    local item = menuItems[menuSel]
    if item then
      if item.cycle then item.cycle(1); play("click")
      elseif item.action then item.action() end
    end
    return
  end
  if state == "pause" then
    if pauseSel == 1 then state = "game"; play("click")
    elseif pauseSel == 2 then newGame(modeKey)
    elseif pauseSel == 3 then buildMenu(); state = "menu"
    elseif pauseSel == 4 then love.event.quit() end
    return
  end
  if state == "stats" then buildMenu(); state = "menu"; return end
  if state == "win" then buildMenu(); state = "menu"; return end
  if state ~= "game" then return end

  if cursor.zone == "stock" and not held then
    doDraw(); return
  end
  if held then
    local same = (held.from.from == "tableau"
        and cursor.zone == "tab"
        and held.from.fromIndex == cursor.index)
      or (held.from.from == "waste" and cursor.zone == "waste")
      or (held.from.from == "foundation" and cursor.zone == "found"
        and held.from.fromIndex == cursor.index)
    if same then
      held = nil; play("click"); return
    end
    tryDrop()
    return
  end
  local from = fromCursor()
  local cards = movableCards(from)
  if #cards > 0 then
    held = { from = from, cards = cards }
    play("pick")
  else
    play("error")
    say("Esa carta no se puede coger")
  end
end

local function pressB()
  if state == "stats" or state == "win" then
    buildMenu(); state = "menu"; return
  end
  if state == "pause" then state = "game"; play("click"); return end
  if state ~= "game" then return end
  if held then
    held = nil; play("click"); return
  end
  local ok
  if game.kind == "spider" then ok = logic.undoSpider(game)
  else ok = logic.undoKlondike(game) end
  if ok then
    play("undo"); say("Deshecho"); afterAction()
  else
    play("error"); say("Nada que deshacer")
  end
end

local function pressX()
  if state == "game" then autoMove() end
end

local function pressY()
  if state ~= "game" then return end
  local from, to, text = findHint()
  say("Pista: " .. text)
  play("click")
  if from and to then
    hint = { from = from, to = to, timer = 3.5 }
  else
    hint = nil
  end
end

function newGame(key)
  modeKey = key
  game = logic.dealMode(key)
  seconds = 0
  held, hint = nil, nil
  countedWin = false
  cursor = { zone = "tab", index = 1, card = 1 }
  cursor.card = math.max(1, #game.tableau[1])
  local s = statFor(key)
  s.played = s.played + 1
  saveStats()
  state = "game"
  saveGame()
  play("deal")
  say(logic.findMode(key).label)
end

local function continueGame()
  local text = love.filesystem.read("partida.txt")
  local g, key, secs = logic.deserialize(text)
  if not g then
    say("No hay partida guardada"); play("error"); return
  end
  game, modeKey, seconds = g, key, secs
  held, hint = nil, nil
  countedWin = false
  cursor = { zone = "tab", index = 1,
    card = math.max(1, #game.tableau[1]) }
  state = "game"
  play("click")
  say("Partida continuada: " .. logic.findMode(key).label)
end

function buildMenu()
  menuItems = {}
  if hasSave() then
    menuItems[#menuItems + 1] = { label = "Continuar partida",
      action = continueGame }
  end
  for _, m in ipairs(logic.MODES) do
    local key = m.key
    menuItems[#menuItems + 1] = { label = m.label,
      action = function() newGame(key) end }
  end
  menuItems[#menuItems + 1] = { label = "Estadísticas",
    action = function() state = "stats"; play("click") end }
  menuItems[#menuItems + 1] = {
    label = function()
      return "Tapete: " .. TAPETES[settings.tapete].name
    end,
    cycle = function(dx)
      settings.tapete = ((settings.tapete - 1 + dx) % #TAPETES) + 1
      saveSettings()
    end }
  menuItems[#menuItems + 1] = {
    label = function()
      return "Dorso: " .. DORSOS[settings.dorso].name
    end,
    cycle = function(dx)
      settings.dorso = ((settings.dorso - 1 + dx) % #DORSOS) + 1
      saveSettings()
    end }
  menuItems[#menuItems + 1] = { label = "Salir",
    action = function() love.event.quit() end }
  if menuSel > #menuItems then menuSel = 1 end
end

function startCascade()
  cascade = {}
  local lay = layout()
  local sources = {}
  if game.kind == "klondike" then
    for i = 1, 4 do
      for _, c in ipairs(game.foundations[i]) do
        sources[#sources + 1] = { card = c, x = colX(lay, i + 3),
          y = lay.topY }
      end
    end
  else
    for i = 1, 10 do
      local col = game.tableau[i]
      for _, c in ipairs(col) do
        if c.faceUp then
          sources[#sources + 1] = { card = c, x = colX(lay, i),
            y = lay.tabY }
        end
      end
    end
    for _, run in ipairs(game.foundations) do
      for _, c in ipairs(run) do
        sources[#sources + 1] = { card = c, x = colX(lay, 5),
          y = lay.topY }
      end
    end
  end
  for i, s in ipairs(sources) do
    cascade[#cascade + 1] = {
      card = s.card, x = s.x, y = s.y,
      vx = (math.random() - 0.5) * 260,
      vy = -math.random() * 220 - 60,
      delay = i * 0.045, cw = lay.cw, ch = lay.ch,
    }
  end
end

-- Dibujo de cartas --------------------------------------------------------
local function suitColor(card)
  if card.color == "red" then return 0.78, 0.12, 0.16 end
  return 0.12, 0.12, 0.16
end

local function drawSuit(suit, cx, cy, s)
  -- s = semiancho aproximado
  if suit == "D" then
    love.graphics.polygon("fill", cx, cy - s * 1.25,
      cx + s * 0.8, cy, cx, cy + s * 1.25, cx - s * 0.8, cy)
  elseif suit == "H" then
    love.graphics.circle("fill", cx - s * 0.45, cy - s * 0.35, s * 0.52)
    love.graphics.circle("fill", cx + s * 0.45, cy - s * 0.35, s * 0.52)
    love.graphics.polygon("fill", cx - s * 0.92, cy - s * 0.05,
      cx + s * 0.92, cy - s * 0.05, cx, cy + s * 1.2)
  elseif suit == "S" then
    love.graphics.circle("fill", cx - s * 0.45, cy + s * 0.35, s * 0.52)
    love.graphics.circle("fill", cx + s * 0.45, cy + s * 0.35, s * 0.52)
    love.graphics.polygon("fill", cx - s * 0.92, cy + s * 0.1,
      cx + s * 0.92, cy + s * 0.1, cx, cy - s * 1.25)
    love.graphics.polygon("fill", cx - s * 0.18, cy + s * 0.55,
      cx + s * 0.18, cy + s * 0.55, cx + s * 0.42, cy + s * 1.2,
      cx - s * 0.42, cy + s * 1.2)
  else -- C tréboles
    love.graphics.circle("fill", cx, cy - s * 0.55, s * 0.55)
    love.graphics.circle("fill", cx - s * 0.55, cy + s * 0.25, s * 0.55)
    love.graphics.circle("fill", cx + s * 0.55, cy + s * 0.25, s * 0.55)
    love.graphics.polygon("fill", cx - s * 0.16, cy + s * 0.3,
      cx + s * 0.16, cy + s * 0.3, cx + s * 0.42, cy + s * 1.2,
      cx - s * 0.42, cy + s * 1.2)
  end
end

local PIP_LAYOUTS = {
  [2] = { { 0, -1 }, { 0, 1 } },
  [3] = { { 0, -1 }, { 0, 0 }, { 0, 1 } },
  [4] = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } },
  [5] = { { -1, -1 }, { 1, -1 }, { 0, 0 }, { -1, 1 }, { 1, 1 } },
  [6] = { { -1, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 },
    { -1, 1 }, { 1, 1 } },
  [7] = { { -1, -1 }, { 1, -1 }, { 0, -0.5 }, { -1, 0 }, { 1, 0 },
    { -1, 1 }, { 1, 1 } },
  [8] = { { -1, -1 }, { 1, -1 }, { 0, -0.5 }, { -1, 0 }, { 1, 0 },
    { 0, 0.5 }, { -1, 1 }, { 1, 1 } },
  [9] = { { -1, -1 }, { 1, -1 }, { -1, -0.34 }, { 1, -0.34 },
    { 0, 0 }, { -1, 0.34 }, { 1, 0.34 }, { -1, 1 }, { 1, 1 } },
  [10] = { { -1, -1 }, { 1, -1 }, { 0, -0.67 }, { -1, -0.34 },
    { 1, -0.34 }, { -1, 0.34 }, { 1, 0.34 }, { 0, 0.67 },
    { -1, 1 }, { 1, 1 } },
}

local function drawCard(card, x, y, cw, ch, opts)
  opts = opts or {}
  -- sombra
  love.graphics.setColor(0, 0, 0, 0.25)
  love.graphics.rectangle("fill", x + 2, y + 3, cw, ch, 6, 6)
  if not card.faceUp then
    local dorso = DORSOS[settings.dorso].c
    love.graphics.setColor(0.97, 0.97, 0.95)
    love.graphics.rectangle("fill", x, y, cw, ch, 6, 6)
    love.graphics.setColor(dorso[1], dorso[2], dorso[3])
    love.graphics.rectangle("fill", x + 4, y + 4, cw - 8, ch - 8, 4, 4)
    love.graphics.setColor(1, 1, 1, 0.35)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", x + 8, y + 8, cw - 16, ch - 16, 3, 3)
    love.graphics.circle("line", x + cw / 2, y + ch / 2,
      math.min(cw, ch) * 0.22)
  else
    love.graphics.setColor(0.99, 0.99, 0.97)
    love.graphics.rectangle("fill", x, y, cw, ch, 6, 6)
    love.graphics.setColor(0.55, 0.55, 0.58)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x, y, cw, ch, 6, 6)
    local r, g, b = suitColor(card)
    love.graphics.setColor(r, g, b)
    local small = cw < 64
    local font = small and fonts.cardSmall or fonts.card
    love.graphics.setFont(font)
    love.graphics.print(card.rank, x + 4, y + 2)
    drawSuit(card.suit, x + (card.rank == "10" and (small and 11 or 14)
      or (small and 9 or 11)),
      y + (small and 24 or 30), small and 5 or 6)
    local val = logic.RANK_VAL[card.rank]
    if val == 1 then
      drawSuit(card.suit, x + cw / 2, y + ch / 2, cw * 0.24)
    elseif val >= 11 then
      -- figura: letra grande con marco de color
      love.graphics.setColor(r, g, b, 0.14)
      love.graphics.rectangle("fill", x + cw * 0.24, y + ch * 0.16,
        cw * 0.56, ch * 0.68, 4, 4)
      love.graphics.setColor(r, g, b)
      love.graphics.setLineWidth(1.5)
      love.graphics.rectangle("line", x + cw * 0.24, y + ch * 0.16,
        cw * 0.56, ch * 0.68, 4, 4)
      love.graphics.setFont(small and fonts.courtSmall or fonts.court)
      local tw = love.graphics.getFont():getWidth(card.rank)
      love.graphics.print(card.rank, x + cw / 2 - tw / 2 + cw * 0.04,
        y + ch * 0.24)
      drawSuit(card.suit, x + cw / 2 + cw * 0.04, y + ch * 0.74,
        cw * 0.11)
    else
      local layoutPips = PIP_LAYOUTS[val]
      local pipS = small and 5.5 or 7.5
      for _, p in ipairs(layoutPips) do
        drawSuit(card.suit,
          x + cw / 2 + p[1] * cw * 0.24 + cw * 0.05,
          y + ch / 2 + p[2] * ch * 0.32, pipS)
      end
    end
  end
  if opts.selected then
    love.graphics.setColor(1, 0.85, 0.2)
    love.graphics.setLineWidth(3)
    love.graphics.rectangle("line", x - 2, y - 2, cw + 4, ch + 4, 7, 7)
  end
  if opts.held then
    love.graphics.setColor(0.35, 0.9, 1)
    love.graphics.setLineWidth(3)
    love.graphics.rectangle("line", x - 2, y - 2, cw + 4, ch + 4, 7, 7)
  end
  if opts.target then
    love.graphics.setColor(0.45, 1, 0.5, 0.9)
    love.graphics.setLineWidth(2.5)
    love.graphics.rectangle("line", x - 4, y - 4, cw + 8, ch + 8, 8, 8)
  end
end

local function drawSlot(x, y, cw, ch, label)
  love.graphics.setColor(1, 1, 1, 0.18)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", x, y, cw, ch, 6, 6)
  if label then
    love.graphics.setColor(1, 1, 1, 0.45)
    love.graphics.setFont(fonts.mid)
    local tw = fonts.mid:getWidth(label)
    love.graphics.print(label, x + cw / 2 - tw / 2, y + ch / 2 - 10)
  end
end

local function fmtTime(s)
  s = math.floor(s)
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function isTarget(zone, index)
  if not held then return false end
  local saved = { zone = cursor.zone, index = cursor.index }
  cursor.zone, cursor.index = zone, index
  local ok = canDropHere(held.cards, held.from)
  cursor.zone, cursor.index = saved.zone, saved.index
  return ok
end

local function isHintPile(zone, index)
  if not hint then return false end
  if hint.to.zone == zone and hint.to.index == index then
    return true
  end
  local f = hint.from
  if f.from == "tableau" and zone == "tab"
    and f.fromIndex == index then return true end
  if f.from == "waste" and zone == "waste" then return true end
  if f.from == "stock" and zone == "stock" then return true end
  return false
end

local function drawGame()
  local tapete = TAPETES[settings.tapete]
  love.graphics.setColor(tapete.bg[1], tapete.bg[2], tapete.bg[3])
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(tapete.dark[1], tapete.dark[2], tapete.dark[3])
  love.graphics.rectangle("fill", 0, 0, W, 44)
  love.graphics.rectangle("fill", 0, H - 30, W, 30)

  local lay = layout()
  -- cabecera
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(fonts.mid)
  local mode = logic.findMode(modeKey)
  love.graphics.print(mode and mode.label or "", 12, 12)
  local info = "Movimientos: " .. game.moves
    .. "   Tiempo: " .. fmtTime(seconds)
  if game.kind == "klondike" and game.scoring == "vegas" then
    info = info .. "   Vegas: " .. game.score .. "$"
      .. " (banca " .. vegasBank .. "$)"
  elseif game.kind == "spider" then
    info = info .. "   Escaleras: " .. #game.foundations .. "/8"
  end
  local tw = fonts.mid:getWidth(info)
  love.graphics.print(info, W - tw - 12, 12)

  -- fila superior
  if game.kind == "klondike" then
    local sx = colX(lay, 1)
    if #game.stock > 0 then
      drawCard({ faceUp = false }, sx, lay.topY, lay.cw, lay.ch,
        { selected = cursor.zone == "stock",
          target = isHintPile("stock", 1) })
      love.graphics.setColor(1, 1, 1)
      love.graphics.setFont(fonts.small)
      love.graphics.print(#game.stock, sx + 4, lay.topY + lay.ch - 18)
    else
      drawSlot(sx, lay.topY, lay.cw, lay.ch,
        logic.canRedeal(game) and #game.waste > 0 and "↺" or nil)
      if cursor.zone == "stock" then
        love.graphics.setColor(1, 0.85, 0.2)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", sx - 2, lay.topY - 2,
          lay.cw + 4, lay.ch + 4, 7, 7)
      end
    end
    local wx = colX(lay, 2)
    if #game.waste > 0 then
      -- mostrar hasta 3 del descarte desplazadas si roba 3
      local show = math.min(game.draw == 3 and 3 or 1, #game.waste)
      for i = show, 1, -1 do
        local c = game.waste[#game.waste - i + 1]
        drawCard(c, wx + (show - i) * 14, lay.topY, lay.cw, lay.ch,
          { selected = i == 1 and cursor.zone == "waste",
            held = i == 1 and held and held.from.from == "waste",
            target = i == 1 and isHintPile("waste", 1) })
      end
    else
      drawSlot(wx, lay.topY, lay.cw, lay.ch)
      if cursor.zone == "waste" then
        love.graphics.setColor(1, 0.85, 0.2)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", wx - 2, lay.topY - 2,
          lay.cw + 4, lay.ch + 4, 7, 7)
      end
    end
    local suitLabels = { "A", "A", "A", "A" }
    for i = 1, 4 do
      local fx = colX(lay, i + 3)
      local f = game.foundations[i]
      if #f > 0 then
        drawCard(f[#f], fx, lay.topY, lay.cw, lay.ch,
          { selected = cursor.zone == "found"
              and cursor.index == i,
            held = held and held.from.from == "foundation"
              and held.from.fromIndex == i,
            target = isTarget("found", i)
              or isHintPile("found", i) })
      else
        drawSlot(fx, lay.topY, lay.cw, lay.ch, suitLabels[i])
        if cursor.zone == "found" and cursor.index == i then
          love.graphics.setColor(1, 0.85, 0.2)
          love.graphics.setLineWidth(3)
          love.graphics.rectangle("line", fx - 2, lay.topY - 2,
            lay.cw + 4, lay.ch + 4, 7, 7)
        end
        if isTarget("found", i) or isHintPile("found", i) then
          love.graphics.setColor(0.45, 1, 0.5, 0.9)
          love.graphics.setLineWidth(2.5)
          love.graphics.rectangle("line", fx - 4, lay.topY - 4,
            lay.cw + 8, lay.ch + 8, 8, 8)
        end
      end
    end
  else
    local sx = colX(lay, 1)
    if #game.stock > 0 then
      drawCard({ faceUp = false }, sx, lay.topY, lay.cw, lay.ch,
        { selected = cursor.zone == "stock",
          target = isHintPile("stock", 1) })
      love.graphics.setColor(1, 1, 1)
      love.graphics.setFont(fonts.small)
      love.graphics.print(math.floor(#game.stock / 10) .. " repartos",
        sx + lay.cw + 10, lay.topY + lay.ch / 2 - 8)
    else
      drawSlot(sx, lay.topY, lay.cw, lay.ch)
      if cursor.zone == "stock" then
        love.graphics.setColor(1, 0.85, 0.2)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", sx - 2, lay.topY - 2,
          lay.cw + 4, lay.ch + 4, 7, 7)
      end
    end
    -- escaleras completadas como dorsos apilados a la derecha
    for i = 1, 8 do
      local fx = W - 20 - (8 - i + 1) * (lay.cw * 0.62)
      if i <= #game.foundations then
        local run = game.foundations[i]
        drawCard(run[#run], fx, lay.topY, lay.cw * 0.62,
          lay.ch * 0.62, {})
      else
        drawSlot(fx, lay.topY, lay.cw * 0.62, lay.ch * 0.62)
      end
    end
  end

  -- columnas
  for i = 1, lay.cols do
    local col = game.tableau[i]
    local x = colX(lay, i)
    if #col == 0 then
      drawSlot(x, lay.tabY, lay.cw, lay.ch,
        game.kind == "klondike" and "K" or nil)
      if cursor.zone == "tab" and cursor.index == i then
        love.graphics.setColor(1, 0.85, 0.2)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", x - 2, lay.tabY - 2,
          lay.cw + 4, lay.ch + 4, 7, 7)
      end
      if isTarget("tab", i) or isHintPile("tab", i) then
        love.graphics.setColor(0.45, 1, 0.5, 0.9)
        love.graphics.setLineWidth(2.5)
        love.graphics.rectangle("line", x - 4, lay.tabY - 4,
          lay.cw + 8, lay.ch + 8, 8, 8)
      end
    else
      for ci, c in ipairs(col) do
        local y = cardY(lay, col, ci)
        local isCursor = cursor.zone == "tab"
          and cursor.index == i and cursor.card == ci
        local isHeld = held and held.from.from == "tableau"
          and held.from.fromIndex == i and ci >= held.from.cardIndex
        local lift = isHeld and -6 or 0
        drawCard(c, x, y + lift, lay.cw, lay.ch,
          { selected = isCursor, held = isHeld,
            target = ci == #col and (isTarget("tab", i)
              or isHintPile("tab", i)) })
      end
    end
  end

  -- pie: controles / mensaje
  love.graphics.setFont(fonts.small)
  if messageTimer > 0 and message ~= "" then
    love.graphics.setColor(1, 0.95, 0.6)
    local mw = fonts.small:getWidth(message)
    love.graphics.print(message, W / 2 - mw / 2, H - 24)
  else
    love.graphics.setColor(1, 1, 1, 0.85)
    local help = held
      and "A soltar en destino verde · B cancelar"
      or "A coger/soltar · X auto · Y pista · B deshacer · Start pausa"
    local hw = fonts.small:getWidth(help)
    love.graphics.print(help, W / 2 - hw / 2, H - 24)
  end
end

local function drawMenu()
  local tapete = TAPETES[settings.tapete]
  love.graphics.setColor(tapete.bg[1], tapete.bg[2], tapete.bg[3])
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(tapete.dark[1], tapete.dark[2], tapete.dark[3])
  love.graphics.rectangle("fill", 0, 0, W, 64)
  love.graphics.rectangle("fill", 0, H - 34, W, 34)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(fonts.title)
  local title = "Solitario de Puter"
  love.graphics.print(title,
    W / 2 - fonts.title:getWidth(title) / 2, 14)

  -- cartas decorativas a la derecha
  local demo = {
    { suit = "S", rank = "A", color = "black", faceUp = true },
    { suit = "H", rank = "K", color = "red", faceUp = true },
    { suit = "D", rank = "Q", color = "red", faceUp = true },
    { faceUp = false },
  }
  for i, c in ipairs(demo) do
    drawCard(c, 452 + (i - 1) * 34, 120 + (i % 2) * 26, 76, 106, {})
  end
  love.graphics.setColor(1, 1, 1, 0.9)
  love.graphics.setFont(fonts.small)
  love.graphics.print("Klondike · Vegas · Spider", 452, 268)
  love.graphics.print("7 modos, en español,", 452, 290)
  love.graphics.print("todo con mando.", 452, 310)

  local y = 84
  for i, item in ipairs(menuItems) do
    local label = type(item.label) == "function"
      and item.label() or item.label
    if i == menuSel then
      love.graphics.setColor(1, 1, 1, 0.22)
      love.graphics.rectangle("fill", 56, y - 3, 360, 30, 6, 6)
      love.graphics.setColor(1, 0.85, 0.2)
      love.graphics.print(">", 66, y)
    end
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(fonts.mid)
    love.graphics.print(label, 92, y)
    y = y + 32
  end
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(1, 1, 1, 0.85)
  local help = "Cruceta elegir · A confirmar · L/R cambiar ajuste"
  love.graphics.print(help, W / 2 - fonts.small:getWidth(help) / 2,
    H - 26)
end

local function drawStats()
  local tapete = TAPETES[settings.tapete]
  love.graphics.setColor(tapete.bg[1], tapete.bg[2], tapete.bg[3])
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(fonts.big)
  love.graphics.print("Estadísticas", 60, 36)
  love.graphics.setFont(fonts.mid)
  local y = 92
  for _, m in ipairs(logic.MODES) do
    local s = stats[m.key] or { played = 0, won = 0 }
    local line = string.format("%-22s jugadas %d · ganadas %d%s",
      m.label, s.played, s.won,
      s.best and (" · mejor " .. s.best .. " mov.") or "")
    love.graphics.print(line, 60, y)
    y = y + 34
  end
  love.graphics.print("Banca Vegas: " .. vegasBank .. "$", 60, y + 8)
  love.graphics.setFont(fonts.small)
  love.graphics.print("A o B para volver", 60, H - 44)
end

local function drawPause()
  drawGame()
  love.graphics.setColor(0, 0, 0, 0.62)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(fonts.big)
  love.graphics.print("Pausa", W / 2 - fonts.big:getWidth("Pausa") / 2,
    130)
  local items = { "Continuar", "Nueva partida (mismo modo)",
    "Menú principal", "Salir" }
  love.graphics.setFont(fonts.mid)
  for i, label in ipairs(items) do
    local y = 196 + (i - 1) * 40
    if i == pauseSel then
      love.graphics.setColor(1, 1, 1, 0.22)
      love.graphics.rectangle("fill", 170, y - 4, 300, 32, 6, 6)
      love.graphics.setColor(1, 0.85, 0.2)
      love.graphics.print(">", 186, y)
    end
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(label, 214, y)
  end
end

local function drawWin()
  local tapete = TAPETES[settings.tapete]
  love.graphics.setColor(tapete.bg[1], tapete.bg[2], tapete.bg[3])
  love.graphics.rectangle("fill", 0, 0, W, H)
  for _, p in ipairs(cascade) do
    if p.delay <= 0 then
      drawCard(p.card, p.x, p.y, p.cw, p.ch, {})
    end
  end
  love.graphics.setColor(0, 0, 0, 0.45)
  love.graphics.rectangle("fill", 120, 168, 400, 130, 10, 10)
  love.graphics.setColor(1, 0.9, 0.4)
  love.graphics.setFont(fonts.title)
  local t = "¡Has ganado!"
  love.graphics.print(t, W / 2 - fonts.title:getWidth(t) / 2, 186)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(fonts.mid)
  local info = game.moves .. " movimientos · " .. fmtTime(seconds)
  if game.scoring == "vegas" then
    info = info .. " · Vegas " .. game.score .. "$"
  end
  love.graphics.print(info, W / 2 - fonts.mid:getWidth(info) / 2, 238)
  love.graphics.setFont(fonts.small)
  local help = "A para volver al menú"
  love.graphics.print(help, W / 2 - fonts.small:getWidth(help) / 2,
    268)
end

-- Sonidos -----------------------------------------------------------------
local function makeTone(freq, dur, vol)
  local rate = 22050
  local data = love.sound.newSoundData(
    math.floor(rate * dur), rate, 16, 1)
  for i = 0, data:getSampleCount() - 1 do
    local t = i / rate
    local env = 1 - (i / data:getSampleCount())
    data:setSample(i, math.sin(2 * math.pi * freq * t) * vol * env)
  end
  return love.audio.newSource(data, "static")
end

function love.load()
  love.graphics.setDefaultFilter("linear", "linear")
  fonts = {
    title = love.graphics.newFont(32),
    big = love.graphics.newFont(24),
    mid = love.graphics.newFont(17),
    small = love.graphics.newFont(14),
    card = love.graphics.newFont(19),
    cardSmall = love.graphics.newFont(15),
    court = love.graphics.newFont(40),
    courtSmall = love.graphics.newFont(28),
  }
  local ok, snd = pcall(function()
    return {
      click = makeTone(660, 0.05, 0.22),
      pick = makeTone(520, 0.06, 0.25),
      move = makeTone(440, 0.09, 0.3),
      deal = makeTone(380, 0.07, 0.25),
      undo = makeTone(300, 0.08, 0.25),
      error = makeTone(160, 0.12, 0.25),
      win = makeTone(784, 0.4, 0.3),
    }
  end)
  sounds = ok and snd or {}
  math.randomseed(os.time())
  loadSettings()
  loadStats()
  buildMenu()
  state = "menu"
end

function love.joystickpressed(joystick, button)
  if button == BTN.SELECT then selectHeld = true end
  if button == BTN.START and selectHeld then
    if game and state == "game" then saveGame() end
    love.event.quit()
    return
  end
  if button == BTN.A then pressA()
  elseif button == BTN.B then pressB()
  elseif button == BTN.X then pressX()
  elseif button == BTN.Y then pressY()
  elseif button == BTN.START then
    if state == "game" then
      pauseSel = 1; state = "pause"; play("click")
    elseif state == "pause" then
      state = "game"; play("click")
    end
  elseif button == BTN.L1 then moveCursor(-1, 0)
  elseif button == BTN.R1 then moveCursor(1, 0) end
end

function love.joystickreleased(joystick, button)
  if button == BTN.SELECT then selectHeld = false end
end

-- Teclado solo para pruebas en escritorio.
function love.keypressed(key)
  if key == "return" or key == "space" then pressA()
  elseif key == "escape" then pressB()
  elseif key == "up" then moveCursor(0, -1)
  elseif key == "down" then moveCursor(0, 1)
  elseif key == "left" then moveCursor(-1, 0)
  elseif key == "right" then moveCursor(1, 0)
  elseif key == "x" then pressX()
  elseif key == "y" then pressY()
  elseif key == "p" then
    if state == "game" then pauseSel = 1; state = "pause"
    elseif state == "pause" then state = "game" end
  end
end

function love.update(dt)
  if messageTimer > 0 then messageTimer = messageTimer - dt end
  if hint then
    hint.timer = hint.timer - dt
    if hint.timer <= 0 then hint = nil end
  end
  if state == "game" then seconds = seconds + dt end
  if state == "win" then
    for _, p in ipairs(cascade) do
      if p.delay > 0 then
        p.delay = p.delay - dt
      else
        p.vy = p.vy + 620 * dt
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        if p.y + p.ch > H then
          p.y = H - p.ch
          p.vy = -p.vy * 0.72
          if math.abs(p.vy) < 60 then p.vy = -260 end
        end
        if p.x < 0 then p.x = 0; p.vx = -p.vx end
        if p.x + p.cw > W then p.x = W - p.cw; p.vx = -p.vx end
      end
    end
  end
  local joysticks = love.joystick.getJoysticks()
  local joy = joysticks[1]
  if joy then
    local hat = joy:getHatCount() > 0 and joy:getHat(1) or "c"
    local ax, ay = joy:getAxis(1) or 0, joy:getAxis(2) or 0
    local dx, dy = 0, 0
    if hat:find("l") or ax < -0.5 then dx = -1 end
    if hat:find("r") or ax > 0.5 then dx = 1 end
    if hat:find("u") or ay < -0.5 then dy = -1 end
    if hat:find("d") or ay > 0.5 then dy = 1 end
    local key = dx .. "," .. dy
    if dx == 0 and dy == 0 then
      hatPrev, repeatTimer = "c", 0
    elseif key ~= hatPrev then
      hatPrev, repeatTimer = key, 0.35
      moveCursor(dx, dy)
    else
      repeatTimer = repeatTimer - dt
      if repeatTimer <= 0 then
        repeatTimer = 0.15
        moveCursor(dx, dy)
      end
    end
  end
end

function love.draw()
  if state == "menu" then drawMenu()
  elseif state == "stats" then drawStats()
  elseif state == "pause" then drawPause()
  elseif state == "win" then drawWin()
  else drawGame() end
end

-- Gancho para el harness de pruebas (no afecta al juego).
function love.getStateForTest()
  local item = menuItems[menuSel]
  return {
    state = state, mode = modeKey,
    menu = item and (type(item.label) == "function"
      and item.label() or item.label) or "",
    moves = game and game.moves or -1,
    held = held ~= nil,
    cursorZone = cursor.zone, cursorIndex = cursor.index,
    cursorCard = cursor.card,
    stock = game and #game.stock or -1,
    waste = game and game.waste and #game.waste or -1,
    foundations = game and #game.foundations or -1,
    message = message,
  }
end
-- Gancho de prueba: fuerza una posición casi ganada para la cascada.
function love.debugForceWin()
  if not game then newGame("klondike-1") end
  if game.kind == "klondike" then
    for i, s in ipairs(logic.SUITS) do
      game.foundations[i] = {}
      for _, rank in ipairs(logic.RANKS) do
        game.foundations[i][#game.foundations[i] + 1] =
          { suit = s, rank = rank, color = logic.SUIT_COLOR[s],
            faceUp = true, id = s .. rank }
      end
    end
  else
    game.foundations = {}
    for i = 1, 8 do game.foundations[i] = {} end
  end
  checkWin()
end
