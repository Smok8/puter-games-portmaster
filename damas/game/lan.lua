-- LAN entre dos consolas, patrón del Ajedrez de HeyPuter: descubrimiento
-- broadcast UDP + IP manual guardada; partida TCP por líneas.
--   HELLO 1
--   START color=<invitado> tc=<ritmo>
--   MOVE <camino 11-15|11x18x27> <relojW> <relojB>
--   RESIGN | DRAW | DRAWACCEPT | DRAWDECLINE | REMATCH | END r motivo
-- Cada lado valida el camino con su motor antes de aplicarlo.
local M = {}
M.TCP_PORT = 24244
M.UDP_PORT = 24245
M.MAGIC = "PUTERCHECKERS1"
function M.encodeAnnounce(ip, port, tcId, hostColor, variant)
  return string.format("%s ip=%s port=%d tc=%s color=%s variant=%s",
    M.MAGIC, ip, port, tcId, hostColor, variant or "inglesa")
end
function M.decodeAnnounce(data)
  if type(data) ~= "string" or data:sub(1, #M.MAGIC) ~= M.MAGIC then
    return nil
  end
  local kv = {}
  for k, v in data:gmatch("(%w+)=([^%s]+)") do kv[k] = v end
  if not kv.ip or not kv.ip:match("^%d+%.%d+%.%d+%.%d+$") then return nil end
  if kv.ip:match("^127%.") then return nil end
  return { ip = kv.ip, port = tonumber(kv.port) or M.TCP_PORT,
    tc = kv.tc or "sin", hostColor = kv.color == "b" and "b" or "w",
    variant = kv.variant == "espanola" and "espanola" or "inglesa" }
end
function M.encodeMove(pdn, clockW, clockB)
  return string.format("MOVE %s %.2f %.2f", pdn, clockW or 0, clockB or 0)
end
-- Camino PDN -> lista de casillas (acepta - y x).
function M.parsePath(pdn)
  if type(pdn) ~= "string" then return nil end
  if not pdn:match("^%d+[%-x]%d+") then return nil end
  local path = {}
  for n in pdn:gmatch("%d+") do
    local v = tonumber(n)
    if v < 1 or v > 32 then return nil end
    path[#path+1] = v
  end
  if #path < 2 then return nil end
  return path
end
function M.decodeLine(line)
  if type(line) ~= "string" then return nil end
  line = line:gsub("\r$", "")
  local pdn, cw, cb = line:match("^MOVE ([%dx%-]+) ([%d%.]+) ([%d%.]+)$")
  if pdn and M.parsePath(pdn) then
    return { type = "move", pdn = pdn, path = M.parsePath(pdn),
      clockW = tonumber(cw), clockB = tonumber(cb) }
  end
  local color, tc, variant = line:match("^START color=([wb]) tc=([^%s]+) variant=(%a+)$")
  if color then return { type = "start", color = color, tc = tc,
    variant = variant == "espanola" and "espanola" or "inglesa" } end
  color, tc = line:match("^START color=([wb]) tc=([^%s]+)$")
  if color then return { type = "start", color = color, tc = tc, variant = "inglesa" } end
  local result, reason = line:match("^END ([^%s]+) ([^%s]+)$")
  if result then return { type = "end", result = result, reason = reason } end
  local simple = { HELLO = "hello", RESIGN = "resign", DRAW = "draw",
    DRAWACCEPT = "drawaccept", DRAWDECLINE = "drawdecline",
    REMATCH = "rematch" }
  local word = line:match("^(%u+)")
  if word and simple[word] then return { type = simple[word] } end
  return nil
end
function M.broadcastOf(ip)
  local a, b, c = ip:match("^(%d+)%.(%d+)%.(%d+)%.%d+$")
  if not a then return "255.255.255.255" end
  return a .. "." .. b .. "." .. c .. ".255"
end
local socket = nil
function M.socket()
  if socket then return socket end
  local ok, s = pcall(require, "socket")
  if ok then socket = s end
  return socket
end
function M.localIp()
  local s = M.socket()
  if not s then return nil end
  local u = s.udp()
  if not u then return nil end
  local ok = u:setpeername("8.8.8.8", 80)
  local ip = ok and u:getsockname() or nil
  u:close()
  if ip and not ip:match("^127%.") and ip ~= "0.0.0.0" then return ip end
  local name = s.dns and s.dns.gethostname()
  if name then
    local resolved = s.dns.toip(name)
    if resolved and not resolved:match("^127%.") then return resolved end
  end
  return nil
end
return M
