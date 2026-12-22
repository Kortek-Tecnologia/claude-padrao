# A decisão da trava de SÓ-LEITURA (trava-leitura.sh), num awk só.
#
# Entrada: três linhas do jq — `agent_type`, `tool_name` e o comando do Bash.
# -v so_leem traz os agentes que só leem (regex): fora deles, silêncio; neles,
# ferramenta que não é o Bash é negada inteira. Silêncio = segue.
#
# Regra: FECHADA POR PADRÃO, e curta de propósito. Em vez de acompanhar o shell
# (a versão até a 2.21 fazia isso, e cada revisão achava mais uma forma que
# passava), a trava só aceita o comando em que não há nada para o shell expandir:
#
# - uma linha só, sem caractere de controle;
# - fora de aspas, nada de `$`, crase, barra invertida, `<`, `>`, parênteses,
#   chaves nem `&` sozinho; entre aspas duplas, nada de `$`, crase nem barra
#   invertida. Aspas simples levam qualquer texto (`grep 'fim$'`, `'a\.b'`);
# - redirecionamento só o inofensivo, como palavra inteira: `2>&1`, `>&2`,
#   `2>/dev/null`, `>/dev/null`;
# - os comandos se separam por `|`, `||`, `&&` e `;`, e cada um começa por um
#   leitor da lista. Ficam de fora os que gravam por opção ou executam o que
#   recebem (sort, uniq, find, sed, awk, rg, file) e os que o shell avalia mesmo
#   entre aspas simples (printf, test, [): para isso há Read, Grep e Glob;
# - git só com subcomando de leitura, sem opção global além de `-C pasta`,
#   `--no-pager`, `-P` e `--no-optional-locks`, sem `--output`/`--ext-diff`, no
#   `git grep` sem `-O`, e sem curinga fora de aspas: o shell o troca por nomes de
#   arquivo, e um arquivo chamado `--output=x` ou `-Obash` viraria opção (nos outros
#   leitores isso não grava).
#
# Sem expansão, as palavras são exatamente as escritas: a regra de opção olha a
# palavra inteira, sem aspas. Opção longa vale abreviada, por isso casa o prefixo.
#
# POSIX awk (gawk, mawk): sem classes [[:...:]] nem intervalo {n}.

