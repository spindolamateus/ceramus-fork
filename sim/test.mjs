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
    name: 'modelo: 9 zonas tetromino conexas de 4 celulas cobrindo o tabuleiro',
    lua: `
      srand(31) reset_game()
      local count = {}
      for x = 1, board_size do
        for y = 1, board_size do
          local zi = zone_grid[x][y]
          assert(zi >= 1 and zi <= zone_count, 'zona invalida')
          count[zi] = (count[zi] or 0) + 1
          assert(zones[x][y] == zone_color[zi], 'cor da celula difere da zona')
        end
      end
      for zi = 1, zone_count do
        assert(count[zi] == 4, 'zona '..zi..' nao tem 4 celulas')
      end
      -- conexidade de cada zona (flood a partir da primeira celula)
      local dirs = {{-1,0},{1,0},{0,-1},{0,1}}
      for zi = 1, zone_count do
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
    `,
  },
  {
    name: 'zona replicada paga zone_pts uma unica vez (anti-farm)',
    lua: `
      srand(33) reset_game() game_state = state_game
      score = 5
      local cells = zone_cells[1]
      for i = 1, 4 do
        board[cells[i][1]][cells[i][2]] = { zone_to_tile[zone_color[1]] }
      end
      check_win_condition()
      assert(score == 5 + zone_pts, 'zona deveria pagar zone_pts, score='..score)
      check_win_condition()
      assert(score == 5 + zone_pts, 'zona completa nao pode pagar duas vezes')
      board[cells[1][1]][cells[1][2]] = {}
      check_win_condition()
      board[cells[1][1]][cells[1][2]] = { zone_to_tile[zone_color[1]] }
      check_win_condition()
      assert(score == 5 + zone_pts, 'recompletar zona nao paga de novo (anti-farm)')
    `,
  },
  {
    name: 'colocar peca sem completar zona nao pontua (fim do 1/3/5 por altura)',
    lua: `
      srand(37) reset_game() game_state = state_game
      local s0 = score
      hand = { { shape = {{0,0}}, tiles = { zone_to_tile[zones[1][1]] } } }
      selected_idx = 1
      place_piece(1, 1)
      assert(score == s0, 'sem zona completa nao ha pontos, score='..score)
    `,
  },
  {
    name: 'marcacao da zona no model e viva: quebrar apaga, recompletar reacende sem re-pagar',
    lua: `
      srand(61) reset_game() game_state = state_game
      score = 5
      local cells = zone_cells[1]
      local certo = zone_to_tile[zone_color[1]]
      for i = 1, 4 do
        board[cells[i][1]][cells[i][2]] = { certo }
      end
      check_win_condition()
      assert(zone_complete(1) == true, 'zona completa deveria marcar no model')
      assert(zone_paid[1] == true, 'zona completa deveria estar paga')
      assert(score == 5 + zone_pts, 'primeiro pagamento')
      -- destruir uma peca da zona: a marcacao apaga NA HORA
      deli(board[cells[1][1]][cells[1][2]])
      assert(zone_complete(1) == false, 'quebrou no board -> model nao pode seguir marcando completo')
      assert(zone_paid[1] == true, 'pagamento e permanente (anti-farm)')
      -- recompleta: marcacao volta, pagamento nao
      board[cells[1][1]][cells[1][2]] = { certo }
      local s0 = score
      check_win_condition()
      assert(zone_complete(1) == true, 'recompletou -> model marca de novo')
      assert(score == s0, 'recompletar nao paga de novo')
    `,
  },
  {
    name: 'combo peca perfeita: arma +50%, aplica na proxima pontuacao e consome',
    lua: `
      srand(43) reset_game() game_state = state_game
      score = 5
      -- peca 1x1 perfeita numa celula qualquer (nao completa zona)
      hand = { { shape = {{0,0}}, tiles = { zone_to_tile[zones[1][1]] } } }
      selected_idx = 1
      place_piece(1, 1)
      assert(combo_perfect_armed == true, 'peca perfeita deveria armar o combo')
      assert(score == 5, 'armar combo nao pontua por si so')
      -- completa a zona 2 manualmente: premio com +50%
      local cells = zone_cells[2]
      for i = 1, 4 do
        board[cells[i][1]][cells[i][2]] = { zone_to_tile[zone_color[2]] }
      end
      local s0 = score
      check_win_condition()
      local esperado = flr(zone_pts * (1 + combo_perfect_pct))
      assert(score == s0 + esperado, 'premio com perfect: esperava +'..esperado..', veio +'..(score - s0))
      assert(combo_perfect_armed == false, 'combo deve ser consumido ao pontuar')
    `,
  },
  {
    name: 'combo perfeito nao acumula: duas pecas perfeitas = um bonus so',
    lua: `
      srand(47) reset_game() game_state = state_game
      score = 5
      for k = 1, 2 do
        deck_count = 12 -- cada place com mao de 1 peca puxa 5 do deck
        hand = { { shape = {{0,0}}, tiles = { zone_to_tile[zones[k][k]] } } }
        selected_idx = 1
        place_piece(k, k)
      end
      assert(combo_perfect_armed == true, 'combo deveria seguir armado')
      local cells = zone_cells[3]
      for i = 1, 4 do
        board[cells[i][1]][cells[i][2]] = { zone_to_tile[zone_color[3]] }
      end
      local s0 = score
      check_win_condition()
      local esperado = flr(zone_pts * (1 + combo_perfect_pct))
      assert(score == s0 + esperado, 'bonus nao pode acumular: esperava +'..esperado..', veio +'..(score - s0))
    `,
  },
  {
    name: 'corrente: zonas em jogadas seguidas pagam o bonus da corrente',
    lua: `
      srand(53) reset_game() game_state = state_game
      score = 20
      -- jogada 1: peca 1x1 perfeita completa a zona 1 (3 celulas ja prontas)
      local c1 = zone_cells[1]
      for i = 2, 4 do
        board[c1[i][1]][c1[i][2]] = { zone_to_tile[zone_color[1]] }
      end
      board[c1[1][1]][c1[1][2]] = {}
      deck_count = 12 -- cada place com mao de 1 peca puxa 5 do deck
      hand = { { shape = {{0,0}}, tiles = { zone_to_tile[zone_color[1]] } } }
      selected_idx = 1
      local s0 = score
      place_piece(c1[1][1], c1[1][2])
      assert(score == s0 + zone_pts, 'primeira zona paga o premio base, veio +'..(score - s0))
      assert(zones_prev_move == 1, 'corrente deveria estar armada')
      assert(combo_perfect_armed == true, 'peca 1x1 correta e perfeita: arma para a proxima')
      -- jogada 2: idem na zona 2 -> base * (1 + perfect 0.5 + corrente 1.0)
      local c2 = zone_cells[2]
      for i = 2, 4 do
        board[c2[i][1]][c2[i][2]] = { zone_to_tile[zone_color[2]] }
      end
      board[c2[1][1]][c2[1][2]] = {}
      deck_count = 12
      hand = { { shape = {{0,0}}, tiles = { zone_to_tile[zone_color[2]] } } }
      selected_idx = 1
      s0 = score
      place_piece(c2[1][1], c2[1][2])
      local esperado = flr(zone_pts * (1 + combo_perfect_pct + combo_chain_pct))
      assert(score == s0 + esperado, 'corrente+perfect: esperava +'..esperado..', veio +'..(score - s0))
      assert(combo_perfect_count == 1 and combo_chain_count == 1, 'contadores de combo errados')
    `,
  },
  {
    name: 'comprar quebra a corrente de zonas',
    lua: `
      srand(59) reset_game() game_state = state_game
      score = 20
      zones_prev_move = 1 -- simula zona completada na jogada anterior
      deck_count = 10
      buy_piece_deck()
      assert(zones_prev_move == 0, 'compra deveria quebrar a corrente')
      -- completa uma zona agora: paga so o base
      local cells = zone_cells[4]
      for i = 1, 4 do
        board[cells[i][1]][cells[i][2]] = { zone_to_tile[zone_color[4]] }
      end
      local s0 = score
      check_win_condition()
      assert(score == s0 + zone_pts, 'sem corrente: premio base, veio +'..(score - s0))
    `,
  },
  {
    name: 'lixeira que revela o tile certo pode completar e pagar a zona',
    lua: `
      srand(41) reset_game() game_state = state_game
      score = 5
      local cells = zone_cells[1]
      local certo = zone_to_tile[zone_color[1]]
      for i = 1, 4 do
        board[cells[i][1]][cells[i][2]] = { certo }
      end
      -- topo errado por cima do certo na primeira celula
      add(board[cells[1][1]][cells[1][2]], certo % 4 + 1)
      check_win_condition()
      assert(score == 5, 'zona com topo errado nao pode pagar')
      -- lixeira do jogo: paga 1, remove topo, checa fim de jogo
      score = score - 1
      deli(board[cells[1][1]][cells[1][2]])
      check_win_condition()
      check_game_over()
      assert(score == 4 + zone_pts, 'revelar o tile certo deveria pagar a zona')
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
