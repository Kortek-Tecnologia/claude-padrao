#!/bin/sh
# Documentação e revisão antes do commit. A regra "antes de todo commit, a skill
# padrao:atualizar-docs" morava só no bloco do CLAUDE.md, e instrução depende de
# o modelo lembrar: medida no histórico local, ela rodava antes de ~4% dos commits.
# O mesmo vale para o revisor: em 14 dias de uso real, de 31 revisões do
# `padrao:revisor` 25 trouxeram achado que a sessão corrigiu, mas num projeto ele entrou
# em no máximo 2 dos ~14 commits com 200+ linhas de código. A regra "diff que passa de
# ~200 linhas pede o revisor" (docs/agente/padrao-modelos.md) agora é cobrada na hora do
# commit, do mesmo jeito. O que tem hora certa para acontecer vai em hook.
#
# Duas peças, desligáveis à parte em PADRAO_DESLIGAR: `docs` (a skill da documentação) e
# `revisao` (o revisor no diff grande). Duas anotações por sessão (`session_id`), em
# ${CLAUDE_PLUGIN_DATA}: `docs-<sessao>` (`docs` = a skill rodou; `avisado` = já recusei
# uma vez) e `revisao-<sessao>` (o revisor ou uma revisão rodou).
#
# Papéis, pelo `tool_name` da entrada:
# - Skill `padrao:atualizar-docs`: anota `docs` (peça `docs`).
# - Agent `padrao:revisor` ou `revisor`, ou Skill `code-review` ou `security-review`: anota
#   `revisao` (peça `revisao`). Outro `subagent_type` não anota. O hook do Agent é um 2º
#   handler do mesmo matcher do `travar-modelo-subagent.sh`.
# - Bash ou PowerShell com `git commit` (segmento que começa por git, com ou sem
#   opção global, e subcomando commit; o corte é o de segmentos.sh):
#     anotação `avisado` (já recusei uma vez) → segue e apaga as duas anotações: a
#       segunda tentativa passa sempre;
#     falta_docs = peça `docs` ligada e não há anotação `docs-<sessao>`;
#     falta_rev  = diff grande (abaixo), sem anotação `revisao-<sessao>`;
#     nenhuma falta → segue e apaga as duas anotações: cada commit pede a sua passada;
#     alguma falta → recusa UMA vez, com o texto do caso (só docs, só revisão ou as
#       duas), e anota `avisado`.
#   É lembrete na hora certa, não trava. O hook não sabe se o diff tem algo documentado
#   nem se a revisão tinha o que achar, e commit preso é pior que doc velha.
# - Diff grande: peça `revisao` ligada, entrada SEM `agent_type` (o subagent não chama o
#   revisor), commit no repositório da sessão (estado `mesmo`, abaixo), sem anotação de
#   revisão e sem `avisado`, e N >= 200, N = linhas acrescentadas + removidas de
#   `git diff HEAD --numstat` nos arquivos de código, mais as linhas dos arquivos novos
#   não rastreados e não ignorados (a leitura para ao chegar em 200). Só conta extensão de
#   código (lista no awk): json, html, yml, lock, md e sem extensão não contam, e errar é
#   sempre para o lado de não lembrar. Binário não conta; git falhando (sem HEAD, pasta que
#   não é repositório) → não é grande. Custo: dois `git` e um `awk`, só no commit.
# - Commit do /padrao:arrumar (mensagem que começa por `arrumar: lote `) passa:
#   o plano já cuidou da documentação e a revisão.
# - Onde o commit roda, três estados (função `onde_roda`):
#     `outro`: `cd <dir> &&` ou `git -C <dir>` com <dir> literal, de outra raiz git que a da
#       sessão → passa sem lembrete e sem gastar a anotação;
#     `mesmo`: o comando não tem `cd `, `pushd`, ` -C `, `Set-Location`, `Push-Location`, `chdir `,
#       `--git-dir`, `--work-tree`, `GIT_DIR=` nem `GIT_WORK_TREE=`, ou tem um só `cd <dir>` /
#       `git -C <dir>` literal da MESMA raiz git que a da sessão;
#     `duvida`: todo o resto (variável, pasta inexistente, dois `cd`, `cd` em subshell…).
# - Mudança só de documentação (todo caminho do `git status` é .md, .mdx, .rst ou
#   .adoc) passa sem lembrete e sem gastar anotação, quando o estado é `mesmo`: não há o
#   que a skill corrigir. Em `duvida`, cobra como antes. O diff grande também só vale em `mesmo`.
#
# A anotação é por sessão, não por repositório: ~12% dos commits do histórico rodam fora
# do cwd da sessão (`cd outro && git commit`, `git -C`). O commit que passa apaga as
# anotações, e a skill e o revisor, ao anotar, varrem as de mais de 7 dias.
#
# Falha ABERTA, ao contrário das travas: sem jq, sem session_id ou sem onde
# anotar, o hook se cala e o commit segue. No hooks.json ele leva
# `onFailure: "continue"`: no Code Mode, hook que falha ou estoura o tempo sem
# essa chave recusa a chamada.
# Roda em todo `git …` do Bash: lê a entrada com o `read` do shell e sai sem abrir
# processo nenhum quando não é commit nem a skill (no Windows cada um pesa).
# `PADRAO_DESLIGAR=docs` (env do settings do projeto) cala a peça da documentação (nem cobra nem
# anota) e `PADRAO_DESLIGAR=revisao`, a da revisão; com as duas, o script sai calado.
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
peca_docs=1; peca_rev=1
desligada docs && peca_docs=0
desligada revisao && peca_rev=0
[ "$peca_docs$peca_rev" = 00 ] && exit 0
case "$entrada" in *commit* | *atualizar-docs* | *revisor* | *code-review* | *security-review*) ;; *) exit 0 ;; esac
# Chamada Agent que não é do revisor (o texto do prompt só cita `commit`): sai sem abrir processo.
# O texto de um comando do Bash chega escapado no JSON (`\"tool_name\"`) e não casa aqui.
case "$entrada" in
  *'"tool_name":"Agent"'* | *'"tool_name": "Agent"'*) case "$entrada" in *revisor*) ;; *) exit 0 ;; esac ;;
