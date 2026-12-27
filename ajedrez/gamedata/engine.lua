-- Motor de ajedrez: estado del tablero, generación de movimientos legales
-- y detección de fin de partida.
--
-- Traducción a Lua del motor de Chess de Puter (HeyPuter/everything,
-- src/chess/src/engine/chess.js), licencia MIT, Copyright (c) 2026 Puter
-- Technologies Inc. Ver LICENSE.md. La lógica es la misma; cambia el lenguaje.
--
-- Tablero: tabla plana de 64 casillas indexadas 0..63, donde 0 es a8 y 63
-- es h1 (fila 8 a fila 1, columnas a..h). Piezas como un carácter:
-- mayúsculas blancas ("PNBRQK"), minúsculas negras ("pnbrqk"), nil vacío.
-- Los métodos con guion bajo operan con movimientos internos (índices
-- numéricos) y los comparte la búsqueda de la IA; la API pública habla
-- casillas algebraicas ("e4") y movimientos detallados.

local Chess = {}
Chess.__index = Chess

local WHITE, BLACK = "w", "b"
local START_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local FILES = "abcdefgh"

local KNIGHT_DELTAS = { {1,2},{2,1},{2,-1},{1,-2},{-1,-2},{-2,-1},{-2,1},{-1,2} }
local KING_DELTAS = { {1,0},{1,1},{0,1},{-1,1},{-1,0},{-1,-1},{0,-1},{1,-1} }
local BISHOP_DIRS = { {1,1},{1,-1},{-1,1},{-1,-1} }
local ROOK_DIRS = { {1,0},{-1,0},{0,1},{0,-1} }
local QUEEN_DIRS = { {1,1},{1,-1},{-1,1},{-1,-1},{1,0},{-1,0},{0,1},{0,-1} }

local C_WK, C_WQ, C_BK, C_BQ = 1, 2, 4, 8
local CASTLE_MASK = {}
for i = 0, 63 do CASTLE_MASK[i] = 15 end
CASTLE_MASK[0] = 15 - C_BQ          -- a8
CASTLE_MASK[4] = 15 - C_BK - C_BQ   -- e8
CASTLE_MASK[7] = 15 - C_BK          -- h8
CASTLE_MASK[56] = 15 - C_WQ         -- a1
CASTLE_MASK[60] = 15 - C_WK - C_WQ  -- e1
CASTLE_MASK[63] = 15 - C_WK         -- h1

-- AND de bits aritmético (valores 0..15), portable Lua 5.1/LuaJIT.
local function band(a, b)
  local r, bit = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + bit end
    a = math.floor(a / 2); b = math.floor(b / 2); bit = bit * 2
  end
  return r
end

local function squareToIndex(square)
  local file = square:byte(1) - 97
  local rank = square:byte(2) - 49
  if file < 0 or file > 7 or rank < 0 or rank > 7 then
    error("Invalid square: " .. square)
  end
  return (7 - rank) * 8 + file
end

local function indexToSquare(index)
  local f = index % 8
  return FILES:sub(f + 1, f + 1) .. (8 - math.floor(index / 8))
end

local function colorOf(piece)
  return piece:byte(1) < 97 and WHITE or BLACK
end

local function typeOf(piece) return piece:lower() end
local function otherColor(color) return color == WHITE and BLACK or WHITE end

function Chess.new(fen)
  local self = setmetatable({}, Chess)
  self:load(fen or START_FEN)
  return self
end

