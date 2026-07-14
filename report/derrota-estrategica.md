# Ceramus — que derrota ameaca o jogador estrategico?

**Pergunta do PO:** a derrota por deck 0 (ou mao+deck vazios) so acontece com jogador ruim. Qual outra condicao de derrota seria interessante para o jogador estrategico?

**Metodo:** 14 variantes de regra testadas com o bot estrategico (o mesmo `smart` da validacao da v1.4), 20,000 partidas por variante, seeds identicas entre variantes (comparacao pareada), rodando o codigo real do cartucho. As variantes sao injetadas por cima das regras v1.4 sem alterar o jogo (`sim/experiments.mjs`).

**Ponto de partida (dados da v1.4):** o estrategico vence 33,6%, perde 66,4% por travamento e **0% por deck** — confirmando a observacao do PO. As derrotas economicas nao o ameacam porque a economia e' farta: ele termina as partidas com ~150 pontos sobrando.

## Resultado por variante

| variante | vitoria | trava | deck 0 | orcamento | completude mediana na derrota | turnos (med.) | compras (med.) | score sobrando na derrota (med.) |
|---|---|---|---|---|---|---|---|---|
| v1.4 atual (referencia) | **33.9%** | 66.2% | 0.0% | 0.0% | 32/36 | 64 | 17 | 154 |
| orcamento: vencer com ate 20 pecas | **11.9%** | 0.2% | 0.0% | 87.8% | 33/36 | 45 | 12 | 115 |
| orcamento: vencer com ate 24 pecas | **27.8%** | 10.8% | 0.0% | 61.4% | 33/36 | 58 | 16 | 142 |
| orcamento: vencer com ate 28 pecas | **33.3%** | 54.2% | 0.0% | 12.5% | 32/36 | 64 | 17 | 153 |
| inflacao: compra sobe 1pt a cada 2 compras | **33.8%** | 65.9% | 0.3% | 0.0% | 32/36 | 64 | 17 | 78 |
| inflacao: compra sobe 1pt a cada 4 compras | **33.9%** | 66.1% | 0.0% | 0.0% | 32/36 | 64 | 17 | 120 |
| inflacao: compra sobe 1pt a cada 8 compras | **33.9%** | 66.2% | 0.0% | 0.0% | 32/36 | 64 | 17 | 141 |
| mare: deck perde 1 peca por turno | **0.0%** | 0.0% | 100.0% | 0.0% | 16/36 | 24 | 19 | 3 |
| mare: deck perde 1 peca a cada 2 turnos | **33.8%** | 66.1% | 0.1% | 0.0% | 32/36 | 126 | 79 | 87 |
| mare: deck perde 1 peca a cada 3 turnos | **33.9%** | 66.2% | 0.0% | 0.0% | 32/36 | 95 | 48 | 120 |
| mare: deck perde 1 peca a cada 5 turnos | **33.9%** | 66.2% | 0.0% | 0.0% | 32/36 | 79 | 33 | 137 |
| economia seca (1pt so ao corrigir celula), sem derrota nova | **30.6%** | 59.6% | 9.8% | 0.0% | 30/36 | 63 | 17 | 1 |
| economia seca + mare a cada 3 turnos | **7.3%** | 1.3% | 91.4% | 0.0% | 31/36 | 60 | 29 | 0 |
| economia seca + mare a cada 5 turnos | **18.4%** | 15.8% | 65.8% | 0.0% | 30/36 | 63 | 25 | 0 |

## Leitura

### Pressoes economicas puras nao mordem o estrategico

Inflacao da compra (`price*`) mantem a taxa de vitoria identica a referencia (33.9%) — so drena a sobra de pontos (154 -> 78 na versao mais cara) sem nunca ameacar. A mare no deck (`decay*`) e' pior: nao tem meio-termo. Ate 1 peca a cada 2 turnos, o jogador bom absorve tudo comprando mais — mesma taxa de vitoria, mas partidas 2x mais longas (mediana de 79 compras contra 17) = tedio, nao tensao. Com 1 peca por turno, a renda nao acompanha e **100% morrem** no turno ~24. O motivo esta na coluna de score sobrando: com o bonus por altura (1/3/5), o jogador bom produz pontos muito mais rapido do que qualquer taxa razoavel consegue drenar. **Enquanto a economia for farta, condicao de derrota economica ou e' inocua ou e' um paredao — nunca uma disputa.**

### Orcamento de pecas e' a pressao que funciona de imediato

O `budget` cria um eixo de derrota novo (eficiencia, nao economia): vencer usando no maximo N pecas. Ele e' o unico que desloca a taxa de vitoria de forma continua e controlavel (ver budget20/24/28), morde exatamente o jogador estrategico (o ruim ja morria antes), e as derrotas continuam proximas do fim (completude alta) — perde-se por pouco, o que gera tensao em vez de frustracao. E' tambem trivial de comunicar na tela: um contador de pecas restantes.

### Se quiser pressao economica, seque a economia primeiro

A variante `dry` (pontua 1 pt apenas quando uma celula fica correta pela primeira vez — de quebra elimina o farm empilha-e-apaga) derruba a renda para perto do custo de sobrevivencia. Sobre ela, a mare (`drydecay*`) volta a produzir mortes por deck no jogador bom — o relogio economico passa a existir de verdade. E' o caminho para um jogo de gestao mais tenso, ao custo de reequilibrar toda a economia (precos, score inicial).

## Recomendacao

1. **Adotar o orcamento de pecas como a condicao de derrota do jogador estrategico** — "venca o modelo com ate N pecas" — com N calibravel pela tabela acima conforme a dificuldade desejada (24 pecas ~ um terco de vitorias com o bot; jogadores humanos tendem a ficar abaixo do bot). Exibir o contador na UI (pecas restantes), pois a regra so gera tensao se for visivel.
2. **Manter deck 0 e travamento como estao** — continuam cobrindo o jogador desatento e o fim de jogo fisico do tabuleiro; nenhuma variante os tornou redundantes.
3. **(Opcional, mudanca maior)** se o PO preferir pressao economica a pressao de eficiencia: adotar a economia seca (`dry`) e entao a mare no deck passa a funcionar (drydecay3/5). Exige rebalancear precos e score inicial; so recomendo com playtest.

_Gerado por sim/analyze_experiments.py a partir de sim/data/experiments.jsonl. Nenhuma regra do jogo foi alterada nesta analise._
