# Ceramus

Puzzle para PICO-8: replique o **modelo** de cores no tabuleiro 6×6 usando peças
tetromino de tiles coloridos, administrando um deck finito de peças e uma
economia de pontos.

> O arquivo `ceramus v1.3.p8` deste repositório contém apenas a seção de
> código Lua do cartucho (sem `__gfx__`/`__map__`/`__sfx__`). Para jogar,
> mescle o código no cartucho completo dentro do PICO-8.

## Regras (v1.5)

- Tabuleiro 6×6; cada célula é uma pilha de até 3 tiles.
- O **modelo** (canto da tela) é particionado em **9 zonas-tetromino** (regiões
  conexas de 4 células), cada uma de uma cor, destacadas por contorno preto —
  contorno fica branco quando a zona é replicada. O mapeamento cor-do-modelo →
  tipo-de-tile é a tabela `zone_to_tile` no código.
- Mão de até 5 peças (formas I/O/T/S) com tiles de cores aleatórias; rotação livre.
- **Pontos** (moeda, não objetivo): a única renda é **replicar uma zona do
  modelo no tabuleiro** (as 4 células dela com o topo correto) — paga
  `zone_pts` pontos, **uma única vez por zona**. Comprar peça custa 1 pt;
  lixeira (apagar o topo de uma pilha) custa 1 pt.
- **Combos**:
  - **Peça perfeita** — todos os tiles da peça batendo com o modelo nas
    células onde ela caiu arma **+50% sobre a próxima pontuação** (não
    acumula; é consumido ao pontuar).
  - **Corrente** — completar zona em jogadas seguidas **dobra** a pontuação
    da segunda em diante (comprar peça quebra a corrente).
  - Os dois somam: perfeita + corrente = ×2,5 no prêmio da zona.
- **Deck**: começa com 15 peças e **nunca pode chegar a 0** — cada peça
  colocada consome uma reposição, então compre para mantê-lo vivo. Teto: 15.

### Vitória
Replicar 100% o modelo: **as 36 células com o topo da pilha na cor exigida**.
Não há vitória por pontos.

### Derrota (sem resgate)
1. **Travou** — nenhuma peça da mão encaixa no tabuleiro, em nenhuma rotação; ou
2. **Deck zerou** — acabaram as peças da reserva.

## Autoplay (modo demo)

O jogo pode jogar sozinho, reproduzindo os mesmos perfis de bot usados na
simulação (`random`, `greedy`, `smart`) — um perfil é sorteado a cada partida
e aparece no rodapé da tela. Ao fim de cada partida, o autoplay emenda a
próxima automaticamente.

Para ligar/desligar: **menu de pausa (ENTER) → "autoplay"**, no title ou
durante uma partida. Desligar devolve o controle ao jogador na hora.

## Estrutura do repositório

| caminho | conteúdo |
|---|---|
| `ceramus v1.3.p8` | código Lua do jogo (regras v1.4 aplicadas) |
| `CHANGELOG.md` | o que mudou na v1.4, com as evidências da simulação |
| `sim/` | simulador headless que roda o código real do cartucho ([como usar](sim/README.md)) |
| `report/insights.md` | insights de 600 mil partidas simuladas + recomendações de balanceamento |
| `old-web-version/` | protótipo web antigo (referência histórica) |

## Verificação

As regras v1.4 foram validadas por 600.000 partidas simuladas sobre o código
real do cartucho (zero soft-locks, zero fins de jogo incorretos — detalhes no
[CHANGELOG](CHANGELOG.md) e em [report/insights.md](report/insights.md)) e por
12 testes dirigidos (`cd sim && npm install && node test.mjs`).
