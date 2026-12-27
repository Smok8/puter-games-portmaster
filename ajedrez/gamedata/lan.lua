-- LAN entre dos consolas en la misma Wi-Fi.
--
-- Descubrimiento: el anfitrión anuncia por broadcast UDP (puerto
-- 24243) cada segundo "PUTERCHESS1 ..." con su IP Wi-Fi real, puerto
-- TCP, ritmo y color; quien se une escucha y lista partidas. La IP
-- real se detecta con un socket UDP "conectado" (sin enviar nada):
-- nada de resolver el hostname, que en Knulli da 127.x y el broadcast
-- nunca sale a la Wi-Fi (lección de Zandronum LAN).
--
-- Partida: TCP puerto 24242, líneas de texto:
--   HELLO 1
--   START color=<color del invitado> tc=<ritmo>
--   MOVE <uci> <relojW> <relojB>     (relojes tras mover, con incremento)
--   RESIGN | DRAW | DRAWACCEPT | DRAWDECLINE | REMATCH | END <result> <motivo>
-- Cada lado valida el movimiento recibido con su motor; si es ilegal,
-- se corta la conexión. Módulo con la parte de protocolo pura y
-- testeable; los sockets se crean con LuaSocket (incluido en LÖVE).
local M = {}

M.TCP_PORT = 24242
M.UDP_PORT = 24243
M.MAGIC = "PUTERCHESS1"

-- Protocolo puro ------------------------------------------------------------
function M.encodeAnnounce(ip, port, tcId, hostColor)
  return string.format("%s ip=%s port=%d tc=%s color=%s",
    M.MAGIC, ip, port, tcId, hostColor)
end

function M.decodeAnnounce(data)
  if type(data) ~= "string" then return nil end
  if data:sub(1, #M.MAGIC) ~= M.MAGIC then return nil end
  local kv = {}
  for k, v in data:gmatch("(%w+)=([^%s]+)") do kv[k] = v end
  if not kv.ip or not kv.ip:match("^%d+%.%d+%.%d+%.%d+$") then return nil end
  if kv.ip:match("^127%.") then return nil end
  return {
    ip = kv.ip,
    port = tonumber(kv.port) or M.TCP_PORT,
    tc = kv.tc or "sin",
    hostColor = kv.color == "b" and "b" or "w",
  }
end

function M.encodeMove(uci, clockW, clockB)
  return string.format("MOVE %s %.2f %.2f", uci, clockW or 0, clockB or 0)
end

function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  local uci, cw, cb = line:match("^MOVE ([a-h][1-8][a-h][1-8][qrbn]?) ([%d%.]+) ([%d%.]+)$")
  if uci then
    return { type = "move", uci = uci,
      clockW = tonumber(cw), clockB = tonumber(cb) }
  end
  local color, tc = line:match("^START color=([wb]) tc=([^%s]+)$")
  if color then return { type = "start", color = color, tc = tc } end
  local result, reason = line:match("^END ([^%s]+) ([^%s]+)$")
  if result then return { type = "end", result = result, reason = reason } end
  local simple = {
    HELLO = "hello", RESIGN = "resign", DRAW = "draw",
    DRAWACCEPT = "drawaccept", DRAWDECLINE = "drawdecline",
    REMATCH = "rematch",
  }
  local word = line:match("^(%u+)")
  if word and simple[word] then return { type = simple[word] } end
  return nil
end

-- Dirección de broadcast de la subred /24 (la típica doméstica).
function M.broadcastOf(ip)
  local a, b, c = ip:match("^(%d+)%.(%d+)%.(%d+)%.%d+$")
  if not a then return "255.255.255.255" end
  return a .. "." .. b .. "." .. c .. ".255"
end

-- Sockets (LuaSocket) -------------------------------------------------------
local socket = nil
function M.socket()
  if socket then return socket end
  local ok, s = pcall(require, "socket")
  if ok then socket = s end
  return socket
end

-- IP Wi-Fi real: socket UDP conectado a una IP externa (no se envía
-- ningún paquete; el sistema elige la interfaz de salida).
function M.localIp()
  local s = M.socket()
  if not s then return nil end
  local u = s.udp()
  if not u then return nil end
  local ok = u:setpeername("8.8.8.8", 80)
  local ip = nil
  if ok then ip = u:getsockname() end
  u:close()
  if ip and not ip:match("^127%.") and ip ~= "0.0.0.0" then return ip end
  -- Respaldo: resolver el hostname filtrando 127.x.
  local name = s.dns and s.dns.gethostname()
  if name then
    local resolved = s.dns.toip(name)
    if resolved and not resolved:match("^127%.") then return resolved end
  end
  return nil
end

return M
