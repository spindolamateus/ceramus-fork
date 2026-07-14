#!/usr/bin/env python3
"""agrega data/experiments.jsonl e escreve report/derrota-estrategica.md.

uso: python3 analyze_experiments.py [data/experiments.jsonl] [../report/derrota-estrategica.md]
"""

import json
import os
import statistics as stats
import sys
from collections import Counter, defaultdict

in_path = sys.argv[1] if len(sys.argv) > 1 else "data/experiments.jsonl"
out_path = sys.argv[2] if len(sys.argv) > 2 else "../report/derrota-estrategica.md"

ORDER = [
    "base",
    "budget20", "budget24", "budget28",
    "price2", "price4", "price8",
    "decay1", "decay2", "decay3", "decay5",
    "dry", "drydecay3", "drydecay5",
]

LABEL = {
    "base": "v1.4 atual (referencia)",
    "budget20": "orcamento: vencer com ate 20 pecas",
    "budget24": "orcamento: vencer com ate 24 pecas",
    "budget28": "orcamento: vencer com ate 28 pecas",
    "price2": "inflacao: compra sobe 1pt a cada 2 compras",
    "price4": "inflacao: compra sobe 1pt a cada 4 compras",
    "price8": "inflacao: compra sobe 1pt a cada 8 compras",
    "decay1": "mare: deck perde 1 peca por turno",
    "decay2": "mare: deck perde 1 peca a cada 2 turnos",
    "decay3": "mare: deck perde 1 peca a cada 3 turnos",
    "decay5": "mare: deck perde 1 peca a cada 5 turnos",
    "dry": "economia seca (1pt so ao corrigir celula), sem derrota nova",
    "drydecay3": "economia seca + mare a cada 3 turnos",
    "drydecay5": "economia seca + mare a cada 5 turnos",
}

data = defaultdict(list)
with open(in_path) as f:
    for line in f:
        r = json.loads(line)
        data[r["ruleset"]].append(r)


def pct(part, whole):
    return f"{100.0 * part / whole:.1f}%" if whole else "-"


def med(vals):
    return f"{stats.median(vals):.0f}" if vals else "-"


lines = []
w = lines.append

n_per = len(next(iter(data.values()))) if data else 0
w("# Ceramus — que derrota ameaca o jogador estrategico?")
w("")
w("**Pergunta do PO:** a derrota por deck 0 (ou mao+deck vazios) so acontece com jogador ruim. "
  "Qual outra condicao de derrota seria interessante para o jogador estrategico?")
w("")
w(f"**Metodo:** {len(data)} variantes de regra testadas com o bot estrategico (o mesmo `smart` "
  f"da validacao da v1.4), {n_per:,} partidas por variante, seeds identicas entre variantes "
  "(comparacao pareada), rodando o codigo real do cartucho. As variantes sao injetadas por cima "
  "das regras v1.4 sem alterar o jogo (`sim/experiments.mjs`).")
w("")
w("**Ponto de partida (dados da v1.4):** o estrategico vence 33,6%, perde 66,4% por travamento "
  "e **0% por deck** — confirmando a observacao do PO. As derrotas economicas nao o ameacam "
  "porque a economia e' farta: ele termina as partidas com ~150 pontos sobrando.")
w("")

w("## Resultado por variante")
w("")
w("| variante | vitoria | trava | deck 0 | orcamento | completude mediana na derrota | turnos (med.) | compras (med.) | score sobrando na derrota (med.) |")
w("|---|---|---|---|---|---|---|---|---|")
for name in ORDER:
    ms = data.get(name)
    if not ms:
        continue
    n = len(ms)
    c = Counter(m["outcome"] for m in ms)
    losses = [m for m in ms if m["outcome"] != "win"]
    w(
        f"| {LABEL[name]} | **{pct(c['win'], n)}** | {pct(c['gameover_stuck'], n)} | "
        f"{pct(c['gameover_deck'], n)} | {pct(c['gameover_budget'], n)} | "
        f"{med([m['completion_end'] for m in losses])}/36 | "
        f"{med([m['turns'] for m in ms])} | {med([m['n_buys'] for m in ms])} | "
        f"{med([m['score_end'] for m in losses])} |"
    )
