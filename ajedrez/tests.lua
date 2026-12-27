-- Tests del motor/IA adaptados de los upstream (tests/perft, fen, san,
-- rules, ai de HeyPuter/everything src/chess, MIT). Se ejecutan con
-- cualquier Lua: lua tests.lua  (desde la raíz del proyecto, con game/
-- en el path) o dentro de LÖVE vía harness.
package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local ai = require("ai")
local Chess, perft = engine.Chess, engine.perft

local pass, fail = 0, 0
local function eq(name, got, want)
  if got == want then
    pass = pass + 1
    print("PASS " .. name)
  else
    fail = fail + 1
    print("FAIL " .. name .. " got=" .. tostring(got)
      .. " want=" .. tostring(want))
  end
end

-- perft (valores de referencia chessprogramming.org, como upstream)
local function perftCase(name, fen, cases)
  local g = fen and Chess.new(fen) or Chess.new()
  for depth, want in pairs(cases) do
    eq("perft " .. name .. " d" .. depth, perft(g, depth), want)
  end
end
perftCase("start", nil, { [1] = 20, [2] = 400, [3] = 8902, [4] = 197281 })
perftCase("kiwipete",
  "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
  { [1] = 48, [2] = 2039, [3] = 97862 })
perftCase("pos3", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
  { [1] = 14, [2] = 191, [4] = 43238 })
perftCase("pos4",
  "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
  { [1] = 6, [3] = 9467 })
perftCase("pos5",
  "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
  { [1] = 44, [2] = 1486, [3] = 62379 })
do
  local g = Chess.new()
  local before = g:fen()
  perft(g, 3)
  eq("perft no altera la posición", g:fen(), before)
end

-- FEN
eq("fen inicial", Chess.new():fen(), engine.START_FEN)
for _, fen in ipairs({
  "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
  "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
  "rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2",
  "4k3/8/8/8/8/8/8/4K3 b - - 42 99",
}) do
  eq("fen round-trip " .. fen:sub(1, 20), Chess.new(fen):fen(), fen)
end
do
  local g = Chess.new()
  g:move("e2", "e4")
  eq("fen tras e4", g:fen(),
    "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1")
  g:move("c7", "c5")
  eq("fen tras c5", g:fen(),
    "rnbqkbnr/pp1ppppp/8/2p5/4P3/8/PPPP1PPP/RNBQKBNR w KQkq c6 0 2")
  eq("get e1", Chess.new():get("e1"), "K")
  eq("get d8", Chess.new():get("d8"), "q")
  eq("get e4 vacío", Chess.new():get("e4"), nil)
end
for _, bad in ipairs({
  "not a fen", "8/8/8/8/8/8/8 w - - 0 1", "9/8/8/8/8/8/8/8 w - - 0 1",
  "8/8/8/8/8/8/8/8 w - - 0 1", "4k3/8/8/8/8/8/8/4K3 x - - 0 1",
}) do
  eq("fen inválido rechazado: " .. bad, pcall(Chess.new, bad), false)
end

