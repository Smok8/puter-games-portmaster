-- Rival por ordenador: búsqueda negamax con poda alfa-beta, ordenación
-- MVV-LVA y búsqueda de quietud opcional, sobre evaluación de material +
-- tablas posicionales ("Simplified Evaluation Function") con término de
-- remate contra rey solo. Los movimientos que acaban en tablas por triple
-- repetición o regla de los cincuenta valen lo que son: tablas.
--
-- Traducción a Lua de la IA de Chess de Puter (HeyPuter/everything,
-- src/chess/src/engine/ai.js), licencia MIT, Copyright (c) 2026 Puter
-- Technologies Inc. Ver LICENSE.md.
--
-- Dificultad = profundidad + ventana de aleatoriedad: elige al azar entre
-- los movimientos raíz a `window` centipeones del mejor, así los niveles
-- bajos juegan plausible pero imperfecto.

local engine = require("engine")
local WHITE = engine.WHITE
local indexToSquare = engine.indexToSquare

local MATE = 100000
local INFINITY = 1000000

local PIECE_VALUES = { p = 100, n = 320, b = 330, r = 500, q = 900, k = 0 }

-- Tablas posicionales desde el punto de vista de las blancas, fila 8
-- primero (coincide con la indexación del tablero). Las negras usan la
-- casilla espejada verticalmente. En Lua las tablas van 1..64: casilla i
-- del tablero (0..63) es PST[i + 1].
local PST = {
  p = {
    0, 0, 0, 0, 0, 0, 0, 0,
    50, 50, 50, 50, 50, 50, 50, 50,
    10, 10, 20, 30, 30, 20, 10, 10,
    5, 5, 10, 25, 25, 10, 5, 5,
    0, 0, 0, 20, 20, 0, 0, 0,
    5, -5, -10, 0, 0, -10, -5, 5,
    5, 10, 10, -20, -20, 10, 10, 5,
    0, 0, 0, 0, 0, 0, 0, 0,
  },
  n = {
    -50, -40, -30, -30, -30, -30, -40, -50,
    -40, -20, 0, 0, 0, 0, -20, -40,
    -30, 0, 10, 15, 15, 10, 0, -30,
    -30, 5, 15, 20, 20, 15, 5, -30,
    -30, 0, 15, 20, 20, 15, 0, -30,
    -30, 5, 10, 15, 15, 10, 5, -30,
    -40, -20, 0, 5, 5, 0, -20, -40,
    -50, -40, -30, -30, -30, -30, -40, -50,
  },
  b = {
    -20, -10, -10, -10, -10, -10, -10, -20,
    -10, 0, 0, 0, 0, 0, 0, -10,
    -10, 0, 5, 10, 10, 5, 0, -10,
    -10, 5, 5, 10, 10, 5, 5, -10,
    -10, 0, 10, 10, 10, 10, 0, -10,
    -10, 10, 10, 10, 10, 10, 10, -10,
    -10, 5, 0, 0, 0, 0, 5, -10,
    -20, -10, -10, -10, -10, -10, -10, -20,
  },
  r = {
    0, 0, 0, 0, 0, 0, 0, 0,
    5, 10, 10, 10, 10, 10, 10, 5,
    -5, 0, 0, 0, 0, 0, 0, -5,
    -5, 0, 0, 0, 0, 0, 0, -5,
    -5, 0, 0, 0, 0, 0, 0, -5,
    -5, 0, 0, 0, 0, 0, 0, -5,
    -5, 0, 0, 0, 0, 0, 0, -5,
    0, 0, 0, 5, 5, 0, 0, 0,
  },
  q = {
    -20, -10, -10, -5, -5, -10, -10, -20,
    -10, 0, 0, 0, 0, 0, 0, -10,
    -10, 0, 5, 5, 5, 5, 0, -10,
    -5, 0, 5, 5, 5, 5, 0, -5,
    0, 0, 5, 5, 5, 5, 0, -5,
    -10, 5, 5, 5, 5, 5, 0, -10,
    -10, 0, 5, 0, 0, 0, 0, -10,
    -20, -10, -10, -5, -5, -10, -10, -20,
  },
  k = {
    -30, -40, -40, -50, -50, -40, -40, -30,
    -30, -40, -40, -50, -50, -40, -40, -30,
    -30, -40, -40, -50, -50, -40, -40, -30,
    -30, -40, -40, -50, -50, -40, -40, -30,
    -20, -30, -30, -40, -40, -30, -30, -20,
    -10, -20, -20, -20, -20, -20, -20, -10,
    20, 20, 0, 0, 0, 0, 20, 20,
    20, 30, 10, 0, 0, 10, 30, 20,
  },
  kEnd = {
    -50, -40, -30, -20, -20, -30, -40, -50,
    -30, -20, -10, 0, 0, -10, -20, -30,
    -30, -10, 20, 30, 30, 20, -10, -30,
    -30, -10, 30, 40, 40, 30, -10, -30,
    -30, -10, 30, 40, 40, 30, -10, -30,
    -30, -10, 20, 30, 30, 20, -10, -30,
    -30, -30, 0, 0, 0, 0, -30, -30,
    -50, -30, -30, -30, -30, -30, -30, -50,
  },}

