package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local ai = require("ai")
local lan = require("lan")
local pdn = require("pdn")
local relojes = require("relojes")
local Checkers = engine.Checkers
local pass, fail = 0, 0
local function check(name, cond)
  if cond then pass = pass + 1 else fail = fail + 1; print("FAIL", name) end
end
-- Perft publicado (Bik 2012)
local g = Checkers.new()
for d, want in ipairs({7, 49, 302, 1469, 7361, 36768}) do
  check("perft " .. d, engine.perft(g, d) == want)
end
check("perft no toca", g:fen() == engine.START_FEN and #g:history() == 0)
-- Reglas (adaptados de tests/rules.test.js y moves)
g = Checkers.new()
local mv = g:move({11, 15})
check("11-15", mv and mv.pdn == "11-15" and g:get(15) == "b" and g:turn() == "w")
g = Checkers.new("B:W15,23:B11")
g:move({11, 18, 27})
check("cadena", not g:get(15) and not g:get(23) and g:get(27) == "b")
g = Checkers.new("B:W1:B25"); g:move({25, 29})
check("corona", g:get(29) == "B")
g = Checkers.new()
check("ilegal salto sin pieza", g:move({11, 18}) == nil)
check("ilegal atrás", g:move({11, 7}) == nil)
g = Checkers.new("B:W19,28:B15,11")
check("captura obligatoria", g:move({11, 16}) == nil and g:move({15, 24}) ~= nil)
g = Checkers.new("B:W15,23:B11")
local before = g:fen(); g:move({11, 18, 27}); g:undo()
check("undo cadena", g:fen() == before and g:turn() == "b")
g = Checkers.new("B:W1:B25"); g:move({25, 29}); g:undo()
check("undo corona", g:get(25) == "b")
g = Checkers.new("B:W15,23:B11")
local pv = g:preview({11, 18})
check("preview", not pv[11] and not pv[15] and pv[18] == "b" and pv[23] == "w"
  and g:get(11) == "b")
-- Corona termina turno aunque haya salto
g = Checkers.new("B:W22,23:B18")
local ms = g:moves()
local found = false
for _, m in ipairs(ms) do if m.pdn == "18x25" or m.pdn == "18x27" then found = true end end
check("salto a corona existe", found)
-- Finales
check("sin jugada pierde", Checkers.new("B:W13,14,18:B9"):status().result == "1-0")
check("sin piezas pierde", Checkers.new("W:W:B1,2"):status().result == "0-1")
check("inicio no termina", not Checkers.new():status().over)
check("mustCapture", Checkers.new("B:W19,27:B15"):status().mustCapture == true)
g = Checkers.new("B:WK32:BK1")
for _ = 1, 2 do for _, p in ipairs({{1,5},{32,28},{5,1},{28,32}}) do g:move(p) end end
check("triple repetición", g:isThreefold() and g:status().result == "1/2-1/2")
-- FEN ida y vuelta con damas
g = Checkers.new("W:WK5,21:BK9,12")
check("fen roundtrip", g:fen() == "W:WK5,21:BK9,12")
-- IA: captura obligatoria y niveles
for _, lvl in ipairs({"easy", "medium", "hard"}) do
  g = Checkers.new("B:W15,23:B11")
  local m = ai.findBestMove(g, lvl, function() return 0 end)
  check("ia captura " .. lvl, m and m.pdn == "11x18x27")
end
g = Checkers.new()
local t0 = os.clock()
local m = ai.findBestMove(g, "hard", function() return 0 end)
print(string.format("ia hard apertura: %s en %.2fs", m.pdn, os.clock() - t0))
check("ia hard legal", m ~= nil)
check("eval inicial ~0", math.abs(ai.evaluate(Checkers.new())) < 30)
-- LAN protocolo
local ann = lan.decodeAnnounce(lan.encodeAnnounce("192.168.1.50", 24244, "5+3", "b"))
check("announce", ann and ann.ip == "192.168.1.50" and ann.tc == "5+3" and ann.hostColor == "b")
check("announce 127 rechazado", lan.decodeAnnounce(lan.encodeAnnounce("127.0.1.1", 1, "sin", "w")) == nil)
local line = lan.decodeLine(lan.encodeMove("11x18x27", 300, 299.5))
check("move line", line and line.type == "move" and #line.path == 3 and line.clockB == 299.5)
check("path inválido", lan.parsePath("11-99") == nil and lan.parsePath("hola") == nil)
check("start line", lan.decodeLine("START color=w tc=3+2").color == "w")
check("broadcast", lan.broadcastOf("192.168.1.50") == "192.168.1.255")
-- PDN
local text = pdn.build({ Black = "Smok", White = "Máquina", Result = "1-0",
  Date = "2026.12.27", TimeControl = "300+3" }, { "11-15", "23-19", "15x22" })
check("pdn", text:match('%[GameType "21"%]') and text:match("1%. 11%-15 23%-19 2%. 15x22 1%-0"))
-- Relojes
check("reloj texto", relojes.texto(65) == "1:05" and relojes.porId("5+3").inc == 3)

-- Españolas
local function pdns(g)
  local t = {}
  for _, m in ipairs(g:moves()) do t[#t+1] = m.pdn end
  table.sort(t); return table.concat(t, " ")
end
g = Checkers.new(nil, "espanola")
check("es salen blancas", g:turn() == "w" and #g:moves() == 7)
-- Dama voladora quieta: WK en 32? usar K en 29 (fila7 col0) diagonal libre
g = Checkers.new("W:WK29:B1", "espanola")
check("es dama vuela", pdns(g):find("29%-22") ~= nil and pdns(g):find("29%-4") ~= nil, pdns(g))
-- Captura a distancia con aterrizajes
g = Checkers.new("W:WK29:B18", "espanola")
check("es captura distancia", pdns(g) == "29x11 29x15 29x4 29x8", pdns(g))
-- Peón no captura atrás: blanca en 18, negra detrás en 22 (fila5)
g = Checkers.new("W:W18:B22", "espanola")
check("es peon no atras", not pdns(g):find("x"), pdns(g))
-- Cantidad: doble obligatoria frente a simple
g = Checkers.new("W:W22,31:B18,11,27", "espanola")
-- 23x14? geometria: comprobar que todas capturan el maximo
local ms = g:moves()
local maxc = 0
for _, m in ipairs(ms) do if #m.captured > maxc then maxc = #m.captured end end
local allmax = true
for _, m in ipairs(ms) do if #m.captured ~= maxc then allmax = false end end
check("es cantidad maxima", allmax and maxc == 2 and pdns(g) == "22x15x8", pdns(g))
-- Calidad: dos capturas de 1, una come dama
g = Checkers.new("W:W23:BK18,19", "espanola")
check("es calidad come dama", pdns(g) == "23x14", pdns(g))
-- Corona termina turno
g = Checkers.new("W:W9:B6,7", "espanola")
check("es corona fin", pdns(g):find("9x2") ~= nil and not pdns(g):find("9x2x"), pdns(g))
-- IA española captura
g = Checkers.new("W:WK29:B18,11", "espanola")
m = ai.findBestMove(g, "medium", function() return 0 end)
check("es ia captura", m and #m.captured >= 1, m and m.pdn)

print(string.format("tests: %d PASS %d FAIL", pass, fail))
os.exit(fail == 0 and 0 or 1)