function Chess:load(fen)
  local fields = {}
  for w in fen:gmatch("%S+") do fields[#fields + 1] = w end
  if #fields < 4 then error('Invalid FEN: expected at least 4 fields in "' .. fen .. '"') end
  local placement, turn, castling, ep = fields[1], fields[2], fields[3], fields[4]
  local halfmove, fullmove = fields[5] or "0", fields[6] or "1"

  local board = {}
  local ranks = {}
  for r in (placement .. "/"):gmatch("([^/]*)/") do ranks[#ranks + 1] = r end
  if #ranks ~= 8 then error('Invalid FEN: expected 8 ranks in "' .. placement .. '"') end
  local kw, kb = -1, -1
  for r = 0, 7 do
    local f = 0
    local rank = ranks[r + 1]
    for i = 1, #rank do
      local ch = rank:sub(i, i)
      if ch >= "1" and ch <= "8" then
        f = f + ch:byte(1) - 48
      elseif ("pnbrqkPNBRQK"):find(ch, 1, true) then
        if f > 7 then error('Invalid FEN: rank overflow in "' .. rank .. '"') end
        local idx = r * 8 + f
        board[idx] = ch
        if ch == "K" then kw = idx end
        if ch == "k" then kb = idx end
        f = f + 1
      else
        error('Invalid FEN: bad character "' .. ch .. '"')
      end
    end
    if f ~= 8 then error('Invalid FEN: rank "' .. rank .. '" does not fill 8 files') end
  end
  if kw == -1 or kb == -1 then error("Invalid FEN: both kings must be on the board") end
  if turn ~= WHITE and turn ~= BLACK then
    error('Invalid FEN: bad side to move "' .. turn .. '"')
  end

  local castleBits = 0
  if castling ~= "-" then
    local bits = { K = C_WK, Q = C_WQ, k = C_BK, q = C_BQ }
    for i = 1, #castling do
      local bit = bits[castling:sub(i, i)]
      if not bit then error('Invalid FEN: bad castling "' .. castling .. '"') end
      if band(castleBits, bit) == 0 then castleBits = castleBits + bit end
    end
  end

  self._board = board
  self._turn = turn
  self._castling = castleBits
  self._ep = ep == "-" and -1 or squareToIndex(ep)
  self._halfmove = tonumber(halfmove)
  self._fullmove = tonumber(fullmove)
  self._kw, self._kb = kw, kb
  self._history = {}
  self._log = {}
  self._positionCounts = { [self:_positionKey()] = 1 }
end

function Chess:reset() self:load(START_FEN) end

function Chess:fen()
  local placement = ""
  for r = 0, 7 do
    local empty = 0
    for f = 0, 7 do
      local piece = self._board[r * 8 + f]
      if piece == nil then
        empty = empty + 1
      else
        if empty > 0 then placement = placement .. empty end
        empty = 0
        placement = placement .. piece
      end
    end
    if empty > 0 then placement = placement .. empty end
    if r < 7 then placement = placement .. "/" end
  end
  local castling = ""
  if band(self._castling, C_WK) ~= 0 then castling = castling .. "K" end
  if band(self._castling, C_WQ) ~= 0 then castling = castling .. "Q" end
  if band(self._castling, C_BK) ~= 0 then castling = castling .. "k" end
  if band(self._castling, C_BQ) ~= 0 then castling = castling .. "q" end
  local ep = self._ep == -1 and "-" or indexToSquare(self._ep)
  return table.concat({ placement, self._turn, castling ~= "" and castling or "-",
    ep, self._halfmove, self._fullmove }, " ")
end

function Chess:turn() return self._turn end
function Chess:get(square) return self._board[squareToIndex(square)] end
function Chess:kingSquare(color)
  return indexToSquare(color == WHITE and self._kw or self._kb)
end
function Chess:moveNumber() return self._fullmove end
function Chess:history()
  local out = {}
  for i, m in ipairs(self._log) do out[i] = m end
  return out
end
function Chess:lastMove() return self._log[#self._log] end

function Chess:_pushPawnMoves(moves, from, to, piece, color, captured)
  local promoRow = color == WHITE and 0 or 7
  if math.floor(to / 8) == promoRow then
    local flags = captured and "cp" or "p"
    for _, promotion in ipairs({ "q", "r", "b", "n" }) do
      moves[#moves + 1] = { from = from, to = to, piece = piece, color = color,
        flags = flags, captured = captured, promotion = promotion }
    end
  else
    moves[#moves + 1] = { from = from, to = to, piece = piece, color = color,
      flags = captured and "c" or "n", captured = captured, promotion = nil }
  end
end

function Chess:_castlingMoves(moves, color, from)
  local home = color == WHITE and 60 or 4
  if from ~= home then return end
  local board = self._board
  local enemy = otherColor(color)
  local rook = color == WHITE and "R" or "r"
  local kBit = color == WHITE and C_WK or C_BK
  local qBit = color == WHITE and C_WQ or C_BQ
  if band(self._castling, kBit) ~= 0
    and board[home + 1] == nil and board[home + 2] == nil
    and board[home + 3] == rook
    and not self:_attacked(home, enemy)
    and not self:_attacked(home + 1, enemy)
    and not self:_attacked(home + 2, enemy) then
    moves[#moves + 1] = { from = from, to = home + 2, piece = board[from],
      color = color, flags = "k", captured = nil, promotion = nil }
  end
  if band(self._castling, qBit) ~= 0
    and board[home - 1] == nil and board[home - 2] == nil
    and board[home - 3] == nil and board[home - 4] == rook
    and not self:_attacked(home, enemy)
    and not self:_attacked(home - 1, enemy)
    and not self:_attacked(home - 2, enemy) then
    moves[#moves + 1] = { from = from, to = home - 2, piece = board[from],
      color = color, flags = "q", captured = nil, promotion = nil }
  end
end

function Chess:_pseudoMoves(color)
  color = color or self._turn
  local moves = {}
  local board = self._board
  for from = 0, 63 do
    local piece = board[from]
    if piece ~= nil and colorOf(piece) == color then
      local type = typeOf(piece)
      local f, r = from % 8, math.floor(from / 8)
      if type == "p" then
        local dir = color == WHITE and -1 or 1
        local startRow = color == WHITE and 6 or 1
        local one = from + dir * 8
        if board[one] == nil then
          self:_pushPawnMoves(moves, from, one, piece, color, nil)
          local two = from + dir * 16
          if r == startRow and board[two] == nil then
            moves[#moves + 1] = { from = from, to = two, piece = piece,
              color = color, flags = "b", captured = nil, promotion = nil }
          end
        end
        for _, df in ipairs({ -1, 1 }) do
          local tf = f + df
          if tf >= 0 and tf <= 7 then
            local to = one + df
            local target = board[to]
            if target ~= nil and colorOf(target) ~= color then
              self:_pushPawnMoves(moves, from, to, piece, color, target)
            elseif to == self._ep then
              moves[#moves + 1] = { from = from, to = to, piece = piece,
                color = color, flags = "e",
                captured = color == WHITE and "p" or "P", promotion = nil }
            end
          end
        end
      elseif type == "n" or type == "k" then
        local deltas = type == "n" and KNIGHT_DELTAS or KING_DELTAS
        for _, d in ipairs(deltas) do
          local tf, tr = f + d[1], r + d[2]
          if tf >= 0 and tf <= 7 and tr >= 0 and tr <= 7 then
            local to = tr * 8 + tf
            local target = board[to]
            if target == nil then
              moves[#moves + 1] = { from = from, to = to, piece = piece,
                color = color, flags = "n", captured = nil, promotion = nil }
            elseif colorOf(target) ~= color then
              moves[#moves + 1] = { from = from, to = to, piece = piece,
                color = color, flags = "c", captured = target, promotion = nil }
            end
          end
        end
        if type == "k" then self:_castlingMoves(moves, color, from) end
      else
        local dirs = type == "b" and BISHOP_DIRS
          or type == "r" and ROOK_DIRS or QUEEN_DIRS
        for _, d in ipairs(dirs) do
          local tf, tr = f + d[1], r + d[2]
          while tf >= 0 and tf <= 7 and tr >= 0 and tr <= 7 do
            local to = tr * 8 + tf
            local target = board[to]
            if target == nil then
              moves[#moves + 1] = { from = from, to = to, piece = piece,
                color = color, flags = "n", captured = nil, promotion = nil }
            else
              if colorOf(target) ~= color then
                moves[#moves + 1] = { from = from, to = to, piece = piece,
                  color = color, flags = "c", captured = target, promotion = nil }
              end
              break
            end
            tf, tr = tf + d[1], tr + d[2]
          end
        end
      end
    end
  end
  return moves
end

function Chess:_attacked(square, by)
  local board = self._board
  local f, r = square % 8, math.floor(square / 8)
  local pawnRow = by == WHITE and r + 1 or r - 1
  if pawnRow >= 0 and pawnRow <= 7 then
    local pawn = by == WHITE and "P" or "p"
    if f > 0 and board[pawnRow * 8 + f - 1] == pawn then return true end
    if f < 7 and board[pawnRow * 8 + f + 1] == pawn then return true end
  end
  local knight = by == WHITE and "N" or "n"
  for _, d in ipairs(KNIGHT_DELTAS) do
    local tf, tr = f + d[1], r + d[2]
    if tf >= 0 and tf <= 7 and tr >= 0 and tr <= 7
      and board[tr * 8 + tf] == knight then return true end
  end
  local king = by == WHITE and "K" or "k"
  for _, d in ipairs(KING_DELTAS) do
    local tf, tr = f + d[1], r + d[2]
    if tf >= 0 and tf <= 7 and tr >= 0 and tr <= 7
      and board[tr * 8 + tf] == king then return true end
  end
  local rook = by == WHITE and "R" or "r"
  local bishop = by == WHITE and "B" or "b"
  local queen = by == WHITE and "Q" or "q"
  for _, d in ipairs(ROOK_DIRS) do
    local tf, tr = f + d[1], r + d[2]
    while tf >= 0 and tf <= 7 and tr >= 0 and tr <= 7 do
      local target = board[tr * 8 + tf]
      if target ~= nil then
        if target == rook or target == queen then return true end
        break
      end
      tf, tr = tf + d[1], tr + d[2]
    end
  end
  for _, d in ipairs(BISHOP_DIRS) do
    local tf, tr = f + d[1], r + d[2]
    while tf >= 0 and tf <= 7 and tr >= 0 and tr <= 7 do
      local target = board[tr * 8 + tf]
      if target ~= nil then
        if target == bishop or target == queen then return true end
        break
      end
      tf, tr = tf + d[1], tr + d[2]
    end
  end
  return false
end

function Chess:_kingAttacked(color)
  local kingIdx = color == WHITE and self._kw or self._kb
  return self:_attacked(kingIdx, otherColor(color))
end

function Chess:_makeMove(m)
  local us = m.color
  self._history[#self._history + 1] = {
    m = m, castling = self._castling, ep = self._ep,
    halfmove = self._halfmove, kw = self._kw, kb = self._kb,
  }
  local board = self._board
  board[m.from] = nil
  board[m.to] = m.promotion
    and (us == WHITE and m.promotion:upper() or m.promotion) or m.piece
  if m.flags == "e" then
    board[us == WHITE and m.to + 8 or m.to - 8] = nil
  elseif m.flags == "k" then
    board[m.to - 1] = board[m.to + 1]
    board[m.to + 1] = nil
  elseif m.flags == "q" then
    board[m.to + 1] = board[m.to - 2]
    board[m.to - 2] = nil
  end
  if m.piece == "K" then self._kw = m.to
  elseif m.piece == "k" then self._kb = m.to end
  self._castling = band(self._castling, band(CASTLE_MASK[m.from], CASTLE_MASK[m.to]))
  self._ep = m.flags == "b" and math.floor((m.from + m.to) / 2) or -1
  self._halfmove = (typeOf(m.piece) == "p" or m.captured)
    and 0 or self._halfmove + 1
  if us == BLACK then self._fullmove = self._fullmove + 1 end
  self._turn = otherColor(us)
end

function Chess:_undoMove()
  local entry = table.remove(self._history)
  if not entry then return nil end
  local m = entry.m
  self._castling, self._ep, self._halfmove = entry.castling, entry.ep, entry.halfmove
  self._kw, self._kb = entry.kw, entry.kb
  self._turn = m.color
  if m.color == BLACK then self._fullmove = self._fullmove - 1 end
  local board = self._board
  board[m.from] = m.piece
  board[m.to] = nil
  if m.flags == "e" then
    board[m.color == WHITE and m.to + 8 or m.to - 8] = m.captured
  elseif m.captured then
    board[m.to] = m.captured
  end
  if m.flags == "k" then
    board[m.to + 1] = board[m.to - 1]
    board[m.to - 1] = nil
  elseif m.flags == "q" then
    board[m.to - 2] = board[m.to + 1]
    board[m.to + 1] = nil
  end
  return m
end

function Chess:_legalMoves()
  local us = self._turn
  local legal = {}
  for _, m in ipairs(self:_pseudoMoves(us)) do
    self:_makeMove(m)
    if not self:_kingAttacked(us) then legal[#legal + 1] = m end
    self:_undoMove()
  end
  return legal
end

function Chess:_verbose(m)
  return {
    color = m.color, piece = m.piece,
    from = indexToSquare(m.from), to = indexToSquare(m.to),
    flags = m.flags, captured = m.captured, promotion = m.promotion,
  }
end

function Chess:moves(square)
  local fromIdx = square == nil and -1 or squareToIndex(square)
  local result = {}
  for _, m in ipairs(self:_legalMoves()) do
    if fromIdx == -1 or m.from == fromIdx then
      result[#result + 1] = self:_verbose(m)
    end
  end
  return result
end

function Chess:_moveToSan(m, legalMoves)
  local san
  if m.flags == "k" then
    san = "O-O"
  elseif m.flags == "q" then
    san = "O-O-O"
  elseif typeOf(m.piece) == "p" then
    if m.captured then
      local f = m.from % 8
      san = FILES:sub(f + 1, f + 1) .. "x" .. indexToSquare(m.to)
    else
      san = indexToSquare(m.to)
    end
    if m.promotion then san = san .. "=" .. m.promotion:upper() end
  else
    local disambiguator = ""
    local rivals = {}
    for _, o in ipairs(legalMoves) do
      if o ~= m and o.piece == m.piece and o.to == m.to and o.from ~= m.from then
        rivals[#rivals + 1] = o
      end
    end
    if #rivals > 0 then
      local sameFile, sameRank = false, false
      for _, o in ipairs(rivals) do
        if o.from % 8 == m.from % 8 then sameFile = true end
        if math.floor(o.from / 8) == math.floor(m.from / 8) then sameRank = true end
      end
      if not sameFile then
        local f = m.from % 8
        disambiguator = FILES:sub(f + 1, f + 1)
      elseif not sameRank then
        disambiguator = tostring(8 - math.floor(m.from / 8))
      else
        disambiguator = indexToSquare(m.from)
      end
    end
    san = m.piece:upper() .. disambiguator
      .. (m.captured and "x" or "") .. indexToSquare(m.to)
  end
  self:_makeMove(m)
  if self:_kingAttacked(self._turn) then
    san = san .. (#self:_legalMoves() == 0 and "#" or "+")
  end
  self:_undoMove()
  return san
end

function Chess:move(from, to, promotion)
  promotion = promotion or "q"
  local fromIdx, toIdx = squareToIndex(from), squareToIndex(to)
  local legal = self:_legalMoves()
  local found = nil
  for _, o in ipairs(legal) do
    if o.from == fromIdx and o.to == toIdx
      and (o.promotion == nil or o.promotion == promotion) then
      found = o
      break
    end
  end
  if not found then return nil end
  local san = self:_moveToSan(found, legal)
  self:_makeMove(found)
  local key = self:_positionKey()
  self._positionCounts[key] = (self._positionCounts[key] or 0) + 1
  local verbose = self:_verbose(found)
  verbose.san = san
  self._log[#self._log + 1] = verbose
  return verbose
end

function Chess:undo()
  if #self._log == 0 then return nil end
  local key = self:_positionKey()
  local count = self._positionCounts[key]
  if count and count > 1 then
    self._positionCounts[key] = count - 1
  else
    self._positionCounts[key] = nil
  end
  self:_undoMove()
  return table.remove(self._log)
end

function Chess:_positionKey()
  local parts = {}
  for w in self:fen():gmatch("%S+") do parts[#parts + 1] = w end
  local ep = "-"
  if self._ep ~= -1 then
    for _, m in ipairs(self:_legalMoves()) do
      if m.flags == "e" then ep = parts[4]; break end
    end
  end
  return parts[1] .. " " .. parts[2] .. " " .. parts[3] .. " " .. ep
end

function Chess:inCheck() return self:_kingAttacked(self._turn) end
function Chess:isCheckmate()
  return self:inCheck() and #self:_legalMoves() == 0
end
function Chess:isStalemate()
  return not self:inCheck() and #self:_legalMoves() == 0
end

function Chess:isInsufficientMaterial()
  local minors = {}
  local bishopsOnly = true
  for i = 0, 63 do
    local piece = self._board[i]
    if piece ~= nil then
      local type = typeOf(piece)
      if type == "p" or type == "r" or type == "q" then return false end
      if type ~= "k" then
        minors[#minors + 1] = i
        if type == "n" then bishopsOnly = false end
      end
    end
  end
  if #minors <= 1 then return true end
  if not bishopsOnly then return false end
  local function shade(i) return (i % 8 + math.floor(i / 8)) % 2 end
  for _, i in ipairs(minors) do
    if shade(i) ~= shade(minors[1]) then return false end
  end
  return true
end

function Chess:isThreefoldRepetition()
  return (self._positionCounts[self:_positionKey()] or 0) >= 3
end

function Chess:hasMatingMaterial(color)
  local minors = 0
  for i = 0, 63 do
    local piece = self._board[i]
    if piece ~= nil and colorOf(piece) == color then
      local type = typeOf(piece)
      if type == "n" or type == "b" then
        minors = minors + 1
      elseif type ~= "k" then
        return true
      end
    end
  end
  return minors > 1
end

function Chess:isFiftyMoveRule() return self._halfmove >= 100 end

function Chess:isDraw()
  if self:isCheckmate() then return false end
  return self:isStalemate() or self:isInsufficientMaterial()
    or self:isFiftyMoveRule() or self:isThreefoldRepetition()
end

function Chess:isGameOver() return self:isCheckmate() or self:isDraw() end

function Chess:status()
  local check = self:inCheck()
  local hasMoves = #self:_legalMoves() > 0
  if not hasMoves and check then
    return { over = true, result = self._turn == WHITE and "0-1" or "1-0",
      reason = "checkmate", check = check, turn = self._turn }
  end
  local reason = nil
  if not hasMoves then reason = "stalemate"
  elseif self:isInsufficientMaterial() then reason = "insufficient material"
  elseif self:isFiftyMoveRule() then reason = "fifty-move rule"
  elseif self:isThreefoldRepetition() then reason = "threefold repetition" end
  if reason then
    return { over = true, result = "1/2-1/2", reason = reason,
      check = check, turn = self._turn }
  end
  return { over = false, result = nil, reason = nil, check = check, turn = self._turn }
end

local function perft(game, depth)
  if depth == 0 then return 1 end
  local nodes = 0
  for _, m in ipairs(game:_pseudoMoves(game._turn)) do
    game:_makeMove(m)
    if not game:_kingAttacked(m.color) then
      nodes = nodes + (depth == 1 and 1 or perft(game, depth - 1))
    end
    game:_undoMove()
  end
  return nodes
end

return {
  Chess = Chess, WHITE = WHITE, BLACK = BLACK, START_FEN = START_FEN,
  squareToIndex = squareToIndex, indexToSquare = indexToSquare,
  colorOf = colorOf, typeOf = typeOf, perft = perft,
}
