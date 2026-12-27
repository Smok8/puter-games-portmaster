-- Solitario de Puter: lógica de juego traducida a Lua desde
-- HeyPuter/everything src/solitaire/src/game/ (deck.js, rules.js,
-- state.js, spider.js, modes.js), licencia MIT. Ver LICENSE.md.
-- Port de Smok: interfaz y adaptación a consola nuevas.
local M = {}

M.SUITS = { "S", "H", "D", "C" } -- picas, corazones, diamantes, tréboles
M.SUIT_COLOR = { S = "black", C = "black", H = "red", D = "red" }
M.RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
M.RANK_VAL = {}
for i, r in ipairs(M.RANKS) do M.RANK_VAL[r] = i end
M.HISTORY_LIMIT = 200
M.VEGAS_ANTE = 52
M.VEGAS_PER_CARD = 5

local function shuffle(deck, random)
  random = random or math.random
  for i = #deck, 2, -1 do
    local j = math.floor(random() * i) + 1
    if j > i then j = i end
    deck[i], deck[j] = deck[j], deck[i]
  end
  return deck
end

function M.newDeck(random)
  local deck = {}
  for _, suit in ipairs(M.SUITS) do
    for _, rank in ipairs(M.RANKS) do
      deck[#deck + 1] = { suit = suit, rank = rank,
        color = M.SUIT_COLOR[suit], faceUp = false, id = suit .. rank }
    end
  end
  return shuffle(deck, random)
end

M.SPIDER_SUITS = { [1] = { "S" }, [2] = { "S", "H" }, [4] = M.SUITS }
function M.newSpiderDeck(suitCount, random)
  local suits = M.SPIDER_SUITS[suitCount or 1]
  if not suits then error("bad suit count") end
  local copies = 8 / #suits
  local deck = {}
  for _, suit in ipairs(suits) do
    for n = 0, copies - 1 do
      for _, rank in ipairs(M.RANKS) do
        deck[#deck + 1] = { suit = suit, rank = rank,
          color = M.SUIT_COLOR[suit], faceUp = false,
          id = suit .. rank .. "#" .. n }
      end
    end
  end
  return shuffle(deck, random)
end

