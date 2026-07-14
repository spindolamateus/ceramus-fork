-- driver.lua : dirige partidas headless sobre o codigo real do cartucho.
-- carregar DEPOIS de shim.lua e do cartucho (preprocessado).
-- funciona nos dois rulesets: v1.3 (original) e v1.4 (corrigido).
-- deteccao de ruleset: v1.4 define deck_max/zone_to_tile; v1.3 nao.

local TURN_LIMIT = 2000
local SAMPLE_MOVES_EVERY = 500 -- 1 a cada N seeds guarda o log jogada a jogada

-- regras experimentais de derrota (setadas pelo harness de experimentos):
--   exp_rules = {
--     piece_budget    = N, -- derrota ao colocar a N-esima peca sem vencer
--     buy_price_every = K, -- preco da compra sobe 1 a cada K compras
--     deck_decay_every= K, -- o deck perde 1 peca a cada K turnos ("mare")
--   }
-- nil = regras oficiais do cartucho, sem alteracao.
exp_rules = nil

local cur_st = nil -- stats da partida em andamento (para regras experimentais)

local function exp_buy_price()
  if exp_rules and exp_rules.buy_price_every and cur_st then
    return 1 + math.floor(cur_st.n_buys / exp_rules.buy_price_every)
  end
  return 1
end

-- utilidades puras -----------------------------------------------------------

local function copy_shape(s)
  local c = {}
  for i = 1, #s do c[i] = { s[i][1], s[i][2] } end
  return c
end

-- mesma matematica de rotacao do cartucho, sem tocar estado global
local function rot_shape(s)
  local ns, mx, my = {}, 99, 99
  for i = 1, #s do
    local nx, ny = -s[i][2], s[i][1]
    ns[i] = { nx, ny }
    if nx < mx then mx = nx end
    if ny < my then my = ny end
  end
  for i = 1, #ns do
    ns[i][1] = ns[i][1] - mx
    ns[i][2] = ns[i][2] - my
  end
  return ns
end

