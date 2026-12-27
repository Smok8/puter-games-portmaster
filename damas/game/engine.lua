-- Motor de damas inglesas traducido a Lua desde Checkers de HeyPuter
-- (HeyPuter/everything, MIT, © Puter Technologies Inc.).
-- Original: src/checkers/src/engine/checkers.js + geometry.js.
-- Invariante del original: solo turnos completos; un salto múltiple es
-- una jugada con camino completo, nunca parcial.
local M = {}
M.START_FEN = "B:W21,22,23,24,25,26,27,28,29,30,31,32:B1,2,3,4,5,6,7,8,9,10,11,12"
-- Españolas: mismas 32 casillas en abstracto (el tablero oficial va en
-- espejo, no cambia las reglas), pero salen blancas.
M.START_FEN_ES = "W:W21,22,23,24,25,26,27,28,29,30,31,32:B1,2,3,4,5,6,7,8,9,10,11,12"
function M.colorOf(p) return (p == "b" or p == "B") and "b" or "w" end
function M.isKing(p) return p == "B" or p == "W" end
-- Geometría: casillas oscuras 1-32, fila 0 arriba (negras 1-12 avanzan
-- a números mayores; blancas 29-32). Direcciones 0..3.
local DELTAS = { {-1,-1}, {-1,1}, {1,-1}, {1,1} }
local DIRS_BLACK, DIRS_WHITE, DIRS_KING = {3,4}, {1,2}, {1,2,3,4}
local CROWN_ROW = { b = 7, w = 0 }
function M.squareToRowCol(n)
  local row = math.floor((n - 1) / 4)
  local idx = (n - 1) % 4
  return row, idx * 2 + (row % 2 == 0 and 1 or 0)
end
function M.rowColToSquare(row, col)
  if row < 0 or row > 7 or col < 0 or col > 7 then return 0 end
  if (row + col) % 2 == 0 then return 0 end
  return row * 4 + math.floor(col / 2) + 1
end
local function isCrowning(n, color)
  local row = M.squareToRowCol(n)
  return row == CROWN_ROW[color]
end
local STEPS, JUMPS = {}, {}
for n = 1, 32 do
  local row, col = M.squareToRowCol(n)
  STEPS[n], JUMPS[n] = {}, {}
  for d = 1, 4 do
    local dr, dc = DELTAS[d][1], DELTAS[d][2]
    STEPS[n][d] = M.rowColToSquare(row + dr, col + dc)
    local over = STEPS[n][d]
    local land = M.rowColToSquare(row + dr * 2, col + dc * 2)
    JUMPS[n][d] = (over ~= 0 and land ~= 0) and { over = over, land = land } or nil
  end
end

local Checkers = {}
Checkers.__index = Checkers
M.Checkers = Checkers

function Checkers.new(fen, variant)
  local self = setmetatable({}, Checkers)
  self.variant = variant == "espanola" and "espanola" or "inglesa"
  self:load(fen or (self.variant == "espanola" and M.START_FEN_ES or M.START_FEN))
  return self
end