local LEVELS = {
  easy = { depth = 1, window = 150, quiescence = false, label = "Fácil" },
  medium = { depth = 2, window = 40, quiescence = true, label = "Medio" },
  hard = { depth = 3, window = 0, quiescence = true, label = "Difícil" },
}

local function mirror(i) -- i XOR 56: misma columna, fila espejada
  return (7 - math.floor(i / 8)) * 8 + i % 8
end

local function centerDistance(square)
  local f, r = square % 8, math.floor(square / 8)
  return math.max(3 - f, f - 4) + math.max(3 - r, r - 4)
end

local function kingDistance(a, b)
  return math.abs(a % 8 - b % 8)
    + math.abs(math.floor(a / 8) - math.floor(b / 8))
end

local function mopUp(winnerKing, loserKing)
  return 10 * centerDistance(loserKing)
    + 4 * (14 - kingDistance(winnerKing, loserKing))
end

local function evaluate(game)
  local board = game._board
  local score, nonPawnMaterial = 0, 0
  local whiteMaterial, blackMaterial = 0, 0
  for i = 0, 63 do
    local piece = board[i]
    if piece ~= nil then
      local isWhite = piece:byte(1) < 97
      local type = piece:lower()
      if type ~= "k" then
        if type ~= "p" then nonPawnMaterial = nonPawnMaterial + PIECE_VALUES[type] end
        local pstIdx = isWhite and i or mirror(i)
        local value = PIECE_VALUES[type] + PST[type][pstIdx + 1]
        if isWhite then
          score = score + value
          whiteMaterial = whiteMaterial + PIECE_VALUES[type]
        else
          score = score - value
          blackMaterial = blackMaterial + PIECE_VALUES[type]
        end
      end
    end
  end
  if blackMaterial == 0 and whiteMaterial > 0 then
    score = score + mopUp(game._kw, game._kb)
  elseif whiteMaterial == 0 and blackMaterial > 0 then
    score = score - mopUp(game._kb, game._kw)
  else
    local kingTable = nonPawnMaterial <= 2000 and PST.kEnd or PST.k
    score = score + kingTable[game._kw + 1]
    score = score - kingTable[mirror(game._kb) + 1]
  end
  return score
end

local function sideScore(game)
  return game._turn == WHITE and evaluate(game) or -evaluate(game)
end

local function orderMoves(moves)
  for _, m in ipairs(moves) do
    local score = 0
    if m.captured then
      score = 10 * PIECE_VALUES[m.captured:lower()]
        - PIECE_VALUES[m.piece:lower()] + 1000
    end
    if m.promotion then score = score + PIECE_VALUES[m.promotion] + 2000 end
    m._order = score
  end
  table.sort(moves, function(a, b) return a._order > b._order end)
  return moves
end

