// experiments.mjs : sweep de condicoes de derrota candidatas para o jogador
// estrategico (bot smart), sobre as regras v1.4 do cartucho.
//
// cada variante e' injetada como exp_rules no driver — o cartucho nao muda.
//
// uso: node experiments.mjs [--n 20000] [--policy smart] [--workers 8]
// saida: data/experiments.jsonl (campo "ruleset" = nome da variante)

import { readFileSync, writeFileSync, mkdirSync, readdirSync, appendFileSync, rmSync, existsSync } from 'node:fs'
import { Worker } from 'node:worker_threads'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'
import os from 'node:os'
import { p8ToLua } from './preprocess.mjs'

const SIM_DIR = dirname(fileURLToPath(import.meta.url))

function arg(name, def) {
  const i = process.argv.indexOf(`--${name}`)
  if (i === -1) return def
  const v = process.argv[i + 1]
  return v && !v.startsWith('--') ? v : true
}

const N = parseInt(arg('n', 20000), 10)
const policy = String(arg('policy', 'smart'))
const nWorkers = parseInt(arg('workers', Math.max(1, Math.min(8, os.cpus().length - 2))), 10)
const outDir = join(SIM_DIR, 'data')

// economia seca: pontua 1 pt apenas quando a celula FICA correta
// (transicao errada/vazia -> correta). elimina o bonus por altura e o
// farm "empilha certo -> apaga -> repete".
const DRY_SCORING = `
function get_points_for_placement(cx, cy, piece)
    local points = 0
    for i=1,#piece.shape do
        local nx = cx + piece.shape[i][1]
        local ny = cy + piece.shape[i][2]
        local alvo = zone_to_tile[zones[nx][ny]]
        local st = board[nx][ny]
        local tinha = #st > 0 and st[#st] == alvo
        if piece.tiles[i] == alvo and not tinha then points = points + 1 end
    end
    return points
end`

// variantes de derrota em teste (sobre a v1.4 vigente)
const VARIANTS = {
  base: 'exp_rules = nil',
  // orcamento de pecas: vencer com ate N pecas colocadas
  budget20: 'exp_rules = { piece_budget = 20 }',
  budget24: 'exp_rules = { piece_budget = 24 }',
  budget28: 'exp_rules = { piece_budget = 28 }',
  // inflacao: preco da compra sobe 1 a cada K compras
  price2: 'exp_rules = { buy_price_every = 2 }',
  price4: 'exp_rules = { buy_price_every = 4 }',
  price8: 'exp_rules = { buy_price_every = 8 }',
  // mare: o deck perde 1 peca a cada K turnos
  decay1: 'exp_rules = { deck_decay_every = 1 }',
  decay2: 'exp_rules = { deck_decay_every = 2 }',
  decay3: 'exp_rules = { deck_decay_every = 3 }',
  decay5: 'exp_rules = { deck_decay_every = 5 }',
  // economia seca (sem nova condicao de derrota; muda so a renda)
  dry: `exp_rules = {}\n${DRY_SCORING}`,
  // economia seca + mare: a pressao economica volta a morder?
  drydecay3: `exp_rules = { deck_decay_every = 3 }\n${DRY_SCORING}`,
  drydecay5: `exp_rules = { deck_decay_every = 5 }\n${DRY_SCORING}`,
}

const shim = readFileSync(join(SIM_DIR, 'shim.lua'), 'utf8')
const driver = readFileSync(join(SIM_DIR, 'driver.lua'), 'utf8')
const cart = p8ToLua(readFileSync(join(SIM_DIR, '..', 'ceramus v1.3.p8'), 'utf8'))

const sources = {}
for (const [name, snippet] of Object.entries(VARIANTS)) {
  sources[name] = `${shim}\n${cart}\n${driver}\n${snippet}`
}

const shardDir = join(outDir, 'exp-shards')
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
      policy,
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
console.log(`experimentos: ${Object.keys(VARIANTS).length} variantes x ${N} partidas (${policy}) = ${total}`)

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

const outPath = join(outDir, 'experiments.jsonl')
if (existsSync(outPath)) rmSync(outPath)
writeFileSync(outPath, '')
for (const f of readdirSync(shardDir).sort()) {
  appendFileSync(outPath, readFileSync(join(shardDir, f)))
}
rmSync(shardDir, { recursive: true })
console.log(`\nok: ${total} partidas em ${((Date.now() - t0) / 1000).toFixed(1)}s -> ${outPath}`)