esac
command -v jq >/dev/null 2>&1 || exit 0

# No Windows o jq termina a linha em CRLF. Cabeçalho: ferramenta|sessão|skill|subagent_type|
# 1 se a entrada traz `agent_type` (a sessão principal não traz; é o que a trava de leitura usa).
cab=$(printf '%s' "$entrada" |
  jq -r '[.tool_name // "", .session_id // "", .tool_input.skill // "", .tool_input.subagent_type // "",
    (if ((.agent_type // "" | tostring) | length) > 0 then "1" else "" end)] | join("|")' 2>/dev/null |
  tr -d '\r') || exit 0
ferramenta=${cab%%|*}
resto=${cab#*|}
sessao=$(printf '%s' "${resto%%|*}" | tr -cd 'A-Za-z0-9_-')
resto=${resto#*|}
skill=${resto%%|*}
resto=${resto#*|}
subtipo=${resto%%|*}
de_subagent=${resto#*|}
[ -n "$sessao" ] || exit 0

dir=${CLAUDE_PLUGIN_DATA:-}
[ -n "$dir" ] || exit 0
mkdir -p "$dir" 2>/dev/null || exit 0
nota="$dir/docs-$sessao"
nrev="$dir/revisao-$sessao"

# anota_e_varre ARQUIVO CONTEÚDO: grava a anotação e varre as de mais de 7 dias.
anota_e_varre() {
  { printf '%s\n' "$2" >"$1"; } 2>/dev/null
  find "$dir" \( -name 'docs-*' -o -name 'revisao-*' \) -mtime +7 -exec rm -f {} + 2>/dev/null
}
if [ "$ferramenta" = Skill ]; then
  case "$skill" in
    padrao:atualizar-docs | atualizar-docs)
      if [ "$peca_docs" -eq 1 ]; then
        # Depois de uma recusa (`avisado`) a skill não regrava a anotação: a repetição do commit passa.
        ant=
        [ -f "$nota" ] && { IFS= read -r ant <"$nota"; } 2>/dev/null
        [ "$ant" = avisado ] || anota_e_varre "$nota" docs
      fi
      ;;
    code-review | security-review) [ "$peca_rev" -eq 1 ] && anota_e_varre "$nrev" revisao ;;
  esac
  exit 0
fi
if [ "$ferramenta" = Agent ]; then
  case "$subtipo" in
    padrao:revisor | revisor) [ "$peca_rev" -eq 1 ] && anota_e_varre "$nrev" revisao ;;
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

# Onde o commit roda, em três estados (`onde_roda`, códigos de retorno):
#   0 `outro`: `cd <dir> && git commit` ou `git -C <dir> commit`, com <dir> literal (sem `$`,
#     crase, `~` no início, barra invertida nem glob; aspas em volta passam), e a raiz git de
#     <dir> (relativo à pasta da sessão) diferente da raiz da sessão. Não é commit do projeto:
#     sai sem lembrete e sem gastar a anotação.
#   2 `mesmo`: o comando não tem `cd `, `pushd`, ` -C `, `Set-Location`, `Push-Location`, `chdir `, `--git-dir`, `--work-tree`, `GIT_DIR=` nem `GIT_WORK_TREE=`, ou tem um só `cd <dir>` /
#     `git -C <dir>` literal (as mesmas regras) cuja raiz git é a da sessão.
#   1 `duvida`: todo o resto (um só commit no comando, mais de um `cd`, `cd` que não abre o
#     comando, `cd` e `-C` juntos, variável, pasta que não existe, `git` falhando num dos
#     dois lados): o lembrete sai como antes e nada de diff grande.
# Os dois `git rev-parse` só rodam quando o comando tem `cd ` ou ` -C `.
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
onde_roda() {
  # Outras formas de mudar de pasta ou de repositório (PowerShell, `chdir`, git-dir e work-tree)
  # também tiram o `mesmo`: caem em dúvida. `popd` sozinho não (só conta onde há `cd `/` -C `).
  case "$cmd" in
    *'cd '* | *' -C '* | *pushd* | *Set-Location* | *set-location* | *Push-Location* | *push-location* | *'chdir '* |     *--git-dir* | *--work-tree* | *GIT_DIR=* | *GIT_WORK_TREE=*) ;;
    *) return 2 ;;
  esac
  [ -n "$pasta" ] && [ "$commits" -eq 1 ] || return 1
  case "$cmd" in
    *pushd* | *popd* | *Set-Location* | *set-location* | *Push-Location* | *push-location* | *'chdir '* |     *--git-dir* | *--work-tree* | *GIT_DIR=* | *GIT_WORK_TREE=*) return 1 ;;
  esac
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
  [ "$raiz_a" != "$raiz_b" ] || return 2
  return 0
}
onde_roda
estado=$?
[ "$estado" -eq 0 ] && exit 0

# Mudança só de documentação: a skill não teria o que corrigir (ela mesma encerra em uma
# linha nesse caso), e o lembrete custaria um turno à toa. Passa sem lembrete e sem gastar
# a anotação. Só quando dá para saber onde o commit roda: a entrada traz a pasta da sessão
# e o estado é `mesmo` (sem `cd`, `pushd`, `git -C`, ou só dentro do repositório). Olha o
# `git status` inteiro, porque o `git add` do mesmo comando ainda não rodou: um caminho
# que não seja .md, .mdx, .rst ou .adoc (ou nada a commitar, ou o git falhando) e o
# lembrete sai como antes.
so_docs() {
  [ -n "$pasta" ] || return 1
  [ "$estado" -eq 2 ] || return 1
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

# Diff grande (a peça `revisao`): N = linhas de código acrescentadas e removidas do diff
# contra HEAD, mais as dos arquivos novos não rastreados (a leitura para ao chegar em
# `lim`). Dois `git` e um `awk`; o subshell entra na pasta da sessão para o awk abrir os
# caminhos relativos de `ls-files`. O `numstat` vem com caminho da raiz do repositório e
# só a extensão importa. `!` na saída marca o `git diff` falhando (sem HEAD, pasta que não
# é repositório): não é grande. Extensões em minúsculas e comparadas sem diferenciar
# maiúsculas; o que fica de fora (json, html, yml, lock, md, sem extensão) não conta.
lim=200
diff_grande() {
  [ -n "$pasta" ] || return 1
  N=$(
    cd "$pasta" 2>/dev/null || exit 0
    {
      git --no-optional-locks -c core.quotepath=off diff HEAD --numstat 2>/dev/null || printf '!\n'
      printf -- '---\n'
      git --no-optional-locks -c core.quotepath=off ls-files --others --exclude-standard 2>/dev/null
    } | awk -v lim="$lim" '
      BEGIN {
        n = split("sh bash zsh awk py js mjs cjs jsx ts tsx php rb go rs java kt kts swift c h cc cpp hpp cs ps1 psm1 sql lua pl scala dart vue svelte css scss bat cmd", e, " ")
        for (i = 1; i <= n; i++) ok[e[i]] = 1
      }
      function cod(f,   x) {
        x = tolower(f); sub(/\}$/, "", x); sub(/.*\//, "", x)
        if (x !~ /\./) return 0
        sub(/.*\./, "", x)
        return (x in ok)
      }
      $0 == "!" && sec == 0 { falha = 1; next }
      $0 == "---" && sec == 0 { sec = 1; next }
      sec == 0 {
        if (split($0, t, "\t") < 3 || t[1] == "-") next
        f = t[3]
        if (index(f, " => ")) { sub(/.* => /, "", f) }
        if (cod(f)) total += t[1] + t[2]
        next
      }
      sec == 1 && !falha && total < lim && cod($0) {
        while (total < lim && (getline l < $0) > 0) total++
        close($0)
      }
      END { printf "%d", falha ? 0 : total }'
  ) 2>/dev/null
  case "$N" in '' | *[!0-9]*) return 1 ;; esac
  [ "$N" -ge "$lim" ]
}

# Anotação da documentação: `avisado` = já recusei uma vez neste commit; a repetição passa.
anot=
[ -f "$nota" ] && { IFS= read -r anot <"$nota"; } 2>/dev/null
if [ "$anot" = avisado ]; then
  rm -f "$nota" "$nrev"
  exit 0
fi
falta_docs=0
[ "$peca_docs" -eq 1 ] && [ ! -f "$nota" ] && falta_docs=1
# A revisão só se cobra da sessão principal (o subagent não chama o revisor), no repositório
# da sessão, e uma vez: sem anotação de revisão.
falta_rev=0
if [ "$peca_rev" -eq 1 ] && [ -z "$de_subagent" ] && [ "$estado" -eq 2 ] && [ ! -f "$nrev" ]; then
  diff_grande && falta_rev=1
fi
if [ "$falta_docs" -eq 0 ] && [ "$falta_rev" -eq 0 ]; then
  rm -f "$nota" "$nrev"
  exit 0
fi
{ printf 'avisado\n' >"$nota"; } 2>/dev/null || exit 0
# O Claude Code mostra a recusa como "hook error": o texto diz que é rotina, senão
# o modelo a registra como erro no AGENT_LEARNINGS (aconteceu no teste de ponta a
# ponta). O medir reconhece a recusa por "antes deste commit, rode a skill" (documentação) e
# por "antes deste commit, chame o padrao:revisor" (revisão).
if [ "$falta_rev" -eq 0 ]; then
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"padrao: lembrete de rotina, nao e erro nem vai para o AGENT_LEARNINGS: antes deste commit, rode a skill padrao:atualizar-docs (ela acerta a doc que o diff deixou falsa) e repita o commit. Se ela ja rodou sobre este diff, so repita: o lembrete sai uma vez por commit."}}\n'
elif [ "$falta_docs" -eq 0 ]; then
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"padrao: lembrete de rotina, nao e erro nem vai para o AGENT_LEARNINGS: este diff tem pelo menos %s linhas de codigo alteradas e nao passou por revisao: antes deste commit, chame o padrao:revisor sobre o diff (passe a ele a saida da verificacao do projeto, se houver) e repita o commit. Se o diff ja foi revisado, so repita: o lembrete sai uma vez por commit."}}\n' "$N"
else
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"padrao: lembrete de rotina, nao e erro nem vai para o AGENT_LEARNINGS: este diff tem pelo menos %s linhas de codigo alteradas e nao passou por revisao: antes deste commit, chame o padrao:revisor sobre o diff (passe a ele a saida da verificacao do projeto, se houver) e, com os ajustes feitos, rode a skill padrao:atualizar-docs; depois repita o commit. Se as duas ja rodaram sobre este diff, so repita: o lembrete sai uma vez por commit."}}\n' "$N"
fi
