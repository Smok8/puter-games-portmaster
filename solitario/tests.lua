-- Tests de reglas adaptados de los upstream (deck/rules/state/spider/
-- serialize.test.js de HeyPuter/everything src/solitaire, MIT).
package.path = "port/putersolitaire/gamedata/?.lua;" .. package.path
local L = require("logic")
local pass, fail = 0, 0
local function check(name, cond)
  if cond then pass = pass + 1
  else fail = fail + 1; print("FAIL", name) end
end
local function card(suit, rank, up)
  return { suit = suit, rank = rank, color = L.SUIT_COLOR[suit],
    faceUp = up ~= false, id = suit .. rank }
end
local function seeded(seed)
  local s = seed
  return function()
    s = (s * 1103515245 + 12345) % 2147483648
    return s / 2147483648
  end
end

-- deck
local d = L.newDeck(seeded(42))
check("mazo 52", #d == 52)
local seen = {}
for _, c in ipairs(d) do seen[c.id] = true end
local n = 0; for _ in pairs(seen) do n = n + 1 end
check("52 únicas", n == 52)
check("spider 1 palo 104", #L.newSpiderDeck(1, seeded(1)) == 104)
local sd = L.newSpiderDeck(2, seeded(1))
local suits = {}
for _, c in ipairs(sd) do suits[c.suit] = true end
check("spider 2 palos solo S/H", suits.S and suits.H
  and not suits.D and not suits.C)
check("spider 4 palos 104", #L.newSpiderDeck(4, seeded(1)) == 104)

-- rules
check("K en hueco", L.canPlaceOnTableau(card("S", "K"), {}))
check("Q no en hueco", not L.canPlaceOnTableau(card("S", "Q"), {}))
check("rojo sobre negro", L.canPlaceOnTableau(card("H", "Q"),
  { card("S", "K") }))
check("negro sobre negro no", not L.canPlaceOnTableau(card("C", "Q"),
  { card("S", "K") }))
check("rango mal no", not L.canPlaceOnTableau(card("H", "J"),
  { card("S", "K") }))
check("boca abajo no", not L.canPlaceOnTableau(card("H", "Q"),
  { card("S", "K", false) }))
check("as a fundación", L.canPlaceOnFoundation(card("H", "A"), {}))
check("2 no a fundación vacía",
  not L.canPlaceOnFoundation(card("H", "2"), {}))
check("2 sobre as mismo palo", L.canPlaceOnFoundation(card("H", "2"),
  { card("H", "A") }))
check("2 sobre as otro palo no",
  not L.canPlaceOnFoundation(card("S", "2"), { card("H", "A") }))

-- reparto Klondike
local g = L.createKlondike(L.newDeck(seeded(7)), { draw = 1 })
check("stock 24", #g.stock == 24)
for i = 1, 7 do
  check("columna " .. i, #g.tableau[i] == i
    and g.tableau[i][i].faceUp)
end
local total = #g.stock
for i = 1, 7 do total = total + #g.tableau[i] end
check("total 52", total == 52)

-- robar 1 y 3, reciclar, vegas
local r = L.drawFromStock(g)
check("robar 1", r.ok and #g.waste == 1 and g.waste[1].faceUp)
local g3 = L.createKlondike(L.newDeck(seeded(7)), { draw = 3 })
L.drawFromStock(g3)
check("robar 3", #g3.waste == 3)
local gv = L.createKlondike(L.newDeck(seeded(7)),
  { draw = 1, scoring = "vegas" })
check("vegas ante -52", gv.score == -52)
check("vegas robar1 sin redeal", not L.canRedeal(gv))
local gv3 = L.createKlondike(L.newDeck(seeded(7)),
  { draw = 3, scoring = "vegas" })
check("vegas robar3 dos redeals", L.redealLimit(gv3) == 2)
check("estándar redeal infinito", L.canRedeal(g))

-- movimiento + volteo + deshacer
local gm = L.createKlondike(L.newDeck(seeded(3)), {})
gm.tableau[1] = { card("S", "9", false), card("H", "Q") }
gm.tableau[2] = { card("S", "K") }
local mv = L.applyMoveKlondike(gm,
  { from = "tableau", fromIndex = 1, cardIndex = 2 },
  { kind = "tableau", index = 2 }, { gm.tableau[1][2] })
check("mover Q sobre K", mv.ok and #gm.tableau[2] == 2)
check("voltea al descubrir", gm.tableau[1][1].faceUp
  and mv.flipped == "S9")
check("deshacer", L.undoKlondike(gm) and #gm.tableau[1] == 2
  and not gm.tableau[1][1].faceUp)
local bad = L.applyMoveKlondike(gm,
  { from = "tableau", fromIndex = 1, cardIndex = 2 },
  { kind = "foundation", index = 1 }, { gm.tableau[1][2] })
check("Q no a fundación", not bad.ok)
gm.waste = { card("H", "A") }
local va = L.createKlondike(L.newDeck(seeded(3)),
  { scoring = "vegas" })
va.waste = { card("H", "A") }
L.applyMoveKlondike(va, { from = "waste" },
  { kind = "foundation", index = 1 }, { va.waste[1] })
check("vegas +5 fundación", va.score == -47)
L.applyMoveKlondike(va, { from = "foundation", fromIndex = 1 },
  { kind = "tableau", index = 1 }, { va.foundations[1][1] })
-- puede no valer según columna; si valió, -5
check("vegas devolución o rechazo coherente",
  va.score == -52 or va.score == -47)

-- victoria Klondike
local gw = L.createKlondike(L.newDeck(seeded(1)), {})
for i, s in ipairs(L.SUITS) do
  gw.foundations[i] = {}
  for _, rank in ipairs(L.RANKS) do
    gw.foundations[i][#gw.foundations[i] + 1] = card(s, rank)
  end
end
check("victoria klondike", L.isWonKlondike(gw))

-- Spider reparto
local sp = L.createSpider(L.newSpiderDeck(1, seeded(5)), { suits = 1 })
check("spider stock 50", #sp.stock == 50)
local stot = #sp.stock
for i = 1, 10 do
  stot = stot + #sp.tableau[i]
  check("spider col " .. i .. " cima arriba",
    sp.tableau[i][#sp.tableau[i]].faceUp)
end
check("spider total 104", stot == 104)
check("spider cols 6/5", #sp.tableau[1] == 6 and #sp.tableau[5] == 5)

-- isRun / canDrop / autoTargets
check("secuencia mismo palo", L.isRun(
  { card("S", "K"), card("S", "Q"), card("S", "J") }))
check("secuencia mixta no es run", not L.isRun(
  { card("S", "K"), card("H", "Q") }))
check("boca abajo no run", not L.isRun({ card("S", "K", false) }))
local sp2 = L.createSpider(L.newSpiderDeck(2, seeded(5)), { suits = 2 })
sp2.tableau[1] = { card("S", "8") }
sp2.tableau[2] = { card("H", "7") }
sp2.tableau[3] = { card("S", "7") }
local targets = L.autoTargetsSpider(sp2,
  { from = "tableau", fromIndex = 2, cardIndex = 1 },
  { sp2.tableau[2][1] })
check("autoTarget mismo palo primero",
  #targets >= 1 and targets[1].index == 1)

-- completar escalera K..A
local sp3 = L.createSpider(L.newSpiderDeck(1, seeded(5)), { suits = 1 })
local run = {}
for i = 13, 2, -1 do run[#run + 1] = card("S", L.RANKS[i]) end
sp3.tableau[1] = run
sp3.tableau[2] = { card("S", "A") }
sp3.tableau[3] = { card("S", "2") }
-- mover el as sobre el 2 no completa; montar: K..2 en col1, A sola col2,
-- destino col1 no vale (A sobre 2 sí vale y completa)
local res = L.applyMoveSpider(sp3,
  { from = "tableau", fromIndex = 2, cardIndex = 1 },
  { kind = "tableau", index = 1 }, { sp3.tableau[2][1] })
check("completa escalera", res.ok and #sp3.foundations == 1
  and #sp3.tableau[1] == 0)
check("deshacer spider", L.undoSpider(sp3)
  and #sp3.foundations == 0 and #sp3.tableau[1] == 12)

-- repartir fila y hueco
local sp4 = L.createSpider(L.newSpiderDeck(1, seeded(9)), { suits = 1 })
local dr = L.dealRowSpider(sp4)
check("repartir fila", dr.ok and #sp4.stock == 40)
sp4.tableau[1] = {}
local dr2 = L.dealRowSpider(sp4)
check("no repartir con hueco", not dr2.ok
  and dr2.reason == "empty-column")

-- modos
check("7 modos", #L.MODES == 7)
for _, m in ipairs(L.MODES) do
  local game = L.dealMode(m.key, seeded(11))
  check("reparte " .. m.key, game ~= nil and #game.tableau > 0)
end

-- serialización ida y vuelta
local gs = L.dealMode("vegas-3", seeded(13))
L.drawFromStock(gs)
local text = L.serialize(gs, "vegas-3", 95)
local back, key, secs = L.deserialize(text)
check("serialize klondike", back ~= nil and key == "vegas-3"
  and secs == 95 and #back.waste == #gs.waste
  and back.score == gs.score and back.moves == gs.moves)
local ss = L.dealMode("spider-2", seeded(13))
L.dealRowSpider(ss)
local sback, skey = L.deserialize(L.serialize(ss, "spider-2", 10))
check("serialize spider", sback ~= nil and skey == "spider-2"
  and #sback.stock == #ss.stock
  and #sback.tableau[1] == #ss.tableau[1])

print(string.format("tests: %d PASS / %d FAIL", pass, fail))
os.exit(fail == 0 and 0 or 1)