function negar(porque) {
  # aspas, barra e caractere de controle deixariam o JSON inválido, e recusa que
  # não se lê não recusa
  gsub(/["\\]/, "", porque)
  gsub("[\001-\037]", " ", porque)
  printf "{\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\",\"permissionDecision\":\"deny\",\"permissionDecisionReason\":\"%s so le: %s\"}}\n", tipo, porque
  negou = 1
  exit 0
}

# motivo(): por que o comando em w[1..nw] é negado, ou "" se é leitura.
function motivo(    i, sub_git) {
  if (w[1] ~ /^(cat|head|tail|wc|ls|stat|diff|cmp|grep|egrep|fgrep|jq|cut|tr|nl|column|echo|pwd|cd|basename|dirname|realpath|readlink|true|false)$/) return ""
  if (w[1] != "git") return "comando fora da lista de leitura (cat, head, tail, wc, ls, stat, diff, grep, jq, cut, tr, git de leitura); para ler ou buscar use Read/Grep/Glob"
  sub_git = ""
  for (i = 2; i <= nw; i++) {
    if (w[i] == "-C") { i++; continue }
    if (w[i] !~ /^-/) { sub_git = w[i]; break }
    # opção global com valor faria o valor passar por subcomando (`git --namespace log commit`)
    if (w[i] !~ /^(--no-pager|-P|--no-optional-locks)$/) return "opcao global do git fora da lista (antes do subcomando, so -C pasta e --no-pager)"
  }
  if (curinga) return "git com curinga fora de aspas (arquivo com nome de opcao viraria opcao): escreva os caminhos, ou ponha o padrao entre aspas simples"
  if (sub_git !~ /^(log|show|diff|blame|grep|status|ls-files|ls-tree|rev-parse|rev-list|cat-file|shortlog|merge-base|name-rev|describe)$/) return "git so com subcomando de leitura (log, show, diff, status, grep...)"
  for (i = 2; i <= nw; i++) {
    # --output grava em arquivo; --ext-diff roda o programa de diff da config
    if (w[i] ~ /^--ou/ || w[i] ~ /^--ext(-|$)/) return "opcao do git que grava arquivo ou executa programa"
    # no `git grep`, -O/--open-files-in-pager abre um programa (também colado: -nO./prog)
    if (sub_git == "grep" && (w[i] ~ /^-[A-Za-z0-9]*O/ || w[i] ~ /^--op/)) return "opcao do git que grava arquivo ou executa programa"
  }
  return ""
}

function fecha_palavra() { if (aberta) w[++nw] = pal; pal = ""; aberta = 0 }

function fecha_comando(fim,    m) {
  fecha_palavra()
  if (nw) {
    m = motivo()
    if (m != "") negar(m ": " substr(comando, ini, fim - ini + 1))
  }
  nw = 0; curinga = 0; ini = fim + 1
}

{ sub(/\r$/, "") }          # o jq do Windows termina a linha em CRLF
NR == 1 { tipo = $0; next }
NR == 2 { ferramenta = $0; next }
{ comando = comando (NR > 3 ? "\n" : "") $0 }

END {
  if (negou) exit 0
  # o jq sempre entrega as duas primeiras linhas: menos que isso é jq que falhou,
  # e quem chamou (trava-leitura.sh) nega o agente que só lê
  if (NR < 2) exit 3
  if (tipo !~ ("^(" so_leem ")$")) exit 0
  if (ferramenta != "Bash") negar(ferramenta " fechado. Use Read/Grep/Glob ou Bash de leitura.")
  sub(/[ \t\n]+$/, "", comando)
  if (comando == "") exit 0
  if (comando ~ "[\001-\010\012-\037]") negar("comando de varias linhas ou com caractere de controle: um comando de leitura por chamada, numa linha so")
  q = ""; pal = ""; aberta = 0; nw = 0; curinga = 0; ini = 1
  n = length(comando)
  for (i = 1; i <= n; i++) {
    c = substr(comando, i, 1)
    if (q == "\047") { if (c == "\047") q = ""; else pal = pal c; continue }
    if (q == "\"") {
      if (c == "\"") q = ""
      else if (c == "$" || c == "`" || c == "\\") negar("expansao do shell entre aspas duplas (" c "): escreva o valor, ou use aspas simples se o texto e literal")
      else pal = pal c
      continue
    }
    if (c == "\047" || c == "\"") { q = c; aberta = 1; continue }
    if (c == " " || c == "\t") { fecha_palavra(); continue }
    if (c == ";") { fecha_comando(i - 1); ini = i + 1; continue }
    if (c == "|" || (c == "&" && substr(comando, i + 1, 1) == "&")) {
      fecha_comando(i - 1)
      if (substr(comando, i + 1, 1) == c) i++
      ini = i + 1
      continue
    }
    if (!aberta) {
      # redirecionamento inofensivo, só como palavra inteira (`>/dev/nullX` grava)
      resto = substr(comando, i); pulou = 0
      for (k = 1; k <= 4; k++) {
        t = (k == 1) ? "2>&1" : (k == 2) ? ">&2" : (k == 3) ? "2>/dev/null" : ">/dev/null"
        d = substr(resto, length(t) + 1, 1)
        if (substr(resto, 1, length(t)) == t && (d == "" || index(" \t;|&", d))) { i += length(t) - 1; pulou = 1; break }
      }
      if (pulou) continue
    }
    if (index("$`\\<>(){}&", c)) negar("forma que a trava nao aceita (" c "): sem variavel, substituicao, redirecionamento para arquivo nem agrupamento; escreva o valor e use Read/Grep/Glob")
    if (c == "*" || c == "?" || c == "[") curinga = 1
    pal = pal c; aberta = 1
  }
  if (q != "") negar("aspas sem fechar")
  fecha_comando(n)
}
