# Changelog

## v1.4 — 2026-07-14

Revisão completa das condições de Vitória e Game Over + simulador headless.
Todas as mudanças abaixo estão em `ceramus v1.3.p8` (código Lua); os números
vêm de 600.000 partidas simuladas com o código real do cartucho
(100.000 por combinação de regras × política de bot — ver `report/insights.md`).

### Por que mexer

Quantificação dos problemas da v1.3 na simulação:

| problema | evidência (100k partidas por bot) |
|---|---|
| Vitória por score ≥ 50 era trivial | bots guloso e estratégico venciam **100%** das partidas |
| Game over falso (mão+deck vazios com score ≥ 1, quando comprar destravaria) | **100%** dos 85.177 game overs do bot aleatório |
| Soft-lock (jogo travado para sempre, sem tela de derrota) | 86 partidas congeladas |
| Farm infinito (empilhar cor certa no nível 3 = +5, apagar = −1, repetir) | ganho líquido ilimitado → vitória garantida |

### Vitória — nova condição única

- **Vencer = replicar 100% o modelo**: as 36 células do tabuleiro com o topo
  da pilha na cor que o modelo exige. (`check_win_condition` agora varre o
  tabuleiro em vez de comparar score.)
- Vitória por score **removida** — pontos passam a ser apenas moeda.
- A checagem roda após colocar peça **e após usar a lixeira** (apagar um topo
  errado pode revelar o tile certo embaixo e completar o modelo).

### Game over — duas condições, sem resgate

- **Travou**: nenhuma peça da mão encaixa no tabuleiro, testando as 4 rotações
  de cada peça em todas as células (novas funções puras `rotate_shape`,
  `shape_fits_somewhere`, `any_piece_fits`). Ter pontos não salva.
- **Deck zerou**: `deck_count == 0` encerra a partida. O deck nunca pode estar
  em 0, o que força a compra contínua de peças.
- A checagem roda após colocar, apagar e comprar — não existe mais estado em
  que o jogo continue sem nenhuma ação possível.

### Deck

- **Teto de 15 peças**: `buy_piece_deck` recusa a compra no limite
  (`deck_max = 15`), sem cobrar o ponto, com feedback de erro.

### Mapeamento explícito cor ↔ tile

- Nova tabela `zone_to_tile` — a correspondência entre a cor da zona no modelo
  e o tipo de tile que a satisfaz era implícita (comparação numérica direta +
  convenção de spritesheet). Agora pontuação, checagem de vitória e desenho do
  modelo usam a mesma tabela.
- **Atenção na arte**: o sprite do tile `n` e o sprite `16+n` (versão desenhada
  no modelo) precisam representar o mesmo tile. Conferir no cartucho completo.

### Correções acessórias

- Reiniciar após vitória/derrota usa `reset_game()` + `music(0)` em vez de
  `_init()` (não re-registra o `menuitem` nem repete o setup).
- O item de menu "comprar tile" é ignorado fora de uma partida em andamento.
- `game_won` e `game_lost` não podem mais coexistir (guardas nas duas checagens).
- Constantes `state_win`/`state_gameover` (declaradas e nunca usadas) removidas.
- `rotate_piece` refatorada para reusar `rotate_shape`.

### Validação

- 300.000 partidas na v1.4: **zero** soft-locks, **zero** partidas sem fim,
  game over disparando exatamente quando (nada encaixa) ou (deck == 0),
  deck sempre em [0, 15], score nunca negativo, toda vitória com 36/36
  células corretas (`sim/validate.py`).
- 12 testes dirigidos de regras e determinismo (`sim/test.mjs`).
- Comportamento resultante: bot estratégico vence **33,6%** das partidas;
  jogar sem administrar o deck perde em 10 jogadas. Recomendações de
  balanceamento (não aplicadas) em `report/insights.md`.

### Novo: simulador headless (`sim/`)

Infra para simular partidas em massa rodando o **código Lua real do cartucho**
(VM Lua 5.4 via wasmoon + shim da API do PICO-8 + bots em Lua), com saída
JSONL determinística por seed. Uso e detalhes em `sim/README.md`.

### Novo: autoplay (modo demo)

O jogo joga sozinho reproduzindo os perfis de bot do simulador
(`random`/`greedy`/`smart`) com cursor animado — um perfil sorteado por
partida, indicado no rodapé, emendando partidas em sequência (attract mode).
Liga/desliga no menu de pausa (ENTER → "autoplay"); desligar devolve o
controle ao jogador. A lógica de decisão espelha `sim/driver.lua`, e o modo
é coberto por teste headless que dirige `_update()` por 120 mil frames
(`sim/test.mjs`).

## v1.3

Versão original deste repositório (commit inicial): vitória por score ≥ 50,
game over apenas com mão e deck vazios, sem teto de deck.
