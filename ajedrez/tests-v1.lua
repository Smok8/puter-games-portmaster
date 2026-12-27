-- Tests v1: ritmos/reloj, PGN y protocolo LAN (módulos puros).
-- Ejecutar: lua5.1 tests-v1.lua  (desde la raíz del proyecto)
package.path = "game/?.lua;" .. package.path
local engine = require("engine")
local relojes = require("relojes")
local pgn = require("pgn")
local lan = require("lan")

local pass, fail = 0, 0
local function eq(name, got, want)
  if got == want then
    pass = pass + 1; print("PASS " .. name)
  else
    fail = fail + 1
    print("FAIL " .. name .. " got=" .. tostring(got)
      .. " want=" .. tostring(want))
  end
end

-- Ritmos: los 8 del original + sin reloj
eq("ritmos count", #relojes.RITMOS, 9)
eq("ritmo 1+0 base", relojes.porId("1+0").base, 60)
eq("ritmo 3+2 inc", relojes.porId("3+2").inc, 2)
eq("ritmo 15+10 base", relojes.porId("15+10").base, 900)
eq("ritmo desconocido -> sin", relojes.porId("99+99").id, "sin")
eq("sin reloj no cuenta", relojes.conReloj(relojes.porId("sin")), false)
eq("10+5 cuenta", relojes.conReloj(relojes.porId("10+5")), true)
local clocks = relojes.iniciales(relojes.porId("3+2"))
eq("iniciales 180", clocks.w, 180)
clocks.w = clocks.w - 10
relojes.aplicarIncremento(clocks, relojes.porId("3+2"), "w")
eq("incremento suma 2", clocks.w, 172)
eq("incremento no toca rival", clocks.b, 180)
relojes.aplicarIncremento(clocks, relojes.porId("sin"), "w")
eq("sin reloj no suma", clocks.w, 172)
eq("texto 600", relojes.texto(600), "10:00")
eq("texto 61", relojes.texto(61), "1:01")
eq("texto bajo 10 con décimas", relojes.texto(9.94), "0:09.9")
eq("pgn tc 600+0", relojes.pgnTimeControl(relojes.porId("10+0")), "600+0")
eq("pgn tc sin", relojes.pgnTimeControl(relojes.porId("sin")), "-")

-- PGN construir/parsear ida y vuelta con partida real (mate del pastor)
local g = engine.Chess.new()
for _, uci in ipairs({ "e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6",
  "h5f7" }) do
  local from, to, promo = pgn.parseUci(uci)
  g:move(from, to, promo)
end
local sans = {}
for _, m in ipairs(g:history()) do sans[#sans + 1] = m.san end
local text = pgn.build({
  Event = "Ajedrez de Puter", Site = "PortMaster", Date = "2026.12.27",
  White = "Smok", Black = "Máquina (fácil)", Result = "1-0",
  TimeControl = "180+2",
}, sans)
eq("pgn cabecera Event", text:find('%[Event "Ajedrez de Puter"%]') ~= nil, true)
eq("pgn cabecera Result", text:find('%[Result "1%-0"%]') ~= nil, true)
eq("pgn movetext mate", text:find("4%. Qxf7# 1%-0") ~= nil, true)
local headers, parsedSans, result = pgn.parse(text)
eq("pgn parse White", headers.White, "Smok")
eq("pgn parse result", result, "1-0")
eq("pgn parse jugadas", #parsedSans, 7)
eq("pgn parse última", parsedSans[7], "Qxf7#")
local ucis = pgn.sanToUci(engine, parsedSans)
eq("san->uci count", ucis and #ucis, 7)
eq("san->uci última", ucis and ucis[7], "h5f7")
local bad, badIdx = pgn.sanToUci(engine, { "e4", "e5", "Qh9" })
eq("san ilegal detectada", bad, nil)
eq("san ilegal índice", badIdx, 3)
-- Coronación en SAN->UCI
local promoUcis = pgn.sanToUci(engine,
  { "e4", "d5", "exd5", "c6", "dxc6", "Nf6", "cxb7", "Bd7", "bxa8=Q" })
eq("san coronación uci", promoUcis and promoUcis[9], "b7a8q")
eq("parseUci promo", select(3, pgn.parseUci("e7e8n")), "n")
eq("parseUci malo", pgn.parseUci("e9e4"), nil)
eq("parseUci basura", pgn.parseUci("hola"), nil)

-- Protocolo LAN
local ann = lan.encodeAnnounce("192.168.1.50", 24242, "5+3", "w")
local dec = lan.decodeAnnounce(ann)
eq("anuncio ip", dec.ip, "192.168.1.50")
eq("anuncio tc", dec.tc, "5+3")
eq("anuncio color", dec.hostColor, "w")
eq("anuncio 127 rechazado",
  lan.decodeAnnounce(lan.encodeAnnounce("127.0.1.1", 24242, "5+3", "w")), nil)
eq("anuncio basura", lan.decodeAnnounce("hola"), nil)
eq("broadcast /24", lan.broadcastOf("192.168.1.50"), "192.168.1.255")
local mv = lan.decodeLine(lan.encodeMove("e2e4", 599.5, 600))
eq("move uci", mv.uci, "e2e4")
eq("move relojW", mv.clockW, 599.5)
local mvPromo = lan.decodeLine("MOVE e7e8q 10.00 20.00")
eq("move coronación", mvPromo.uci, "e7e8q")
local start = lan.decodeLine("START color=b tc=3+2")
eq("start color", start.color, "b")
eq("start tc", start.tc, "3+2")
eq("resign", lan.decodeLine("RESIGN").type, "resign")
eq("draw", lan.decodeLine("DRAW").type, "draw")
eq("rematch", lan.decodeLine("REMATCH").type, "rematch")
local endMsg = lan.decodeLine("END 1-0 timeout")
eq("end result", endMsg.result, "1-0")
eq("end reason", endMsg.reason, "timeout")
eq("línea basura", lan.decodeLine("MOVE z9z9 1 2"), nil)
eq("línea vacía", lan.decodeLine(""), nil)

print(string.format("TOTAL pass=%d fail=%d", pass, fail))
os.exit(fail == 0 and 0 or 1)