-- tile que o modelo exige na celula (v1.4 usa zone_to_tile; v1.3 e' direto)
local function target_tile(x, y)
  if zone_to_tile ~= nil then return zone_to_tile[zones[x][y]] end
  return zones[x][y]
end

local function fits_at(s, ax, ay)
  for i = 1, #s do
    local nx, ny = ax + s[i][1], ay + s[i][2]
    if nx > board_size or ny > board_size or #board[nx][ny] >= max_stack then
      return false
    end
  end
  return true
end

-- todas as jogadas de encaixe legais: peca x rotacao x ancora
local function legal_moves()
  local mv = {}
  for h = 1, #hand do
    local s = hand[h].shape
    for r = 0, 3 do
      if r > 0 then s = rot_shape(s) end
      for x = 1, board_size do
        for y = 1, board_size do
          if fits_at(s, x, y) then
            mv[#mv + 1] = { h = h, r = r, x = x, y = y, shape = s }
          end
        end
      end
    end
  end
  return mv
end

-- quantas celulas ja replicam o modelo (topo == tile exigido)
local function completion_count()
  local n = 0
  for x = 1, board_size do
    for y = 1, board_size do
      local st = board[x][y]
      if #st > 0 and st[#st] == target_tile(x, y) then n = n + 1 end
    end
  end
  return n
end

-- ganho liquido de celulas corretas se a jogada for feita
local function move_gain(m)
  local tiles, g = hand[m.h].tiles, 0
  for i = 1, #m.shape do
    local nx, ny = m.x + m.shape[i][1], m.y + m.shape[i][2]
    local st = board[nx][ny]
    local was = #st > 0 and st[#st] == target_tile(nx, ny)
    local will = tiles[i] == target_tile(nx, ny)
    if will and not was then g = g + 1 end
    if was and not will then g = g - 1 end
  end
  return g
end

local function can_buy()
  if score < exp_buy_price() then return false end
  if deck_max ~= nil and deck_count >= deck_max then return false end
  return true
end

local function nonempty_cells()
  local c = {}
  for x = 1, board_size do
    for y = 1, board_size do
      if #board[x][y] > 0 then c[#c + 1] = { x = x, y = y } end
    end
  end
  return c
end

local function wrong_top_cells()
  local c = {}
  for x = 1, board_size do
    for y = 1, board_size do
      local st = board[x][y]
      if #st > 0 and st[#st] ~= target_tile(x, y) then
        c[#c + 1] = { x = x, y = y, h = #st }
      end
    end
  end
  return c
end

local function pick(list) return list[flr(rnd(#list)) + 1] end

-- acoes ----------------------------------------------------------------------

-- replica o bloco inline da lixeira de update_game (custo 1, remove topo,
-- roda as mesmas checagens que o jogo roda)
local function do_trash(x, y)
  local stack = board[x][y]
  score = score - 1
  deli(stack, #stack)
  check_win_condition()
  check_game_over()
end

local function do_place(m)
  trash_mode = false
  selected_idx = m.h
  hand[m.h].shape = copy_shape(m.shape) -- rotacao escolhida pelo bot
  place_piece(m.x, m.y)
end

-- politicas ------------------------------------------------------------------

local function best_moves_by_gain(mv)
  local best, bg = {}, -99
  for i = 1, #mv do
    local g = move_gain(mv[i])
    if g > bg then
      bg = g
      best = { mv[i] }
    elseif g == bg then
      best[#best + 1] = mv[i]
    end
  end
  return best, bg
end

-- sem encaixe possivel: tenta comprar (pode destravar no v1.3); senao
-- lixeira aleatoria; senao nada -> softlock (so' alcancavel no v1.3,
-- no v1.4 o check_game_over ja teria encerrado)
local function fallback_action()
  if can_buy() then return { t = 'buy' } end
  if score >= 1 then
    local cells = nonempty_cells()
    if #cells > 0 then return { t = 'trash', c = pick(cells) } end
  end
  return nil
end

local function pick_action(policy, mv)
  if policy == 'random' then
    if #mv > 0 then return { t = 'place', m = pick(mv) } end
    return fallback_action()
  end

  if policy == 'greedy' then
    if #mv > 0 then
      local best = best_moves_by_gain(mv)
      return { t = 'place', m = pick(best) }
    end
    return fallback_action()
  end

  -- smart: greedy + gestao de deck + lixeira corretiva
  -- colocar peca consome 1 do deck (reposicao da mao), entao compra cedo
  if deck_count <= 2 and can_buy() then return { t = 'buy' } end
  if #mv > 0 then
    local best, bg = best_moves_by_gain(mv)
    if bg <= 0 and score >= 2 then
      -- nenhuma jogada melhora o modelo: apaga o topo errado mais alto
      -- (libera espaco e pode revelar tile certo embaixo)
      local wrong = wrong_top_cells()
      if #wrong > 0 then
        local bestc, bh = {}, -1
        for i = 1, #wrong do
          if wrong[i].h > bh then
            bh = wrong[i].h
            bestc = { wrong[i] }
          elseif wrong[i].h == bh then
            bestc[#bestc + 1] = wrong[i]
          end
        end
        return { t = 'trash', c = pick(bestc) }
      end
    end
    return { t = 'place', m = pick(best) }
  end
  return fallback_action()
end

-- serializacao json ----------------------------------------------------------

local function jval(v)
  local ty = type(v)
  if ty == 'number' then
    if v % 1 == 0 then return string.format('%d', v) end
    return string.format('%.4f', v)
  elseif ty == 'boolean' then
    return v and 'true' or 'false'
  elseif ty == 'string' then
    return '"' .. v .. '"'
  elseif ty == 'table' then
    local parts = {}
    if #v > 0 or next(v) == nil then
      for i = 1, #v do parts[#parts + 1] = jval(v[i]) end
      return '[' .. table.concat(parts, ',') .. ']'
    end
    -- chaves ordenadas: a ordem de pairs() varia entre VMs e quebraria
    -- a comparacao byte a byte do teste de determinismo
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys)
    for i = 1, #keys do
      parts[#parts + 1] = '"' .. keys[i] .. '":' .. jval(v[keys[i]])
    end
    return '{' .. table.concat(parts, ',') .. '}'
  end
  return 'null'
end

-- partida --------------------------------------------------------------------

function run_match(seed, policy)
  srand(seed)
  reset_game()
  game_state = state_game

  local sample = (seed % SAMPLE_MOVES_EVERY == 0)
  local st = {
    seed = seed,
    policy = policy,
    turns = 0,
    n_places = 0,
    n_trashes = 0,
    n_buys = 0,
    tiles_placed = 0,
    tiles_matched = 0,
    points_earned = 0,
    points_spent = 0,
    pts_h0 = 0,
    pts_h1 = 0,
    pts_h2 = 0,
    min_score = score,
    max_score = score,
    min_deck = deck_count,
    max_deck = deck_count,
    completion_max = 0,
    softlock = false,
  }
  if sample then st.moves = {} end
  cur_st = st

  while (not game_won) and (not game_lost) and st.turns < TURN_LIMIT do
    st.turns = st.turns + 1
    local mv = legal_moves()
    local a = pick_action(policy, mv)
    if a == nil then
      st.softlock = true
      break
    end

    if a.t == 'place' then
      -- contabiliza acertos/pontos por altura ANTES de colocar
      local m, tiles = a.m, hand[a.m.h].tiles
      for i = 1, #m.shape do
        local nx, ny = m.x + m.shape[i][1], m.y + m.shape[i][2]
        if tiles[i] == target_tile(nx, ny) then
          st.tiles_matched = st.tiles_matched + 1
          local hgt = #board[nx][ny]
          if hgt == 0 then st.pts_h0 = st.pts_h0 + 1
          elseif hgt == 1 then st.pts_h1 = st.pts_h1 + 3
          elseif hgt == 2 then st.pts_h2 = st.pts_h2 + 5 end
        end
      end
      st.tiles_placed = st.tiles_placed + #m.shape
      do_place(m)
      st.n_places = st.n_places + 1
      -- experimento: orcamento de pecas (derrota ao estourar sem vencer)
      if exp_rules and exp_rules.piece_budget
         and st.n_places >= exp_rules.piece_budget
         and not game_won and not game_lost then
        game_lost = true
        st.budget_out = true
      end
    elseif a.t == 'buy' then
      -- experimento: inflacao da compra (preco > 1 cobra a diferenca aqui;
      -- buy_piece_deck cobra o 1 restante)
      local price = exp_buy_price()
      if price > 1 then score = score - (price - 1) end
      buy_piece_deck()
      st.n_buys = st.n_buys + 1
      st.points_spent = st.points_spent + price
    else
      do_trash(a.c.x, a.c.y)
      st.n_trashes = st.n_trashes + 1
      st.points_spent = st.points_spent + 1
    end

    -- experimento: mare no deck (perde 1 peca a cada K turnos)
    if exp_rules and exp_rules.deck_decay_every
       and st.turns % exp_rules.deck_decay_every == 0
       and not game_won and not game_lost then
      deck_count = deck_count - 1
      if deck_count < 0 then deck_count = 0 end
      st.decayed = (st.decayed or 0) + 1
      check_game_over()
    end

    if score < st.min_score then st.min_score = score end
    if score > st.max_score then st.max_score = score end
    if deck_count < st.min_deck then st.min_deck = deck_count end
    if deck_count > st.max_deck then st.max_deck = deck_count end
    local comp = completion_count()
    if comp > st.completion_max then st.completion_max = comp end

    if sample then
      st.moves[#st.moves + 1] = {
        t = a.t, s = score, d = deck_count, hd = #hand, l = #mv, c = comp,
      }
    end
  end

  st.points_earned = st.pts_h0 + st.pts_h1 + st.pts_h2
  st.score_end = score
  st.deck_end = deck_count
  st.hand_end = #hand
  st.completion_end = completion_count()
  st.fits_end = #legal_moves() > 0 -- para validar o game over "travou"

  if game_won then
    st.outcome = 'win'
    st.moves_to_win = st.turns
  elseif game_lost then
    if st.budget_out then
      st.outcome = 'gameover_budget'
    elseif deck_max ~= nil then
      if deck_count <= 0 then st.outcome = 'gameover_deck' else st.outcome = 'gameover_stuck' end
    else
      st.outcome = 'gameover_empty'
      -- game over falso do v1.3: perdeu podendo comprar (score >= 1)
      st.false_gameover = score >= 1
    end
  elseif st.softlock then
    st.outcome = 'softlock'
  else
    st.outcome = 'turn_limit'
  end

  return st
end

-- lote: uma travessia js<->lua por chamada, devolve jsonl
function run_batch(seed_start, count, policy, ruleset_name)
  local out = {}
  for i = 0, count - 1 do
    local st = run_match(seed_start + i, policy)
    st.ruleset = ruleset_name
    out[#out + 1] = jval(st)
  end
  return table.concat(out, '\n')
end