-- Reglas Klondike (rules.js)
function M.canPlaceOnTableau(card, target)
  if #target == 0 then return card.rank == "K" end
  local top = target[#target]
  if not top.faceUp then return false end
  if top.color == card.color then return false end
  return M.RANK_VAL[top.rank] == M.RANK_VAL[card.rank] + 1
end

function M.canPlaceOnFoundation(card, target)
  if #target == 0 then return card.rank == "A" end
  local top = target[#target]
  if top.suit ~= card.suit then return false end
  return M.RANK_VAL[card.rank] == M.RANK_VAL[top.rank] + 1
end

function M.isWonKlondike(game)
  if #game.foundations ~= 4 then return false end
  for _, f in ipairs(game.foundations) do
    if #f ~= 13 then return false end
  end
  return true
end

-- Copia profunda de pilas para historial (snapshot upstream).
local function copyPiles(piles)
  local out = {}
  for i, pile in ipairs(piles) do
    local p = {}
    for j, c in ipairs(pile) do
      p[j] = { suit = c.suit, rank = c.rank, color = c.color,
        faceUp = c.faceUp, id = c.id }
    end
    out[i] = p
  end
  return out
end
local function copyPile(pile) return copyPiles({ pile })[1] end
M.copyPiles, M.copyPile = copyPiles, copyPile

local function pushHistory(game, snap)
  game.history[#game.history + 1] = snap
  if #game.history > M.HISTORY_LIMIT then table.remove(game.history, 1) end
end

-- Klondike (state.js)
function M.redealLimit(game)
  if game.scoring ~= "vegas" then return math.huge end
  return game.draw == 3 and 2 or 0
end
function M.canRedeal(game)
  return (game.redeals or 0) < M.redealLimit(game)
end

function M.createKlondike(deck, opts)
  opts = opts or {}
  local cards = {}
  for i, c in ipairs(deck or M.newDeck()) do cards[i] = c end
  local tableau = { {}, {}, {}, {}, {}, {}, {} }
  for i = 1, 7 do
    for j = i, 7 do
      local c = table.remove(cards)
      if j == i then c.faceUp = true end
      tableau[j][#tableau[j] + 1] = c
    end
  end
  local scoring = opts.scoring or "standard"
  return {
    kind = "klondike", draw = opts.draw or 1, scoring = scoring,
    tableau = tableau, foundations = { {}, {}, {}, {} },
    stock = cards, waste = {}, moves = 0,
    score = scoring == "vegas" and -M.VEGAS_ANTE or 0,
    redeals = 0, history = {},
  }
end

local function snapshotK(game)
  pushHistory(game, {
    tableau = copyPiles(game.tableau),
    foundations = copyPiles(game.foundations),
    stock = copyPile(game.stock), waste = copyPile(game.waste),
    moves = game.moves, score = game.score, redeals = game.redeals,
  })
end

function M.undoKlondike(game)
  if #game.history == 0 then return false end
  local prev = table.remove(game.history)
  game.tableau, game.foundations = prev.tableau, prev.foundations
  game.stock, game.waste = prev.stock, prev.waste
  game.moves, game.score, game.redeals =
    prev.moves, prev.score, prev.redeals
  return true
end

local function sliceFrom(pile, idx)
  local out = {}
  for i = idx, #pile do out[#out + 1] = pile[i] end
  return out
end
M.sliceFrom = sliceFrom

function M.movingKlondike(game, from)
  if from.from == "tableau" then
    return sliceFrom(game.tableau[from.fromIndex], from.cardIndex)
  elseif from.from == "waste" then
    return #game.waste > 0 and { game.waste[#game.waste] } or {}
  elseif from.from == "foundation" then
    local f = game.foundations[from.fromIndex]
    return #f > 0 and { f[#f] } or {}
  end
  return {}
end

function M.canDropKlondike(game, cards, from, to)
  if #cards == 0 then return false end
  if from.from == to.kind and from.fromIndex == to.index then
    return false
  end
  if to.kind == "foundation" then
    if from.from == "foundation" then return false end
    return #cards == 1
      and M.canPlaceOnFoundation(cards[1], game.foundations[to.index])
  elseif to.kind == "tableau" then
    return M.canPlaceOnTableau(cards[1], game.tableau[to.index])
  end
  return false
end

function M.applyMoveKlondike(game, from, to, cards)
  if not M.canDropKlondike(game, cards, from, to) then
    return { ok = false }
  end
  snapshotK(game)
  local flipped = nil
  if from.from == "tableau" then
    local col = game.tableau[from.fromIndex]
    for _ = from.cardIndex, #col do table.remove(col) end
    if #col > 0 and not col[#col].faceUp then
      col[#col].faceUp = true
      flipped = col[#col].id
    end
  elseif from.from == "waste" then
    table.remove(game.waste)
  elseif from.from == "foundation" then
    table.remove(game.foundations[from.fromIndex])
  end
  if to.kind == "foundation" then
    local f = game.foundations[to.index]
    f[#f + 1] = cards[1]
  else
    local col = game.tableau[to.index]
    for _, c in ipairs(cards) do col[#col + 1] = c end
  end
  if game.scoring == "vegas" then
    if to.kind == "foundation" then
      game.score = game.score + M.VEGAS_PER_CARD
    end
    if from.from == "foundation" then
      game.score = game.score - M.VEGAS_PER_CARD
    end
  end
  game.moves = game.moves + 1
  return { ok = true, flipped = flipped }
end

function M.drawFromStock(game)
  if #game.stock == 0 and (#game.waste == 0 or not M.canRedeal(game)) then
    return { ok = false, drawn = {}, recycled = false,
      reason = #game.waste > 0 and "no-redeals" or "empty" }
  end
  snapshotK(game)
  local drawn, recycled = {}, false
  if #game.stock == 0 then
    local stock = {}
    for i = #game.waste, 1, -1 do
      local c = game.waste[i]
      stock[#stock + 1] = { suit = c.suit, rank = c.rank,
        color = c.color, faceUp = false, id = c.id }
    end
    game.stock, game.waste = stock, {}
    game.redeals = (game.redeals or 0) + 1
    recycled = true
  else
    local n = math.min(game.draw == 3 and 3 or 1, #game.stock)
    for _ = 1, n do
      local c = table.remove(game.stock)
      c.faceUp = true
      game.waste[#game.waste + 1] = c
      drawn[#drawn + 1] = c.id
    end
  end
  game.moves = game.moves + 1
  return { ok = true, drawn = drawn, recycled = recycled }
end

-- Spider (spider.js)
M.SPIDER_COLUMNS = 10
M.SPIDER_RUNS = 8

function M.createSpider(deck, opts)
  opts = opts or {}
  local suits = opts.suits or 1
  local cards = {}
  for i, c in ipairs(deck or M.newSpiderDeck(suits)) do cards[i] = c end
  local tableau = {}
  for i = 1, M.SPIDER_COLUMNS do tableau[i] = {} end
  for i = 0, 53 do
    local col = tableau[(i % M.SPIDER_COLUMNS) + 1]
    col[#col + 1] = table.remove(cards)
  end
  for _, col in ipairs(tableau) do col[#col].faceUp = true end
  return {
    kind = "spider", suits = suits, tableau = tableau,
    foundations = {}, stock = cards, moves = 0, history = {},
  }
end

local function snapshotS(game)
  pushHistory(game, {
    tableau = copyPiles(game.tableau),
    foundations = copyPiles(game.foundations),
    stock = copyPile(game.stock), moves = game.moves,
  })
end

function M.undoSpider(game)
  if #game.history == 0 then return false end
  local prev = table.remove(game.history)
  game.tableau, game.foundations = prev.tableau, prev.foundations
  game.stock, game.moves = prev.stock, prev.moves
  return true
end

function M.isRun(cards)
  if #cards == 0 then return false end
  for _, c in ipairs(cards) do if not c.faceUp then return false end end
  for i = 2, #cards do
    if cards[i].suit ~= cards[1].suit then return false end
    if M.RANK_VAL[cards[i - 1].rank] ~= M.RANK_VAL[cards[i].rank] + 1 then
      return false
    end
  end
  return true
end

function M.canPlaceOnSpider(card, target)
  if #target == 0 then return true end
  local top = target[#target]
  return top.faceUp
    and M.RANK_VAL[top.rank] == M.RANK_VAL[card.rank] + 1
end

function M.canDropSpider(game, cards, from, to)
  if to.kind ~= "tableau" then return false end
  if from.from == "tableau" and from.fromIndex == to.index then
    return false
  end
  return M.isRun(cards)
    and M.canPlaceOnSpider(cards[1], game.tableau[to.index])
end

function M.autoTargetsSpider(game, from, cards)
  if not M.isRun(cards) then return {} end
  local same, any, empty = {}, {}, {}
  for i, col in ipairs(game.tableau) do
    local to = { kind = "tableau", index = i }
    if M.canDropSpider(game, cards, from, to) then
      if #col == 0 then
        if from.cardIndex > 1 then empty[#empty + 1] = to end
      elseif col[#col].suit == cards[1].suit then
        same[#same + 1] = to
      else
        any[#any + 1] = to
      end
    end
  end
  local out = {}
  for _, t in ipairs(same) do out[#out + 1] = t end
  for _, t in ipairs(any) do out[#out + 1] = t end
  for _, t in ipairs(empty) do out[#out + 1] = t end
  return out
end

local function flipTop(col, flipped)
  local top = col[#col]
  if top and not top.faceUp then
    top.faceUp = true
    if flipped then flipped[#flipped + 1] = top.id end
    return top.id
  end
  return nil
end

local function collectRun(game, i, flipped)
  local col = game.tableau[i]
  if #col < 13 then return nil end
  local tail = sliceFrom(col, #col - 12)
  if tail[1].rank ~= "K" or not M.isRun(tail) then return nil end
  for _ = 1, 13 do table.remove(col) end
  game.foundations[#game.foundations + 1] = tail
  flipTop(col, flipped)
  return tail[1].id
end

function M.applyMoveSpider(game, from, to, cards)
  if not M.canDropSpider(game, cards, from, to) then
    return { ok = false, flipped = {}, completed = {} }
  end
  local src = game.tableau[from.fromIndex]
  if #src - from.cardIndex + 1 ~= #cards
    or not src[from.cardIndex]
    or src[from.cardIndex].id ~= cards[1].id then
    return { ok = false, flipped = {}, completed = {} }
  end
  snapshotS(game)
  for _ = from.cardIndex, #src do table.remove(src) end
  local dst = game.tableau[to.index]
  for _, c in ipairs(cards) do dst[#dst + 1] = c end
  local flipped, completed = {}, {}
  flipTop(src, flipped)
  local run = collectRun(game, to.index, flipped)
  if run then completed[#completed + 1] = run end
  game.moves = game.moves + 1
  return { ok = true, flipped = flipped, completed = completed }
end

function M.dealRowSpider(game)
  if #game.stock == 0 then
    return { ok = false, drawn = {}, reason = "empty" }
  end
  for _, col in ipairs(game.tableau) do
    if #col == 0 then
      return { ok = false, drawn = {}, reason = "empty-column" }
    end
  end
  snapshotS(game)
  local drawn = {}
  for _, col in ipairs(game.tableau) do
    local c = table.remove(game.stock)
    c.faceUp = true
    col[#col + 1] = c
    drawn[#drawn + 1] = c.id
  end
  local flipped, completed = {}, {}
  for i = 1, #game.tableau do
    local run = collectRun(game, i, flipped)
    if run then completed[#completed + 1] = run end
  end
  game.moves = game.moves + 1
  return { ok = true, drawn = drawn, flipped = flipped,
    completed = completed }
end

function M.isWonSpider(game)
  return #game.foundations == M.SPIDER_RUNS
end

-- Modos (modes.js)
M.MODES = {
  { key = "klondike-1", label = "Klondike: robar 1", game = "klondike",
    opts = { draw = 1, scoring = "standard" } },
  { key = "klondike-3", label = "Klondike: robar 3", game = "klondike",
    opts = { draw = 3, scoring = "standard" } },
  { key = "vegas-1", label = "Vegas: robar 1", game = "klondike",
    opts = { draw = 1, scoring = "vegas" } },
  { key = "vegas-3", label = "Vegas: robar 3", game = "klondike",
    opts = { draw = 3, scoring = "vegas" } },
  { key = "spider-1", label = "Spider: 1 palo", game = "spider",
    opts = { suits = 1 } },
  { key = "spider-2", label = "Spider: 2 palos", game = "spider",
    opts = { suits = 2 } },
  { key = "spider-4", label = "Spider: 4 palos", game = "spider",
    opts = { suits = 4 } },
}
function M.findMode(key)
  for _, m in ipairs(M.MODES) do if m.key == key then return m end end
  return nil
end
function M.dealMode(key, random)
  local mode = M.findMode(key) or M.MODES[1]
  if mode.game == "spider" then
    return M.createSpider(M.newSpiderDeck(mode.opts.suits, random),
      mode.opts)
  end
  return M.createKlondike(M.newDeck(random), mode.opts)
end

-- Serialización propia del port (continuar partida).
local function pileToText(pile)
  local parts = {}
  for _, c in ipairs(pile) do
    parts[#parts + 1] = c.suit .. c.rank .. (c.faceUp and "u" or "d")
  end
  return table.concat(parts, ",")
end
local function pileFromText(text)
  local pile = {}
  if not text or text == "" then return pile end
  for code in text:gmatch("[^,]+") do
    local suit, rest = code:sub(1, 1), code:sub(2)
    local face = rest:sub(-1)
    local rank = rest:sub(1, -2)
    pile[#pile + 1] = { suit = suit, rank = rank,
      color = M.SUIT_COLOR[suit], faceUp = face == "u",
      id = suit .. rank }
  end
  return pile
end

function M.serialize(game, modeKey, seconds)
  local lines = { "v1", "mode=" .. modeKey,
    "moves=" .. game.moves, "seconds=" .. math.floor(seconds or 0) }
  if game.kind == "klondike" then
    lines[#lines + 1] = "score=" .. game.score
    lines[#lines + 1] = "redeals=" .. (game.redeals or 0)
    lines[#lines + 1] = "stock=" .. pileToText(game.stock)
    lines[#lines + 1] = "waste=" .. pileToText(game.waste)
    for i, f in ipairs(game.foundations) do
      lines[#lines + 1] = "f" .. i .. "=" .. pileToText(f)
    end
  else
    lines[#lines + 1] = "stock=" .. pileToText(game.stock)
    lines[#lines + 1] = "runs=" .. #game.foundations
    for i, f in ipairs(game.foundations) do
      lines[#lines + 1] = "f" .. i .. "=" .. pileToText(f)
    end
  end
  for i, col in ipairs(game.tableau) do
    lines[#lines + 1] = "t" .. i .. "=" .. pileToText(col)
  end
  return table.concat(lines, "\n") .. "\n"
end

function M.deserialize(text)
  if not text then return nil end
  local kv = {}
  for line in text:gmatch("[^\n]+") do
    local k, v = line:match("^([%w]+)=(.*)$")
    if k then kv[k] = v end
  end
  local mode = M.findMode(kv.mode or "")
  if not mode then return nil end
  local game
  if mode.game == "spider" then
    game = { kind = "spider", suits = mode.opts.suits, tableau = {},
      foundations = {}, stock = pileFromText(kv.stock),
      moves = tonumber(kv.moves) or 0, history = {} }
    for i = 1, 10 do
      game.tableau[i] = pileFromText(kv["t" .. i])
    end
    for i = 1, tonumber(kv.runs) or 0 do
      game.foundations[i] = pileFromText(kv["f" .. i])
    end
  else
    game = { kind = "klondike", draw = mode.opts.draw,
      scoring = mode.opts.scoring, tableau = {}, foundations = {},
      stock = pileFromText(kv.stock), waste = pileFromText(kv.waste),
      moves = tonumber(kv.moves) or 0,
      score = tonumber(kv.score) or 0,
      redeals = tonumber(kv.redeals) or 0, history = {} }
    for i = 1, 7 do game.tableau[i] = pileFromText(kv["t" .. i]) end
    for i = 1, 4 do
      game.foundations[i] = pileFromText(kv["f" .. i])
    end
  end
  return game, mode.key, tonumber(kv.seconds) or 0
end

return M
