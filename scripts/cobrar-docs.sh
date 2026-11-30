#!/bin/sh
# Documentação antes do commit. A regra "antes de todo commit, a skill
# padrao:atualizar-docs" morava só no bloco do CLAUDE.md, e instrução depende de
# o modelo lembrar: medida no histórico local, ela rodava antes de ~4% dos commits.
# O que tem hora certa para acontecer vai em hook; este cobra a skill na hora
# do `git commit`.
#
# Dois papéis, pelo `tool_name` da entrada:
# - Skill `padrao:atualizar-docs`: anota `docs` para a sessão.
# - Bash ou PowerShell com `git commit` (segmento que começa por git, com ou sem
#   opção global, e subcomando commit; o corte é o de segmentos.sh):
#     há anotação — `docs` (a skill rodou) ou `avisado` (já recusei uma vez) —
#       → segue, e a anotação é gasta: cada commit pede a sua passada;
#     não há → recusa UMA vez, mandando rodar a skill, e anota `avisado`.
#   A segunda tentativa sempre passa: é lembrete na hora certa, não trava. O
#   hook não sabe se o diff tem algo documentado, e commit preso é pior que doc
#   velha.
# - Commit do /padrao:arrumar (mensagem que começa por `arrumar: lote `) passa:
#   o plano já cuidou da documentação.
# - Mudança só de documentação (todo caminho do `git status` é .md, .mdx, .rst ou
#   .adoc) passa sem lembrete: não há o que a skill corrigir.
# - Commit de outro repositório (`cd <dir> &&` ou `git -C <dir>` com <dir> literal, de
#   outra raiz git que a da sessão) passa sem lembrete e sem gastar a anotação; na
#   dúvida (variável, pasta inexistente, mais de um `cd`, `cd` que não abre o comando), cobra como antes.
#
# A anotação é por sessão (`session_id`), não por repositório: ~12% dos commits
# do histórico rodam fora do cwd da sessão (`cd outro && git commit`, `git -C`).
# Mora em ${CLAUDE_PLUGIN_DATA}, um arquivo por sessão; o commit que passa o
# apaga, e a skill varre os de mais de 7 dias (skill que rodou sem commit).
#
# Falha ABERTA, ao contrário das travas: sem jq, sem session_id ou sem onde
# anotar, o hook se cala e o commit segue. No hooks.json ele leva
# `onFailure: "continue"`: no Code Mode, hook que falha ou estoura o tempo sem
# essa chave recusa a chamada.
# Roda em todo `git …` do Bash: lê a entrada com o `read` do shell e sai sem abrir
# processo nenhum quando não é commit nem a skill (no Windows cada um pesa).
# `PADRAO_DESLIGAR=docs` (env do settings do projeto) cala o hook: nem cobra nem anota.
# desligada PECA: a peça está em PADRAO_DESLIGAR (vírgula e/ou espaço), sem abrir processo.
desligada() {
  lista=${PADRAO_DESLIGAR:-}
  [ -n "$lista" ] || return 1
  while :; do case "$lista" in *" "*) lista=${lista%% *},${lista#* } ;; *) break ;; esac; done
  case ",$lista," in *",$1,"*) return 0 ;; esac
  return 1
}
nl='
'
entrada=
while IFS= read -r linha || [ -n "$linha" ]; do entrada="$entrada$linha$nl"; done
desligada docs && exit 0
case "$entrada" in *commit* | *atualizar-docs*) ;; *) exit 0 ;; esac
command -v jq >/dev/null 2>&1 || exit 0

# No Windows o jq termina a linha em CRLF.
cab=$(printf '%s' "$entrada" |
  jq -r '[.tool_name // "", .session_id // "", .tool_input.skill // ""] | join("|")' 2>/dev/null |
  tr -d '\r') || exit 0
ferramenta=${cab%%|*}
resto=${cab#*|}
skill=${resto#*|}
sessao=$(printf '%s' "${resto%%|*}" | tr -cd 'A-Za-z0-9_-')
[ -n "$sessao" ] || exit 0

dir=${CLAUDE_PLUGIN_DATA:-}
[ -n "$dir" ] || exit 0
mkdir -p "$dir" 2>/dev/null || exit 0
nota="$dir/docs-$sessao"

if [ "$ferramenta" = Skill ]; then
  case "$skill" in
    padrao:atualizar-docs | atualizar-docs)
      { printf 'docs\n' >"$nota"; } 2>/dev/null
      find "$dir" -name 'docs-*' -mtime +7 -exec rm -f {} + 2>/dev/null
      ;;
  esac
  exit 0
fi
case "$ferramenta" in Bash | PowerShell) ;; *) exit 0 ;; esac

# Um jq tira a pasta da sessão (1ª linha) e o comando (o resto).
saida=$(printf '%s' "$entrada" | jq -r '(.cwd // "" | tostring), (.tool_input.command // "" | tostring)' 2>/dev/null | tr -d '\r')
case "$saida" in
  *"$nl"*) pasta=${saida%%"$nl"*}; cmd=${saida#*"$nl"} ;;
  *) pasta=$saida; cmd= ;;