local quiescence
quiescence = function(game, alpha, beta, ply)
  local standPat = sideScore(game)
  if standPat >= beta then return standPat end
  if standPat > alpha then alpha = standPat end
  local best = standPat
  local captures = {}
  for _, m in ipairs(game:_pseudoMoves(game._turn)) do
    if m.captured or m.promotion then captures[#captures + 1] = m end
  end
  for _, m in ipairs(orderMoves(captures)) do
    game:_makeMove(m)
    if not game:_kingAttacked(m.color) then
      local score = -quiescence(game, -beta, -alpha, ply + 1)
      game:_undoMove()
      if score > best then best = score end
      if score > alpha then alpha = score end
      if alpha >= beta then break end
    else
      game:_undoMove()
    end
  end
  return best
end

local repetitionsPossible = false

local function endsInDraw(game)
  if game._halfmove >= 100 then return not game:isCheckmate() end
  return repetitionsPossible
    and (game._positionCounts[game:_positionKey()] or 0) >= 2
end

local DRAW_CHECK_PLIES = 2

local search
search = function(game, depth, alpha, beta, ply, useQuiescence)
  if depth == 0 then
    return useQuiescence and quiescence(game, alpha, beta, ply)
      or sideScore(game)
  end
  local moves = orderMoves(game:_pseudoMoves(game._turn))
  local best, legal = -INFINITY, 0
  for _, m in ipairs(moves) do
    game:_makeMove(m)
    if not game:_kingAttacked(m.color) then
      legal = legal + 1
      local score
      if ply < DRAW_CHECK_PLIES and endsInDraw(game) then
        score = 0
      else
        score = -search(game, depth - 1, -beta, -alpha, ply + 1, useQuiescence)
      end
      game:_undoMove()
      if score > best then best = score end
      if score > alpha then alpha = score end
      if alpha >= beta then break end
    else
      game:_undoMove()
    end
  end
  if legal == 0 then
    return game:_kingAttacked(game._turn) and -MATE + ply or 0
  end
  return best
end

-- Elige movimiento para el bando que mueve. Devuelve
-- {from, to, promotion, score} algebraico, o nil si la partida acabó.
-- `level` es clave de LEVELS o tabla {depth, window, quiescence};
-- `rng` inyectable para tests deterministas (devuelve [0,1)).
local function findBestMove(game, level, rng)
  level = level or "medium"
  rng = rng or math.random
  local cfg = type(level) == "string" and LEVELS[level] or level
  if not cfg then error("Unknown difficulty level: " .. tostring(level)) end

  local rootMoves = orderMoves(game:_legalMoves())
  if #rootMoves == 0 then return nil end

  repetitionsPossible = false
  for _, count in pairs(game._positionCounts) do
    if count >= 2 then repetitionsPossible = true; break end
  end

  local scored = {}
  local alpha = -INFINITY
  for _, m in ipairs(rootMoves) do
    game:_makeMove(m)
    if endsInDraw(game) then
      game:_undoMove()
      scored[#scored + 1] = { m = m, score = 0, exact = true }
      if alpha < 0 then alpha = 0 end
    else
      local score = -search(game, cfg.depth - 1, -INFINITY,
        -alpha + cfg.window, 1, cfg.quiescence)
      game:_undoMove()
      scored[#scored + 1] =
        { m = m, score = score, exact = score > alpha - cfg.window }
      if score > alpha then alpha = score end
    end
  end

  local best = -INFINITY
  for _, s in ipairs(scored) do
    if s.score > best then best = s.score end
  end
  for _, s in ipairs(scored) do
    if not s.exact and s.score >= best - cfg.window then
      game:_makeMove(s.m)
      s.score = -search(game, cfg.depth - 1, -INFINITY, INFINITY, 1,
        cfg.quiescence)
      game:_undoMove()
    end
  end
  local candidates = {}
  for _, s in ipairs(scored) do
    if s.score >= best - cfg.window then candidates[#candidates + 1] = s end
  end
  local pick = candidates[math.floor(rng() * #candidates) + 1]
  return {
    from = indexToSquare(pick.m.from), to = indexToSquare(pick.m.to),
    promotion = pick.m.promotion, score = pick.score,
  }
end

return {
  LEVELS = LEVELS, PIECE_VALUES = PIECE_VALUES,
  evaluate = evaluate, findBestMove = findBestMove,
}
