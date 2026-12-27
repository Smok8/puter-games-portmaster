-- Ritmos de reloj (como los del Chess de HeyPuter original) e incremento.
-- Módulo puro: sin LÖVE, testeable con cualquier Lua.
local M = {}

M.RITMOS = {
  { id = "sin",   label = "Sin reloj", base = 0,   inc = 0 },
  { id = "1+0",   label = "1+0 bala",  base = 60,  inc = 0 },
  { id = "3+0",   label = "3+0",       base = 180, inc = 0 },
  { id = "3+2",   label = "3+2",       base = 180, inc = 2 },
  { id = "5+0",   label = "5+0",       base = 300, inc = 0 },
  { id = "5+3",   label = "5+3",       base = 300, inc = 3 },
  { id = "10+0",  label = "10+0",      base = 600, inc = 0 },
  { id = "10+5",  label = "10+5",      base = 600, inc = 5 },
  { id = "15+10", label = "15+10",     base = 900, inc = 10 },
}

function M.porId(id)
  for i, r in ipairs(M.RITMOS) do
    if r.id == id then return r, i end
  end
  return M.RITMOS[1], 1
end

function M.conReloj(ritmo) return ritmo and ritmo.base > 0 end

-- Relojes iniciales para un ritmo.
function M.iniciales(ritmo)
  return { w = ritmo.base, b = ritmo.base }
end

-- Incremento Fischer: se suma al reloj de quien acaba de mover.
function M.aplicarIncremento(clocks, ritmo, color)
  if M.conReloj(ritmo) and ritmo.inc > 0 then
    clocks[color] = clocks[color] + ritmo.inc
  end
  return clocks
end

-- Texto mm:ss (con décimas bajo 10 s, como los relojes de ajedrez).
function M.texto(sec)
  sec = math.max(0, sec)
  if sec < 10 then
    return string.format("0:%04.1f", sec)
  end
  sec = math.ceil(sec)
  return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- Cabecera PGN TimeControl.
function M.pgnTimeControl(ritmo)
  if not M.conReloj(ritmo) then return "-" end
  return ritmo.base .. "+" .. ritmo.inc
end

return M
