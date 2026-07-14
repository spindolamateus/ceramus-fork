// experiments_tz.mjs : simula a proposta do PO — "modelo tetromino":
//   - o MODEL e' particionado em 9 zonas-tetromino conexas de 4 celulas,
//     uma cor por zona (mesmo algoritmo da versao web antiga do jogo);
//   - pontuacao: +1 ponto CADA VEZ que uma zona do modelo e' replicada no
//     board (4 topos corretos). o bonus por altura (1/3/5) deixa de existir;
//   - vitoria continua sendo replicar 100% o modelo (= todas as zonas).
//
// tudo injetado por cima da v1.4 — o cartucho nao muda.
//
// uso: node experiments_tz.mjs [--n 20000] [--workers 8]
// saida: data/experiments_tz.jsonl (campo "ruleset" = nome da variante)

import { readFileSync, writeFileSync, mkdirSync, readdirSync, appendFileSync, rmSync, existsSync } from 'node:fs'
import { Worker } from 'node:worker_threads'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'
import os from 'node:os'
import { LuaFactory } from 'wasmoon'
import { p8ToLua } from './preprocess.mjs'

const SIM_DIR = dirname(fileURLToPath(import.meta.url))

function arg(name, def) {
  const i = process.argv.indexOf(`--${name}`)
  if (i === -1) return def
  const v = process.argv[i + 1]
  return v && !v.startsWith('--') ? v : true
}

const N = parseInt(arg('n', 20000), 10)
const nWorkers = parseInt(arg('workers', Math.max(1, Math.min(8, os.cpus().length - 2))), 10)
const outDir = join(SIM_DIR, 'data')

// nucleo do modelo tetromino, injetado apos shim + cartucho + driver
const TZ_CORE = `
TZ = { deck0 = 15, score0 = 5, pts = 1, bonus_deck = 0 }

-- particiona o 6x6 em 9 regioes conexas de 4 celulas (tetrominos livres),
-- por crescimento de regiao — mesmo metodo do generateRandomLayout da
-- versao web antiga
function tz_partition()
  local dirs = {{-1,0},{1,0},{0,-1},{0,1}}
  for attempt = 1, 800 do
    local grid = {}
    for x = 1, board_size do
      grid[x] = {}
      for y = 1, board_size do grid[x][y] = 0 end
    end
    local ok = true
    for zi = 1, 9 do
      local sx, sy = nil, nil
      for x = 1, board_size do
        for y = 1, board_size do
          if grid[x][y] == 0 and sx == nil then sx, sy = x, y end
        end
      end
      if sx == nil then ok = false break end
      grid[sx][sy] = zi
      local region = {{sx, sy}}
      while #region < 4 do
        local frontier, seen = {}, {}
        for i = 1, #region do
          for d = 1, 4 do
            local nx = region[i][1] + dirs[d][1]
            local ny = region[i][2] + dirs[d][2]
            if nx >= 1 and nx <= board_size and ny >= 1 and ny <= board_size
               and grid[nx][ny] == 0 then
              local key = nx * 16 + ny
              if not seen[key] then
                seen[key] = true
                frontier[#frontier + 1] = {nx, ny}
              end
            end
          end
        end
        if #frontier == 0 then ok = false break end
        local pick = frontier[flr(rnd(#frontier)) + 1]
        grid[pick[1]][pick[2]] = zi
        region[#region + 1] = pick
      end
      if not ok then break end
    end
    if ok then return grid end
  end
  return nil
end

local tz_orig_reset = reset_game
function reset_game()
  tz_orig_reset()
  score = TZ.score0
  deck_count = TZ.deck0 - 5 -- a mao inicial (5 pecas) ja saiu do deck

  local grid = tz_partition()
  assert(grid ~= nil, 'tz: particao do modelo falhou')
  zone_grid = grid
  zone_color = {}
  zone_cells = {}
  zone_done = {}
  for zi = 1, 9 do
    zone_color[zi] = flr(rnd(4)) + 1
    zone_cells[zi] = {}
    zone_done[zi] = false
  end
  for x = 1, board_size do
    for y = 1, board_size do
      local zi = grid[x][y]
      zones[x][y] = zone_color[zi]
      local c = zone_cells[zi]
      c[#c + 1] = {x, y}
    end
  end
end

-- sem pontos por altura/tile: a unica renda e' replicar zonas
function get_points_for_placement() return 0 end

-- +1 ponto na TRANSICAO de zona incompleta -> replicada
-- (quebrar nao tira ponto, mas rearma a zona)
function tz_award()
  for zi = 1, 9 do
    local done = true
    local cells = zone_cells[zi]
    for i = 1, #cells do
      local st = board[cells[i][1]][cells[i][2]]
      if #st == 0 or st[#st] ~= zone_to_tile[zone_color[zi]] then
        done = false
        break
      end
    end
    if done and not zone_done[zi] then
      score = score + TZ.pts
      if TZ.bonus_deck > 0 then
        deck_count = deck_count + TZ.bonus_deck
        if deck_count > deck_max then deck_count = deck_max end
      end
      zone_done[zi] = true
    elseif not done then
      zone_done[zi] = false
    end
  end
end

-- check_win_condition e' chamado apos place E apos trash: e' o ponto certo
-- para premiar zonas antes de testar a vitoria (que continua 36/36)
local tz_orig_check_win = check_win_condition
function check_win_condition()
  tz_award()
  tz_orig_check_win()
end
`