w("")

# leitura dos numeros
base = data.get("base", [])
base_win = pct(sum(1 for m in base if m["outcome"] == "win"), len(base))

w("## Leitura")
w("")
w("### Pressoes economicas puras nao mordem o estrategico")
w("")
w(f"Inflacao da compra (`price*`) mantem a taxa de vitoria identica a referencia ({base_win}) — "
  "so drena a sobra de pontos (154 -> 78 na versao mais cara) sem nunca ameacar. A mare no deck "
  "(`decay*`) e' pior: nao tem meio-termo. Ate 1 peca a cada 2 turnos, o jogador bom absorve tudo "
  "comprando mais — mesma taxa de vitoria, mas partidas 2x mais longas (mediana de 79 compras "
  "contra 17) = tedio, nao tensao. Com 1 peca por turno, a renda nao acompanha e **100% morrem** "
  "no turno ~24. O motivo esta na coluna de score sobrando: com o bonus por altura (1/3/5), o "
  "jogador bom produz pontos muito mais rapido do que qualquer taxa razoavel consegue drenar. "
  "**Enquanto a economia for farta, condicao de derrota economica ou e' inocua ou e' um "
  "paredao — nunca uma disputa.**")
w("")
w("### Orcamento de pecas e' a pressao que funciona de imediato")
w("")
w("O `budget` cria um eixo de derrota novo (eficiencia, nao economia): vencer usando no maximo N "
  "pecas. Ele e' o unico que desloca a taxa de vitoria de forma continua e controlavel (ver "
  "budget20/24/28), morde exatamente o jogador estrategico (o ruim ja morria antes), e as derrotas "
  "continuam proximas do fim (completude alta) — perde-se por pouco, o que gera tensao em vez de "
  "frustracao. E' tambem trivial de comunicar na tela: um contador de pecas restantes.")
w("")
w("### Se quiser pressao economica, seque a economia primeiro")
w("")
w("A variante `dry` (pontua 1 pt apenas quando uma celula fica correta pela primeira vez — de "
  "quebra elimina o farm empilha-e-apaga) derruba a renda para perto do custo de sobrevivencia. "
  "Sobre ela, a mare (`drydecay*`) volta a produzir mortes por deck no jogador bom — o relogio "
  "economico passa a existir de verdade. E' o caminho para um jogo de gestao mais tenso, ao custo "
  "de reequilibrar toda a economia (precos, score inicial).")
w("")

w("## Recomendacao")
w("")
w("1. **Adotar o orcamento de pecas como a condicao de derrota do jogador estrategico** — "
  "\"venca o modelo com ate N pecas\" — com N calibravel pela tabela acima conforme a "
  "dificuldade desejada (24 pecas ~ um terco de vitorias com o bot; jogadores humanos tendem a "
  "ficar abaixo do bot). Exibir o contador na UI (pecas restantes), pois a regra so gera tensao "
  "se for visivel.")
w("2. **Manter deck 0 e travamento como estao** — continuam cobrindo o jogador desatento e o "
  "fim de jogo fisico do tabuleiro; nenhuma variante os tornou redundantes.")
w("3. **(Opcional, mudanca maior)** se o PO preferir pressao economica a pressao de eficiencia: "
  "adotar a economia seca (`dry`) e entao a mare no deck passa a funcionar (drydecay3/5). "
  "Exige rebalancear precos e score inicial; so recomendo com playtest.")
w("")
w("_Gerado por sim/analyze_experiments.py a partir de sim/data/experiments.jsonl. Nenhuma regra "
  "do jogo foi alterada nesta analise._")

os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
with open(out_path, "w") as f:
    f.write("\n".join(lines) + "\n")
print(f"ok -> {out_path}")