function Checkers:load(fen)
  local parts = {}
  for p in (tostring(fen) .. ":"):gmatch("([^:]*):") do parts[#parts+1] = p end
  assert(#parts == 3, "Bad FEN: " .. tostring(fen))
  local turn = parts[1]:upper()
  assert(turn == "B" or turn == "W", "Bad FEN side")
  local board = {}
  for gi = 2, 3 do
    local group = parts[gi]
    local color = group:sub(1,1):upper()
    assert(color == "B" or color == "W", "Bad FEN group")
    local body = group:sub(2)
    if body ~= "" then
      for entry in (body .. ","):gmatch("([^,]*),") do
        local king = entry:sub(1,1):upper() == "K"
        local num = tonumber(king and entry:sub(2) or entry)
        assert(num and num >= 1 and num <= 32, "Bad FEN square")
        local letter = color == "B" and "b" or "w"
        board[num] = king and letter:upper() or letter
      end
    end
  end
  self._board = board
  self._turn = turn == "B" and "b" or "w"
  self._history = {}
  self._quietPlies = 0
  self._positions = {}
  self:_countPosition()
end

function Checkers:reset() self:load(self.variant == "espanola" and M.START_FEN_ES or M.START_FEN) end

function Checkers:fen()
  local function group(color)
    local sq = {}
    for n = 1, 32 do
      local p = self._board[n]
      if p and M.colorOf(p) == color then
        sq[#sq+1] = M.isKing(p) and ("K" .. n) or tostring(n)
      end
    end
    return (color == "w" and "W" or "B") .. table.concat(sq, ",")
  end
  return (self._turn == "b" and "B" or "W") .. ":" .. group("w") .. ":" .. group("b")
end

function Checkers:turn() return self._turn end
function Checkers:get(sq) return self._board[sq] end
function Checkers:boardCopy()
  local b = {}
  for n = 1, 32 do b[n] = self._board[n] end
  return b
end

local function dirsFor(piece)
  if M.isKing(piece) then return DIRS_KING end
  return M.colorOf(piece) == "b" and DIRS_BLACK or DIRS_WHITE
end

local function buildMove(color, path, captured, crowned)
  local p = {}
  for i, v in ipairs(path) do p[i] = v end
  local c = {}
  for i, v in ipairs(captured) do c[i] = v end
  return { color = color, path = p, captured = c, crowned = crowned,
    pdn = table.concat(p, #c > 0 and "x" or "-") }
end

function Checkers:_collectJumps(from, piece, path, captured, out)
  local color = M.colorOf(piece)
  for _, dir in ipairs(dirsFor(piece)) do
    local jump = JUMPS[from][dir]
    if jump then
      local target = self._board[jump.over]
      if target and M.colorOf(target) ~= color and not self._board[jump.land] then
        local crowns = not M.isKing(piece) and isCrowning(jump.land, color)
        self._board[jump.over] = nil
        local origin = self._board[from]
        self._board[from] = nil
        path[#path+1] = jump.land
        captured[#captured+1] = jump.over
        if crowns then
          out[#out+1] = buildMove(color, path, captured, true)
        else
          local before = #out
          self:_collectJumps(jump.land, piece, path, captured, out)
          if #out == before then
            out[#out+1] = buildMove(color, path, captured, false)
          end
        end
        path[#path] = nil
        captured[#captured] = nil
        self._board[from] = origin
        self._board[jump.over] = target
      end
    end
  end
end


-- Damas españolas: dama voladora, peón captura solo hacia delante,
-- capturadas quedan en el tablero hasta el fin (no se saltan dos veces
-- ni se atraviesan), ley de cantidad y luego de calidad.
function Checkers:_collectJumpsEs(from, piece, path, captured, capturedSet, out)
  local color = M.colorOf(piece)
  local king = M.isKing(piece)
  local dirs = king and DIRS_KING or dirsFor(piece)
  local row, col = M.squareToRowCol(from)
  local found = false
  for _, dir in ipairs(dirs) do
    local dr, dc = DELTAS[dir][1], DELTAS[dir][2]
    if king then
      local r, c = row + dr, col + dc
      local over = nil
      while true do
        local sq = M.rowColToSquare(r, c)
        if sq == 0 then break end
        local p = self._board[sq]
        if not over then
          if p then
            if M.colorOf(p) ~= color and not capturedSet[sq] then
              over = sq
            else break end
          end
        else
          if p then break end
          -- Aterrizaje posible tras la capturada.
          found = true
          path[#path+1] = sq
          captured[#captured+1] = over
          capturedSet[over] = true
          local before = #out
          self:_collectJumpsEs(sq, piece, path, captured, capturedSet, out)
          if #out == before then
            out[#out+1] = buildMove(color, path, captured, false)
          end
          capturedSet[over] = nil
          captured[#captured] = nil
          path[#path] = nil
        end
        r, c = r + dr, c + dc
      end
    else
      local jump = JUMPS[from][dir]
      if jump then
        local target = self._board[jump.over]
        if target and M.colorOf(target) ~= color
            and not capturedSet[jump.over] and not self._board[jump.land] then
          found = true
          local crowns = isCrowning(jump.land, color)
          path[#path+1] = jump.land
          captured[#captured+1] = jump.over
          capturedSet[jump.over] = true
          if crowns then
            out[#out+1] = buildMove(color, path, captured, true)
          else
            local before = #out
            self:_collectJumpsEs(jump.land, piece, path, captured, capturedSet, out)
            if #out == before then
              out[#out+1] = buildMove(color, path, captured, false)
            end
          end
          capturedSet[jump.over] = nil
          captured[#captured] = nil
          path[#path] = nil
        end
      end
    end
  end
  return found
end

function Checkers:_movesEs(square)
  local color = self._turn
  local jumps = {}
  for from = 1, 32 do
    local piece = self._board[from]
    if piece and M.colorOf(piece) == color then
      local origin = self._board[from]
      self._board[from] = nil
      self:_collectJumpsEs(from, piece, {from}, {}, {}, jumps)
      self._board[from] = origin
    end
  end
  local all = jumps
  if #all > 0 then
    -- Ley de la cantidad y de la calidad.
    local bestN, bestK = -1, -1
    for _, m in ipairs(all) do
      local kings = 0
      for _, sq in ipairs(m.captured) do
        if M.isKing(self._board[sq]) then kings = kings + 1 end
      end
      m._kings = kings
      if #m.captured > bestN or (#m.captured == bestN and kings > bestK) then
        bestN, bestK = #m.captured, kings
      end
    end
    local filtered = {}
    for _, m in ipairs(all) do
      if #m.captured == bestN and m._kings == bestK then
        filtered[#filtered+1] = m
      end
    end
    all = filtered
  else
    all = {}
    for from = 1, 32 do
      local piece = self._board[from]
      if piece and M.colorOf(piece) == color then
        local row, col = M.squareToRowCol(from)
        if M.isKing(piece) then
          for dir = 1, 4 do
            local dr, dc = DELTAS[dir][1], DELTAS[dir][2]
            local r, c = row + dr, col + dc
            while true do
              local sq = M.rowColToSquare(r, c)
              if sq == 0 or self._board[sq] then break end
              all[#all+1] = buildMove(color, {from, sq}, {}, false)
              r, c = r + dr, c + dc
            end
          end
        else
          for _, dir in ipairs(dirsFor(piece)) do
            local to = STEPS[from][dir]
            if to ~= 0 and not self._board[to] then
              all[#all+1] = buildMove(color, {from, to}, {},
                isCrowning(to, color))
            end
          end
        end
      end
    end
  end
  if square == nil then return all end
  local out = {}
  for _, m in ipairs(all) do
    if m.path[1] == square then out[#out+1] = m end
  end
  return out
end

function Checkers:moves(square)
  if self.variant == "espanola" then return self:_movesEs(square) end
  local color = self._turn
  local jumps = {}
  for from = 1, 32 do
    local piece = self._board[from]
    if piece and M.colorOf(piece) == color then
      self:_collectJumps(from, piece, {from}, {}, jumps)
    end
  end
  local all = jumps
  if #all == 0 then
    all = {}
    for from = 1, 32 do
      local piece = self._board[from]
      if piece and M.colorOf(piece) == color then
        for _, dir in ipairs(dirsFor(piece)) do
          local to = STEPS[from][dir]
          if to ~= 0 and not self._board[to] then
            all[#all+1] = buildMove(color, {from, to}, {},
              not M.isKing(piece) and isCrowning(to, color))
          end
        end
      end
    end
  end
  if square == nil then return all end
  local out = {}
  for _, m in ipairs(all) do
    if m.path[1] == square then out[#out+1] = m end
  end
  return out
end

function Checkers:mustCapture()
  if self.variant == "espanola" then
    local ms = self:_movesEs()
    return #ms > 0 and #ms[1].captured > 0
  end
  local color = self._turn
  for from = 1, 32 do
    local piece = self._board[from]
    if piece and M.colorOf(piece) == color then
      for _, dir in ipairs(dirsFor(piece)) do
        local jump = JUMPS[from][dir]
        if jump then
          local target = self._board[jump.over]
          if target and M.colorOf(target) ~= color
              and not self._board[jump.land] then
            return true
          end
        end
      end
    end
  end
  return false
end

function Checkers:move(path)
  if type(path) ~= "table" or #path < 2 then return nil end
  local legal = nil
  for _, m in ipairs(self:moves()) do
    if #m.path == #path then
      local same = true
      for i = 1, #path do if m.path[i] ~= path[i] then same = false break end end
      if same then legal = m break end
    end
  end
  if not legal then return nil end
  local from, to = legal.path[1], legal.path[#legal.path]
  local piece = self._board[from]
  local taken = {}
  for i, sq in ipairs(legal.captured) do taken[i] = self._board[sq] end
  local undo = { move = legal, piece = piece, taken = taken,
    quietPlies = self._quietPlies }
  self._board[from] = nil
  for _, sq in ipairs(legal.captured) do self._board[sq] = nil end
  self._board[to] = legal.crowned and piece:upper() or piece
  if #legal.captured > 0 or not M.isKing(piece) then
    self._quietPlies = 0
  else
    self._quietPlies = self._quietPlies + 1
  end
  self._turn = self._turn == "b" and "w" or "b"
  self._history[#self._history+1] = undo
  self:_countPosition()
  return legal
end

function Checkers:undo()
  local undo = table.remove(self._history)
  if not undo then return nil end
  self:_discountPosition()
  local mv = undo.move
  self._board[mv.path[#mv.path]] = nil
  self._board[mv.path[1]] = undo.piece
  for i, sq in ipairs(mv.captured) do self._board[sq] = undo.taken[i] end
  self._quietPlies = undo.quietPlies
  self._turn = mv.color
  return mv
end

function Checkers:history()
  local out = {}
  for i, e in ipairs(self._history) do out[i] = e.move end
  return out
end
function Checkers:lastMove()
  local e = self._history[#self._history]
  return e and e.move or nil
end

function Checkers:preview(path)
  local board = self:boardCopy()
  if type(path) ~= "table" or #path < 2 then return board end
  local piece = board[path[1]]
  if not piece then return board end
  local color = M.colorOf(piece)
  board[path[1]] = nil
  local crowned = false
  for i = 2, #path do
    local from, to = path[i-1], path[i]
    local r1, c1 = M.squareToRowCol(from)
    local r2, c2 = M.squareToRowCol(to)
    local dr = r2 > r1 and 1 or -1
    local dc = c2 > c1 and 1 or -1
    local r, c = r1 + dr, c1 + dc
    while r ~= r2 and c ~= c2 do
      local sq = M.rowColToSquare(r, c)
      if sq ~= 0 and board[sq] and M.colorOf(board[sq]) ~= color then
        board[sq] = nil
      end
      r, c = r + dr, c + dc
    end
    if not M.isKing(piece) and isCrowning(to, color) then crowned = true end
  end
  board[path[#path]] = crowned and piece:upper() or piece
  return board
end

function Checkers:_positionKey()
  local t = { self._turn }
  for n = 1, 32 do t[#t+1] = self._board[n] or "-" end
  return table.concat(t)
end
function Checkers:_countPosition()
  local k = self:_positionKey()
  self._positions[k] = (self._positions[k] or 0) + 1
end
function Checkers:_discountPosition()
  local k = self:_positionKey()
  local c = self._positions[k] or 0
  if c <= 1 then self._positions[k] = nil else self._positions[k] = c - 1 end
end
function Checkers:isThreefold()
  return (self._positions[self:_positionKey()] or 0) >= 3
end
function Checkers:isFortyMove() return self._quietPlies >= 80 end
function Checkers:isDraw() return self:isThreefold() or self:isFortyMove() end

function Checkers:status()
  local turn = self._turn
  local mc = self:mustCapture()
  if self:isThreefold() then
    return { over = true, turn = turn, result = "1/2-1/2",
      reason = "threefold repetition", mustCapture = mc }
  end
  if self:isFortyMove() then
    return { over = true, turn = turn, result = "1/2-1/2",
      reason = "40-move rule", mustCapture = mc }
  end
  if #self:moves() == 0 then
    return { over = true, turn = turn,
      result = turn == "b" and "1-0" or "0-1",
      reason = "no moves", mustCapture = false }
  end
  return { over = false, turn = turn, result = "*", mustCapture = mc }
end

function M.perft(game, depth)
  if depth == 0 then return 1 end
  local moves = game:moves()
  if depth == 1 then return #moves end
  local nodes = 0
  for _, m in ipairs(moves) do
    game:move(m.path)
    nodes = nodes + M.perft(game, depth - 1)
    game:undo()
  end
  return nodes
end

return M