// deck pode chegar a 0 sem derrota instantanea: joga ate a mao esvaziar
const SOFTDECK = `
function check_game_over()
  if game_won or game_lost then return end
  if not any_piece_fits() then
    game_lost = true
    music(-1)
    sfx(6)
  end
end
`

const VARIANTS = {
  // proposta do PO ao pe' da letra: 1 pt por zona replicada
  tz_base: `${TZ_CORE}\nexp_rules = nil`,
  // balance: deck/score iniciais seguram o jogo?
  tz_deck18: `${TZ_CORE}\nexp_rules = nil\nTZ.deck0 = 18`,
  tz_deck21: `${TZ_CORE}\nexp_rules = nil\nTZ.deck0 = 21`,
  tz_score8: `${TZ_CORE}\nexp_rules = nil\nTZ.score0 = 8`,
  // balance: renda por zona replicada
  tz_pts2: `${TZ_CORE}\nexp_rules = nil\nTZ.pts = 2`,
  tz_pts3: `${TZ_CORE}\nexp_rules = nil\nTZ.pts = 3`,
  tz_pts4: `${TZ_CORE}\nexp_rules = nil\nTZ.pts = 4`,
  tz_pts2_deck18: `${TZ_CORE}\nexp_rules = nil\nTZ.pts = 2\nTZ.deck0 = 18`,
  // balance: zona replicada devolve pecas ao deck (renda na moeda que falta)
  tz_zonedeck: `${TZ_CORE}\nexp_rules = nil\nTZ.bonus_deck = 2`,
  // end games candidatos sobre a economia nova
  tz_softdeck: `${TZ_CORE}\nexp_rules = nil\n${SOFTDECK}`,
  tz_decay3: `${TZ_CORE}\nexp_rules = { deck_decay_every = 3 }`,
  tz_decay5: `${TZ_CORE}\nexp_rules = { deck_decay_every = 5 }`,
  tz_budget24: `${TZ_CORE}\nexp_rules = { piece_budget = 24 }`,
  tz_budget28: `${TZ_CORE}\nexp_rules = { piece_budget = 28 }`,
}

const shim = readFileSync(join(SIM_DIR, 'shim.lua'), 'utf8')
const driver = readFileSync(join(SIM_DIR, 'driver.lua'), 'utf8')
const cart = p8ToLua(readFileSync(join(SIM_DIR, '..', 'ceramus v1.3.p8'), 'utf8'))

const sources = {}
for (const [name, snippet] of Object.entries(VARIANTS)) {
  sources[name] = `${shim}\n${cart}\n${driver}\n${snippet}`
}

