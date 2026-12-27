-- IA traducida a Lua desde Checkers de HeyPuter (HeyPuter/everything, MIT):
-- negamax alfa-beta, quiescencia exacta por captura obligatoria y
-- ventana de aleatoriedad por nivel. Original src/engine/ai.js.
local engine = require("engine")
local M = {}
local WIN, INF = 100000, 1000000
M.MAN, M.KING = 100, 175
M.LEVELS = {
  easy = { depth = 2, window = 120 },
  medium = { depth = 6, window = 30 },
  hard = { depth = 8, window = 0 },
}
function M.evaluate(game)
  local score = 0
  for n = 1, 32 do
    local piece = game:get(n)
    if piece then
      local black = engine.colorOf(piece) == "b"
      local row, col = engine.squareToRowCol(n)
      local value = engine.isKing(piece) and (game.variant == "espanola" and 300 or M.KING) or M.MAN
      if not engine.isKing(piece) then
        value = value + (black and row or 7 - row) * 4
        if (black and row == 0) or (not black and row == 7) then
          value = value + 6
        end
      end
      value = value + ((col == 0 or col == 7) and -4 or 2)
      score = score + (black and value or -value)
    end
  end
  return score
end
local function sideScore(game)
  return game:turn() == "b" and M.evaluate(game) or -M.evaluate(game)
end
local function orderMoves(moves)
  table.sort(moves, function(a, b) return #a.captured > #b.captured end)
  return moves
end
local quiescence, search
quiescence = function(game, alpha, beta, ply)
  if not game:mustCapture() then
    if #game:moves() == 0 then return -WIN + ply end
    return sideScore(game)
  end
  local moves = game:moves()
  if #moves == 0 then return -WIN + ply end
  local best = -INF
  for _, m in ipairs(moves) do
    game:move(m.path)
    local score = -quiescence(game, -beta, -alpha, ply + 1)
    game:undo()
    if score > best then best = score end
    if score > alpha then alpha = score end
    if alpha >= beta then break end
  end
  return best
end
search = function(game, depth, alpha, beta, ply)
  local moves = orderMoves(game:moves())
  if #moves == 0 then return -WIN + ply end
  if game:isDraw() then return 0 end
  if depth == 0 then return quiescence(game, alpha, beta, ply) end
  local best = -INF
  for _, m in ipairs(moves) do
    game:move(m.path)
    local score = -search(game, depth - 1, -beta, -alpha, ply + 1)
    game:undo()
    if score > best then best = score end
    if score > alpha then alpha = score end
    if alpha >= beta then break end
  end
  return best
end
function M.findBestMove(game, level, rng)
  local cfg = type(level) == "string" and M.LEVELS[level] or level
  assert(cfg, "Unknown difficulty level: " .. tostring(level))
  rng = rng or math.random
  local rootMoves = orderMoves(game:moves())
  if #rootMoves == 0 then return nil end
  local scored, alpha = {}, -INF
  for _, m in ipairs(rootMoves) do
    game:move(m.path)
    local score = -search(game, cfg.depth - 1, -INF, -alpha + cfg.window, 1)
    game:undo()
    scored[#scored+1] = { move = m, score = score,
      exact = score > alpha - cfg.window }
    if score > alpha then alpha = score end
  end
  local best = -INF
  for _, s in ipairs(scored) do if s.score > best then best = s.score end end
  for _, s in ipairs(scored) do
    if not s.exact and s.score >= best - cfg.window then
      game:move(s.move.path)
      s.score = -search(game, cfg.depth - 1, -INF, INF, 1)
      game:undo()
    end
  end
  best = -INF
  for _, s in ipairs(scored) do if s.score > best then best = s.score end end
  local candidates = {}
  for _, s in ipairs(scored) do
    if s.score >= best - cfg.window then candidates[#candidates+1] = s end
  end
  return candidates[math.floor(rng() * #candidates) + 1].move
end
return M