-- SAN
do
  local g = Chess.new()
  eq("san e4", g:move("e2", "e4").san, "e4")
  eq("san d5", g:move("d7", "d5").san, "d5")
  eq("san exd5", g:move("e4", "d5").san, "exd5")
  local g2 = Chess.new()
  g2:move("e2", "e4"); g2:move("d7", "d5")
  eq("san Nf3", g2:move("g1", "f3").san, "Nf3")
  eq("san dxe4", g2:move("d5", "e4").san, "dxe4")
  eq("san Ng5", g2:move("f3", "g5").san, "Ng5")
  local g3 = Chess.new("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
  eq("san O-O", g3:move("e1", "g1").san, "O-O")
  eq("san O-O-O", g3:move("e8", "c8").san, "O-O-O")
  eq("san Nbd2",
    Chess.new("k7/8/8/8/8/5N2/8/1N2K3 w - - 0 1"):move("b1", "d2").san, "Nbd2")
  eq("san R1a3",
    Chess.new("7k/8/8/R7/8/8/8/R3K3 w - - 0 1"):move("a1", "a3").san, "R1a3")
  eq("san Rb8+",
    Chess.new("k7/8/8/8/8/8/1R6/K7 w - - 0 1"):move("b2", "b8").san, "Rb8+")
  eq("san Ra8#",
    Chess.new("7k/5ppp/8/8/8/8/8/R5K1 w - - 0 1"):move("a1", "a8").san, "Ra8#")
  eq("san exd8=Q+",
    Chess.new("3r3k/4P3/8/8/8/8/8/4K3 w - - 0 1"):move("e7", "d8", "q").san,
    "exd8=Q+")
end

-- Reglas
do
  local g = Chess.new()
  eq("20 movimientos iniciales", #g:moves(), 20)
  eq("ilegal e2e5", g:move("e2", "e5"), nil)
  eq("ilegal turno contrario", g:move("e7", "e5"), nil)
  eq("ilegal casilla vacía", g:move("e4", "e5"), nil)
  eq("posición intacta tras ilegales", g:fen(), engine.START_FEN)
  -- mate del loco
  local mate = Chess.new()
  mate:move("f2", "f3"); mate:move("e7", "e5")
  mate:move("g2", "g4")
  eq("san Qh4#", mate:move("d8", "h4").san, "Qh4#")
  eq("jaque mate detectado", mate:isCheckmate(), true)
  eq("resultado 0-1", mate:status().result, "0-1")
  -- rey ahogado
  local stale = Chess.new("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
  eq("rey ahogado", stale:isStalemate(), true)
  eq("tablas por ahogado", stale:isDraw(), true)
  -- captura al paso
  local ep = Chess.new()
  ep:move("e2", "e4"); ep:move("a7", "a6"); ep:move("e4", "e5")
  ep:move("d7", "d5")
  local cap = ep:move("e5", "d6")
  eq("captura al paso san", cap and cap.san, "exd6")
  eq("peón capturado al paso fuera", ep:get("d5"), nil)
  -- coronación a caballo
  local promo = Chess.new("8/P7/8/8/8/8/k6K/8 w - - 0 1")
  eq("coronación a8=N", promo:move("a7", "a8", "n").san, "a8=N")
  eq("caballo coronado", promo:get("a8"), "N")
  -- deshacer
  local u = Chess.new()
  u:move("e2", "e4"); u:move("e7", "e5"); u:undo()
  eq("undo vuelve el turno", u:turn(), "b")
  u:undo()
  eq("undo total = inicial", u:fen(), engine.START_FEN)
end

-- IA
do
  eq("evaluación inicial equilibrada", ai.evaluate(Chess.new()), 0)
  for _, level in ipairs({ "easy", "medium", "hard" }) do
    local g = Chess.new()
    local mv = ai.findBestMove(g, level, function() return 0 end)
    eq("IA " .. level .. " mueve legal",
      g:move(mv.from, mv.to, mv.promotion) ~= nil, true)
  end
  -- mate en 1 blancas y negras
  local m1 = Chess.new("7k/5ppp/8/8/8/8/8/R5K1 w - - 0 1")
  local mv = ai.findBestMove(m1, "hard", function() return 0 end)
  eq("IA mate en 1 blancas", mv.from .. mv.to, "a1a8")
  local m2 = Chess.new("r5k1/8/8/8/8/8/5PPP/7K b - - 0 1")
  mv = ai.findBestMove(m2, "hard", function() return 0 end)
  eq("IA mate en 1 negras", mv.from .. mv.to, "a8a1")
  -- captura dama colgada
  local hang = Chess.new("4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1")
  mv = ai.findBestMove(hang, "medium", function() return 0 end)
  eq("IA captura dama colgada", mv.from .. mv.to, "e4d5")
  -- no deja estado tocado
  local g = Chess.new()
  local before = g:fen()
  ai.findBestMove(g, "hard", function() return 0.5 end)
  eq("IA no altera la posición", g:fen(), before)
  -- partida acabada -> nil
  local over = Chess.new("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
  eq("IA sin movimientos = nil",
    ai.findBestMove(over, "easy", function() return 0 end), nil)
  -- determinista con rng fijo y ventana 0
  local a = ai.findBestMove(Chess.new(), "hard", function() return 0 end)
  local b = ai.findBestMove(Chess.new(), "hard", function() return 0 end)
  eq("IA determinista", a.from .. a.to, b.from .. b.to)
end

print(string.format("TOTAL pass=%d fail=%d", pass, fail))
if fail > 0 then os.exit(1) end