// ---------------------------------------------------------------- sanidade
// antes do sweep: valida particao, pontuacao por zona e vitoria numa VM
{
  const factory = new LuaFactory()
  const lua = await factory.createEngine()
  await lua.doString(sources.tz_base)
  await lua.doString('_init()')
  await lua.doString(`
    srand(42) reset_game() game_state = state_game

    -- 9 zonas de exatamente 4 celulas cobrindo o tabuleiro, cores coerentes
    local count = {}
    for x = 1, board_size do
      for y = 1, board_size do
        local zi = zone_grid[x][y]
        assert(zi >= 1 and zi <= 9, 'zona invalida')
        count[zi] = (count[zi] or 0) + 1
        assert(zones[x][y] == zone_color[zi], 'cor da celula difere da zona')
      end
    end
    for zi = 1, 9 do assert(count[zi] == 4, 'zona sem 4 celulas') end

    -- conexidade de cada zona (flood a partir da 1a celula)
    local dirs = {{-1,0},{1,0},{0,-1},{0,1}}
    for zi = 1, 9 do
      local cells = zone_cells[zi]
      local mark = {}
      local stack = { cells[1] }
      mark[cells[1][1] * 16 + cells[1][2]] = true
      local reached = 1
      while #stack > 0 do
        local c = table.remove(stack)
        for d = 1, 4 do
          local nx, ny = c[1] + dirs[d][1], c[2] + dirs[d][2]
          if nx >= 1 and nx <= board_size and ny >= 1 and ny <= board_size
             and zone_grid[nx][ny] == zi and not mark[nx * 16 + ny] then
            mark[nx * 16 + ny] = true
            reached = reached + 1
            stack[#stack + 1] = {nx, ny}
          end
        end
      end
      assert(reached == 4, 'zona '..zi..' desconexa')
    end

    -- pontuacao: completar uma zona da +1, uma vez; recompletar rearma
    score = 5
    local cells = zone_cells[1]
    for i = 1, 4 do
      board[cells[i][1]][cells[i][2]] = { zone_to_tile[zone_color[1]] }
    end
    check_win_condition()
    assert(score == 6, 'completar zona deveria dar 1 ponto, score='..score)
    check_win_condition()
    assert(score == 6, 'zona completa nao pode pagar duas vezes')
    board[cells[1][1]][cells[1][2]] = {}
    check_win_condition()
    assert(score == 6, 'quebrar zona nao tira ponto')
    board[cells[1][1]][cells[1][2]] = { zone_to_tile[zone_color[1]] }
    check_win_condition()
    assert(score == 7, 'recompletar zona paga de novo')

    -- sem pontos por altura
    assert(get_points_for_placement(1, 1, { shape = {{0,0}}, tiles = {1} }) == 0,
      'pontos por altura deveriam estar desligados')

    -- vitoria: todas as zonas replicadas
    for x = 1, board_size do
      for y = 1, board_size do
        board[x][y] = { zone_to_tile[zones[x][y]] }
      end
    end
    check_win_condition()
    assert(game_won == true, 'todas as zonas replicadas deveria vencer')
  `)
  lua.global.close()
  console.log('sanidade do modelo tetromino: ok')
}

// ---------------------------------------------------------------- sweep
const shardDir = join(outDir, 'tz-shards')
mkdirSync(shardDir, { recursive: true })

const perWorker = Array.from({ length: nWorkers }, () => [])
for (const name of Object.keys(VARIANTS)) {
  const base = Math.floor(N / nWorkers)
  let seed = 1
  for (let w = 0; w < nWorkers; w++) {
    const count = base + (w < N % nWorkers ? 1 : 0)
    if (count === 0) continue
    perWorker[w].push({
      ruleset: name,
      policy: 'smart',
      seedStart: seed,
      count,
      shardPath: join(shardDir, `${name}_w${w}.jsonl`),
    })
    seed += count
  }
}

const total = N * Object.keys(VARIANTS).length
let doneCount = 0
const t0 = Date.now()
console.log(`modelo tetromino: ${Object.keys(VARIANTS).length} variantes x ${N} partidas (smart) = ${total}`)

await Promise.all(
  perWorker.map((assignments, w) => {
    if (assignments.length === 0) return Promise.resolve()
    return new Promise((resolve, reject) => {
      const worker = new Worker(join(SIM_DIR, 'worker.mjs'), {
        workerData: { sources, assignments, batchSize: 250, recycleEvery: 1000 },
      })
      worker.on('message', (msg) => {
        if (msg.type === 'progress') {
          doneCount += msg.n
          process.stdout.write(`\r${doneCount}/${total} (${((doneCount / total) * 100).toFixed(1)}%)   `)
        } else if (msg.type === 'done') resolve()
      })
      worker.on('error', reject)
      worker.on('exit', (code) => {
        if (code !== 0) reject(new Error(`worker ${w} saiu com codigo ${code}`))
      })
    })
  }),
)

const outPath = join(outDir, 'experiments_tz.jsonl')
if (existsSync(outPath)) rmSync(outPath)
writeFileSync(outPath, '')
for (const f of readdirSync(shardDir).sort()) {
  appendFileSync(outPath, readFileSync(join(shardDir, f)))
}
rmSync(shardDir, { recursive: true })
console.log(`\nok: ${total} partidas em ${((Date.now() - t0) / 1000).toFixed(1)}s -> ${outPath}`)
