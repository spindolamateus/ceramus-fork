#!/usr/bin/env python3
"""agrega data/experiments_tz.jsonl e escreve report/modelo-tetromino.md.

uso: python3 analyze_tz.py [data/experiments_tz.jsonl] [../report/modelo-tetromino.md]
"""

import json
import os
import statistics as stats
import sys
from collections import Counter, defaultdict

in_path = sys.argv[1] if len(sys.argv) > 1 else "data/experiments_tz.jsonl"
out_path = sys.argv[2] if len(sys.argv) > 2 else "../report/modelo-tetromino.md"

BALANCE = ["tz_base", "tz_deck18", "tz_deck21", "tz_score8",
           "tz_pts2", "tz_pts3", "tz_pts4", "tz_pts2_deck18", "tz_zonedeck"]
ENDGAME = ["tz_base", "tz_softdeck", "tz_decay3", "tz_decay5",
           "tz_budget24", "tz_budget28"]

LABEL = {
    "tz_base": "proposta ao pe da letra (1 pt/zona, deck 15, score 5)",
    "tz_deck18": "deck inicial 18",
    "tz_deck21": "deck inicial 21",
    "tz_score8": "score inicial 8",
    "tz_pts2": "2 pts por zona replicada",
    "tz_pts3": "3 pts por zona replicada",
    "tz_pts4": "4 pts por zona replicada",
    "tz_pts2_deck18": "2 pts/zona + deck inicial 18",
    "tz_zonedeck": "1 pt/zona + zona devolve 2 pecas ao deck",
    "tz_softdeck": "deck pode zerar; derrota so quando nada encaixa",
    "tz_decay3": "+ mare: deck perde 1 peca a cada 3 turnos",
    "tz_decay5": "+ mare: deck perde 1 peca a cada 5 turnos",
    "tz_budget24": "+ orcamento: vencer com ate 24 pecas",
    "tz_budget28": "+ orcamento: vencer com ate 28 pecas",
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


def row(name):
    ms = data.get(name, [])
    if not ms:
        return None
    n = len(ms)
    c = Counter(m["outcome"] for m in ms)
    losses = [m for m in ms if m["outcome"] != "win"]
    near = sum(1 for m in losses if m["completion_end"] >= 32)
    return (
        f"| {LABEL[name]} | **{pct(c['win'], n)}** | {pct(c['gameover_deck'], n)} | "
        f"{pct(c['gameover_stuck'], n)} | {pct(c['gameover_budget'], n)} | "
        f"{med([m['completion_end'] for m in losses])}/36 | {pct(near, len(losses))} | "
        f"{med([m['n_buys'] for m in ms])} | {med([m['score_end'] for m in losses])} |"
    )


lines = []
w = lines.append

n_per = len(next(iter(data.values()))) if data else 0
w("# Ceramus — modelo tetromino (proposta do PO): balance e End Games")
w("")
w("**Proposta do PO:** o MODEL passa a ser composto por formas de tetris (9 zonas-tetromino de "
  "4 celulas, com contorno preto), e o jogador ganha ponto **apenas** quando replica um tetromino "
  "do MODEL no BOARD — 1 ponto por replicacao. Perguntas: (1) isso e suficiente para balancear as "
  "15 pecas iniciais + HAND? (2) quais os End Games mais interessantes para derrota?")
w("")
w(f"**Metodo:** logica injetada por cima da v1.4 no simulador, sem alterar o cartucho "
  f"(`sim/experiments_tz.mjs`): particao do 6x6 em 9 tetrominos conexos (mesmo algoritmo do "
  f"prototipo web antigo), uma cor por zona, +1 pt na transicao de zona incompleta para replicada "
  f"(recompletar rearma; quebrar nao tira ponto), sem os pontos por altura (1/3/5). Vitoria segue "
  f"sendo replicar 100% o modelo. Bot estrategico, {n_per:,} partidas por variante, seeds pareadas. "
  "Sanidade da particao (9 zonas de 4 celulas, conexas, cobrindo o tabuleiro) e da pontuacao "
  "verificada por asserts antes do sweep.")
w("")

w("## 1. A proposta balanceia as 15 pecas + HAND?")
w("")
w("| variante | vitoria | deck 0 | travado | orcamento | completude na derrota (med.) | derrotas a >=32/36 | compras (med.) | score na derrota (med.) |")
w("|---|---|---|---|---|---|---|---|---|")
for name in BALANCE:
    r = row(name)
    if r:
        w(r)
w("")

w("## 2. End Games sobre a economia nova")
w("")
w("| variante | vitoria | deck 0 | travado | orcamento | completude na derrota (med.) | derrotas a >=32/36 | compras (med.) | score na derrota (med.) |")
w("|---|---|---|---|---|---|---|---|---|")
for name in ENDGAME:
    r = row(name)
    if r:
        w(r)
w("")

w("## Leitura")
w("")
w("### O instinto do PO esta certo: a pontuacao por zona conserta a economia")
w("")
w("A coluna 'score na derrota' despenca de ~150 (regras atuais) para **0** em praticamente todas "
  "as variantes: acabou a sobra de pontos, acabou o farm empilha-e-apaga (recompletar zona custa "
  "mais do que rende), e cada ponto passa a ser uma decisao. E o efeito colateral mais importante: "
  "**a morte por deck 0 deixa de ser 'coisa de jogador ruim' e vira o End Game central** — 99,6% "
  "das derrotas na proposta ao pe da letra, contra 0% nas regras atuais com o mesmo bot.")
w("")
w("### Mas 1 ponto por zona nao fecha a conta")
w("")
w("Renda maxima teorica = 9 zonas x 1 pt + 5 iniciais = 14 pontos para pagar todas as compras e "
  "lixeiras da partida — e replicar 36 celulas com cores aleatorias exige bem mais pecas que as 15 "
  "do deck. Resultado: **0,1% de vitoria**, morrendo a 28/36 do modelo. Aumentar deck inicial "
  "(18/21) ou score inicial (8) quase nao move (0,4–1,0%): o buraco e de **renda recorrente**, "
  "nao de estoque inicial.")
w("")
w("### A renda por zona e' o dial de dificuldade certo")
w("")
w("Subindo o premio por zona, a taxa de vitoria escala de forma continua: 1 pt = 0,1% -> 2 pts = "
  "4,6% -> 3 pts = 14,3% -> 4 pts = 19,9%. Em 4 pts a mistura de derrotas fica saudavel: ~39% por "
  "deck (relogio economico), ~41% travado (pressao espacial), 31% das derrotas a >=32/36 do modelo "
  "(perde-se por pouco). A alternativa 'zona devolve 2 pecas ao deck' tambem funciona (6,8% com "
  "1 pt) e paga na moeda que falta, mas desloca as mortes para travamento — opcao B interessante.")
w("")
w("### End Games extras sao redundantes nessa economia")
w("")
w("Sobre a economia por zona, mare e orcamento nao mudam NADA (a inanicao por deck mata antes de "
  "qualquer limite ser atingido), e 'deck pode zerar, joga ate a mao acabar' so faz o jogador "
  "morrer mais longe do objetivo (23/36 vs 28/36, zero derrotas por pouco) — uma morte lenta sem "
  "agencia. **Nenhuma condicao de derrota nova e' necessaria: deck 0 instantaneo + travado ja "
  "formam o par ideal aqui.**")
w("")
w("## Recomendacao")
w("")
w("1. **Adotar o modelo tetromino com pontuacao por zona** — resolve a economia inflada e da "
  "significado ao deck 0, como o PO intuiu.")
w("2. **Calibrar o premio por zona em 3–4 pontos** (nao 1): e' o dial de dificuldade, e 4 pts "
  "produz o melhor perfil de derrotas do sweep. Deck 15 + score 5 iniciais podem ficar como estao.")
w("3. **Nao adicionar outra condicao de derrota**: deck 0 + travado bastam nessa economia; mare/"
  "orcamento viram redundantes.")
w("4. **Ressalva honesta**: o bot estrategico nao planeja por zonas (otimiza celula a celula) e "
  "usa pouco a lixeira na escassez — jogadores humanos atentos as zonas devem performar melhor que "
  "os numeros absolutos daqui. Trate as taxas como piso e as comparacoes entre variantes como o "
  "sinal; o ajuste fino (3 vs 4 pts) merece playtest.")
w("")
w("_Gerado por sim/analyze_tz.py a partir de sim/data/experiments_tz.jsonl (280 mil partidas). "
  "Nenhuma regra do cartucho foi alterada nesta analise._")

os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
with open(out_path, "w") as f:
    f.write("\n".join(lines) + "\n")
print(f"ok -> {out_path}")