esac
case "$0" in */*) SEGMENTOS_DIR=${0%/*} ;; *) SEGMENTOS_DIR=. ;; esac
lib="$SEGMENTOS_DIR/segmentos.sh"
[ -r "$lib" ] && [ -r "$SEGMENTOS_DIR/segmentos.awk" ] || exit 0
# shellcheck source=segmentos.sh
. "$lib"
# Segmento que é um commit: atribuições (`X=1`, `X="a b"`) e palavras do shell
# na frente, `git` (com caminho ou `.exe`), opções globais (`-C dir`, `-c k=v`,
# `--no-pager`) e o subcomando `commit`. Escapam, e o commit segue sem lembrete:
# `bash -c "git commit"`, alias (`git ci`) e opção global com o valor separado
# (`--git-dir x`) — nenhuma apareceu no histórico.
arg="([^[:space:]\"']|\"[^\"]*\"|'[^']*')+"
commit="^((then|do|else|time|command|exec|env|sudo)[[:space:]]+|[A-Za-z_][A-Za-z0-9_]*=($arg)?[[:space:]]+)*([^[:space:]\"']*[/\\\\])?git(\\.exe)?([[:space:]]+(-[Cc][[:space:]]+$arg|--?[A-Za-z][A-Za-z-]*(=$arg)?))*[[:space:]]+commit([[:space:]]|\$)"
# Corpo de heredoc é texto, não comando: sai antes do corte. O segmentador é o
# da trava, que parte na crase por segurança, e veria um commit em todo texto
# que cita `git commit` (entrada de AGENT_LEARNINGS, doc gravada por `cat <<EOF`).
# Só some o corpo que fecha: `<<` de aritmética ou entre aspas não tem linha de
# fim, e o que vinha depois (talvez um commit) volta.
sem_heredoc() {
  awk -v q="[\"']?" '
    fim != "" {
      l = $0; sub(/^\t+/, "", l)
      if (l == fim) { fim = ""; corpo = "" } else corpo = corpo $0 "\n"
      next
    }
    { print }
    match($0, "(^|[^<])<<-?[ \t]*" q "[A-Za-z_][A-Za-z0-9_]*" q) {
      fim = substr($0, RSTART, RLENGTH)
      sub("^[^<]?<<-?[ \t]*", "", fim)
      gsub("[\"\047]", "", fim)
      corpo = ""
    }
    END { if (fim != "") printf "%s", corpo }'
}
segs=$(segmentar "$(printf '%s\n' "$cmd" | sem_heredoc)")
commits=$(printf '%s\n' "$segs" | grep -Ec "$commit")
[ "${commits:-0}" -gt 0 ] 2>/dev/null || exit 0
# Lote do /padrao:arrumar: a MENSAGEM do commit começa por `arrumar: lote `, em
# `-m "…"` ou na 1ª linha de `-m "$(cat <<EOF`. Citar o texto em outro ponto do
# comando não isenta, e commit comum no mesmo comando continua cobrado.
lotes=0
case "$cmd" in
  *'arrumar: lote '*)
    lotes=$(printf '%s\n' "$cmd" | awk -v q="[\"']" '
      { n += gsub("-m[ \t]*" q "arrumar: lote ", "&") }
      ant ~ /-m[ \t]*"\$\(cat[ \t]*<</ && /^arrumar: lote / { n++ }
      { ant = $0 }
      END { print n + 0 }')
    ;;
esac
[ "${lotes:-0}" -ge "$commits" ] 2>/dev/null && exit 0

# Commit de outro repositório: `cd <dir> && git commit` ou `git -C <dir> commit`, com
# <dir> literal (sem `$`, crase, `~` no início, barra invertida nem glob; aspas em volta passam),
# e a raiz git de <dir> (relativo à pasta da sessão) diferente da raiz da sessão. Não é
# commit do projeto: sai sem lembrete e sem gastar a anotação. Qualquer dúvida (um só
# commit no comando, mais de um `cd`, `cd` que não abre o comando, `cd` e `-C` juntos, pasta que não existe, `git`
# falhando num dos dois lados) devolve 1, e o lembrete sai como antes. Os dois `git
# rev-parse` só rodam quando o comando tem `cd ` ou ` -C `.
# `palavra`: põe em `arg` a 1ª palavra de $1 sem aspas e em `sobra` o resto; falha se
# não for literal.
palavra() {
  arg=; sobra=
  case "$1" in
    \"*) x=${1#\"}; case "$x" in *\"*) ;; *) return 1 ;; esac; arg=${x%%\"*}; sobra=${x#*\"} ;;
    \'*) x=${1#\'}; case "$x" in *\'*) ;; *) return 1 ;; esac; arg=${x%%\'*}; sobra=${x#*\'} ;;
    *) arg=${1%% *}; sobra=${1#"$arg"} ;;
  esac
  case "$arg" in
    '' | -* | \~* | *\$* | *\`* | *\\* | *\** | *\?* | *\[* | *\"* | *\'*) return 1 ;;
  esac
  return 0
}
outro_repo() {
  [ -n "$pasta" ] && [ "$commits" -eq 1 ] || return 1
  case "$cmd" in *'cd '* | *' -C '*) ;; *) return 1 ;; esac
  case "$cmd" in *pushd* | *popd*) return 1 ;; esac
  cs=$(printf '%s\n' "$segs" | grep -E "$commit")
  ncd=0; cdir=; cfdir=
  while IFS= read -r s; do
    while [ "${s# }" != "$s" ]; do s=${s# }; done
    [ -n "$s" ] || continue
    [ "$s" = "$cs" ] && break
    case "$s" in
      cd) return 1 ;;
      cd\ *)
        ncd=$((ncd + 1))
        r=${s#cd }
        while [ "${r# }" != "$r" ]; do r=${r# }; done
        palavra "$r" || return 1
        case "$sobra" in *[!\ ]*) return 1 ;; esac
        cdir=$arg
        ;;
    esac
  done <<EOF
$segs
EOF
  [ "$ncd" -le 1 ] || return 1
  if [ -n "$cdir" ]; then
    # O `cd` tem de abrir o comando e ligar-se ao resto por `&&`, `;` ou quebra de linha:
    # em subshell, condicionado (`x && cd`) ou seguido de `&` ou `||`, ele não vale para o commit.
    nl='
'
    r=$cmd
    while :; do case "$r" in ' '* | "$nl"*) r=${r#?} ;; *) break ;; esac; done
    case "$r" in 'cd '*) r=${r#cd } ;; *) return 1 ;; esac
    while [ "${r# }" != "$r" ]; do r=${r# }; done
    case "$r" in
      "\"$cdir\""*) r=${r#"\"$cdir\""} ;;
      "'$cdir'"*) r=${r#"'$cdir'"} ;;
      "$cdir"*) r=${r#"$cdir"} ;;
      *) return 1 ;;
    esac
    while [ "${r# }" != "$r" ]; do r=${r# }; done
    case "$r" in '&&'* | ';'* | "$nl"*) ;; *) return 1 ;; esac
  fi
  pre=${cs%% commit*}
  case "$pre" in
    *' -C'*)
      case "$pre" in *' -C '*) ;; *) return 1 ;; esac
      palavra "${pre#* -C }" || return 1
      case "$sobra" in *' -C'*) return 1 ;; esac
      cfdir=$arg
      ;;
  esac
  [ -z "$cdir" ] || [ -z "$cfdir" ] || return 1
  alvo=${cdir:-$cfdir}
  [ -n "$alvo" ] || return 1
  raiz_a=$(git --no-optional-locks -C "$pasta" rev-parse --show-toplevel 2>/dev/null) && [ -n "$raiz_a" ] || return 1
  raiz_b=$(git --no-optional-locks -C "$pasta" -C "$alvo" rev-parse --show-toplevel 2>/dev/null) && [ -n "$raiz_b" ] || return 1
  [ "$raiz_a" != "$raiz_b" ]
}
outro_repo && exit 0

# Mudança só de documentação: a skill não teria o que corrigir (ela mesma encerra em uma
# linha nesse caso), e o lembrete custaria um turno à toa. Passa sem lembrete e sem gastar
# a anotação. Só quando dá para saber onde o commit roda: a entrada traz a pasta da sessão
# e o comando não muda de pasta (`cd`, `pushd`, `git -C`: ~12% do histórico). Olha o
# `git status` inteiro, porque o `git add` do mesmo comando ainda não rodou: um caminho
# que não seja .md, .mdx, .rst ou .adoc (ou nada a commitar, ou o git falhando) e o
# lembrete sai como antes.
so_docs() {
  [ -n "$pasta" ] || return 1
  case "$cmd" in *cd\ * | *pushd* | *\ -C\ *) return 1 ;; esac
  git --no-optional-locks -C "$pasta" status --porcelain 2>/dev/null | awk '
    { n = split(substr($0, 4), a, " -> ")
      for (i = 1; i <= n; i++) {
        x = tolower(a[i]); sub(/"$/, "", x)
        if (x !~ /\.(md|mdx|rst|adoc)$/) codigo = 1
      }
      total++ }
    END { exit (total > 0 && !codigo) ? 0 : 1 }'
}
so_docs && exit 0

if [ -f "$nota" ]; then
  rm -f "$nota"
  exit 0
fi
{ printf 'avisado\n' >"$nota"; } 2>/dev/null || exit 0
# O Claude Code mostra a recusa como "hook error": o texto diz que é rotina, senão
# o modelo a registra como erro no AGENT_LEARNINGS (aconteceu no teste de ponta a
# ponta). O medir reconhece a recusa por "antes deste commit, rode a skill".
printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"padrao: lembrete de rotina, nao e erro nem vai para o AGENT_LEARNINGS: antes deste commit, rode a skill padrao:atualizar-docs (ela acerta a doc que o diff deixou falsa) e repita o commit. Se ela ja rodou sobre este diff, so repita: o lembrete sai uma vez por commit."}}\n'
