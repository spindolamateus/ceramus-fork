// test.mjs : testes dirigidos das regras v1.4 + determinismo do simulador.
// uso: node test.mjs

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'
import { LuaFactory } from 'wasmoon'
import { p8ToLua } from './preprocess.mjs'

const SIM_DIR = dirname(fileURLToPath(import.meta.url))
const shim = readFileSync(join(SIM_DIR, 'shim.lua'), 'utf8')
const driver = readFileSync(join(SIM_DIR, 'driver.lua'), 'utf8')
const carts = {
  v13: p8ToLua(readFileSync(join(SIM_DIR, 'carts', 'v13.p8lua'), 'utf8')),
  v14: p8ToLua(readFileSync(join(SIM_DIR, '..', 'ceramus v1.3.p8'), 'utf8')),
}

const factory = new LuaFactory()

async function makeVM(ruleset) {
  const lua = await factory.createEngine()
  await lua.doString(`${shim}\n${carts[ruleset]}\n${driver}`)
  await lua.doString('_init()')
  return lua
}

const scenarios = [
  {
    name: 'vitoria ao completar a replica com um place',
    lua: `
      srand(7) reset_game() game_state = state_game
      for x=1,board_size do for y=1,board_size do
        board[x][y] = { zone_to_tile[zones[x][y]] }
      end end
      board[1][1] = {} board[1][2] = {} board[1][3] = {} board[1][4] = {}
      hand = { { shape = {{0,0},{0,1},{0,2},{0,3}}, tiles = {
        zone_to_tile[zones[1][1]], zone_to_tile[zones[1][2]],
        zone_to_tile[zones[1][3]], zone_to_tile[zones[1][4]] } } }
      selected_idx = 1
      deck_count = 10
      place_piece(1, 1)
      assert(game_won == true, 'esperava game_won apos completar a replica')
      assert(game_lost == false, 'game_lost nao deveria disparar junto')
    `,
  },
  {
    name: 'vitoria via lixeira (apagar topo errado revela o certo)',
    lua: `
      srand(9) reset_game() game_state = state_game
      for x=1,board_size do for y=1,board_size do
        board[x][y] = { zone_to_tile[zones[x][y]] }
      end end
      local certo = zone_to_tile[zones[2][2]]
      add(board[2][2], certo % 4 + 1) -- topo errado por cima do certo
      score = 5
      score = score - 1
      deli(board[2][2], #board[2][2])
      check_win_condition()
      check_game_over()
      assert(game_won == true, 'esperava vitoria ao revelar o tile certo')
    `,
  },
  {
    name: 'replica incompleta nao vence (celula vazia)',
    lua: `
      srand(10) reset_game() game_state = state_game
      for x=1,board_size do for y=1,board_size do
        board[x][y] = { zone_to_tile[zones[x][y]] }
      end end
      board[3][3] = {}
      check_win_condition()
      assert(game_won == false, 'celula vazia nao pode contar como replicada')
    `,
  },
  {
    name: 'game over travado mesmo com score alto (sem resgate)',
    lua: `
      srand(11) reset_game() game_state = state_game
      for x=1,board_size do for y=1,board_size do
        board[x][y] = {1, 1, 1} -- tudo no max_stack: nada encaixa
      end end
      score = 100
      check_game_over()
      assert(game_lost == true, 'esperava game over travado mesmo com score alto')
    `,
  },
  {
    name: 'game over quando o deck chega a 0',
    lua: `
      srand(13) reset_game() game_state = state_game
      deck_count = 0
      check_game_over()
      assert(game_lost == true, 'esperava game over com deck zerado')
    `,
  },
  {
    name: 'compra recusada no teto do deck (nao cobra, nao passa de 15)',
    lua: `
      srand(17) reset_game() game_state = state_game
      deck_count = deck_max
      score = 5
      buy_piece_deck()
      assert(deck_count == deck_max, 'deck nao pode passar do teto')
      assert(score == 5, 'compra recusada nao pode cobrar ponto')
    `,
  },
  {
    name: 'compra normal com mao cheia banca o deck',
    lua: `
      srand(23) reset_game() game_state = state_game
      local d0, s0 = deck_count, score
      buy_piece_deck()
      assert(deck_count == d0 + 1, 'compra com mao cheia guarda no deck')
      assert(score == s0 - 1, 'compra custa 1 ponto')
    `,
  },
  {
    name: 'estado inicial nao e vitoria nem derrota',
    lua: `
      srand(19) reset_game() game_state = state_game
      check_game_over()
      check_win_condition()
      assert(game_lost == false, 'estado inicial nao pode ser game over')
      assert(game_won == false, 'estado inicial nao pode ser vitoria')
    `,
  },
  {
    name: 'vitoria por score foi removida',
    lua: `
      srand(29) reset_game() game_state = state_game
      score = 100
      check_win_condition()
      assert(game_won == false, 'score alto nao pode mais vencer')
    `,
  },
  {
    name: 'autoplay joga partidas inteiras e emenda as proximas (frame a frame)',
    lua: `
      srand(12345)
      autoplay = true
      game_state = state_title
      local ended = 0
      local was_over = false
      local perfis = {}
      for f = 1, 120000 do
        _update()
        assert(game_state == state_game or f < 3, 'autoplay deveria iniciar sozinho do title')
        local over = game_won or game_lost
        if over and not was_over then
          ended = ended + 1
          perfis[ap_profile] = true
        end
        was_over = over
      end
      assert(ended >= 3, 'esperava >=3 partidas concluidas, veio '..ended)
      local n = 0
      for _ in pairs(perfis) do n = n + 1 end
      assert(n >= 2, 'esperava sortear perfis variados, veio '..n)
    `,
  },
]

let failures = 0

console.log('== regras v1.4 ==')
for (const s of scenarios) {
  const lua = await makeVM('v14')
  try {
    await lua.doString(s.lua)
    console.log(`  ok   ${s.name}`)
  } catch (err) {
    failures++
    console.log(`  FAIL ${s.name}\n       ${err.message}`)
  } finally {
    lua.global.close()
  }
}

console.log('== cartucho v1.3 carrega e roda ==')
{
  const lua = await makeVM('v13')
  try {
    const out = lua.global.get('run_batch')(1, 5, 'random', 'v13')
    const lines = out.trim().split('\n')
    if (lines.length !== 5) throw new Error(`esperava 5 partidas, veio ${lines.length}`)
    for (const l of lines) JSON.parse(l)
    console.log('  ok   5 partidas v1.3 rodam e produzem json valido')
  } catch (err) {
    failures++
    console.log(`  FAIL v1.3: ${err.message}`)
  } finally {
    lua.global.close()
  }
}

console.log('== determinismo: mesma seed -> mesmo trace ==')
for (const [ruleset, policy] of [['v14', 'smart'], ['v13', 'random']]) {
  const runs = []
  for (let i = 0; i < 2; i++) {
    const lua = await makeVM(ruleset)
    runs.push(lua.global.get('run_batch')(1, 40, policy, ruleset))
    lua.global.close()
  }
  if (runs[0] === runs[1]) {
    console.log(`  ok   ${ruleset}/${policy}: 40 partidas identicas byte a byte`)
  } else {
    failures++
    console.log(`  FAIL ${ruleset}/${policy}: traces divergem entre execucoes`)
  }
}

if (failures > 0) {
  console.log(`\n${failures} falha(s)`)
  process.exit(1)
}
console.log('\ntodos os testes passaram')
