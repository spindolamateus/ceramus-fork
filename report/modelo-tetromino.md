# Ceramus — modelo tetromino (proposta do PO): balance e End Games

**Proposta do PO:** o MODEL passa a ser composto por formas de tetris (9 zonas-tetromino de 4 celulas, com contorno preto), e o jogador ganha ponto **apenas** quando replica um tetromino do MODEL no BOARD — 1 ponto por replicacao. Perguntas: (1) isso e suficiente para balancear as 15 pecas iniciais + HAND? (2) quais os End Games mais interessantes para derrota?

**Metodo:** logica injetada por cima da v1.4 no simulador, sem alterar o cartucho (`sim/experiments_tz.mjs`): particao do 6x6 em 9 tetrominos conexos (mesmo algoritmo do prototipo web antigo), uma cor por zona, +1 pt na transicao de zona incompleta para replicada (recompletar rearma; quebrar nao tira ponto), sem os pontos por altura (1/3/5). Vitoria segue sendo replicar 100% o modelo. Bot estrategico, 20,000 partidas por variante, seeds pareadas. Sanidade da particao (9 zonas de 4 celulas, conexas, cobrindo o tabuleiro) e da pontuacao verificada por asserts antes do sweep.

## 1. A proposta balanceia as 15 pecas + HAND?

| variante | vitoria | deck 0 | travado | orcamento | completude na derrota (med.) | derrotas a >=32/36 | compras (med.) | score na derrota (med.) |
|---|---|---|---|---|---|---|---|---|
| proposta ao pe da letra (1 pt/zona, deck 15, score 5) | **0.1%** | 99.6% | 0.3% | 0.0% | 28/36 | 2.5% | 7 | 0 |
| deck inicial 18 | **0.4%** | 99.2% | 0.4% | 0.0% | 28/36 | 3.5% | 5 | 0 |
| deck inicial 21 | **1.0%** | 98.1% | 0.9% | 0.0% | 28/36 | 3.5% | 3 | 0 |
| score inicial 8 | **0.4%** | 99.2% | 0.4% | 0.0% | 28/36 | 3.5% | 8 | 0 |
| 2 pts por zona replicada | **4.6%** | 89.0% | 6.4% | 0.0% | 28/36 | 3.7% | 9 | 0 |
| 3 pts por zona replicada | **14.3%** | 61.4% | 24.3% | 0.0% | 28/36 | 17.5% | 12 | 0 |
| 4 pts por zona replicada | **19.9%** | 38.6% | 41.5% | 0.0% | 30/36 | 31.0% | 15 | 4 |
| 2 pts/zona + deck inicial 18 | **7.5%** | 82.1% | 10.5% | 0.0% | 28/36 | 5.7% | 7 | 0 |
| 1 pt/zona + zona devolve 2 pecas ao deck | **6.8%** | 44.4% | 48.8% | 0.0% | 25/36 | 3.3% | 2 | 0 |

## 2. End Games sobre a economia nova

| variante | vitoria | deck 0 | travado | orcamento | completude na derrota (med.) | derrotas a >=32/36 | compras (med.) | score na derrota (med.) |
|---|---|---|---|---|---|---|---|---|
| proposta ao pe da letra (1 pt/zona, deck 15, score 5) | **0.1%** | 99.6% | 0.3% | 0.0% | 28/36 | 2.5% | 7 | 0 |
| deck pode zerar; derrota so quando nada encaixa | **0.1%** | 99.6% | 0.3% | 0.0% | 23/36 | 0.0% | 8 | 0 |
| + mare: deck perde 1 peca a cada 3 turnos | **0.0%** | 100.0% | 0.0% | 0.0% | 25/36 | 0.1% | 7 | 0 |
| + mare: deck perde 1 peca a cada 5 turnos | **0.0%** | 100.0% | 0.0% | 0.0% | 27/36 | 1.4% | 7 | 0 |
| + orcamento: vencer com ate 24 pecas | **0.1%** | 99.6% | 0.3% | 0.0% | 28/36 | 2.5% | 7 | 0 |
| + orcamento: vencer com ate 28 pecas | **0.1%** | 99.6% | 0.3% | 0.0% | 28/36 | 2.5% | 7 | 0 |

## Leitura

### O instinto do PO esta certo: a pontuacao por zona conserta a economia

A coluna 'score na derrota' despenca de ~150 (regras atuais) para **0** em praticamente todas as variantes: acabou a sobra de pontos, acabou o farm empilha-e-apaga (recompletar zona custa mais do que rende), e cada ponto passa a ser uma decisao. E o efeito colateral mais importante: **a morte por deck 0 deixa de ser 'coisa de jogador ruim' e vira o End Game central** — 99,6% das derrotas na proposta ao pe da letra, contra 0% nas regras atuais com o mesmo bot.

### Mas 1 ponto por zona nao fecha a conta

Renda maxima teorica = 9 zonas x 1 pt + 5 iniciais = 14 pontos para pagar todas as compras e lixeiras da partida — e replicar 36 celulas com cores aleatorias exige bem mais pecas que as 15 do deck. Resultado: **0,1% de vitoria**, morrendo a 28/36 do modelo. Aumentar deck inicial (18/21) ou score inicial (8) quase nao move (0,4–1,0%): o buraco e de **renda recorrente**, nao de estoque inicial.

### A renda por zona e' o dial de dificuldade certo

Subindo o premio por zona, a taxa de vitoria escala de forma continua: 1 pt = 0,1% -> 2 pts = 4,6% -> 3 pts = 14,3% -> 4 pts = 19,9%. Em 4 pts a mistura de derrotas fica saudavel: ~39% por deck (relogio economico), ~41% travado (pressao espacial), 31% das derrotas a >=32/36 do modelo (perde-se por pouco). A alternativa 'zona devolve 2 pecas ao deck' tambem funciona (6,8% com 1 pt) e paga na moeda que falta, mas desloca as mortes para travamento — opcao B interessante.

### End Games extras sao redundantes nessa economia

Sobre a economia por zona, mare e orcamento nao mudam NADA (a inanicao por deck mata antes de qualquer limite ser atingido), e 'deck pode zerar, joga ate a mao acabar' so faz o jogador morrer mais longe do objetivo (23/36 vs 28/36, zero derrotas por pouco) — uma morte lenta sem agencia. **Nenhuma condicao de derrota nova e' necessaria: deck 0 instantaneo + travado ja formam o par ideal aqui.**

## Recomendacao

1. **Adotar o modelo tetromino com pontuacao por zona** — resolve a economia inflada e da significado ao deck 0, como o PO intuiu.
2. **Calibrar o premio por zona em 3–4 pontos** (nao 1): e' o dial de dificuldade, e 4 pts produz o melhor perfil de derrotas do sweep. Deck 15 + score 5 iniciais podem ficar como estao.
3. **Nao adicionar outra condicao de derrota**: deck 0 + travado bastam nessa economia; mare/orcamento viram redundantes.
4. **Ressalva honesta**: o bot estrategico nao planeja por zonas (otimiza celula a celula) e usa pouco a lixeira na escassez — jogadores humanos atentos as zonas devem performar melhor que os numeros absolutos daqui. Trate as taxas como piso e as comparacoes entre variantes como o sinal; o ajuste fino (3 vs 4 pts) merece playtest.

_Gerado por sim/analyze_tz.py a partir de sim/data/experiments_tz.jsonl (280 mil partidas). Nenhuma regra do cartucho foi alterada nesta analise._
