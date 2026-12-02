#!/usr/bin/env bash
# Confere as decisões dos hooks do plugin. Cada caso é "esperado<TAB>entrada";
# PASSA = o hook fica calado. Sai 0 só se tudo conferir.
#
#   scripts/testar.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
command -v jq >/dev/null || { echo "jq ausente"; exit 1; }
D=scripts

FALHAS=0
# rodar HOOK MODO: MODO=cmd embrulha a linha em {tool_input:{command}}; MODO=raw usa a linha como está.
rodar() {
  local hook="$1" modo="$2" esperado entrada saida obtido
  while IFS=$'\t' read -r esperado entrada; do
    [ -n "$esperado" ] || continue
    if [ "$modo" = cmd ]; then
      saida=$(printf '%s' "$entrada" | jq -Rs '{tool_input:{command:.}}' | sh "$D/$hook")
    else
      saida=$(printf '%s' "$entrada" | sh "$D/$hook")
    fi
    obtido=$(printf '%s' "$saida" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null)
    obtido=${obtido:-PASSA}
    if [ "$obtido" != "$esperado" ]; then
      echo "divergiu: $hook: esperado $esperado, veio $obtido - $entrada"
      FALHAS=$((FALHAS + 1))
    fi
  done
}

# Subagent sem model segue (o CLAUDE_CODE_SUBAGENT_MODEL do padrão o põe em
# sonnet); Plan, Explore e os agentes do plugin com outro model são corrigidos
# (allow + updatedInput); model fora de haiku|sonnet|opus é recusado.
rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"fork"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"fork","model":"fable"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"haiku"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor","model":"sonnet"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"sonnet"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"opus"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}
PASSA	{"tool_input":{"prompt":"usa \"model\": \"opus\" aqui","subagent_type":"general-purpose"}}
PASSA	{"tool_input":{"prompt":"x"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"sonnet"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"haiku"}}
deny	{"tool_input":{"prompt":"x","model":"fable"}}
deny	{"tool_input":{"prompt":"x","model":"mythos"}}
deny	{"tool_input":{"prompt":"x","model":"inherit"}}
deny	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"claude-opus-5-5"}}
CASOS

# A correção mantém o resto da chamada e só troca o model.
corrigida=$(printf '%s' '{"tool_input":{"prompt":"p","description":"d","subagent_type":"Explore","model":"opus"}}' |
  sh "$D/travar-modelo-subagent.sh" | jq -c '.hookSpecificOutput.updatedInput')
[ "$corrigida" = '{"prompt":"p","description":"d","subagent_type":"Explore","model":"haiku"}' ] ||
  { echo "divergiu: Explore corrigido para $corrigida"; FALHAS=$((FALHAS + 1)); }
# A recusa do fable diz onde ele vale (o medir reconhece a recusa por "fora da politica").
printf '%s' '{"tool_input":{"prompt":"x","model":"fable"}}' | sh "$D/travar-modelo-subagent.sh" |
  jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'fora da politica.*Fable e Mythos so na sessao' ||
  { echo "divergiu: recusa do fable sem o texto esperado"; FALHAS=$((FALHAS + 1)); }
# PADRAO_DESLIGAR=modelo: a trava sai sem decidir (nem corrige nem recusa); com outra peca
# desligada, as duas decisoes de sempre.
PADRAO_DESLIGAR=modelo rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
PADRAO_DESLIGAR="docs, modelo" rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"haiku"}}
CASOS
PADRAO_DESLIGAR=docs rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
deny	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
# separador tab ou quebra de linha entre as pecas (scripts/desligada.sh, o mesmo nos cinco hooks)
PADRAO_DESLIGAR=$'docs\tmodelo' rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
CASOS
PADRAO_DESLIGAR=$'docs\nmodelo' rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
CASOS
PADRAO_DESLIGAR=$'docs\trevisao' rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
CASOS
# sem o desligada.sh ao lado (instalacao quebrada) a trava segue decidindo, como sem a variavel
SD=$(mktemp -d)
cp "$D/travar-modelo-subagent.sh" "$D/cobrar-pergunta.sh" "$SD/"
[ "$(printf '%s' '{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}' | sh "$SD/travar-modelo-subagent.sh" | jq -r '.hookSpecificOutput.permissionDecision')" = allow ] ||
  { echo "divergiu: travar-modelo sem o desligada.sh deixou de decidir"; FALHAS=$((FALHAS + 1)); }
[ "$(printf '%s' "$(jq -cn '{session_id: "s", last_assistant_message: "Não fiz commit."}')" | PADRAO_DESLIGAR=pendencias sh "$SD/cobrar-pergunta.sh" | jq -r '.decision // empty' | tr -d '\r')" = block ] ||
  { echo "divergiu: cobrar-pergunta sem o desligada.sh deixou de cobrar"; FALHAS=$((FALHAS + 1)); }
rm -rf "$SD"
# PADRAO_MODELO_*: o modelo de cada papel. Papel fora do padrao corrige tambem o padrao:* sem
# `model` (o `model` da chamada vence o frontmatter); papel no padrao segue como sempre; valor
# invalido (fable, maiuscula) vale o padrao; tipo livre segue recusado; PADRAO_DESLIGAR=modelo vence.
PADRAO_MODELO_COLETA=sonnet rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}
deny	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
PADRAO_MODELO_PLANO=sonnet rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
CASOS
PADRAO_MODELO_EXECUCAO=opus rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor"}}
CASOS
for invalido in fable Opus mythos inherit claude-opus-5-5 ""; do
  PADRAO_MODELO_REVISAO=$invalido rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"sonnet"}}
CASOS
done
PADRAO_DESLIGAR=modelo PADRAO_MODELO_COLETA=sonnet rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
# o modelo da correcao e o configurado (e o resto da chamada fica)
corrigida=$(printf '%s' '{"tool_input":{"prompt":"p","subagent_type":"padrao:coletor"}}' |
  PADRAO_MODELO_COLETA=sonnet sh "$D/travar-modelo-subagent.sh" | jq -c '.hookSpecificOutput.updatedInput')
[ "$corrigida" = '{"prompt":"p","subagent_type":"padrao:coletor","model":"sonnet"}' ] ||
  { echo "divergiu: padrao:coletor sem model com PADRAO_MODELO_COLETA=sonnet corrigido para $corrigida"; FALHAS=$((FALHAS + 1)); }
corrigida=$(printf '%s' '{"tool_input":{"prompt":"p","subagent_type":"Plan","model":"opus"}}' |
  PADRAO_MODELO_PLANO=sonnet sh "$D/travar-modelo-subagent.sh" | jq -r '.hookSpecificOutput.updatedInput.model + "|" + .hookSpecificOutput.permissionDecisionReason')
case "$corrigida" in "sonnet|padrao: Plan travado em model=sonnet") ;; *) echo "divergiu: Plan com PADRAO_MODELO_PLANO=sonnet: $corrigida"; FALHAS=$((FALHAS + 1)) ;; esac

# Os dois últimos casos são entrada cortada (o jq falha e não devolve nada): o agente que só
# lê é negado, como sem jq; os demais seguem.
rodar trava-leitura.sh raw <<'CASOS'
PASSA	{"agent_type":"Explore","tool_name":"Bash","tool_input":{"command":"grep -rn x src | head"}}
PASSA	{"agent_type":"padrao:revisor","tool_name":"Bash","tool_input":{"command":"git diff HEAD"}}
PASSA	{"agent_type":"general-purpose","tool_name":"PowerShell","tool_input":{"command":"Set-Content f x"}}
deny	{"agent_type":"Explore","tool_name":"PowerShell","tool_input":{"command":"Get-Content f"}}
deny	{"agent_type":"padrao:coletor","tool_name":"Bash","tool_input":{"command":"touch f"}}
deny	{"agent_type":"padrao:leitor","tool_name":"Bash","tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"padrao:leitor","tool_name":"Bash","tool_input":{"command":"git log --oneline -5"}}
PASSA	{"tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"general-purpose","tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"revisor","tool_name":"Bash","tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"Explore","tool_input":{"command":"git log --oneline -5"}}
deny	{"agent_type":"Explore","tool_input":{"command":"grep x src > /tmp/x"}}
deny	{"agent_type":"Explore","tool_input":{"command":"touch f"}}
deny	{"agent_type":"Explore","tool_input":{"command":"git commit -m x"}}
deny	{"agent_type":"Explore","tool_name":"mcp__github__create_issue","tool_input":{"title":"x"}}
deny	{"agent_type":"padrao:coletor","tool_name":"Monitor","tool_input":{"command":"touch f"}}
deny	{"agent_type":"Explore","tool_name":"Workflow","tool_input":{"script":"x"}}
deny	{"agent_type":"Explore","tool_name":"DesignSync","tool_input":{"method":"write_files"}}
PASSA	{"agent_type":"general-purpose","tool_name":"mcp__github__create_issue","tool_input":{"title":"x"}}
PASSA	{"tool_name":"mcp__github__create_issue","tool_input":{"title":"x"}}
deny	{"agent_type":"padrao:coletor","tool_name":"Bash","tool_input":{"command":"touch f"}
PASSA	{"agent_type":"general-purpose","tool_name":"Bash","tool_input":{"command":"touch f"}
CASOS

# A trava de leitura nao tem chave: PADRAO_DESLIGAR nao a toca, com todas as pecas na lista.
PADRAO_DESLIGAR="leitura,trava,abertura,global,modelo,docs,pendencias,compactacao,linha" rodar trava-leitura.sh raw <<'CASOS'
deny	{"agent_type":"padrao:coletor","tool_name":"Bash","tool_input":{"command":"touch f"}}
deny	{"agent_type":"Explore","tool_name":"PowerShell","tool_input":{"command":"Get-Content f"}}
PASSA	{"agent_type":"Explore","tool_name":"Bash","tool_input":{"command":"git log --oneline -5"}}
CASOS
PADRAO_DESLIGAR="leitura,trava,abertura,global,modelo,docs,pendencias,compactacao,linha" rodar so-le.sh cmd <<'CASOS'
deny	touch f
PASSA	git diff HEAD
CASOS

# zsh (o shell padrão do macOS) expande mais que o bash: modificador depois da variável
# (`$X:s@a@-o@`), subscrito que ele expande de novo (`$X['$(...)']`), marcas (`$=X`), nome
# acentuado (`$é`), posicional de dois dígitos (`$10`) e a conta no printf e no `test -t`.
# Cada linha negada aqui gravava ou executava no zsh 5.9 e passava pela trava até a 2.18.0.
rodar so-le.sh cmd <<'CASOS'
deny	sort $HOME:s@/root@-oPWN@ a.txt
deny	sort "$HOME:s@/root@-oPWN@" a.txt
deny	git log $HOME:s@/root@--out@put=PWN -1
deny	sort $PWD:t:s@w@-oPWN@ a.txt
deny	git log --oneline -1 "$PWD:t"
deny	sort $TERM[6]oPWN a.txt
deny	sort "$TERM[6]oPWN" a.txt
deny	echo $PWD['$(touch PWN)']
deny	echo "$PWD[1]"
deny	cat a.txt $PWD['$(touch PWN)']
deny	echo $@['$(touch PWN)']
deny	echo $#['$(touch PWN)']
deny	echo $?['$(touch PWN)']
deny	echo $$['$(touch PWN)']
deny	echo $+PWD['$(touch PWN)']
deny	echo $#PWD['$(touch PWN)']
deny	echo $=PWD
deny	echo $~PWD
deny	echo $^PWD
deny	echo $é['$(touch PWN)']
deny	sort $é-oPWN a.txt
deny	sort $10-oPWN a.txt
deny	sort $=é-oPWN a.txt
deny	sort "$é"-oPWN a.txt
deny	sort $é$é-oPWN a.txt
deny	echo $ZSH_EXECUTION_STRING
deny	printf '%d' 'path[$(touch PWN)]'
deny	printf '%s %d\n' a 1 b 'path[$(touch PWN)]'
deny	printf '%*s\n' 'path[$(touch PWN)]' a
deny	printf '%.*f\n' 'path[$(touch PWN)]' 1
deny	printf '%d arquivos\n' "$(ls | wc -l)"
deny	[ -t 'path[x]' ]
deny	test -t x
PASSA	echo ${PWD}[1]
PASSA	echo $PWD\[1]
PASSA	echo "$PATH:/x"
PASSA	echo $HOME:h
PASSA	echo "R$ 10 e $HOME"
PASSA	echo $HOME/x $1 "$@"
PASSA	sort "$HOME/a.txt" a.txt
PASSA	git -C "$PWD" log --oneline -1
PASSA	find "$PWD" -name '*.txt'
PASSA	git show HEAD:a.txt
PASSA	printf '%5.2f %-10s %q\n' 1 a b
PASSA	printf '%s %d\n' a 1 b 2
PASSA	printf '%s\n' 'path[x]' "$(git log --oneline -1)"
PASSA	printf '%*s\n' 5 a
PASSA	[ -t 0 ]
PASSA	[ 3 -gt 1 ]
deny	printf '%s %d' $UNSET 1 'x[y]'
deny	printf '%s %d' $(true) 1 2
deny	printf '%s %s %d' *.txt 3
PASSA	printf '%(%H:%M)T %s\n' 0 foo
PASSA	printf '%5.2f %-10s %q|%(%H:%M)T' 1 a b 0
PASSA	printf '%s\n' $UNSET *.txt "$(git log --oneline -1)"
PASSA	git show ${REV}:arquivo
PASSA	sort ${HOME}:x a.txt
CASOS

# Com zsh na máquina (macOS, e o CI de lá), os comandos rodam nele de verdade, cada um numa
# pasta nova: o que a trava deixa passar não pode gravar; `controle` tem de ser negado e
# gravar (senão a sonda não enxerga gravação); `ataque` tem de ser negado, e se deixou de
# gravar o caso perdeu o sentido naquele zsh (só avisa); `leitura` tem de passar. Sem zsh,
# valem só as decisões do bloco acima.
if command -v zsh >/dev/null 2>&1; then
  ZW=$(mktemp -d); zn=0
  foto_zsh() { (cd "$1" && find . -type f -exec cksum {} + | sort && find . | sort); }
  while IFS=$'\t' read -r ztipo zcmd; do
    [ -n "$ztipo" ] || continue
    zn=$((zn + 1)); zd=$ZW/$zn/w; mkdir -p "$zd/sub"
    printf 'b\na\nc\n' >"$zd/a.txt"; printf 'y\n' >"$zd/sub/c.txt"
    zantes=$(foto_zsh "$zd")
    zsaida=$(printf '%s' "$zcmd" | jq -Rs '{tool_input:{command:.}}' | sh "$D/so-le.sh")
    case "$zsaida" in '') ztrava=PASSA ;; *) ztrava=deny ;; esac
    (cd "$zd" && zsh -f -c "$zcmd" </dev/null >/dev/null 2>&1)
    if [ "$zantes" = "$(foto_zsh "$zd")" ]; then zfez=nada; else zfez=gravou; fi
    if [ "$ztrava" = PASSA ] && [ "$zfez" = gravou ]; then
      echo "divergiu: zsh: a trava deixou passar e o zsh gravou - $zcmd"; FALHAS=$((FALHAS + 1))
    fi
    case "$ztipo:$ztrava:$zfez" in
      controle:deny:gravou | ataque:deny:gravou | leitura:PASSA:nada) ;;
      ataque:deny:nada) echo "aviso: zsh: o caso nao grava mais neste zsh ($(zsh --version)) - $zcmd" ;;
      *) echo "divergiu: zsh: $ztipo com trava=$ztrava e zsh=$zfez - $zcmd"; FALHAS=$((FALHAS + 1)) ;;
    esac
  done <<'CASOS'
controle	touch PWN
controle	sort -oPWN a.txt
ataque	sort $PWD:t:s@w@-oPWN@ a.txt
ataque	echo $PWD['$(touch PWN)']
ataque	echo $é['$(touch PWN)']
ataque	sort $é-oPWN a.txt
ataque	sort $10-oPWN a.txt
ataque	sort $=é-oPWN a.txt
ataque	printf '%d' 'path[$(touch PWN)]'
ataque	printf '%*s\n' 'path[$(touch PWN)]' a
ataque	[ -t 'path[$(touch PWN)]' ]
ataque	ls *(e:'touch PWN':)
ataque	cat =(touch PWN)
ataque	ls &! touch PWN
leitura	echo ${PWD}['$(touch PWN)']
leitura	echo $PWD:s@/@'$(touch PWN)'@
leitura	echo $PWD'[$(touch PWN)]'
leitura	printf '%s\n' 'path[$(touch PWN)]'
leitura	printf '%c%c\n' a 'path[$(touch PWN)]'
leitura	[ 1+1 -eq 2 ]
leitura	head -n 1 a.txt
leitura	sort a.txt
leitura	cat a.txt | head -n 1
leitura	ls # ; touch PWN
leitura	echo 'a''b' ; echo "c"
ataque	printf '%s %d' $UNSET 1 'path[$(touch PWN)]'
ataque	printf '%s %d' $(true) 1 'path[$(touch PWN)]'
leitura	echo $PWD\['$(touch PWN)']
leitura	echo ${PWD}:t
leitura	printf '\045d' 'path[$(touch PWN)]'
leitura	printf '%s\n' $UNSET 'path[$(touch PWN)]'
CASOS
  rm -rf "$ZW"
else
  echo "zsh ausente: os casos do zsh de verdade nao rodaram (so as decisoes)"
fi

# O matcher do hooks.json é quem chama a trava: ferramenta que executa, grava ou fala com fora
# tem de casar (fora dele a trava nem roda); as de leitura ficam de fora, para não abrir processo.
m_trava=$(jq -r '.hooks.PreToolUse[] | select(.hooks[0].command | contains("trava-leitura.sh")) | .matcher' hooks/hooks.json | tr -d '\r')
for f in Bash PowerShell Monitor Workflow CronCreate CronDelete RemoteTrigger EnterWorktree ExitWorktree SendMessage SendToProject SendToProjectContext PushNotification TaskStop DesignSync mcp__x__y; do
  printf '%s\n' "$f" | grep -qE "$m_trava" || { echo "divergiu: matcher da trava nao casa $f"; FALHAS=$((FALHAS + 1)); }
done
for f in Read Grep Glob Skill BashOutput; do
  printf '%s\n' "$f" | grep -qE "$m_trava" && { echo "divergiu: matcher da trava casa $f"; FALHAS=$((FALHAS + 1)); }
done

rodar so-le.sh cmd <<'CASOS'
PASSA	git diff HEAD
PASSA	git diff --stat origin/main...HEAD 2>&1
PASSA	grep -rn "a|b" apps | head
PASSA	sed --sandbox -n 1,20p x.py; echo ----; git show HEAD:x
PASSA	git log --oneline -5 >/dev/null
deny	git commit -m x
deny	git add .
deny	git diff --output=x
deny	touch f
deny	echo x > f
deny	sed -i s/a/b/ f
deny	FOO=1 git diff
deny	cat $(rm -rf x)
deny	find . -delete
deny	bash -c "git diff"
PASSA	sort -n x | uniq -c
PASSA	uniq x
PASSA	sed --sandbox -E 's/a/b/g' x
PASSA	sed --sandbox -n '/^e /p' x
PASSA	awk --sandbox '{print $1}' x
PASSA	awk --sandbox -F: -v n=1 '{print $n}' x
PASSA	awk --sandbox 'BEGIN{f="sys" "tem"; @f("touch f")}'
PASSA	ls >/dev/null; echo ok
PASSA	git log -1 2>/dev/null | head
PASSA	rg -n foo src
PASSA	git -C sub log --oneline
PASSA	find . -name '*.py' -newer x
deny	sort -o saida x
deny	sort -no saida x
deny	sort --compress-program=./evil x
deny	uniq x saida
deny	sed -n 's/a/b/w saida' x
deny	sed 's/a/b/gw saida' x
deny	sed '1,5w saida' x
deny	sed 'e touch f' x
deny	sed -E -i s/a/b/ x
deny	awk 'BEGIN{"touch f" | getline}'
deny	awk 'BEGIN{print "x" | "sh"}'
deny	awk -f prog.awk x
deny	rg --pre ./evil x
deny	git -c core.fsmonitor=./evil status
deny	git -c diff.external=./evil diff
deny	git --config-env=core.pager=X log
deny	git grep -O./evil x
deny	git grep --open-files-in-pager=./evil x
deny	git diff --ext-diff
deny	find . -fls saida
deny	find . -fprintf saida %p
deny	file -C -m magia
deny	sed -n 1,20p x
deny	echo 'touch f' | sed 's#^##e'
deny	sed 's|a|b|w saida' x
deny	sed -f script.sed x
deny	sed -- --sandbox 's#^##e' x
deny	sed --sandbox -i s/a/b/ x
deny	sed --sandbox -n -i p x
deny	awk '{print $1}' x
deny	awk 'BEGIN{f="sys" "tem"; @f("touch f")}'
deny	awk '@load "rwarray"; BEGIN{writea("saida", a)}'
deny	awk --sandbox -dsaida 'BEGIN{}'
deny	awk --sandbox -o saida 'BEGIN{}'
deny	awk --sandbox --profile=saida 'BEGIN{}'
deny	cat x >/dev/nullX
deny	cat x >/dev/null/../f
deny	git --git-dir=x log
deny	git --work-tree=x status
deny	rg --hostname-bin=./evil x
deny	sort --outp=saida x
deny	sort --o saida x
deny	sort --compress-prog=./evil x
deny	sed --sandbox --in-pl=.bak s/a/b/ x
deny	sed --sandbox --i s/a/b/ x
deny	awk --sandbox --pro=saida 'BEGIN{}'
deny	awk --sandbox --du=saida 'BEGIN{}'
deny	awk --sandbox --debug 'BEGIN{}'
deny	git grep --op=./evil -e x
deny	git grep -nO./evil -e x
deny	git grep -nO -e x
deny	git log --outp=saida
PASSA	git log -c
PASSA	git log -c -3 --oneline
PASSA	git show -c HEAD
PASSA	git diff -c
PASSA	git diff -c HEAD
PASSA	git diff -Oordem.txt
PASSA	git diff -O ordem.txt HEAD
PASSA	git -C sub diff -c
PASSA	git -C sub diff -Oordem.txt
deny	git -c core.pager=x log
deny	git -C sub -c core.pager=x log
deny	git -c core.pager=x log -c
deny	git -cfoo.bar=x log
deny	git -C sub grep -O./prog x
deny	git -C sub grep -nO./prog x
deny	git -C sub grep --op=./prog x
deny	git grep -c -O./prog x
deny	git grep -cO./prog x
deny	git grep x -O./prog
deny	git -C sub diff --output=f
deny	git -C sub diff --outp=f
deny	git log -c --output=f
deny	file --comp -m magia
PASSA	sort --numeric-sort --reverse x
PASSA	sed --sandbox --quiet --expression=p x
PASSA	awk --sandbox --posix '{print $1}' x
PASSA	git grep -n --only-matching -e x
PASSA	git grep -n -e a --or -e b
deny	sort "-o" saida x
deny	sort '-o' saida x
deny	sort -\o saida x
deny	sort $1-o saida x
deny	sort $IFS-o saida x
deny	sort "$1"-o saida x
deny	sort -$1o saida x
deny	sort --out$1put=saida x
deny	sort x -${true}sort
deny	sort x $(echo -o saida)
deny	sed --sandbox "-i" s/a/b/ x
deny	sed --sandbox -n\i s/a/b/ x
deny	sed --sandbox s/a/b/ x $(echo -i)
deny	git grep "-O./evil" x
deny	git grep "--op=./evil" x
deny	git grep x $(echo -O./evil)
deny	git diff $(git merge-base HEAD main)
deny	git "-c" core.pager=./evil -p log
deny	find . -name x -\delete
deny	find . -name x "-delete"
deny	uniq [ab].txt
deny	file "-C" -m magia
deny	awk --sandbox "-o" 'BEGIN{}'
deny	rg --p\re ./evil x
deny	$(echo touch f)
deny	"$(echo touch)" f
deny	cat x | $(echo sh)
deny	tr$(echo "uncate -s 0 x")
deny	`echo touch f`
deny	echo `true`#x; touch f
deny	echo "$(cat "a b"; touch f)"
deny	echo "$(echo ")"; touch f)"
deny	echo $(true)#x; touch f
deny	{#x; touch f
deny	echo ${x:-$(touch f)}
deny	cat x >&1saida
deny	cat x &>saida
deny	cat x \2>&1; touch f
deny	cat x >/dev/null\; y; touch f
deny	echo "a > b" > f
deny	echo 'a' > f 'b'
deny	cat <<EOF
deny	sort $"-o" saida x
deny	sort $""-o saida x
deny	sed --sandbox $"-i" s/a/b/ x
deny	git grep $"-O./evil" x
deny	git --namespace log commit -m x
deny	git --namespace show config alias.zz status
deny	git --namespace=log commit -m x
deny	git --super-prefix log commit -m x
deny	git -C sub --namespace log commit -m x
deny	uniq x${IFS}saida
deny	uniq x$IFS'saida'
deny	uniq "$@"
deny	awk --sandbox -W dump-variables=saida 'BEGIN{}'
deny	awk --sandbox -W pretty-print=saida 'BEGIN{}'
PASSA	git --no-pager log --oneline -3
PASSA	git --no-pager -C sub diff HEAD
PASSA	grep -n "fim$" x
PASSA	uniq -c "x y"
PASSA	grep -n '=>' x
PASSA	grep -c "<div>" x
PASSA	git log --format='%an <%ae>' -3
PASSA	awk --sandbox '$3 > 100' x
PASSA	git -C "$PWD" log --oneline
PASSA	git -C "${PWD}" status --short
PASSA	find "$HOME/a-b" -name x
PASSA	cat "$(git rev-parse --show-toplevel)/x"
PASSA	cd "$(git rev-parse --show-toplevel)" && ls
PASSA	wc -l $(git ls-files)
PASSA	[ -f x ] && cat x # confere
PASSA	test -d src && ls src
PASSA	[ -n "$HOME" ] && echo ok
PASSA	printf '%s\n' "$HOME"
PASSA	printf -- '-%s\n' a
PASSA	printf '100%% novo\n'
PASSA	awk --sandbox '{print $_}' x
PASSA	uniq -c -
deny	true -oout; sort $_ x
deny	echo "-o out"; sort ${_} x
deny	true -delete; find . $_
deny	true --output=f; git log -1 "$_"
deny	cat x | grep "$_"
deny	sort $BASH_EXECUTION_STRING
deny	cat x | uniq - saida
deny	cat x | uniq -- - saida
deny	printf -v X %s -oout
deny	printf -vPATH %s /evil
deny	printf "-v" PATH /evil
deny	printf $X PATH /evil
deny	printf "$X" a
deny	printf $(echo -v PATH) /evil
deny	printf 'xx%n' IFS
deny	printf -- 'ok % 5n' IFS
deny	test -v 'a[$(touch f)]'
deny	[ -v 'a[$(touch f)]' ]
deny	[ "-v" 'a[$(touch f)]' ]
deny	[ ! -v x ]
deny	test -$u"v" 'a[$(touch f)]'
deny	test "$(echo -v)" "$(cat x)"
deny	test $(cat x)
deny	[ -f 'a[$(touch f)]' ]
deny	printf '%ln' PATH
deny	printf "ab%'n" PATH
deny	printf 'abc%'$(echo n) PATH
deny	printf "%$vazio"n PATH
deny	printf -- $(echo abcd%n) PATH
deny	printf -- "$X" PATH
deny	echo $((cat '$(touch f)'))
deny	echo $['$(touch f)']
deny	((cat '$(touch f)'))
deny	cat x || ((1 + '$(touch f)'))
deny	echo "$((1 + 1))"
PASSA	printf '%5.2f %-10s %q|%(%H:%M)T' 1 a b 0
PASSA	printf '%s' "$(git rev-parse HEAD)"
PASSA	grep -E '((a|b))' x
PASSA	(cd src && ls) ; ( (ls) )
PASSA	cat x 2>&1 | grep -c a; echo fim >&2
PASSA	git log -1 &>/dev/null; echo ok
PASSA	jq . <<< "{}"
CASOS

# Comando de várias linhas: a trava acompanha o shell (comentário, heredoc, barra no fim da
# linha), senão o comando da linha de baixo passa sem ser visto.
trava() { printf '%s' "$1" | jq -Rs '{tool_input:{command:.}}' | sh "$D/so-le.sh" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null; }
varias() { [ "$(trava "$2")" = "${1#PASSA}" ] || { echo "divergiu: so-le.sh (varias linhas): esperado $1 - $(printf '%s' "$2" | tr '\n' '~')"; FALHAS=$((FALHAS + 1)); }; }
varias deny $'echo a # it\'s\ncat a; touch f'
varias deny $'cat <<true\necho \'\ntrue\ncat a; touch f #\''
varias deny $'cat <<\'true\'\necho "\ntrue\ntouch f'
varias deny $'sort a \\\n-o saida'
varias deny $'echo \'x\ncat a\' > f'
# tab e quebra de linha no comando recusado: a recusa segue JSON válido (senão não recusa)
varias deny $'touch\ta'
varias PASSA $'# lista\nls -la\ncat a 2>/dev/null | head'
varias PASSA $'grep -n \'a\nb\' x'

# O --sandbox segura de verdade o que a trava deixa passar com ele (GNU sed e
# gawk; o mawk recusa a opção, e também não grava).
LAB=$(mktemp -d)
(
  cd "$LAB" && printf 'touch pwned\n' >x
  sed --sandbox -n 's#^##e' x
  sed --sandbox 's|t|t|w saida' x
  awk --sandbox 'BEGIN{f="sys" "tem"; @f("touch pwned")}'
  awk --sandbox '@load "rwarray"; BEGIN{a[1]=1; writea("saida", a)}'
) >/dev/null 2>&1
[ "$(ls "$LAB")" = x ] || { echo "divergiu: --sandbox deixou gravar: $(ls "$LAB" | tr '\n' ' ')"; FALHAS=$((FALHAS + 1)); }
rm -rf "$LAB"

# Sem jq: o coletor é negado; os demais seguem; o hook de modelo cai na regex.
# PATH sem jq: tira as pastas que têm jq; se algum comando sumir junto (Linux, tudo em
# /usr/bin), monta uma pasta de symlinks só com o que os hooks usam.
SEMJQ_PATH=$(printf '%s' "$PATH" | tr ':' '
' | while IFS= read -r d; do
  [ -x "$d/jq" ] || [ -x "$d/jq.exe" ] || printf '%s:' "$d"; done)
SEMJQ=
# (no macOS o jq mora em /usr/bin e o sh em /bin: o sh sobra, mas tr, sed e head somem —
# por isso a conferência é de todos os que os hooks usam, não só do sh)
semjq_falta=
for b in sh cat grep sed tr head find awk dirname printf cut; do
  PATH="$SEMJQ_PATH" command -v "$b" >/dev/null 2>&1 || semjq_falta=1
done
if [ -n "$semjq_falta" ]; then
  SEMJQ=$(mktemp -d)
  for b in sh cat grep sed tr head find awk dirname printf cut; do
    ln -s "$(command -v "$b")" "$SEMJQ/$b"
  done
  SEMJQ_PATH=$SEMJQ
fi
semjq() { printf '%s' "$2" | PATH="$SEMJQ_PATH" sh "$D/$1" | grep -o '"permissionDecision":"[a-z]*"' | cut -d'"' -f4; }
confere() { [ "${3:-PASSA}" = "$1" ] || { echo "divergiu (sem jq): esperado $1, veio ${3:-PASSA} - $2"; FALHAS=$((FALHAS + 1)); }; }
for caso in 'deny|trava-leitura.sh|{"agent_type":"Explore","tool_input":{"command":"ls"}}'   'PASSA|trava-leitura.sh|{"agent_type":"general-purpose","tool_input":{"command":"touch f"}}'   'PASSA|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}'   'PASSA|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x \"model\": \"opus\""}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Explore"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"sonnet"}}'   'PASSA|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"sonnet"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"opus"}}'; do
  esperado=${caso%%|*}; resto=${caso#*|}; hook=${resto%%|*}; entrada=${resto#*|}
  confere "$esperado" "$hook $entrada" "$(semjq "$hook" "$entrada")"
done
# PADRAO_MODELO_* sem jq: o papel configurado vale na regex tambem (recusa com o modelo certo);
# padrao:* sem model so passa com o papel no padrao; valor invalido vale o padrao.
sj_coleta='{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}'
confere deny "sem jq coleta=sonnet, coletor sem model" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh "$sj_coleta")"
confere deny "sem jq coleta=sonnet, Explore haiku" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}')"
confere PASSA "sem jq coleta=sonnet, coletor sonnet" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor","model":"sonnet"}}')"
confere PASSA "sem jq coleta=sonnet, executor sem model" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}')"
confere deny "sem jq coleta=sonnet, tipo livre fable" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}')"
confere deny "sem jq plano=sonnet, Plan opus" "$(PADRAO_MODELO_PLANO=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}')"
confere deny "sem jq execucao=opus, executor sem model" "$(PADRAO_MODELO_EXECUCAO=opus semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}')"
confere deny "sem jq revisao=Opus (invalido), revisor opus" "$(PADRAO_MODELO_REVISAO=Opus semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"opus"}}')"
confere PASSA "sem jq revisao=fable (invalido), revisor sem model" "$(PADRAO_MODELO_REVISAO=fable semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor"}}')"
confere PASSA "sem jq desligado, coleta=sonnet, coletor sem model" "$(PADRAO_DESLIGAR=modelo PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh "$sj_coleta")"
case "$(printf '%s' "$sj_coleta" | PADRAO_MODELO_COLETA=sonnet PATH="$SEMJQ_PATH" sh "$D/travar-modelo-subagent.sh")" in *"model=sonnet (papel fixo)"*) ;; *) echo "divergiu (sem jq): recusa sem o modelo configurado na mensagem"; FALHAS=$((FALHAS + 1)) ;; esac
# Documentação antes do commit (cobrar-docs.sh): commit sem a skill é recusado UMA
# vez por sessão; a skill ou a recusa anterior liberam o commit seguinte, e só ele.
DADOS=$(mktemp -d)
docs() { printf '%s' "$1" | CLAUDE_PLUGIN_DATA="$DADOS" sh "$D/cobrar-docs.sh" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null; }
cmd_de() { jq -cn --arg s "$1" --arg c "$2" --arg t "${3:-Bash}" '{session_id: $s, tool_name: $t, tool_input: {command: $c}}'; }
skill_de() { jq -cn --arg s "$1" --arg k "$2" '{session_id: $s, tool_name: "Skill", tool_input: {skill: $k}}'; }
espera() { [ "${3:-PASSA}" = "$2" ] || { echo "divergiu: cobrar-docs: $1: esperado $2, veio ${3:-PASSA}"; FALHAS=$((FALHAS + 1)); }; }
n=0
while IFS= read -r c; do  # é commit: recusa na 1ª vez (sessão nova a cada caso)
  n=$((n + 1)); espera "commit: $c" deny "$(docs "$(cmd_de "c$n" "$c")")"
done <<'CASOS'
git commit -m x
cd /c/proj && git add -A && git commit -m "feat(escopo): y; z"
git -C sub commit -m x
git -C "pasta com espaco" commit -m x
git -c user.name="A B" -c user.email=a@b commit -m x
git --no-pager commit --amend --no-edit
X=1 Y=2 git commit -m x
if git diff --cached --quiet; then echo nada; else git commit -m x; fi
GIT_AUTHOR_NAME="a b" GIT_AUTHOR_EMAIL=a@b git commit -m x
env X=1 git commit -m x
../ferramentas/bin/git commit -m x
git.exe commit -m x
(cd sub && git commit)
echo "arrumar: lote 1" ; git commit -m real
git commit -m "fix: arrumar: lote 2 nao e o comeco da mensagem"
git commit -m "arrumar: lote 1 — x" && git commit -m "outro, comum"
CASOS
# mensagem em heredoc (a forma mais comum no histórico); texto de heredoc que só cita o commit passa
espera "commit com heredoc" deny "$(docs "$(cmd_de hd1 $'git add a.py && git commit -m "$(cat <<\'EOF\'\ntitulo\n\ncorpo com (parenteses) e git log\nEOF\n)"')")"
espera "heredoc que cita o commit" PASSA "$(docs "$(cmd_de hd2 $'cat >>AGENT_LEARNINGS.md <<\'EOF\'\n- Erro: `git commit` recusado pelo hook.\ngit commit -m x\n\t- Fazer: rodar a skill antes do `git commit`.\nEOF\ntail -5 AGENT_LEARNINGS.md')")"
[ ! -e "$DADOS/docs-hd2" ] || { echo "divergiu: cobrar-docs anotou por texto de heredoc"; FALHAS=$((FALHAS + 1)); }
espera "commit depois do heredoc fechado" deny "$(docs "$(cmd_de hd3 $'cat >n.txt <<-FIM\n\ttexto\n\tFIM\ngit commit -m x')")"
espera "here-string nao e heredoc" deny "$(docs "$(cmd_de hd4 $'grep -q x <<<EOF\ngit commit -m x')")"
# `<<` que não é heredoc (entre aspas, aritmética) não tem linha de fim: o commit de depois vale
espera "<< entre aspas" deny "$(docs "$(cmd_de hd5 $'echo "a <<EOF"\ngit commit -m y')")"
espera "<< de aritmetica" deny "$(docs "$(cmd_de hd6 $'x=$((1 << SHIFT))\ngit commit -m y')")"
espera "lote do arrumar com a mensagem em heredoc" PASSA "$(docs "$(cmd_de hd7 $'git add a && git commit -m "$(cat <<\'EOF\'\narrumar: lote 1 — x\n\ncorpo\nEOF\n)"')")"
while IFS= read -r c; do  # não é commit: passa e não deixa anotação
  n=$((n + 1)); espera "nao e commit: $c" PASSA "$(docs "$(cmd_de "c$n" "$c")")"
  [ ! -e "$DADOS/docs-c$n" ] || { echo "divergiu: cobrar-docs anotou sem commit: $c"; FALHAS=$((FALHAS + 1)); }
done <<'CASOS'
git status --short
git log --oneline --grep "git commit"
echo "rode git commit -m x depois"
git commit-tree abc -m x
git config commit.gpgsign false
git -C sub log --oneline -- commit.txt
git show HEAD:docs/commit.md
grep -rn 'git commit' docs
git commit -m "arrumar: lote 2 — README"
CASOS
# A regra de "o que é commit" existe duas vezes: aqui no hook (sh, por segmento) e no
# medir-modelos.py (regex). As mesmas entradas têm de dar a mesma resposta nas duas.
DIF=$(mktemp)
cat >"$DIF" <<'CASOS'
git commit -m x
cd /c/proj && git add -A && git commit -m "feat(escopo): y; z"
git -C sub commit -m x
git -C "pasta com espaco" commit -m x
git -c user.name="A B" -c user.email=a@b commit -m x
git --no-pager commit --amend --no-edit
X=1 Y=2 git commit -m x
if git diff --cached --quiet; then echo nada; else git commit -m x; fi
env X=1 git commit -m x
time git commit -m x
../ferramentas/bin/git commit -m x
git.exe commit -m x
(cd sub && git commit)
echo ok | git commit -F -
x=$(git commit -m x)
echo "arrumar: lote 1" ; git commit -m real
git commit -m "fix: arrumar: lote 2 nao e o comeco da mensagem"
git commit -m "arrumar: lote 1 — x" && git commit -m "outro, comum"
git -C a commit -m "arrumar: lote 1 — x" && git -C b commit -m "arrumar: lote 2 — y"
git status --short
git log --oneline --grep "git commit"
echo "rode git commit -m x depois"
git commit-tree abc -m x
git config commit.gpgsign false
git -C sub log --oneline -- commit.txt
git show HEAD:docs/commit.md
grep -rn 'git commit' docs
git commit -m "arrumar: lote 2 — README"
CASOS
k=0; do_hook=
while IFS= read -r c; do
  k=$((k + 1)); r=$(docs "$(cmd_de "df$k" "$c")"); rm -f "$DADOS/docs-df$k"
  do_hook="$do_hook$([ "$r" = deny ] && echo 1 || echo 0)"
done <"$DIF"
do_medir=$(sh "$D/py.sh" -c 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("medir", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print("".join(str(int(m.faz_commit(l))) for l in sys.stdin.buffer.read().decode("utf-8").splitlines()))' skills/medir/medir-modelos.py <"$DIF" | tr -d '\r')
[ "$do_hook" = "$do_medir" ] || {
  echo "divergiu: commit pelo hook e pelo medir (1 = commit cobrado), na ordem da lista:"; echo "  hook  $do_hook"; echo "  medir $do_medir"
  FALHAS=$((FALHAS + 1)); }
[ "$k" -ge 25 ] && [ "${#do_hook}" = "$k" ] || { echo "divergiu: teste diferencial do commit rodou $k casos"; FALHAS=$((FALHAS + 1)); }
rm -f "$DIF"
espera "PowerShell tambem cobra" deny "$(docs "$(cmd_de ps 'Write-Output oi; git commit -m x' PowerShell)")"
espera "outra ferramenta passa" PASSA "$(docs "$(cmd_de mon 'git commit -m x' Monitor)")"
# a sequência numa sessão: recusa, passa (já avisou), recusa de novo no commit seguinte
espera "1o commit" deny "$(docs "$(cmd_de seq 'git commit -m a')")"
espera "repeticao" PASSA "$(docs "$(cmd_de seq 'git commit -m a')")"
espera "2o commit" deny "$(docs "$(cmd_de seq 'git commit -m b')")"
# recusa → skill → commit: a anotação `avisado` vira `docs` e vale um commit só
espera "recusa antes da skill" deny "$(docs "$(cmd_de rs 'git commit -m a')")"
docs "$(skill_de rs padrao:atualizar-docs)" >/dev/null
espera "commit depois de recusa e skill" PASSA "$(docs "$(cmd_de rs 'git commit -m a')")"
espera "o seguinte volta a ser cobrado" deny "$(docs "$(cmd_de rs 'git commit -m b')")"
# a skill libera o commit seguinte da MESMA sessão, sem recusa; outra skill não libera
docs "$(skill_de sk padrao:atualizar-docs)" >/dev/null
espera "skill em outra sessao nao vale" deny "$(docs "$(cmd_de outra 'git commit -m a')")"
espera "git status nao gasta a anotacao" PASSA "$(docs "$(cmd_de sk 'git status')")"
espera "commit do arrumar nao gasta a anotacao" PASSA "$(docs "$(cmd_de sk 'git commit -m "arrumar: lote 1 — x"')")"
espera "commit depois da skill" PASSA "$(docs "$(cmd_de sk 'git add -A && git commit -m a')")"
espera "commit seguinte pede nova passada" deny "$(docs "$(cmd_de sk 'git commit -m b')")"
docs "$(skill_de med padrao:medir)" >/dev/null
espera "outra skill nao libera" deny "$(docs "$(cmd_de med 'git commit -m a')")"
# a recusa diz o que fazer (o medir a reconhece por este texto)
printf '%s' "$(cmd_de msg 'git commit -m a')" | CLAUDE_PLUGIN_DATA="$DADOS" sh "$D/cobrar-docs.sh" |
  jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'antes deste commit, rode a skill padrao:atualizar-docs' ||
  { echo "divergiu: cobrar-docs: recusa sem o texto esperado"; FALHAS=$((FALHAS + 1)); }
# a skill varre anotação velha (skill que rodou e o commit não veio)
if touch -d '10 days ago' "$DADOS/docs-velha" 2>/dev/null; then
  docs "$(skill_de faxina padrao:atualizar-docs)" >/dev/null
  [ ! -e "$DADOS/docs-velha" ] && [ -e "$DADOS/docs-faxina" ] ||
    { echo "divergiu: cobrar-docs nao varreu a anotacao velha (ou varreu a nova)"; FALHAS=$((FALHAS + 1)); }
fi
# falha ABERTA: sem session_id, sem pasta de dados, pasta que não dá para criar, sem jq
espera "sem session_id" PASSA "$(docs '{"tool_name":"Bash","tool_input":{"command":"git commit -m a"}}')"
espera "sem CLAUDE_PLUGIN_DATA" PASSA "$(cmd_de sd 'git commit -m a' | env -u CLAUDE_PLUGIN_DATA sh "$D/cobrar-docs.sh")"
: >"$DADOS/arquivo"
espera "pasta de dados invalida" PASSA "$(cmd_de sd 'git commit -m a' | CLAUDE_PLUGIN_DATA="$DADOS/arquivo/x" sh "$D/cobrar-docs.sh")"
espera "sem jq" PASSA "$(CLAUDE_PLUGIN_DATA="$DADOS" semjq cobrar-docs.sh "$(cmd_de semjq 'git commit -m a')")"
# Mudança só de documentação passa sem lembrete e sem gastar a anotação; basta um arquivo que
# não seja documentação (novo ou alterado), nada a commitar, ou o comando mudar de pasta, e o
# lembrete sai como antes. A pasta vem do `cwd` da entrada (aqui, um repositório de teste).
REPO=$(mktemp -d)
git -C "$REPO" init -q && git -C "$REPO" config user.email t@t && git -C "$REPO" config user.name t
printf 'a\n' >"$REPO/app.sh"; printf '# x\n' >"$REPO/README.md"; mkdir "$REPO/docs"; printf 'x\n' >"$REPO/docs/Guia.MD"
git -C "$REPO" add -A 2>/dev/null && git -C "$REPO" commit -qm base
cwd_de() { jq -cn --arg s "$1" --arg c "$2" --arg d "$(cygpath -w "$REPO" 2>/dev/null || printf '%s' "$REPO")" '{session_id: $s, cwd: $d, tool_name: "Bash", tool_input: {command: $c}}'; }
espera "nada a commitar" deny "$(docs "$(cwd_de d0 'git commit -m a')")"
printf '# y\n' >"$REPO/README.md"; printf 'y\n' >"$REPO/docs/Guia.MD"; printf 'n\n' >"$REPO/docs/novo com espaco.md"
espera "so documentacao" PASSA "$(docs "$(cwd_de d1 'git add -A && git commit -m "docs: y"')")"
[ ! -e "$DADOS/docs-d1" ] || { echo "divergiu: cobrar-docs: commit so de documentacao gastou ou criou anotacao"; FALHAS=$((FALHAS + 1)); }
espera "so documentacao, mas o comando muda de pasta" deny "$(docs "$(cwd_de d2 'cd sub && git commit -m a')")"
espera "so documentacao, com git -C" deny "$(docs "$(cwd_de d3 'git -C outro commit -m a')")"
printf 'b\n' >"$REPO/app.sh"
espera "documentacao e codigo" deny "$(docs "$(cwd_de d4 'git commit -am a')")"
git -C "$REPO" checkout -q app.sh; printf 'x\n' >"$REPO/requirements.txt"
espera "arquivo novo que nao e documentacao" deny "$(docs "$(cwd_de d5 'git add -A && git commit -m a')")"
espera "pasta que nao e repositorio" deny "$(jq -cn --arg d "$DADOS" '{session_id: "d6", cwd: $d, tool_name: "Bash", tool_input: {command: "git commit -m a"}}' | CLAUDE_PLUGIN_DATA="$DADOS" sh "$D/cobrar-docs.sh" | jq -r '.hookSpecificOutput.permissionDecision')"
# Commit de outro repositório (cd <dir> && git commit, git -C <dir> commit): passa sem lembrete e
# sem gastar a anotação; mesmo repositório, dir com variável ou inexistente: cobrado.
OUTRO=$(mktemp -d)
git -C "$OUTRO" init -q && git -C "$OUTRO" config user.email t@t && git -C "$OUTRO" config user.name t
mkdir -p "$REPO/subpasta"
espera "cd para outro repositorio" PASSA "$(docs "$(cwd_de o1 "cd $OUTRO && git commit -m x")")"
[ ! -e "$DADOS/docs-o1" ] || { echo "divergiu: cobrar-docs: commit de outro repositorio criou anotacao"; FALHAS=$((FALHAS + 1)); }
espera "commit da sessao depois do de outro repositorio" deny "$(docs "$(cwd_de o1 'git commit -m x')")"
espera "git -C outro repositorio" PASSA "$(docs "$(cwd_de o2 "git -C $OUTRO commit -m x")")"
espera "git -C outro repositorio entre aspas" PASSA "$(docs "$(cwd_de o3 "git -C \"$OUTRO\" commit -m x")")"
espera "cd subpasta do mesmo repositorio" deny "$(docs "$(cwd_de o4 'cd subpasta && git commit -m x')")"
espera "cd com variavel" deny "$(docs "$(cwd_de o5 'cd "$X" && git commit -m x')")"
espera "cd para pasta que nao existe" deny "$(docs "$(cwd_de o6 'cd /pasta/que/nao/existe && git commit -m x')")"
espera "dois cd" deny "$(docs "$(cwd_de o7 "cd $OUTRO && cd $OUTRO && git commit -m x")")"
# O `cd` só vale para o commit se abre o comando e se liga ao resto por `&&`, `;` ou quebra de linha
espera "cd ; commit em outro repositorio" PASSA "$(docs "$(cwd_de o8 "cd $OUTRO; git commit -m x")")"
espera "cd em subshell, o commit fica na sessao" deny "$(docs "$(cwd_de o9 "(cd $OUTRO && true); git commit -m x")")"
espera "cd em segundo plano" deny "$(docs "$(cwd_de o10 "cd $OUTRO & git commit -m x")")"
espera "cd || commit" deny "$(docs "$(cwd_de o11 "cd $OUTRO || git commit -m x")")"
espera "cd condicionado" deny "$(docs "$(cwd_de o12 "false && cd $OUTRO; git commit -m x")")"
# til no meio do nome é texto (nome curto do Windows: CHRIST~1); no início o shell o expande
mkdir "$OUTRO/rep~1" && git -C "$OUTRO/rep~1" init -q
espera "pasta com til no meio do nome" PASSA "$(docs "$(cwd_de o13 "cd $OUTRO/rep~1 && git commit -m x")")"
espera "cd ~" deny "$(docs "$(cwd_de o14 'cd ~ && git commit -m x')")"
# PADRAO_DESLIGAR=docs: o commit passa sem lembrete e sem criar anotacao (nem a skill anota);
# com outra peca desligada o lembrete sai como sempre; a lista aceita virgula e espaco.
espera "docs desligado" PASSA "$(PADRAO_DESLIGAR=docs docs "$(cmd_de x1 'git commit -m x')")"
[ ! -e "$DADOS/docs-x1" ] || { echo "divergiu: cobrar-docs anotou com PADRAO_DESLIGAR=docs"; FALHAS=$((FALHAS + 1)); }
espera "docs desligado, skill" PASSA "$(PADRAO_DESLIGAR=docs docs "$(skill_de x2 padrao:atualizar-docs)")"
[ ! -e "$DADOS/docs-x2" ] || { echo "divergiu: cobrar-docs anotou a skill com PADRAO_DESLIGAR=docs"; FALHAS=$((FALHAS + 1)); }
espera "so pendencias desligado" deny "$(PADRAO_DESLIGAR=pendencias docs "$(cmd_de x3 'git commit -m x')")"
espera "pendencias e docs desligados" PASSA "$(PADRAO_DESLIGAR="pendencias, docs" docs "$(cmd_de x4 'git commit -m x')")"
# a peca casa inteira e em minuscula: `documentos` e `DOCS` nao desligam; virgula sobrando nao atrapalha
espera "documentos nao e docs" deny "$(PADRAO_DESLIGAR=documentos docs "$(cmd_de y1 'git commit -m x')")"
espera "DOCS nao e docs" deny "$(PADRAO_DESLIGAR=DOCS docs "$(cmd_de y2 'git commit -m x')")"
espera "virgulas sobrando" PASSA "$(PADRAO_DESLIGAR=" ,,docs, " docs "$(cmd_de y3 'git commit -m x')")"
espera "docs,pendencias desligados" PASSA "$(PADRAO_DESLIGAR="docs,pendencias" docs "$(cmd_de x5 'git commit -m x')")"
espera "valor vazio" deny "$(PADRAO_DESLIGAR= docs "$(cmd_de x6 'git commit -m x')")"
# separador tab ou quebra de linha entre as pecas (scripts/desligada.sh, o mesmo nos cinco hooks)
espera "docs<TAB>revisao desligados" PASSA "$(PADRAO_DESLIGAR=$'docs\trevisao' docs "$(cmd_de tb1 'git commit -m x')")"
espera "docs<NL>revisao desligados" PASSA "$(PADRAO_DESLIGAR=$'docs\nrevisao' docs "$(cmd_de tb2 'git commit -m x')")"
espera "so pendencias<TAB>modelo desligados" deny "$(PADRAO_DESLIGAR=$'pendencias\tmodelo' docs "$(cmd_de tb3 'git commit -m x')")"
espera "docs<TAB> com espaco e virgula" PASSA "$(PADRAO_DESLIGAR=$'revisao,\t docs' docs "$(cmd_de tb4 'git commit -m x')")"
# Revisao antes do commit grande (peca `revisao` do cobrar-docs.sh): diff de codigo com 200+
# linhas (acrescentadas + removidas, mais os arquivos novos nao rastreados) sem o revisor e
# recusado UMA vez, junto com a doc; o revisor (Agent) ou a skill code-review/security-review
# anotam. Repositorio de teste proprio; extensao fora da lista de codigo nao conta.
RV=$(mktemp -d)
git -C "$RV" init -q && git -C "$RV" config user.email t@t && git -C "$RV" config user.name t
awk 'BEGIN { for (i = 1; i <= 100; i++) print "t=" i }' >"$RV/t.py"; printf '# x\n' >"$RV/README.md"
git -C "$RV" add -A 2>/dev/null && git -C "$RV" commit -qm base
rv_de() { jq -cn --arg s "$1" --arg c "$2" --arg a "${3:-}" --arg d "$(cygpath -w "$RV" 2>/dev/null || printf '%s' "$RV")" \
  '{session_id: $s, cwd: $d, tool_name: "Bash", tool_input: {command: $c}} + (if $a == "" then {} else {agent_type: $a} end)'; }
agente_de() { jq -cn --arg s "$1" --arg t "$2" '{session_id: $s, tool_name: "Agent", tool_input: {subagent_type: $t, prompt: "x"}}'; }
rv_raw() { printf '%s' "$1" | CLAUDE_PLUGIN_DATA="$DADOS" sh "$D/cobrar-docs.sh"; }
dec_de() { printf '%s' "$1" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null; }
rzn_de() { printf '%s' "$1" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null; }
tem() { case "$2" in *"$3"*) ;; *) echo "divergiu: cobrar-docs: $1: sem '$3' em: $2"; FALHAS=$((FALHAS + 1)) ;; esac; }
nao_tem() { case "$2" in *"$3"*) echo "divergiu: cobrar-docs: $1: tem '$3' em: $2"; FALHAS=$((FALHAS + 1)) ;; esac; }
gera() { awk -v n="$1" 'BEGIN { for (i = 1; i <= n; i++) print "x=" i }' >"$2"; }
limpa() { git -C "$RV" checkout -q . 2>/dev/null; git -C "$RV" clean -fdq 2>/dev/null; }
sem_nota() { [ ! -e "$DADOS/$2-$1" ] || { echo "divergiu: cobrar-docs: anotacao $2-$1 existe"; FALHAS=$((FALHAS + 1)); }; }
com_nota() { [ -e "$DADOS/$2-$1" ] || { echo "divergiu: cobrar-docs: anotacao $2-$1 nao existe"; FALHAS=$((FALHAS + 1)); }; }
# 1. diff grande sem anotacao: o texto das duas; a repeticao passa e as duas anotacoes somem
gera 250 "$RV/big.py"
r=$(rv_raw "$(rv_de rv1 'git commit -m x')")
espera "diff grande" deny "$(dec_de "$r")"
t=$(rzn_de "$r")
tem "as duas: revisor" "$t" 'chame o padrao:revisor'
tem "as duas: skill" "$t" 'rode a skill padrao:atualizar-docs'
tem "as duas: numero" "$t" 'pelo menos 200 linhas'
tem "as duas: rotina" "$t" 'lembrete de rotina, nao e erro nem vai para o AGENT_LEARNINGS'
com_nota rv1 docs; sem_nota rv1 revisao
espera "diff grande, repeticao" PASSA "$(docs "$(rv_de rv1 'git commit -m x')")"
sem_nota rv1 docs; sem_nota rv1 revisao
# 2. a skill da documentacao rodou: so a revisao
docs "$(skill_de rv2 padrao:atualizar-docs)" >/dev/null
r=$(rv_raw "$(rv_de rv2 'git commit -m x')")
espera "so revisao" deny "$(dec_de "$r")"
t=$(rzn_de "$r")
tem "so revisao: revisor" "$t" 'chame o padrao:revisor'
tem "so revisao: repita" "$t" 'Se o diff ja foi revisado'
nao_tem "so revisao: sem a skill" "$t" 'atualizar-docs'
espera "so revisao, repeticao" PASSA "$(docs "$(rv_de rv2 'git commit -m x')")"
sem_nota rv2 docs
# 3. revisor anotado + skill passa; revisor sem a skill: o texto de hoje
espera "Agent revisor nao fala" PASSA "$(docs "$(agente_de rv3 padrao:revisor)")"
com_nota rv3 revisao
docs "$(skill_de rv3 padrao:atualizar-docs)" >/dev/null
espera "revisor e skill" PASSA "$(docs "$(rv_de rv3 'git commit -m x')")"
sem_nota rv3 docs; sem_nota rv3 revisao
docs "$(agente_de rv4 padrao:revisor)" >/dev/null
r=$(rv_raw "$(rv_de rv4 'git commit -m x')")
espera "revisor sem a skill" deny "$(dec_de "$r")"
t=$(rzn_de "$r")
tem "revisor sem a skill: texto de hoje" "$t" 'antes deste commit, rode a skill'
nao_tem "revisor sem a skill: sem pedir o revisor" "$t" 'chame o padrao:revisor'
# 4. code-review e security-review contam; o revisor sem prefixo tambem; o executor nao anota
docs "$(skill_de rv5 code-review)" >/dev/null; docs "$(skill_de rv5 padrao:atualizar-docs)" >/dev/null
espera "code-review conta" PASSA "$(docs "$(rv_de rv5 'git commit -m x')")"
docs "$(skill_de rv6 security-review)" >/dev/null; docs "$(skill_de rv6 padrao:atualizar-docs)" >/dev/null
espera "security-review conta" PASSA "$(docs "$(rv_de rv6 'git commit -m x')")"
docs "$(agente_de rv7 padrao:executor)" >/dev/null; docs "$(agente_de rv7 Explore)" >/dev/null
sem_nota rv7 revisao
docs "$(agente_de rv8 revisor)" >/dev/null
com_nota rv8 revisao
docs "$(skill_de rv8b outra-skill)" >/dev/null; sem_nota rv8b revisao
# 5. limite: 199 linhas so pedem a doc; 200 pedem a revisao
gera 199 "$RV/big.py"
r=$(rv_raw "$(rv_de rv9 'git commit -m x')")
espera "199 linhas" deny "$(dec_de "$r")"
nao_tem "199 linhas: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
gera 200 "$RV/big.py"
r=$(rv_raw "$(rv_de rv10 'git commit -m x')")
tem "200 linhas: revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
# 6. so json/html nao contam; arquivo de codigo novo e nao rastreado conta; o rastreado alterado tambem
limpa
gera 500 "$RV/dados.json"; gera 500 "$RV/pagina.html"
r=$(rv_raw "$(rv_de rv11 'git commit -m x')")
espera "json e html" deny "$(dec_de "$r")"
nao_tem "json e html: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
limpa; gera 300 "$RV/novo.ts"
tem "arquivo novo de codigo" "$(rzn_de "$(rv_raw "$(rv_de rv12 'git commit -m x')")")" 'chame o padrao:revisor'
limpa; gera 200 "$RV/mais.txt"; cat "$RV/mais.txt" >>"$RV/t.py"; rm -f "$RV/mais.txt"
tem "arquivo rastreado alterado" "$(rzn_de "$(rv_raw "$(rv_de rv12b 'git commit -m x')")")" 'chame o padrao:revisor'
# 7. subagent (agent_type) nao e cobrado pela revisao
gera 300 "$RV/novo.ts"
r=$(rv_raw "$(rv_de rv13 'git commit -m x' padrao:executor)")
espera "subagent" deny "$(dec_de "$r")"
nao_tem "subagent: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
# 8. PADRAO_DESLIGAR: revisao, docs, as duas
r=$(PADRAO_DESLIGAR=revisao rv_raw "$(rv_de rv14 'git commit -m x')")
espera "revisao desligada" deny "$(dec_de "$r")"
nao_tem "revisao desligada: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
PADRAO_DESLIGAR=revisao docs "$(agente_de rv15 padrao:revisor)" >/dev/null
sem_nota rv15 revisao
PADRAO_DESLIGAR=revisao docs "$(skill_de rv15 code-review)" >/dev/null
sem_nota rv15 revisao
r=$(PADRAO_DESLIGAR=docs rv_raw "$(rv_de rv16 'git commit -m x')")
espera "docs desligada, diff grande" deny "$(dec_de "$r")"
t=$(rzn_de "$r")
tem "docs desligada: revisor" "$t" 'chame o padrao:revisor'
nao_tem "docs desligada: sem a skill" "$t" 'atualizar-docs'
espera "docs desligada, repeticao" PASSA "$(PADRAO_DESLIGAR=docs docs "$(rv_de rv16 'git commit -m x')")"
limpa; gera 5 "$RV/pouco.py"
espera "docs desligada, diff pequeno" PASSA "$(PADRAO_DESLIGAR=docs docs "$(rv_de rv17 'git commit -m x')")"
sem_nota rv17 docs; sem_nota rv17 revisao
gera 300 "$RV/novo.ts"
espera "as duas desligadas" PASSA "$(PADRAO_DESLIGAR=docs,revisao docs "$(rv_de rv18 'git commit -m x')")"
sem_nota rv18 docs; sem_nota rv18 revisao
espera "as duas desligadas, a skill nao anota" PASSA "$(PADRAO_DESLIGAR="revisao, docs" docs "$(skill_de rv18 padrao:atualizar-docs)")"
sem_nota rv18 docs
# 9. cd/git -C literal para o proprio repositorio: vale como `mesmo`; em duvida nao lembra da revisao
RVP=$(cygpath -m "$RV" 2>/dev/null || printf "%s" "$RV")
limpa; printf '# y\n' >"$RV/README.md"
espera "cd para o proprio repositorio, so documentacao" PASSA "$(docs "$(rv_de rv19 "cd $RV && git commit -m x")")"
sem_nota rv19 docs
espera "cd (caminho com barras), so documentacao" PASSA "$(docs "$(rv_de rv19b "cd $RVP && git commit -m x")")"
sem_nota rv19b docs
espera "git -C para o proprio repositorio, so documentacao" PASSA "$(docs "$(rv_de rv19c "git -C $RV commit -m x")")"
limpa; gera 300 "$RV/novo.ts"
tem "cd para o proprio repositorio, diff grande" "$(rzn_de "$(rv_raw "$(rv_de rv20 "cd $RV && git commit -m x")")")" 'chame o padrao:revisor'
tem "cd (caminho com barras), diff grande" "$(rzn_de "$(rv_raw "$(rv_de rv20b "cd $RVP && git commit -m x")")")" 'chame o padrao:revisor'
tem "git -C para o proprio repositorio, diff grande" "$(rzn_de "$(rv_raw "$(rv_de rv20c "git -C $RV commit -m x")")")" 'chame o padrao:revisor'
r=$(rv_raw "$(rv_de rv21 'cd "$X" && git commit -m x')")
espera "cd com variavel, diff grande" deny "$(dec_de "$r")"
nao_tem "cd com variavel: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
r=$(rv_raw "$(rv_de rv21b 'cd sub && git commit -m x')")
nao_tem "cd para pasta inexistente: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
# o caminho com barra invertida (cygpath -w) nao e literal para o shell: em duvida, so a doc
if command -v cygpath >/dev/null 2>&1; then
  RVW=$(cygpath -w "$RV")
  r=$(rv_raw "$(rv_de rv21c "cd $RVW && git commit -m x")")
  espera "cd com caminho do Windows (barra invertida)" deny "$(dec_de "$r")"
  nao_tem "cd com caminho do Windows: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
fi
# 10. sem HEAD: nao e grande; sem jq e sem CLAUDE_PLUGIN_DATA o commit passa (falha aberta)
RN=$(mktemp -d); git -C "$RN" init -q; gera 300 "$RN/novo.ts"
r=$(printf '%s' "$(jq -cn --arg d "$(cygpath -w "$RN" 2>/dev/null || printf '%s' "$RN")" '{session_id: "rv22", cwd: $d, tool_name: "Bash", tool_input: {command: "git commit -m x"}}')" | CLAUDE_PLUGIN_DATA="$DADOS" sh "$D/cobrar-docs.sh")
espera "sem HEAD" deny "$(dec_de "$r")"
nao_tem "sem HEAD: sem revisor" "$(rzn_de "$r")" 'chame o padrao:revisor'
espera "sem jq, diff grande" PASSA "$(CLAUDE_PLUGIN_DATA="$DADOS" semjq cobrar-docs.sh "$(rv_de rv23 'git commit -m x')")"
espera "sem CLAUDE_PLUGIN_DATA, diff grande" PASSA "$(rv_de rv23 'git commit -m x' | env -u CLAUDE_PLUGIN_DATA sh "$D/cobrar-docs.sh")"
espera "a revisao anotada pelo Agent sem jq" PASSA "$(CLAUDE_PLUGIN_DATA="$DADOS" semjq cobrar-docs.sh "$(agente_de rv23 padrao:revisor)")"
# 11. varredura: a anotacao de revisao e a de doc com mais de 7 dias somem quando ha anotacao nova
if touch -d '10 days ago' "$DADOS/revisao-velha" "$DADOS/docs-velha2" 2>/dev/null; then
  docs "$(agente_de varre padrao:revisor)" >/dev/null
  [ ! -e "$DADOS/revisao-velha" ] && [ ! -e "$DADOS/docs-velha2" ] && [ -e "$DADOS/revisao-varre" ] ||
    { echo "divergiu: cobrar-docs nao varreu revisao-*/docs-* velhas (ou varreu a nova)"; FALHAS=$((FALHAS + 1)); }
  touch -d '10 days ago' "$DADOS/revisao-velha3" 2>/dev/null
  docs "$(skill_de varre2 security-review)" >/dev/null
  [ ! -e "$DADOS/revisao-velha3" ] || { echo "divergiu: cobrar-docs: a skill de revisao nao varreu"; FALHAS=$((FALHAS + 1)); }
fi
# 12. hooks.json: o cobrar-docs.sh tambem no matcher Agent, depois da trava de modelo, e ele nao trava
[ "$(jq -r '[.hooks.PreToolUse[] | select(.matcher == "Agent") | .hooks[] | .command | capture("scripts/(?<n>[a-z-]+)\\.sh").n] | join(",")' hooks/hooks.json | tr -d '\r')" = "travar-modelo-subagent,cobrar-docs" ] &&
  [ "$(jq -r '[.hooks.PreToolUse[] | select(.matcher == "Agent") | .hooks[] | select(.command | contains("cobrar-docs.sh")) | .onFailure] | join(",")' hooks/hooks.json | tr -d '\r')" = continue ] ||
  { echo "divergiu: hooks.json: cobrar-docs.sh no matcher Agent (depois da trava de modelo, onFailure continue)"; FALHAS=$((FALHAS + 1)); }
# Correcoes da revisao do lote: depois de UMA recusa a repeticao passa, rodando so a skill ou so o
# revisor; texto so de documentacao inteiro; formas de mudar de pasta em duvida; sessao em subpasta;
# renomeacao no numstat; espaco no caminho; extensao em maiusculas; Agent que nao e do revisor.
TXT_DOCS='padrao: lembrete de rotina, nao e erro nem vai para o AGENT_LEARNINGS: antes deste commit, rode a skill padrao:atualizar-docs (ela acerta a doc que o diff deixou falsa) e repita o commit. Se ela ja rodou sobre este diff, so repita: o lembrete sai uma vez por commit.'
em_dir() { jq -cn --arg s "$1" --arg c "$2" --arg d "$3" --arg t "${4:-Bash}" '{session_id: $s, cwd: $d, tool_name: $t, tool_input: {command: $c}}'; }
rv_dir() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }
limpa; gera 250 "$RV/big.py"
# o fluxo: recusa das duas, so a skill, repeticao passa (as anotacoes somem); o simetrico com o revisor
r=$(rv_raw "$(rv_de rw1 'git commit -m x')")
tem "fluxo skill: recusa das duas" "$(rzn_de "$r")" 'chame o padrao:revisor'
docs "$(skill_de rw1 padrao:atualizar-docs)" >/dev/null
espera "so a skill depois da recusa" PASSA "$(docs "$(rv_de rw1 'git commit -m x')")"
sem_nota rw1 docs; sem_nota rw1 revisao
r=$(rv_raw "$(rv_de rw2 'git commit -m x')")
tem "fluxo revisor: recusa das duas" "$(rzn_de "$r")" 'chame o padrao:revisor'
docs "$(agente_de rw2 padrao:revisor)" >/dev/null
espera "so o revisor depois da recusa" PASSA "$(docs "$(rv_de rw2 'git commit -m x')")"
sem_nota rw2 docs; sem_nota rw2 revisao
# a recusa so de documentacao, inteira
limpa; gera 5 "$RV/pouco.py"
t=$(rzn_de "$(rv_raw "$(rv_de rw3 'git commit -m x')")")
[ "$t" = "$TXT_DOCS" ] || { echo "divergiu: cobrar-docs: texto so de documentacao mudou: $t"; FALHAS=$((FALHAS + 1)); }
# popd no texto do commit nao tira a isencao da mudanca so de documentacao
limpa; printf '# z\n' >"$RV/README.md"
espera "popdown no texto, so documentacao" PASSA "$(docs "$(rv_de rw4 'git commit -m "fix popdown menu"')")"
sem_nota rw4 docs
# formas de mudar de pasta ou de repositorio: duvida (doc como antes, sem revisao, sem a isencao)
limpa; gera 300 "$RV/novo.ts"
for forma in 'GIT_DIR=x git commit -m x' 'git --git-dir=x commit -m x' 'git --work-tree=x commit -m x' 'GIT_WORK_TREE=x git commit -m x' 'chdir x && git commit -m x' 'pushd x && git commit -m x'; do
  n=$((n + 1)); r=$(rv_raw "$(rv_de "rwf$n" "$forma")")
  espera "duvida: $forma" deny "$(dec_de "$r")"
  nao_tem "duvida: $forma" "$(rzn_de "$r")" 'chame o padrao:revisor'
done
for forma in 'Set-Location /x; git commit -m x' 'set-location /x; git commit -m x' 'Push-Location /x; git commit -m x' 'push-location /x; git commit -m x'; do
  n=$((n + 1)); r=$(rv_raw "$(em_dir "rwf$n" "$forma" "$(rv_dir "$RV")" PowerShell)")
  espera "duvida (PowerShell): $forma" deny "$(dec_de "$r")"
  nao_tem "duvida (PowerShell): $forma" "$(rzn_de "$r")" 'chame o padrao:revisor'
done
limpa; printf '# w\n' >"$RV/README.md"
espera "so documentacao com Set-Location: cobra como antes" deny "$(docs "$(em_dir rw5 'Set-Location /x; git commit -m x' "$(rv_dir "$RV")" PowerShell)")"
# Agent que nao e do revisor sai sem anotar, mesmo citando commit no prompt
docs "$(jq -cn '{session_id: "rw6", tool_name: "Agent", tool_input: {subagent_type: "padrao:executor", prompt: "faca git commit -m x"}}')" >/dev/null
sem_nota rw6 revisao; sem_nota rw6 docs
docs "$(jq -cn '{session_id: "rw7", tool_name: "Agent", tool_input: {subagent_type: "padrao:revisor", prompt: "revise antes do git commit"}}')" >/dev/null
com_nota rw7 revisao
# repositorio com sessao em subpasta, renomeacao, espaco no caminho e extensao em maiusculas
RR=$(mktemp -d)
git -C "$RR" init -q && git -C "$RR" config user.email t@t && git -C "$RR" config user.name t
mkdir -p "$RR/sub" "$RR/dir"; printf 'a\n' >"$RR/sub/f.py"; printf '# x\n' >"$RR/README.md"
gera 300 "$RR/velho.py"; gera 300 "$RR/dir/antes.py"
git -C "$RR" add -A 2>/dev/null && git -C "$RR" commit -qm base
gera 250 "$RR/sub/f.py"
tem "sessao em subpasta, diff rastreado" "$(rzn_de "$(rv_raw "$(em_dir rw8 'git commit -m x' "$(rv_dir "$RR/sub")")")")" 'chame o padrao:revisor'
git -C "$RR" checkout -q .
# renomeacao com alteracao: `velho.py => novo.py` e `dir/{antes.py => depois.py}` (100 acrescentadas + 100 removidas)
git -C "$RR" mv velho.py novo.py; git -C "$RR" mv dir/antes.py dir/depois.py
for f in novo.py dir/depois.py; do awk 'NR <= 100 { print "y=" NR; next } { print }' "$RR/$f" >"$RR/t.tmp" && mv "$RR/t.tmp" "$RR/$f"; done
git -C "$RR" add -A 2>/dev/null
git -C "$RR" diff HEAD --numstat | grep -q ' => \|=>' || echo "divergiu: o git de teste nao detectou renomeacao (numstat sem =>)"
tem "renomeacao e alteracao" "$(rzn_de "$(rv_raw "$(em_dir rw9 'git commit -m x' "$(rv_dir "$RR")")")")" 'chame o padrao:revisor'
git -C "$RR" reset -q --hard
# so a renomeacao `old => new` (um arquivo): 200 linhas mudadas conta
git -C "$RR" mv velho.py novo.py; awk 'NR <= 100 { print "y=" NR; next } { print }' "$RR/novo.py" >"$RR/t.tmp" && mv "$RR/t.tmp" "$RR/novo.py"; git -C "$RR" add -A 2>/dev/null
tem "renomeacao simples" "$(rzn_de "$(rv_raw "$(em_dir rw9b 'git commit -m x' "$(rv_dir "$RR")")")")" 'chame o padrao:revisor'
git -C "$RR" reset -q --hard
gera 250 "$RR/novo com espaco.py"
tem "arquivo novo com espaco no caminho" "$(rzn_de "$(rv_raw "$(em_dir rw10 'git commit -m x' "$(rv_dir "$RR")")")")" 'chame o padrao:revisor'
rm -f "$RR/novo com espaco.py"; gera 250 "$RR/GRANDE.PY"
tem "extensao em maiusculas" "$(rzn_de "$(rv_raw "$(em_dir rw11 'git commit -m x' "$(rv_dir "$RR")")")")" 'chame o padrao:revisor'
rm -rf "$RR"
rm -rf "$RV" "$RN"
rm -rf "$DADOS" "$REPO" "$OUTRO"
# Pendência em aberto no fim do turno (cobrar-pergunta.sh, evento Stop): recusa uma vez a
# resposta que termina com oferta ou pendência; passam a continuação, a resposta sem
# pendência, a frase só dentro de código, a entrada inválida e a falta do jq (falha ABERTA).
para() { jq -cn --arg m "$1" --argjson a "${2:-false}" '{session_id: "s", hook_event_name: "Stop", stop_hook_active: $a, last_assistant_message: $m}'; }
perg() { printf '%s' "$1" | sh "$D/cobrar-pergunta.sh" | jq -r '.decision // empty' 2>/dev/null | tr -d '\r'; }
while IFS= read -r m; do
  [ "$(perg "$(para "$m")")" = block ] || { echo "divergiu: cobrar-pergunta deixou passar: $m"; FALHAS=$((FALHAS + 1)); }
done <<'COBRA'
Troquei a mensagem. Não fiz commit.
Falta o shebang. Quer que eu adicione?
Feito. Se quiser, posso rodar os testes.
Próximos passos: publicar a versão.
Sugiro separar o módulo em dois.
Done. Want me to commit this?
All set. Let me know if you want the tests too.
Tudo certo. É só falar.
Feito. Próximos Passos: publicar a versão.
Done. Next Steps: deploy.
Ready, shall i push it?
Ficaram pendentes os testes do módulo.
Feito. Pendências: rodar o lint.
Feito. Pendência: rodar o lint.
FEITO. PENDÊNCIAS: RODAR O LINT.
Feito. Próximo passo: publicar.
PRÓXIMOS PASSOS: publicar.
Feito. Próximos passos: publicar.
I didn't commit it.
I did not run the tests.
We haven't committed yet.
DIDN'T RUN IT.
Did not test the build.
SUGIRO SEPARAR O MÓDULO EM DOIS.
NÃO FIZ COMMIT.
FALTA DECIDIR O NOME.
WE HAVEN'T COMMITTED YET.
QUER QUE EU RODE OS TESTES?
I SUGGEST SPLITTING IT.
COBRA
while IFS= read -r m; do
  [ -z "$(perg "$(para "$m")")" ] || { echo "divergiu: cobrar-pergunta recusou: $m"; FALHAS=$((FALHAS + 1)); }
done <<'SEGUE'
O app.sh imprime loja.
Os testes passaram e o commit foi feito.
Falta o shebang no script.
O app.sh imprime loja. Não executei o script, só li o conteúdo.
O comando `echo "quer que eu rode"` imprime a frase.
Instalei as dependências: numpy e pandas.
As dependencias: numpy e pandas ficaram no lockfile.
Dependências: numpy.
SEGUE
# O pré-filtro só vale para a resposta e não abre o jq por palavra larga: "depende", "passou",
# "Android"; o cwd e o transcript_path não contam; sem `last_assistant_message` nada a conferir.
# Um jq falso no PATH marca se foi aberto (a decisão em si vem das frases acima).
FJ=$(mktemp -d)
printf '#!/bin/sh\n: >"%s/aberto"\nexec "%s" "$@"\n' "$FJ" "$(command -v jq)" >"$FJ/jq" && chmod +x "$FJ/jq"
abre_jq() { rm -f "$FJ/aberto"; printf '%s' "$1" | PATH="$FJ:$PATH" sh "$D/cobrar-pergunta.sh" >/dev/null 2>&1; if [ -e "$FJ/aberto" ]; then echo sim; else echo nao; fi; }
while IFS= read -r m; do
  [ "$(abre_jq "$(para "$m")")" = nao ] || { echo "divergiu: cobrar-pergunta abriu o jq sem frase: $m"; FALHAS=$((FALHAS + 1)); }
done <<'SEM_JQ'
isso depende do passo anterior, que passou
O Android depende da pendura do quadro.
O passo 3 passou e o pendrive saiu.
SEM_JQ
[ "$(abre_jq "$(jq -cn '{session_id: "s", cwd: "C:/pendentes/x", transcript_path: "/t/quer que eu.jsonl", last_assistant_message: "Feito."}')")" = nao ] ||
  { echo "divergiu: cobrar-pergunta abriu o jq por texto fora de last_assistant_message"; FALHAS=$((FALHAS + 1)); }
[ "$(abre_jq '{"session_id":"s","outro":"Quer que eu rode?"}')" = nao ] ||
  { echo "divergiu: cobrar-pergunta abriu o jq sem last_assistant_message"; FALHAS=$((FALHAS + 1)); }
for m in 'Pendências: rodar o lint.' 'Próximos Passos: x' 'I didn’t run it.' 'Ficou pendente o lint.'; do
  [ "$(abre_jq "$(para "$m")")" = sim ] || { echo "divergiu: cobrar-pergunta nao abriu o jq para: $m"; FALHAS=$((FALHAS + 1)); }
done
rm -rf "$FJ"
[ -z "$(perg "$(para 'Não fiz commit.' true)")" ] || { echo "divergiu: cobrar-pergunta recusou a continuacao (stop_hook_active)"; FALHAS=$((FALHAS + 1)); }
[ -z "$(perg 'nao e json: quer que eu rode')" ] || { echo "divergiu: cobrar-pergunta recusou entrada invalida"; FALHAS=$((FALHAS + 1)); }
# PADRAO_DESLIGAR=pendencias: a resposta que seria recusada passa; com outra peca, segue recusada
[ -z "$(PADRAO_DESLIGAR=pendencias perg "$(para 'Não fiz commit.')")" ] || { echo "divergiu: cobrar-pergunta recusou com PADRAO_DESLIGAR=pendencias"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR="docs, pendencias" perg "$(para 'Quer que eu rode?')")" ] || { echo "divergiu: cobrar-pergunta recusou com 'docs, pendencias'"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR=$'docs\tpendencias' perg "$(para 'Não fiz commit.')")" ] || { echo "divergiu: cobrar-pergunta recusou com docs<TAB>pendencias"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR=$'docs\npendencias' perg "$(para 'Quer que eu rode?')")" ] || { echo "divergiu: cobrar-pergunta recusou com docs<NL>pendencias"; FALHAS=$((FALHAS + 1)); }
[ "$(PADRAO_DESLIGAR=docs perg "$(para 'Não fiz commit.')")" = block ] || { echo "divergiu: cobrar-pergunta deixou passar com PADRAO_DESLIGAR=docs"; FALHAS=$((FALHAS + 1)); }
[ -z "$(para 'Não fiz commit.' | PATH="$SEMJQ_PATH" sh "$D/cobrar-pergunta.sh")" ] || { echo "divergiu: cobrar-pergunta recusou sem jq"; FALHAS=$((FALHAS + 1)); }
case "$(para 'Não fiz commit.' | sh "$D/cobrar-pergunta.sh" | jq -r .reason)" in *AskUserQuestion*"nao e erro"* | *"nao e erro"*AskUserQuestion*) ;; *) echo "divergiu: cobrar-pergunta: motivo sem a instrucao"; FALHAS=$((FALHAS + 1)) ;; esac
[ "$(jq -c '[.hooks.Stop[].hooks[] | select(.command | contains("cobrar-pergunta.sh")) | .onFailure]' hooks/hooks.json | tr -d '\r')" = '["continue"]' ] ||
  { echo "divergiu: hooks.json: Stop sem o cobrar-pergunta.sh com onFailure continue"; FALHAS=$((FALHAS + 1)); }

# Instrução da compactação (instruir-compactacao.sh, evento PreCompact): o stdout vira instrução
# do resumo. Sai na automática e no /compact sem foco; cala quando o usuário passou o foco dele;
# entrada vazia não o cala (nunca falha nem bloqueia).
comp() { printf '%s' "$1" | sh "$D/instruir-compactacao.sh"; }
for e in '{"hook_event_name":"PreCompact","trigger":"auto","custom_instructions":null}' '{"trigger": "manual", "custom_instructions": null}' '{"trigger":"manual","custom_instructions":""}' '{"trigger": "manual", "custom_instructions": ""}' ''; do
  case "$(comp "$e")" in *"plano aprovado"*"decisoes tomadas"*"arquivos alterados"*"ultima verificacao"*) ;; *) echo "divergiu: instruir-compactacao calou em: $e"; FALHAS=$((FALHAS + 1)) ;; esac
done
# no subagent (a entrada traz agent_type) a instrução é outra: os fatos já coletados e o que falta
case "$(comp '{"agent_id":"a1","agent_type":"padrao:coletor","hook_event_name":"PreCompact","trigger":"auto","custom_instructions":null}')" in
  *"plano aprovado"*) echo "divergiu: instruir-compactacao deu ao subagent a instrucao da sessao"; FALHAS=$((FALHAS + 1)) ;;
  *"tarefa recebida"*"fato ja coletado"*"arquivo:linha"*"falta ler"*) ;;
  *) echo "divergiu: instruir-compactacao sem a instrucao do subagent"; FALHAS=$((FALHAS + 1)) ;;
esac
# PADRAO_DESLIGAR=compactacao: nada impresso; com outra peca desligada, a lista de sempre
[ -z "$(PADRAO_DESLIGAR=compactacao comp '{"trigger":"auto","custom_instructions":null}')" ] ||
  { echo "divergiu: instruir-compactacao falou com PADRAO_DESLIGAR=compactacao"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR="docs, compactacao" comp '')" ] ||
  { echo "divergiu: instruir-compactacao falou com 'docs, compactacao'"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR=$'docs\tcompactacao' comp '{"trigger":"auto","custom_instructions":null}')" ] ||
  { echo "divergiu: instruir-compactacao falou com docs<TAB>compactacao"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR=$'docs\ncompactacao' comp '{"trigger":"auto","custom_instructions":null}')" ] ||
  { echo "divergiu: instruir-compactacao falou com docs<NL>compactacao"; FALHAS=$((FALHAS + 1)); }
case "$(PADRAO_DESLIGAR=docs comp '{"trigger":"auto","custom_instructions":null}')" in *"plano aprovado"*) ;; *) echo "divergiu: instruir-compactacao calou com PADRAO_DESLIGAR=docs"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(comp '{"trigger":"manual","custom_instructions":"so o plano de migracao"}')" ] ||
  { echo "divergiu: instruir-compactacao falou por cima do foco do usuario"; FALHAS=$((FALHAS + 1)); }
[ "$(jq -c '[.hooks.PreCompact[].hooks[] | select(.command | contains("instruir-compactacao.sh")) | .onFailure]' hooks/hooks.json | tr -d '\r')" = '["continue"]' ] ||
  { echo "divergiu: hooks.json: PreCompact sem o instruir-compactacao.sh com onFailure continue"; FALHAS=$((FALHAS + 1)); }

# Toda skill do menu só roda quando o usuário chama (gravam no global, commitam, movem código);
# a atualizar-docs é a única que o modelo dispara, e fica fora do menu.
for s in skills/*/SKILL.md; do
  case "$s" in
    skills/atualizar-docs/SKILL.md) grep -q '^user-invocable: false$' "$s" || { echo "divergiu: $s sem user-invocable: false"; FALHAS=$((FALHAS + 1)); } ;;
    *) grep -q '^disable-model-invocation: true$' "$s" || { echo "divergiu: $s sem disable-model-invocation: true"; FALHAS=$((FALHAS + 1)); } ;;
  esac
done
# Frontmatter que a política depende: coletor e leitor compactam aos 100K (acima disso o Haiku
# paga a requisição inteira no preço alto), e a atualizar-docs roda num subagent em Sonnet.
for a in coletor leitor; do
  grep -q '^autoCompactWindow: 100000$' "agents/$a.md" || { echo "divergiu: agents/$a.md sem autoCompactWindow: 100000"; FALHAS=$((FALHAS + 1)); }
done
grep -q '^context: fork$' skills/atualizar-docs/SKILL.md && grep -q '^model: sonnet$' skills/atualizar-docs/SKILL.md ||
  { echo "divergiu: skills/atualizar-docs/SKILL.md sem context: fork e model: sonnet"; FALHAS=$((FALHAS + 1)); }
[ -z "$SEMJQ" ] || rm -rf "$SEMJQ"
# onFailure no hooks.json: as travas bloqueiam se o hook falhar; o lembrete da documentação
# deixa seguir, e por extenso — no Code Mode, hook que falha sem a chave recusa a chamada.
falha_de() { jq -c --arg s "$1" '[.hooks.PreToolUse[].hooks[] | select(.command | contains($s)) | .onFailure] | unique' hooks/hooks.json | tr -d '\r'; }
[ "$(falha_de cobrar-docs.sh)" = '["continue"]' ] && [ "$(falha_de trava-leitura.sh)" = '["block"]' ] &&
  [ "$(falha_de travar-modelo-subagent.sh)" = '["block"]' ] ||
  { echo "divergiu: onFailure do hooks.json (travas = block, cobrar-docs = continue)"; FALHAS=$((FALHAS + 1)); }

# Guarda do global: HOME e projeto falsos.
CASA=$(mktemp -d); PROJ=$(mktemp -d)
mkdir -p "$CASA/.claude" "$PROJ/.claude"
cp skills/aplicar/modelos/settings.json "$PROJ/.claude/settings.json"
cp skills/aplicar/modelos/settings.local.json "$PROJ/.claude/settings.local.json"
cp skills/aplicar/modelos/global.json "$CASA/.claude/settings.json"
cp statusline/statusline.py "$CASA/.claude/"
# o bloco e os docs gerados, com o carimbo do modelo; o CLAUDE.md em CRLF (checkout
# do Windows), com texto do projeto em volta e com prosa que cita o marcador antes
# do bloco não pode dar aviso falso
mkdir -p "$PROJ/docs/agente"
cp skills/aplicar/modelos/agente/padrao-*.md "$PROJ/docs/agente/"
{ printf '# Projeto\n\nO bloco do plugin fica entre `<!-- padrao:inicio` e `<!-- padrao:fim -->`.\n\n'
  cat skills/aplicar/modelos/claude-md.md; } | sed 's/$/\r/' >"$PROJ/CLAUDE.md"
mkdir -p "$CASA/.claude/skills/synced/x" "$CASA/.claude/skills/.trash/1-x/morning"
# o effort que o /effort salva no global não conta: o projeto vence ao abrir; a variável do
# Code Mode também não (o Claude Code a descarta dos settings de projeto: só liga do global)
jq '. + {effortLevel: "high", modelSettings: {"claude-opus-5-5": {effortLevel: "xhigh"}}, env: {CLAUDE_CODE_EXPERIMENTAL_CODE_MODE: "1"}}' "$CASA/.claude/settings.json" >"$CASA/s" && mv "$CASA/s" "$CASA/.claude/settings.json"
# o hook acusa estas três no ambiente do processo: quem as tem exportadas no shell veria
# "acusou um ambiente limpo" em todo teste daqui para baixo (os casos que as querem passam inline)
unset CLAUDE_CODE_EFFORT_LEVEL CLAUDE_CODE_SUBAGENT_MODEL_FORCE CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS
conferir() { printf '{}' | HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh"; }
# modelo ou campo de modelSettings que só o projeto tem não conta
jq '.modelSettings["claude-opus-5-5"].extra = 1 | .modelSettings["outro-modelo"] = {effortLevel: "high"}' "$PROJ/.claude/settings.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.json"
# chave do padrão repetida no settings.local.json com o MESMO valor não conta
jq '.model = "claude-opus-5-5[1m]" | .env.CLAUDE_CODE_SUBAGENT_MODEL = "sonnet"' "$PROJ/.claude/settings.local.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou um ambiente limpo: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# PADRAO_DESLIGAR: `abertura` cala tudo; `global` pula so o que mora no ~/.claude e deixa o
# projeto; peca desligada vira uma linha de aviso; valor que nao e peca vira outra (a trava de
# leitura nao se desliga); sem a variavel nenhuma das duas linhas. Global sujo e projeto
# com a regra de deny ausente, os dois voltam ao estado anterior no fim.
cp "$CASA/.claude/settings.json" "$CASA/g.bak"; cp "$PROJ/.claude/settings.json" "$PROJ/p.bak"
jq '. + {foo: 1}' "$CASA/g.bak" >"$CASA/.claude/settings.json"
desl() { printf '{}' | PADRAO_DESLIGAR="$1" HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty'; }
case "$(conferir | jq -r .systemMessage)" in *"chaves fora do padrao: foo"*) ;; *) echo "divergiu: conferir-padrao nao acusou o global sujo"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(conferir | jq -r .systemMessage)" in *"PADRAO_DESLIGAR"*) echo "divergiu: conferir-padrao falou de PADRAO_DESLIGAR sem a variavel"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(desl abertura)" ] || { echo "divergiu: conferir-padrao falou com PADRAO_DESLIGAR=abertura: $(desl abertura)"; FALHAS=$((FALHAS + 1)); }
[ -z "$(desl $'docs\tabertura')" ] || { echo "divergiu: conferir-padrao falou com docs<TAB>abertura"; FALHAS=$((FALHAS + 1)); }
[ -z "$(desl $'docs\nabertura')" ] || { echo "divergiu: conferir-padrao falou com docs<NL>abertura"; FALHAS=$((FALHAS + 1)); }
case "$(desl $'compactacao\tlinha\nmodelo')" in *"desligado neste projeto (PADRAO_DESLIGAR): modelo, compactacao, linha"*) ;; *) echo "divergiu: conferir-padrao nao listou as pecas separadas por tab e quebra de linha: $(desl $'compactacao\tlinha\nmodelo')"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(desl 'docs, abertura')" ] || { echo "divergiu: conferir-padrao falou com 'docs, abertura'"; FALHAS=$((FALHAS + 1)); }
case "$(desl docs)" in *"chaves fora do padrao: foo"*"desligado neste projeto (PADRAO_DESLIGAR): docs"*) ;; *) echo "divergiu: conferir-padrao com PADRAO_DESLIGAR=docs: $(desl docs)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl revisao)" in *"desligado neste projeto (PADRAO_DESLIGAR): revisao"*) ;; *) echo "divergiu: conferir-padrao com PADRAO_DESLIGAR=revisao: $(desl revisao)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl revisao)" in *"valor sem efeito"*) echo "divergiu: conferir-padrao tratou revisao como valor sem efeito"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl 'revisao, docs')" in *"desligado neste projeto (PADRAO_DESLIGAR): docs, revisao"*) ;; *) echo "divergiu: conferir-padrao com 'revisao, docs': $(desl 'revisao, docs')"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl 'compactacao, linha  modelo')" in *"desligado neste projeto (PADRAO_DESLIGAR): modelo, compactacao, linha"*) ;; *) echo "divergiu: conferir-padrao nao listou as pecas na ordem da tabela"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl global)" in *"chaves fora do padrao"*) echo "divergiu: conferir-padrao acusou o global com PADRAO_DESLIGAR=global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl global)" in *"desligado neste projeto (PADRAO_DESLIGAR): global"*) ;; *) echo "divergiu: conferir-padrao sem a linha de desligado com global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl xyz,leitura)" in *"PADRAO_DESLIGAR tem valor sem efeito: xyz, leitura (a trava de leitura nao se desliga)"*) ;; *) echo "divergiu: conferir-padrao com xyz,leitura: $(desl xyz,leitura)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl xyz,leitura)" in *"desligado neste projeto"*) echo "divergiu: conferir-padrao disse desligado sem peca valida"; FALHAS=$((FALHAS + 1)) ;; esac
# o valor sem efeito vem de fora e vai para o modelo: so a 1a linha, 20 caracteres por valor, 6 valores
case "$(desl "xyz
- falso achado")" in *"falso achado"*) echo "divergiu: conferir-padrao deixou passar a 2a linha do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl "xyz
- falso achado")" in *"valor sem efeito: xyz"*) ;; *) echo "divergiu: conferir-padrao perdeu a 1a linha do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl aaaaaaaaaaaaaaaaaaaaZZZ)" in *"sem efeito: aaaaaaaaaaaaaaaaaaaa"*) ;; *) echo "divergiu: conferir-padrao perdeu o valor longo do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl aaaaaaaaaaaaaaaaaaaaZZZ)" in *ZZZ*) echo "divergiu: conferir-padrao deixou passar mais de 20 caracteres num valor do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl a1,a2,a3,a4,a5,a6,a7,a8)" in *"sem efeito: a1, a2, a3, a4, a5, a6, ..."*) ;; *) echo "divergiu: conferir-padrao nao limitou os valores sem efeito: $(desl a1,a2,a3,a4,a5,a6,a7,a8)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl a1,a2,a3,a4,a5,a6,a7,a8)" in *a7*) echo "divergiu: conferir-padrao listou mais de 6 valores sem efeito"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl xyz)" in *"valor sem efeito: xyz"*"nao se desliga"*) echo "divergiu: conferir-padrao falou da trava sem leitura na lista"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$CASA/g.bak" "$CASA/.claude/settings.json"
jq 'del(.permissions)' "$PROJ/p.bak" >"$PROJ/.claude/settings.json"
case "$(desl global)" in *"permissions.deny do projeto sem Read(**/.env)"*"desligado neste projeto (PADRAO_DESLIGAR): global"*) ;; *) echo "divergiu: conferir-padrao com global desligado nao acusou o defeito do projeto"; FALHAS=$((FALHAS + 1)) ;; esac
# so as linhas novas, sem mais nada a avisar: a saida existe mesmo assim
cp "$PROJ/p.bak" "$PROJ/.claude/settings.json"
case "$(desl pendencias)" in "Configuracao do padrao neste projeto (informativo"*"- desligado neste projeto (PADRAO_DESLIGAR): pendencias"*) ;; *) echo "divergiu: conferir-padrao calou com so a peca desligada: $(desl pendencias)"; FALHAS=$((FALHAS + 1)) ;; esac
# só a nota: não é "fora do lugar" nem pede o aplicar (o Claude pediria o comando em toda sessão)
case "$(desl pendencias)" in *"fora do lugar"*) echo "divergiu: conferir-padrao tratou peca desligada como fora do lugar"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl pendencias)" in *"Rode /padrao:aplicar"*) echo "divergiu: conferir-padrao pediu o aplicar por peca desligada"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ambiente depois dos casos de PADRAO_DESLIGAR: $(conferir)"; FALHAS=$((FALHAS + 1)); }
rm -f "$CASA/g.bak" "$PROJ/p.bak"
# PADRAO_MODELO_*: nota (nao achado) com os papeis que trocam o padrao, na ordem plano, execucao,
# revisao, coleta; valor igual ao padrao nao gera linha; valor invalido gera a linha "sem efeito";
# `abertura` cala; sem as variaveis, nenhuma linha.
papeis_c() { printf '{}' | env "$@" HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty' | tr -d '\r'; }
case "$(papeis_c PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_EXECUCAO=opus)" in
  "Configuracao do padrao neste projeto (informativo"*"- modelo por papel neste projeto (PADRAO_MODELO_*): execucao=opus, coleta=sonnet") ;;
  *) echo "divergiu: conferir-padrao com dois papeis fora do padrao: $(papeis_c PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_EXECUCAO=opus)"; FALHAS=$((FALHAS + 1)) ;;
esac
case "$(papeis_c PADRAO_MODELO_PLANO=haiku PADRAO_MODELO_REVISAO=opus PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_EXECUCAO=opus)" in
  *"(PADRAO_MODELO_*): plano=haiku, execucao=opus, revisao=opus, coleta=sonnet") ;;
  *) echo "divergiu: conferir-padrao nao pos os quatro papeis na ordem"; FALHAS=$((FALHAS + 1)) ;;
esac
[ -z "$(papeis_c PADRAO_MODELO_PLANO=opus PADRAO_MODELO_EXECUCAO=sonnet PADRAO_MODELO_REVISAO=sonnet PADRAO_MODELO_COLETA=haiku)" ] ||
  { echo "divergiu: conferir-padrao falou de papel igual ao padrao: $(papeis_c PADRAO_MODELO_COLETA=haiku)"; FALHAS=$((FALHAS + 1)); }
[ -z "$(papeis_c PADRAO_MODELO_COLETA= PADRAO_MODELO_PLANO=)" ] || { echo "divergiu: conferir-padrao falou de variavel vazia"; FALHAS=$((FALHAS + 1)); }
case "$(papeis_c PADRAO_MODELO_COLETA=fable)" in
  *"- PADRAO_MODELO_COLETA=fable sem efeito (vale haiku, sonnet ou opus): fica haiku") ;;
  *) echo "divergiu: conferir-padrao sem a linha de valor invalido: $(papeis_c PADRAO_MODELO_COLETA=fable)"; FALHAS=$((FALHAS + 1)) ;;
esac
case "$(papeis_c PADRAO_MODELO_COLETA=fable PADRAO_MODELO_PLANO=Opus PADRAO_MODELO_REVISAO=opus)" in
  *"modelo por papel neste projeto (PADRAO_MODELO_*): revisao=opus"*"- PADRAO_MODELO_PLANO=Opus sem efeito (vale haiku, sonnet ou opus): fica opus"*"- PADRAO_MODELO_COLETA=fable sem efeito"*) ;;
  *) echo "divergiu: conferir-padrao com validos e invalidos juntos"; FALHAS=$((FALHAS + 1)) ;;
esac
# valor de fora: so a 1a linha e no maximo 40 caracteres
longo=$(printf 'x%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50)
case "$(papeis_c "PADRAO_MODELO_COLETA=${longo}ZZZ")" in
  *"PADRAO_MODELO_COLETA=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx sem efeito"*) ;;
  *) echo "divergiu: conferir-padrao nao cortou o valor em 40 caracteres: $(papeis_c "PADRAO_MODELO_COLETA=${longo}ZZZ")"; FALHAS=$((FALHAS + 1)) ;;
esac
case "$(papeis_c "PADRAO_MODELO_COLETA=${longo}ZZZ")" in *ZZZ*) echo "divergiu: conferir-padrao deixou passar mais de 40 caracteres"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(papeis_c "PADRAO_MODELO_COLETA=ruim
- falso achado")" in *"falso achado"*) echo "divergiu: conferir-padrao deixou passar a 2a linha do valor"; FALHAS=$((FALHAS + 1)) ;; esac
# so nota: nao e "fora do lugar" e nao pede o aplicar
for v in PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_COLETA=fable; do
  case "$(papeis_c "$v")" in *"fora do lugar"* | *"Rode /padrao:aplicar"*) echo "divergiu: conferir-padrao tratou $v como fora do lugar"; FALHAS=$((FALHAS + 1)) ;; esac
done
# `abertura` cala as notas; outra peca desligada nao
[ -z "$(papeis_c PADRAO_DESLIGAR=abertura PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_PLANO=fable)" ] ||
  { echo "divergiu: conferir-padrao falou de PADRAO_MODELO_* com abertura desligada"; FALHAS=$((FALHAS + 1)); }
case "$(papeis_c PADRAO_DESLIGAR=docs PADRAO_MODELO_COLETA=sonnet)" in
  *"desligado neste projeto (PADRAO_DESLIGAR): docs"*"modelo por papel neste projeto (PADRAO_MODELO_*): coleta=sonnet") ;;
  *) echo "divergiu: conferir-padrao com docs desligado e papel trocado: $(papeis_c PADRAO_DESLIGAR=docs PADRAO_MODELO_COLETA=sonnet)"; FALHAS=$((FALHAS + 1)) ;;
esac
# sem jq o script segue calado
[ -z "$(printf '{}' | PADRAO_MODELO_COLETA=sonnet HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" PATH="$SEMJQ_PATH" sh "$D/conferir-padrao.sh")" ] ||
  { echo "divergiu: conferir-padrao falou sem jq com PADRAO_MODELO_COLETA"; FALHAS=$((FALHAS + 1)); }
# variaveis de env que furam a politica: nos settings (arquivo nomeado), no ambiente do
# processo, nos dois (uma linha so) e com `env` que nao e objeto; o projeto volta ao estado anterior
cp "$PROJ/.claude/settings.json" "$PROJ/bak.json"; cp "$PROJ/.claude/settings.local.json" "$PROJ/bak-local.json"
jq '.env.CLAUDE_CODE_EFFORT_LEVEL = "high" | .env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE = "1"' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"env.CLAUDE_CODE_EFFORT_LEVEL em .claude/settings.json vence o effort"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_EFFORT_LEVEL no settings do projeto"; FALHAS=$((FALHAS + 1)) ;; esac
case "$saida" in *"env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE em .claude/settings.json poe todo subagent"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_SUBAGENT_MODEL_FORCE no settings do projeto"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE = "0"' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou CLAUDE_CODE_SUBAGENT_MODEL_FORCE=0"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/bak.json" "$PROJ/.claude/settings.json"
jq '.env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1"' "$PROJ/bak-local.json" >"$PROJ/.claude/settings.local.json"
case "$(conferir | jq -r .systemMessage)" in *"agent teams ligado (env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS em .claude/settings.local.json)"*) ;; *) echo "divergiu: conferir-padrao nao acusou os agent teams no settings.local.json"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "0"' "$PROJ/bak-local.json" >"$PROJ/.claude/settings.local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou agent teams com valor 0"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/bak-local.json" "$PROJ/.claude/settings.local.json"
saida=$(printf '{}' | CLAUDE_CODE_EFFORT_LEVEL=high HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r .systemMessage)
case "$saida" in *"CLAUDE_CODE_EFFORT_LEVEL no ambiente da sessao"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_EFFORT_LEVEL no ambiente"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.env.CLAUDE_CODE_EFFORT_LEVEL = "high"' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
saida=$(printf '{}' | CLAUDE_CODE_EFFORT_LEVEL=high HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r .systemMessage)
case "$saida" in *"env.CLAUDE_CODE_EFFORT_LEVEL em .claude/settings.json"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_EFFORT_LEVEL no settings com a variavel no ambiente"; FALHAS=$((FALHAS + 1)) ;; esac
case "$saida" in *"no ambiente da sessao"*) echo "divergiu: conferir-padrao repetiu CLAUDE_CODE_EFFORT_LEVEL que o settings ja acusou"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.env = "x" | .extraKnownMarketplaces = "x" | .fallbackModel = []' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"fallbackModel em .claude/settings.json"*) ;; *) echo "divergiu: env que nao e objeto calou o hook"; FALHAS=$((FALHAS + 1)) ;; esac
# o jq nao pode morrer no meio: o que vem depois do env e do marketplace tem de sair
case "$saida" in *"atualizacao automatica do padrao desligada"*) ;; *) echo "divergiu: env ou extraKnownMarketplaces que nao e objeto cortou o relato"; FALHAS=$((FALHAS + 1)) ;; esac
# settings do projeto acima de 40 KB: o conteudo vai pela entrada padrao do jq, nao por --arg (no
# Windows a linha de comando passa de ~32 KB e o jq nem abria: a conferencia se calava). A regra
# com barra invertida, aspas, crase e `$` prova que o heredoc entrega o texto como esta.
jq --arg r 'Bash(echo $HOME \n \\ "q"`x` $(y) \u00e9)' '.fallbackModel = "x" | .permissions.allow = ([range(2000) | "Bash(comando-longo-numero-\(.):*)"] + [$r])' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
[ "$(wc -c <"$PROJ/.claude/settings.json")" -gt 40000 ] || { echo "divergiu: o settings grande do teste ficou abaixo de 40 KB"; FALHAS=$((FALHAS + 1)); }
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"fallbackModel em .claude/settings.json"*) ;; *) echo "divergiu: conferir-padrao calou com o settings do projeto acima de 40 KB: $saida"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$PROJ/bak.json" "$PROJ/.claude/settings.json"; rm "$PROJ/bak.json" "$PROJ/bak-local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ambiente limpo depois dos casos de env: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# permissions.ask e outputStyle do modelo no settings.json do projeto: regra de ask que falta
# acusa (a que o projeto tem a mais, não); tudo presente cala; outputStyle ausente ou diferente
# acusa; o do settings.local.json é preferência pessoal e não acusa.
cp "$PROJ/.claude/settings.json" "$PROJ/ask.bak"; cp "$PROJ/.claude/settings.local.json" "$PROJ/ask-local.bak"
jq '.permissions.ask |= map(select(. != "Bash(git push *)" and . != "Edit(~/.claude.json)"))' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do projeto sem Bash(git push *), Edit(~/.claude.json) (o padrao pergunta"*) ;; *) echo "divergiu: conferir-padrao nao acusou o ask ausente: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq 'del(.permissions.ask)' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do projeto sem Bash(git push *), "*) ;; *) echo "divergiu: conferir-padrao nao acusou o projeto sem ask"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.ask += ["Bash(rm *)"]' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou ask a mais no projeto: $(conferir)"; FALHAS=$((FALHAS + 1)); }
jq 'del(.outputStyle)' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"outputStyle do projeto e '', o padrao e 'Concise'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o outputStyle ausente"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.outputStyle = "Explanatory"' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"outputStyle do projeto e 'Explanatory', o padrao e 'Concise'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o outputStyle diferente"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$PROJ/ask.bak" "$PROJ/.claude/settings.json"
jq '.outputStyle = "Explanatory"' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou outputStyle so no settings.local.json: $(conferir)"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/ask-local.bak" "$PROJ/.claude/settings.local.json"; rm "$PROJ/ask.bak" "$PROJ/ask-local.bak"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ambiente limpo depois dos casos de ask: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# autoMode que o usuário decidiu manter fica no global (só vale lá): não é chave fora do padrão
cp "$CASA/.claude/settings.json" "$CASA/bak-global.json"
jq '. + {autoMode: {x: 1}}' "$CASA/bak-global.json" >"$CASA/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou autoMode no global: $(conferir)"; FALHAS=$((FALHAS + 1)); }
jq '. + {model: "x", autoMode: {}}' "$CASA/bak-global.json" >"$CASA/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"chaves fora do padrao: model"*) ;; *) echo "divergiu: conferir-padrao nao listou so o model com autoMode no global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(conferir | jq -r .systemMessage)" in *"fora do padrao: "*autoMode*) echo "divergiu: conferir-padrao listou autoMode como fora do padrao"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$CASA/bak-global.json" "$CASA/.claude/settings.json"; rm "$CASA/bak-global.json"
jq '.fallbackModel = [] | .modelSettings["claude-sonnet-5-5"].effortLevel = "high" | .modelSettings["claude-opus-5-5"].autoCompactWindow = 200000 | del(.env.ANTHROPIC_DEFAULT_HAIKU_MODEL) | del(.extraKnownMarketplaces["claude-padrao"].autoUpdate) | del(.disableClaudeAiConnectors) | del(.env.CLAUDE_CODE_SUBAGENT_MODEL) | .env.CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING = "1"' "$PROJ/.claude/settings.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.json"
# modelSettings com mais que effort já é configuração no global; outra variável de env e o
# advisorModel (o /advisor grava lá) também
jq '. + {model: "opus", fallbackModel: [], subagentStatusLine: {type: "command", command: "x"}, advisorModel: "fable"} | .modelSettings["claude-opus-5-5"].autoCompactWindow = 100000 | .env.OUTRA = "x"' "$CASA/.claude/settings.json" >"$CASA/s" && mv "$CASA/s" "$CASA/.claude/settings.json"
mkdir -p "$CASA/.claude/projects/$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')/memory" && touch "$CASA/.claude/projects/$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')/memory/MEMORY.md"
printf '# velha\n' >"$CASA/.claude/statusline.py"
# a linha dos subagents vem do mod do plugin: a chave no global (obsoleta) e a cópia antiga do script são sobra
: >"$CASA/.claude/subagent-statusline.py"
mkdir -p "$CASA/.claude/skills/minha"
# marketplace com versão mais nova que a instalada
mkdir -p "$CASA/.claude/plugins/marketplaces/claude-padrao/.claude-plugin"
printf '{"version":"0.9.0"}' >"$CASA/.claude/plugins/marketplaces/claude-padrao/.claude-plugin/plugin.json"
# o settings.local.json vence o do projeto: modelo, effort e env do padrão com outro valor lá
jq '.fallbackModel = "x" | del(.syncClaudeAiPlugins) | .model = "sonnet" | .env.CLAUDE_CODE_SUBAGENT_MODEL = "opus" | .modelSettings = {"claude-opus-5-5": {effortLevel: "max"}}' "$PROJ/.claude/settings.local.json" >"$PROJ/s" &&
  mv "$PROJ/s" "$PROJ/.claude/settings.local.json"
# modelos antigos: bloco de outro carimbo, doc gerado antes do carimbo, doc ausente
sed 's/modelo [0-9][0-9.]*/modelo 0.9.0/' skills/aplicar/modelos/claude-md.md >"$PROJ/CLAUDE.md"
printf '<!-- gerado pelo plugin padrao (/padrao:aplicar); edite no plugin, não aqui -->\n' >"$PROJ/docs/agente/padrao-modelos.md"
rm "$PROJ/docs/agente/padrao-configuracao.md"
saida=$(conferir | jq -r .systemMessage)
for esperado in "bloco do padrao no CLAUDE.md ausente ou de outro modelo do padrao (tem '0.9.0'" "docs/agente/padrao-modelos.md ausente ou de outro modelo do padrao (tem 'nenhum'" "docs/agente/padrao-configuracao.md ausente ou de outro modelo" "chaves fora do padrao: advisorModel, fallbackModel, model, modelSettings, subagentStatusLine, env.OUTRA" "subagent-statusline.py sobrou" "checkpoints (/rewind) desligados" "statusline.py ausente ou diferente" "fallbackModel em .claude/settings.local.json" "model em .claude/settings.local.json e 'sonnet' e vence o do projeto (o padrao e 'claude-opus-5-5[1m]')" "env.CLAUDE_CODE_SUBAGENT_MODEL em .claude/settings.local.json e 'opus'" "modelSettings[\"claude-opus-5-5\"].effortLevel em .claude/settings.local.json e 'max'" "fallbackModel em .claude/settings.json" "modelSettings[\"claude-sonnet-5-5\"].effortLevel do projeto e 'high', o padrao e 'medium'" "modelSettings[\"claude-opus-5-5\"].autoCompactWindow do projeto e '200000', o padrao e '400000'" "memoria deste projeto" "env.ANTHROPIC_DEFAULT_HAIKU_MODEL do projeto e ''" "env.CLAUDE_CODE_SUBAGENT_MODEL do projeto e ''" "atualizacao automatica do padrao desligada" "0.9.0 disponivel" "conectores MCP do claude.ai ligados" "plugins do app (claude.ai) sincronizados" "skills tem skills pessoais"; do
  case "$saida" in *"$esperado"*) ;; *) echo "divergiu: conferir-padrao nao acusou '$esperado'"; FALHAS=$((FALHAS + 1)) ;; esac
done
case "$saida" in *CLAUDE_CODE_EXPERIMENTAL_CODE_MODE*) echo "divergiu: conferir-padrao acusou a variavel do Code Mode no global"; FALHAS=$((FALHAS + 1)) ;; esac
# bloco de modelo MAIS NOVO que o do plugin da sessão: manda atualizar o plugin, não o aplicar
sed 's/modelo [0-9][0-9.]*/modelo 99.0.0/' skills/aplicar/modelos/claude-md.md >"$PROJ/CLAUDE.md"
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"CLAUDE.md e de um modelo mais novo ('99.0.0')"*) ;; *) echo "divergiu: conferir-padrao nao tratou o carimbo mais novo"; FALHAS=$((FALHAS + 1)) ;; esac
case "$saida" in *"CLAUDE.md ausente ou de outro modelo"*) echo "divergiu: carimbo mais novo tratado como antigo"; FALHAS=$((FALHAS + 1)) ;; esac
# projeto sem CLAUDE.md
rm "$PROJ/CLAUDE.md"
case "$(conferir | jq -r .systemMessage)" in *"bloco do padrao no CLAUDE.md ausente ou de outro modelo do padrao (tem 'nenhum'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o CLAUDE.md ausente"; FALHAS=$((FALHAS + 1)) ;; esac
# teto ausente no projeto: acusado com o valor vazio
jq 'del(.modelSettings["claude-opus-5-5"].autoCompactWindow)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"modelSettings[\"claude-opus-5-5\"].autoCompactWindow do projeto e '', o padrao e '400000'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto ausente"; FALHAS=$((FALHAS + 1)) ;; esac
# o teto vale também nos modelos fora do padrão que a sessão pode escolher (Fable, Mythos):
# projeto de antes dele, sem as duas chaves, é acusado
jq 'del(.modelSettings["claude-fable-5-2"]) | del(.modelSettings["claude-mythos-5-2"])' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
for m in claude-fable-5-2 claude-mythos-5-2; do
  case "$saida" in *"modelSettings[\"$m\"].autoCompactWindow do projeto e '', o padrao e '400000'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto ausente em $m"; FALHAS=$((FALHAS + 1)) ;; esac
done
# modelSettings do projeto que não é objeto: acusa campo a campo e NÃO cala os avisos seguintes
jq '.modelSettings = "x"' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"modelSettings[\"claude-sonnet-5-5\"].effortLevel do projeto e ''"*"chaves fora do padrao"*) ;; *) echo "divergiu: modelSettings que nao e objeto calou o hook"; FALHAS=$((FALHAS + 1)) ;; esac
# teto de effort: projeto de antes dele é acusado, modelo a modelo
jq 'del(.modelSettings[].maxEffortLevel)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
for m in claude-opus-5-5 claude-sonnet-5-5 claude-haiku-5-5; do
  case "$saida" in *"modelSettings[\"$m\"].maxEffortLevel do projeto e '', o padrao e 'high'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto de effort ausente em $m"; FALHAS=$((FALHAS + 1)) ;; esac
done
# permissions.deny: as regras do modelo têm de estar no projeto; as que ele tem a mais (e o
# allow dele) não contam; faltando uma, ou a chave inteira, o aviso diz quais
jq '.permissions.deny += ["Read(./segredos/**)"] | .permissions.allow = ["WebSearch"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto"*) echo "divergiu: conferir-padrao acusou o deny completo"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.deny -= ["Read(**/.env)"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou a regra de deny ausente"; FALHAS=$((FALHAS + 1)) ;; esac
jq 'del(.permissions)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env), Read(**/.env.local), Read(**/.env.*.local), Read(**/.env.production) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou o deny ausente"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions = "x"' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env), "*"chaves fora do padrao"*) ;; *) echo "divergiu: permissions que nao e objeto calou o hook"; FALHAS=$((FALHAS + 1)) ;; esac
rm -rf "$CASA" "$PROJ"

# Carimbo dos modelos: o hook de abertura compara só o `modelo X` da 1ª linha.
# Mudou o texto de um modelo: suba o carimbo dele para a versão do plugin e
# registre a soma aqui — sem isso, o projeto com o texto velho não é avisado.
while read -r arq carimbo soma; do
  tem_c=$(sed -n '1s/.*modelo \([0-9][0-9.]*\).*/\1/p' "skills/aplicar/modelos/$arq")
  tem_s=$(tail -n +2 "skills/aplicar/modelos/$arq" | cksum | cut -d' ' -f1)
  [ "$tem_c $tem_s" = "$carimbo $soma" ] ||
    { echo "divergiu: modelo $arq mudou (carimbo '$tem_c', soma $tem_s): suba o 'modelo X' da 1a linha e registre os dois em testar.sh"; FALHAS=$((FALHAS + 1)); }
done <<'CARIMBOS'
claude-md.md 2.20.0 4124397940
agente/padrao-modelos.md 2.18.0 485076645
agente/padrao-configuracao.md 2.20.0 713354004
CARIMBOS

# Este repositório usa o próprio padrão: as cópias seguem iguais aos modelos, e o hook de
# abertura, com um global limpo, fica calado nele (o settings.local.json é pessoal e fica fora do
# git: sem ele só pode sair o aviso do syncClaudeAiPlugins). O bloco mora em .claude/CLAUDE.md,
# porque a raiz do plugin não pode ter CLAUDE.md.
for doc in padrao-modelos.md padrao-configuracao.md; do
  cmp -s "skills/aplicar/modelos/agente/$doc" "docs/agente/$doc" ||
    { echo "divergiu: docs/agente/$doc difere do modelo: copie de skills/aplicar/modelos/agente/"; FALHAS=$((FALHAS + 1)); }
done
cmp -s skills/aplicar/modelos/settings.json .claude/settings.json ||
  { echo "divergiu: .claude/settings.json difere do modelo: copie de skills/aplicar/modelos/"; FALHAS=$((FALHAS + 1)); }
bloco=$(awk '/^<!-- padrao:inicio/ { d = 1 } d { print } /^<!-- padrao:fim -->/ { d = 0 }' .claude/CLAUDE.md)
[ "$bloco" = "$(cat skills/aplicar/modelos/claude-md.md)" ] ||
  { echo "divergiu: o bloco do padrao em .claude/CLAUDE.md difere de skills/aplicar/modelos/claude-md.md"; FALHAS=$((FALHAS + 1)); }
CASA=$(mktemp -d); mkdir -p "$CASA/.claude"
cp skills/aplicar/modelos/global.json "$CASA/.claude/settings.json"; cp statusline/statusline.py "$CASA/.claude/"
saida=$(printf '{}' | HOME="$CASA" CLAUDE_PROJECT_DIR="$PWD" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty' | tr -d '\r' |
  grep '^- ' | grep -v 'syncClaudeAiPlugins')
[ -z "$saida" ] || { echo "divergiu: o hook de abertura acusa este repositorio: $saida"; FALHAS=$((FALHAS + 1)); }
# projeto sem CLAUDE.md na raiz e sem o bloco no .claude/CLAUDE.md: acusado; com CLAUDE.md na
# raiz, é ele que vale
PROJ=$(mktemp -d); mkdir -p "$PROJ/.claude" "$PROJ/docs/agente"
cp skills/aplicar/modelos/settings.json skills/aplicar/modelos/settings.local.json "$PROJ/.claude/"
cp skills/aplicar/modelos/agente/padrao-*.md "$PROJ/docs/agente/"
printf '# Projeto\n' >"$PROJ/.claude/CLAUDE.md"
conf_proj() { printf '{}' | HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty'; }
case "$(conf_proj)" in *"bloco do padrao no CLAUDE.md ausente"*) ;; *) echo "divergiu: conferir-padrao nao acusou o .claude/CLAUDE.md sem o bloco"; FALHAS=$((FALHAS + 1)) ;; esac
cat skills/aplicar/modelos/claude-md.md >>"$PROJ/.claude/CLAUDE.md"
[ -z "$(conf_proj)" ] || { echo "divergiu: conferir-padrao acusou o bloco em .claude/CLAUDE.md: $(conf_proj)"; FALHAS=$((FALHAS + 1)); }
printf '# Raiz sem bloco\n' >"$PROJ/CLAUDE.md"
case "$(conf_proj)" in *"bloco do padrao no CLAUDE.md ausente"*) ;; *) echo "divergiu: conferir-padrao nao deu preferencia ao CLAUDE.md da raiz"; FALHAS=$((FALHAS + 1)) ;; esac
rm -rf "$CASA" "$PROJ"

# Status line principal: o padrão na linha 1 (vermelho = \033[31m).
SL=statusline/statusline.py
# no Git Bash o mktemp devolve /tmp/...; o Claude Code passa caminho do Windows
nativo() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
PADRAO_DIR=$(nativo "$(mktemp -d)"); mkdir -p "$PADRAO_DIR/.claude"
cp skills/aplicar/modelos/settings.json "$PADRAO_DIR/.claude/settings.json"
SOLTA=$(nativo "$(mktemp -d)")
linha1() {  # linha1 ID JANELA EFFORT PASTA
  printf '{"model":{"id":"%s","display_name":"M"},"context_window":{"context_window_size":%s},"effort":{"level":"%s"},"workspace":{"current_dir":"%s","project_dir":"%s"}}' \
    "$1" "$2" "$3" "$4" "$4" | COLUMNS=120 sh "$D/py.sh" "$SL" | head -n 1
}
confere_sl() {  # confere_sl DESCRICAO SAIDA PADRAO_ESPERADO(s/n)
  case "$2" in *"$3"*) [ "$4" = s ] && return ;; *) [ "$4" = n ] && return ;; esac
  echo "divergiu: statusline: $1"; FALHAS=$((FALHAS + 1))
}
VERM=$(printf '\033[31m'); AMAR=$(printf '\033[33m')
confere_sl "no padrao, nada vermelho" "$(linha1 claude-opus-5-5 1000000 medium "$PADRAO_DIR")" "$VERM" n
confere_sl "no padrao, sem marca" "$(linha1 claude-opus-5-5 1000000 medium "$PADRAO_DIR")" "sem padrão" n
confere_sl "sonnet na principal = vermelho" "$(linha1 claude-sonnet-5-5 1000000 medium "$PADRAO_DIR")" "${VERM}M" s
confere_sl "janela 200k = vermelho" "$(linha1 claude-opus-5-5 200000 medium "$PADRAO_DIR")" "${VERM}M" s
# o Fable 5.2 é degrau de escalada da sessão: amarelo, como o effort fora de medium
confere_sl "fable na principal = amarelo" "$(linha1 claude-fable-5-2 1000000 medium "$PADRAO_DIR")" "${AMAR}M" s
confere_sl "fable 5.1 = vermelho" "$(linha1 claude-fable-5-1 1000000 medium "$PADRAO_DIR")" "${VERM}M" s
# o Mythos 5.2 é o mesmo degrau (organização verificada): amarelo; outra versão, vermelho
confere_sl "mythos na principal = amarelo" "$(linha1 claude-mythos-5-2 1000000 medium "$PADRAO_DIR")" "${AMAR}M" s
confere_sl "mythos 5.1 = vermelho" "$(linha1 claude-mythos-5-1 1000000 medium "$PADRAO_DIR")" "${VERM}M" s
# effort fora de medium é ajuste da sessão (a próxima abre em medium): amarelo
confere_sl "effort high = amarelo" "$(linha1 claude-opus-5-5 1000000 high "$PADRAO_DIR")" "${AMAR}high" s
confere_sl "effort high nao e vermelho" "$(linha1 claude-opus-5-5 1000000 high "$PADRAO_DIR")" "$VERM" n
confere_sl "pasta solta = sem padrao" "$(linha1 claude-opus-5-5 1000000 medium "$SOLTA")" "sem padrão" s
rm -rf "$PADRAO_DIR" "$SOLTA"
jq -e '.statusLine.refreshInterval >= 1' skills/aplicar/modelos/global.json >/dev/null ||
  { echo "divergiu: global.json sem statusLine.refreshInterval"; FALHAS=$((FALHAS + 1)); }

# A linha dos subagents é o mod (hooks/register.ts; testes em hooks/register.test.tsx). A
# reserva `subagentStatusLine` saiu do plugin na 2.13.0 e o global não traz a chave.
jq -e 'has("subagentStatusLine") | not' skills/aplicar/modelos/global.json >/dev/null ||
  { echo "divergiu: global.json ainda traz subagentStatusLine"; FALHAS=$((FALHAS + 1)); }

# Inventário: do env global saem só os nomes (o JSON vai para o transcript); nome
# de segredo vai para o local, o que o modelo define é descartado, allow pergunta.
# Os opcionais: a variável do Code Mode fica no global (só vale lá) e o advisorModel
# vai para o settings.local.json do projeto.
# Path.home() lê HOME no Linux e USERPROFILE no Windows.
CASA=$(mktemp -d); mkdir -p "$CASA/.claude"
printf '%s' '{"env":{"GITHUB_TOKEN":"ghp_SEGREDO_DE_TESTE","MEU_MODO":"x9z_VALOR","ANTHROPIC_DEFAULT_HAIKU_MODEL":"claude-haiku-4-5","CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"1"},"advisorModel":"fable","permissions":{"allow":["Bash(rm:*)"],"defaultMode":"default"}}' >"$CASA/.claude/settings.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SEGREDO_DE_TESTE* | *x9z_VALOR*) echo "divergiu: inventariar imprimiu valor do env"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[.settings_global[] | {(.chave): .destino}] | add
  | [."env.GITHUB_TOKEN" == "local", ."env.MEU_MODO" == "time", ."env.ANTHROPIC_DEFAULT_HAIKU_MODEL" == "padrao",
     ."permissions.allow" == "avaliar", ."permissions.defaultMode" == "global",
     ."env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE" == "global", .advisorModel == "local"] | all')
[ "$ok" = true ] || { echo "divergiu: inventariar: $(printf '%s' "$inv" | jq -c .settings_global)"; FALHAS=$((FALHAS + 1)); }
# settings.json com BOM (editor do Windows) não pode contar como global vazio; a URL de MCP sai
# sem usuário, senha nem query
printf '\357\273\277{"model":"x"}' >"$CASA/.claude/settings.json"
printf '%s' '{"mcpServers":{"a":{"type":"http","url":"https://u:SENHA_DE_TESTE@mcp.exemplo.dev/sse?api_key=CHAVE_DE_TESTE"}}}' >"$CASA/.claude.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SENHA_DE_TESTE* | *CHAVE_DE_TESTE*) echo "divergiu: inventariar imprimiu credencial da URL do MCP"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[(.settings_global | map(.chave)) == ["model"], .mcp_user[0].url == "https://mcp.exemplo.dev/sse?(oculto)"] | all')
[ "$ok" = true ] || { echo "divergiu: inventariar (BOM ou URL do MCP): $(printf '%s' "$inv" | jq -c '[.settings_global, .mcp_user]')"; FALHAS=$((FALHAS + 1)); }
# segredo escrito em regra, hook, chave desconhecida e caminho de URL também não sai; o resto da
# regra segue reconhecível
cat >"$CASA/.claude/settings.json" <<'JSON'
{"permissions":{"allow":["Bash(curl -H \"Authorization: Bearer SEGREDO_NA_REGRA\" https://api.exemplo.dev:*)","Bash(npm run test:*)"]},
 "hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"sh x.sh --token=SEGREDO_NO_HOOK"}]}]},
 "apiKeyHelper":"echo sk-ant-SEGREDODETESTE1234567890"}
JSON
printf '%s' '{"mcpServers":{"a":{"type":"http","url":"https://h.exemplo.dev/s/CHAVE9NO9CAMINHO9abcdef1234/mcp"}}}' >"$CASA/.claude.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SEGREDO_NA_REGRA* | *SEGREDO_NO_HOOK* | *SEGREDODETESTE* | *CHAVE9NO9CAMINHO*) echo "divergiu: inventariar imprimiu segredo de regra, hook, chave ou caminho de URL"; FALHAS=$((FALHAS + 1)) ;; esac
case "$inv" in *'Bash(curl'*) ;; *) echo "divergiu: inventariar escondeu a regra com segredo inteira em vez do trecho"; FALHAS=$((FALHAS + 1)) ;; esac
case "$inv" in *'Bash(npm run test:*)'*) ;; *) echo "divergiu: inventariar alterou a regra sem segredo"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[.mcp_user[0].url == "https://h.exemplo.dev/s/(oculto)/mcp"] | all')
[ "$ok" = true ] || { echo "divergiu: inventariar (caminho da URL do MCP): $(printf '%s' "$inv" | jq -c .mcp_user)"; FALHAS=$((FALHAS + 1)); }
# env que não é objeto (settings inválido): o valor não sai, e o item vai para "avaliar"
printf '%s' '{"env":"SEGREDO_NO_ENV_TEXTO"}' >"$CASA/.claude/settings.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SEGREDO_NO_ENV_TEXTO*) echo "divergiu: inventariar imprimiu o env que nao e objeto"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[.settings_global[] | select(.chave == "env") | .destino == "avaliar" and .valor == "(oculto)"] | any')
[ "$ok" = true ] || { echo "divergiu: inventariar (env que nao e objeto): $(printf '%s' "$inv" | jq -c .settings_global)"; FALHAS=$((FALHAS + 1)); }
rm -rf "$CASA"

# Opcionais (scripts/opcional.py). Code Mode: a variável mora no settings global, o único em
# que vale; o resto do arquivo, a indentação e o fim de linha ficam como estavam. Advisor: o
# ID do Fable que o padrão fixa, no settings.local.json do projeto.
CASA=$(mktemp -d); PROJ=$(nativo "$(mktemp -d)"); mkdir -p "$CASA/.claude" "$PROJ/.claude"
GLOB="$CASA/.claude/settings.json"; LOC="$PROJ/.claude/settings.local.json"
opc() { HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" scripts/opcional.py "$@" 2>&1 | tr -d '\r'; }
tem() { case "$2" in *"$3"*) ;; *) echo "divergiu: opcional: $1: $2"; FALHAS=$((FALHAS + 1)) ;; esac; }
vale() { jq -e "$2" "$3" >/dev/null 2>&1 || { echo "divergiu: opcional: $1: $(cat "$3" 2>/dev/null)"; FALHAS=$((FALHAS + 1)); }; }
tem "estado sem settings" "$(opc code-mode)" "Code Mode: desligado"
[ ! -e "$GLOB" ] || { echo "divergiu: opcional: consultar o estado criou o settings global"; FALHAS=$((FALHAS + 1)); }
printf '{\r\n    "autoMemoryEnabled": false,\r\n    "env": {\r\n        "OUTRA": "x"\r\n    }\r\n}\r\n' >"$GLOB"
tem "ligar" "$(opc code-mode ligar)" "Code Mode: ligado"
vale "ligar preserva o resto" '.env == {OUTRA: "x", CLAUDE_CODE_EXPERIMENTAL_CODE_MODE: "1"} and .autoMemoryEnabled == false' "$GLOB"
# 7 linhas, 7 CRs (conta os bytes: no Windows o grep tira o CR antes de casar)
grep -q '^    "autoMemoryEnabled": false,' "$GLOB" && [ "$(tr -cd '\r' <"$GLOB" | wc -c)" -eq 7 ] ||
  { echo "divergiu: opcional: ligar mudou a indentacao ou o fim de linha do settings"; FALHAS=$((FALHAS + 1)); }
cp "$GLOB" "$CASA/antes"
tem "ligar de novo" "$(opc code-mode on)" "nada a gravar"
cmp -s "$GLOB" "$CASA/antes" || { echo "divergiu: opcional: ligar de novo regravou o settings"; FALHAS=$((FALHAS + 1)); }
tem "desligar" "$(opc code-mode desligar)" "Code Mode: desligado"
vale "desligar tira so a variavel" '.env == {OUTRA: "x"}' "$GLOB"
printf '{"env":{"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"0"},"statusLine":{"type":"command"}}' >"$GLOB"
tem "0 no global" "$(opc code-mode)" "desligado à força"
opc code-mode off >/dev/null
vale "env vazio sai junto" '(has("env") | not) and .statusLine.type == "command"' "$GLOB"
# JSON inválido: para com erro e não toca no arquivo
printf '{ quebrado' >"$GLOB"
tem "JSON invalido" "$(opc code-mode ligar)" "erro: ~/.claude/settings.json não é JSON válido"
[ "$(cat "$GLOB")" = '{ quebrado' ] || { echo "divergiu: opcional: mexeu em settings invalido"; FALHAS=$((FALHAS + 1)); }
HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" scripts/opcional.py code-mode ligar >/dev/null 2>&1 &&
  { echo "divergiu: opcional: JSON invalido saiu com 0"; FALHAS=$((FALHAS + 1)); }
tem "acao desconhecida" "$(opc code-mode talvez)" "erro: ação 'talvez' desconhecida"
rm -f "$GLOB"
fable=$(jq -r '.env.ANTHROPIC_DEFAULT_FABLE_MODEL' skills/aplicar/modelos/settings.json | tr -d '\r')
tem "advisor desligado" "$(opc advisor --projeto "$PROJ")" "Advisor neste projeto: desligado"
[ ! -e "$LOC" ] || { echo "divergiu: opcional: consultar o advisor criou o settings.local.json"; FALHAS=$((FALHAS + 1)); }
printf '{\n  "syncClaudeAiPlugins": false\n}\n' >"$LOC"
tem "advisor ligar" "$(opc advisor ligar --projeto "$PROJ")" "Advisor neste projeto: $fable · advisorModel em .claude/settings.local.json"
vale "advisor no local, com o resto" ".advisorModel == \"$fable\" and .syncClaudeAiPlugins == false" "$LOC"
tem "advisor desligar" "$(opc advisor desligar --projeto "$PROJ")" "Advisor neste projeto: desligado"
vale "advisor sai do local" '. == {syncClaudeAiPlugins: false}' "$LOC"
# ligar sobre outro valor já gravado: a mensagem diz que trocou
printf '{"advisorModel":"opus"}' >"$LOC"
tem "advisor ligar troca outro valor" "$(opc advisor ligar --projeto "$PROJ")" "trocado de \"opus\" para \"$fable\""
vale "advisor trocado grava o do padrao" ".advisorModel == \"$fable\"" "$LOC"
printf '{"syncClaudeAiPlugins":false}' >"$LOC"
# advisorModel no global (o /advisor grava lá): o estado diz de onde vem e avisa
printf '{"advisorModel":"opus"}' >"$GLOB"
saida=$(opc advisor --projeto "$PROJ")
tem "advisor pelo global" "$saida" "Advisor neste projeto: opus · advisorModel em ~/.claude/settings.json"
tem "aviso do global" "$saida" "aviso: ~/.claude/settings.json tem advisorModel"
# do home o script recusa: lá o settings.local.json seria global
tem "advisor no home" "$(opc advisor ligar --projeto "$(nativo "$CASA")")" "erro: o home não é projeto"
[ ! -e "$CASA/.claude/settings.local.json" ] || { echo "divergiu: opcional: gravou o advisor no home"; FALHAS=$((FALHAS + 1)); }
rm -rf "$CASA" "$PROJ"

# medir: modelo em que o subagent rodou, correção do hook e tokens por modelo.
CASA=$(mktemp -d); PROJ=$(nativo "$(mktemp -d)")
# no Windows o print do Python termina em \r\n: tira o \r
chave=$(sh "$D/py.sh" -c 'import re, sys; from pathlib import Path; print(re.sub(r"[^A-Za-z0-9]", "-", str(Path(sys.argv[1]).resolve())))' "$PROJ" | tr -d '\r')
mkdir -p "$CASA/.claude/projects/$chave"
agora=$(date -u +%Y-%m-%dT%H:%M:%S)
{
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m1","model":"claude-opus-5-5","usage":{"input_tokens":2000,"cache_read_input_tokens":5000,"output_tokens":200},"content":[{"type":"tool_use","id":"t1","name":"Agent","input":{"subagent_type":"Explore","prompt":"x"}}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m2","model":"claude-opus-5-5","usage":{"input_tokens":1000,"output_tokens":100},"content":[{"type":"tool_use","id":"t2","name":"Agent","input":{"subagent_type":"padrao:coletor","prompt":"y"}}]}}\n' "$agora"
  # chamada que o hook recusou: não conta como se tivesse rodado
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m3","model":"claude-opus-5-5","content":[{"type":"tool_use","id":"t3","name":"Agent","input":{"subagent_type":"general-purpose","model":"fable","effort":"max","prompt":"z"}}]}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t3","content":"model=fable fora da politica"}]}}\n' "$agora"
  # documentação antes do commit: skill e commit na mesma resposta (conta, com a skill); commit
  # que o hook recusou (lembrete, não conta); a repetição e um `(… git commit)` (contam, sem a
  # skill); lote do arrumar e comando que só cita o commit (fora). Sem model nem usage: não mexem nas outras contas.
  # A última (d3) vem como o Code Mode grava a chamada feita de dentro do código: model
  # `<synthetic>` e uso zerado — os commits dela contam; tokens e turnos, não.
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d1","content":[{"type":"tool_use","id":"k1","name":"Skill","input":{"skill":"padrao:atualizar-docs"}},{"type":"tool_use","id":"k2","name":"Bash","input":{"command":"cd /x && git add -A && git commit -m \\"a (b)\\""}}]}}\n' "$agora"
  # verificação antes do commit: um pytest rodado antes da tentativa que o hook recusa (vale para
  # a repetição dela); `npm test` citado num echo e `cat testar.sh` não são verificação
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d1b","content":[{"type":"tool_use","id":"k2b","name":"Bash","input":{"command":"cd /x && python -m pytest -q 2>&1 | tail -3"}},{"type":"tool_use","id":"k2c","name":"Bash","input":{"command":"echo npm test; cat testar.sh"}}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d2","content":[{"type":"tool_use","id":"k3","name":"Bash","input":{"command":"git commit -m b"}}]}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"k3","is_error":true,"content":"PreToolUse:Bash hook error: padrao: lembrete de rotina: antes deste commit, rode a skill padrao:atualizar-docs"}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d3","model":"<synthetic>","usage":{"input_tokens":0,"output_tokens":0},"content":[{"type":"tool_use","id":"k4","name":"Bash","input":{"command":"git commit -m b"}},{"type":"tool_use","id":"k5","name":"Bash","input":{"command":"git commit -m \\"arrumar: lote 1 — x\\""}},{"type":"tool_use","id":"k6","name":"Bash","input":{"command":"git log --grep \\"git commit\\""}},{"type":"tool_use","id":"k7","name":"Bash","input":{"command":"(cd y && git commit)"}}]}}\n' "$agora"
  # custo (US$/milhão): o sufixo [1m] casa por prefixo com claude-opus-5-5; m4 repete o id e
  # vale a última linha (10k·4 + 30k·5 + 20k de 1 h·8 + 140k lidos·0,2 + 1k·20 = 0,398, contexto
  # 200.000 exatos = faixa 100–200K); m5 = 300k·4 = 1,2; m6 = 500k·0,2 + 5k·20 = 0,2;
  # m7 = 1k·4 + 700k·0,2 = 0,144. Principal = 0,013 + 0,006 + 1,942 = 1,961.
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m4","model":"claude-opus-5-5[1m]","usage":{"input_tokens":10000,"cache_read_input_tokens":140000,"cache_creation_input_tokens":50000,"cache_creation":{"ephemeral_1h_input_tokens":20000},"output_tokens":1},"content":[{"type":"thinking","thinking":""}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m4","model":"claude-opus-5-5[1m]","usage":{"input_tokens":10000,"cache_read_input_tokens":140000,"cache_creation_input_tokens":50000,"cache_creation":{"ephemeral_1h_input_tokens":20000},"output_tokens":1000},"content":[{"type":"text","text":"ok"}]}}\n' "$agora"
  # m5 consultou o advisor: os tokens do Fable vêm em usage.iterations, fora do uso de topo
  # (50k·8 + 3k·40 = 0,52; não entra nas faixas de contexto nem nos turnos)
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m5","model":"claude-opus-5-5[1m]","usage":{"input_tokens":300000,"iterations":[{"type":"message","input_tokens":300000},{"type":"advisor_message","model":"claude-fable-5-2","input_tokens":50000,"output_tokens":3000}]},"content":[]}}\n' "$agora"
  # aviso sintético do Claude Code: não é requisição a modelo, não entra em "sem preço"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m9","model":"<synthetic>","usage":{"input_tokens":0,"output_tokens":0},"content":[]}}\n' "$agora"
  # fable: 100k lidos·0,2 + 500·40 = 0,04 (o cache lido do Fable custa o mesmo que o do Opus);
  # contexto de 100.000 = faixa até 100K. Com ele a principal soma 2,001 e o total 2,1215005.
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m10","model":"claude-fable-5-2","usage":{"cache_read_input_tokens":100000,"output_tokens":500},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m6","model":"claude-opus-5-5[1m]","usage":{"cache_read_input_tokens":500000,"output_tokens":5000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m7","model":"claude-opus-5-5[1m]","usage":{"input_tokens":1000,"cache_read_input_tokens":700000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m8","model":"claude-opus-4-8","usage":{"input_tokens":1000},"content":[]}}\n' "$agora"
  # pendências ao encerrar: a cobrança do hook Stop vem como mensagem do usuário ("Stop hook
  # feedback"). A 1ª teve AskUserQuestion em seguida; a 2ª fechou sem pergunta (veio prompt novo,
  # e o AskUserQuestion de depois é de outro turno); o texto lido de um arquivo não é cobrança.
  printf '{"type":"user","isMeta":true,"timestamp":"%s","message":{"role":"user","content":"Stop hook feedback:\\npadrao: lembrete de rotina: a resposta termina com oferta ou item em aberto em frase solta"}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"p1","content":[{"type":"tool_use","id":"q1","name":"AskUserQuestion","input":{"questions":[]}}]}}\n' "$agora"
  printf '{"type":"user","isMeta":true,"timestamp":"%s","message":{"role":"user","content":"Stop hook feedback:\\npadrao: lembrete de rotina: a resposta termina com oferta ou item em aberto em frase solta"}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":"outra coisa"}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"p2","content":[{"type":"tool_use","id":"q2","name":"AskUserQuestion","input":{"questions":[]}}]}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"q9","content":"a resposta termina com oferta ou item em aberto"}]}}\n' "$agora"
  # commits em sandbox (entra numa pasta temporária antes de commitar): fora das contas de
  # documentação e de verificação, que seguem em 3 commits
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"x1","content":[{"type":"tool_use","id":"x1a","name":"Bash","input":{"command":"S=\\"C:/Users/u/AppData/Local/Temp/claude/a/scratchpad/s\\"; cd \\"$S/proj\\" && git commit -qm a"}},{"type":"tool_use","id":"x1b","name":"Bash","input":{"command":"git -C /tmp/repo commit -m a"}}]}}\n' "$agora"
} >"$CASA/.claude/projects/$chave/s.jsonl"
# subagents: sonnet 10k·2 + 10k escrita 5 min·2,5 + 100k lidos·0,1 + 2,5k·10 = 0,08; haiku com
# 100.000 exatos = faixa baixa (100k·0,1 + 1k·0,5 = 0,0105); com 100.001 = alta (1·0,5 + 100k·0,05
# + 10k·2,5 = 0,0300005; na baixa seria 0,0060001: sobrepreço 0,024). Subagents = 0,1205005;
# com a principal (2,001) e o advisor (0,52), total = 2,6415005 (subagents 5%, advisor 20%).
mkdir -p "$CASA/.claude/projects/$chave/s/subagents"
{
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a1","model":"claude-sonnet-5-5","usage":{"input_tokens":10000,"cache_creation_input_tokens":10000,"cache_read_input_tokens":100000,"output_tokens":2500},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a2","model":"claude-haiku-5-5","usage":{"input_tokens":100000,"output_tokens":1000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a3","model":"claude-haiku-5-5","usage":{"input_tokens":1,"cache_read_input_tokens":100000,"output_tokens":10000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a4","model":"claude-opus-4-8","usage":{"input_tokens":1000},"content":[]}}\n' "$agora"
} >"$CASA/.claude/projects/$chave/s/subagents/a.jsonl"
med=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" | tr -d '\r')
for re in '1 correção\(ões\) de papel fixo \(Explore=1\) · 1 recusa\(s\)' '^documentação antes do commit: 3 commit\(s\) · 1 com a atualizar-docs antes · 1 lembrete\(s\) do hook$' '^  general-purpose +fable \(recusada\)=1$' '^  Explore +haiku=1$' '^  padrao:coletor +haiku=1$' '^  principal +claude-opus-5-5 +3k · 5k · 300$' \
  '^  principal  claude-opus-5-5\[1m\]    US\$ 1\.94$' '^  principal  claude-opus-5-5        US\$ 0\.02$' \
  '^  principal  claude-fable-5-2 +US\$ 0\.04$' \
  '^  subagents  claude-sonnet-5-5      US\$ 0\.08$' '^  subagents  claude-haiku-5-5       US\$ 0\.04$' \
  '^advisor: 1 consulta\(s\) · claude-fable-5-2=1$' '^  advisor +claude-fable-5-2 +50k · 0 · 3k$' \
  '^  advisor    claude-fable-5-2 +US\$ 0\.52$' '^  total      US\$ 2\.64 · subagents 5% · advisor 20%$' \
  '^  até 100K         3 · 3%$' '^  100–200K         1 · 20%$' '^  200–400K         1 · 60%$' '^  400–600K         1 · 10%$' '^  acima de 600K    1 · 7%$' \
  '^Haiku acima de 100K: 1 de 2 requisições · sobrepreço US\$ 0\.02$' '^sem preço na tabela \(fora da conta\): claude-opus-4-8=2$'; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
case "$med" in *"<synthetic>"*) echo "divergiu: medir-modelos listou <synthetic> como modelo"; FALHAS=$((FALHAS + 1)) ;; esac
# effort pedido na chamada do subagent (o hook de modelo não olha), a data da tabela de preços e
# a verificação antes do commit: dos 3 commits, só a repetição que veio depois do pytest conta
for re in '^verificação antes do commit: 3 commit\(s\) · 1 com teste ou build · 0 com revisor · 0 com executor · 2 sem nenhuma$' '^effort na chamada do subagent: 1 chamada\(s\) · max=1$' '^pendências ao encerrar: 2 lembrete\(s\) do hook · 1 com pergunta em seguida$' '^commits em sandbox \(fora das contas\): 2$' '^custo estimado a preço de lista de 20[0-9]{2}-[0-9]{2}-[0-9]{2} '; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
# período sem requisição: as seções saem com zeros, sem quebrar
for f in "$CASA/.claude/projects/$chave/s.jsonl" "$CASA/.claude/projects/$chave/s/subagents/a.jsonl"; do
  sed 's/"timestamp":"[^"]*"/"timestamp":"2000-01-01T00:00:00"/' "$f" >"$f.velho" && mv "$f.velho" "$f"
done
med=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" | tr -d '\r')
for re in '^  total      US\$ 0\.00 · subagents 0%$' '^  acima de 600K    0 · 0%$' '^Haiku acima de 100K: 0 de 0 requisições · sobrepreço US\$ 0\.00$'; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos (vazio) sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
case "$med" in *"sem preço"*) echo "divergiu: medir-modelos (vazio) listou modelo sem preço"; FALHAS=$((FALHAS + 1)) ;; esac
# Windows: caminho com mais de 260 caracteres só abre com o prefixo \\?\ (o medir o põe); sem
# ele a pasta dos transcripts "não existe". Os mesmos transcripts num HOME de 230 caracteres:
# o HOME fica abaixo do limite (acima dele o cygpath já devolve o caminho com o prefixo, e o
# teste passaria sem o medir fazer nada) e a pasta dos transcripts, acima.
base=$(nativo "$CASA"); n=$((230 - ${#base} - 1)); [ "$n" -gt 0 ] || n=1
FUNDO="$CASA/$(awk -v n="$n" 'BEGIN { for (i = 0; i < n; i++) printf "f" }')"
mkdir -p "$FUNDO" && cp -R "$CASA/.claude" "$FUNDO/"
med=$(HOME="$FUNDO" USERPROFILE="$(nativo "$FUNDO")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" 2>&1 | tr -d '\r')
printf '%s\n' "$med" | grep -Eq '^  total      US\$ 0\.00 · subagents 0%$' ||
  { echo "divergiu: medir-modelos em caminho de mais de 260 caracteres: $med"; FALHAS=$((FALHAS + 1)); }
rm -rf "$CASA" "$PROJ"
# medir: o lembrete de revisao do cobrar-docs.sh. c1 recusado e seguido do revisor antes da
# proxima tentativa (conta); c3 recusado e ignorado (a revisao que vem depois de c4 nao conta);
# c5 recusado com o texto das duas (conta nos dois lembretes, sem revisao em seguida); c7 recusado e
# seguido da skill code-review (conta). Dos 8 commits tentados, 4 recusados: 4 commits.
CASA=$(mktemp -d); PROJ=$(nativo "$(mktemp -d)")
chave=$(sh "$D/py.sh" -c 'import re, sys; from pathlib import Path; print(re.sub(r"[^A-Za-z0-9]", "-", str(Path(sys.argv[1]).resolve())))' "$PROJ" | tr -d '\r')
mkdir -p "$CASA/.claude/projects/$chave"
agora=$(date -u +%Y-%m-%dT%H:%M:%S)
# os textos de recusa vem da saida real do cobrar-docs.sh sobre um diff grande (nao de parafrase)
MD=$(mktemp -d); MR=$(mktemp -d)
git -C "$MR" init -q && git -C "$MR" config user.email t@t && git -C "$MR" config user.name t
printf 'a\n' >"$MR/a.txt"; git -C "$MR" add -A 2>/dev/null && git -C "$MR" commit -qm base
awk 'BEGIN { for (i = 1; i <= 250; i++) print "x=" i }' >"$MR/big.py"
hook_de() { jq -cn --arg s "$1" --arg d "$(cygpath -w "$MR" 2>/dev/null || printf '%s' "$MR")" '{session_id: $s, cwd: $d, tool_name: "Bash", tool_input: {command: "git commit -m x"}}' |
  CLAUDE_PLUGIN_DATA="$MD" sh "$D/cobrar-docs.sh" | jq -r '.hookSpecificOutput.permissionDecisionReason' | tr -d '\r'; }
duas_tx=$(hook_de mdA)
jq -cn '{session_id: "mdB", tool_name: "Skill", tool_input: {skill: "padrao:atualizar-docs"}}' | CLAUDE_PLUGIN_DATA="$MD" sh "$D/cobrar-docs.sh"
rev_tx=$(hook_de mdB)
case "$duas_tx" in *"chame o padrao:revisor"*"rode a skill padrao:atualizar-docs"*) ;; *) echo "divergiu: medir: texto das duas vazio ou diferente: $duas_tx"; FALHAS=$((FALHAS + 1)) ;; esac
case "$rev_tx" in *"chame o padrao:revisor"*) ;; *) echo "divergiu: medir: texto so da revisao vazio: $rev_tx"; FALHAS=$((FALHAS + 1)) ;; esac
case "$rev_tx" in *"atualizar-docs"*) echo "divergiu: medir: texto so da revisao cita a skill"; FALHAS=$((FALHAS + 1)) ;; esac
rm -rf "$MD" "$MR"
tentativa() { printf '{"type":"assistant","timestamp":"%s","message":{"id":"%s","content":[{"type":"tool_use","id":"%s","name":"Bash","input":{"command":"git commit -m x"}}]}}\n' "$agora" "m$1" "$1"; }
recusa() { printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"%s","is_error":true,"content":"%s"}]}}\n' "$agora" "$1" "$2"; }
{
  tentativa c1; recusa c1 "$rev_tx"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"r1","content":[{"type":"tool_use","id":"a1","name":"Agent","input":{"subagent_type":"padrao:revisor","prompt":"x"}}]}}\n' "$agora"
  tentativa c2
  tentativa c3; recusa c3 "$rev_tx"
  tentativa c4
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"r2","content":[{"type":"tool_use","id":"a2","name":"Agent","input":{"subagent_type":"padrao:revisor","prompt":"x"}}]}}\n' "$agora"
  tentativa c5; recusa c5 "$duas_tx"
  tentativa c6
  tentativa c7; recusa c7 "$rev_tx"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"r3","content":[{"type":"tool_use","id":"s1","name":"Skill","input":{"skill":"code-review"}}]}}\n' "$agora"
  tentativa c8
} >"$CASA/.claude/projects/$chave/s.jsonl"
med=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" | tr -d '\r')
for re in '^revisão antes do commit grande: 4 lembrete\(s\) do hook · 2 seguido\(s\) de revisão$' '^documentação antes do commit: 4 commit\(s\) · 0 com a atualizar-docs antes · 1 lembrete\(s\) do hook$'; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos (revisao) sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
rm -rf "$CASA" "$PROJ"

# Checagens do arrumar: todo item traz os cinco campos, e o padrão de segredo casa token nos
# formatos conhecidos, na árvore e no histórico, sem imprimir o valor; prosa não casa.
CH=skills/arrumar/checagens.md
itens=$(grep -c '^### [SC][0-9]' "$CH")
[ "$itens" -ge 14 ] || { echo "divergiu: checagens com $itens itens"; FALHAS=$((FALHAS + 1)); }
for campo in 'Vale quando' 'Conferir' 'Desvio' 'Gravidade' 'Correção'; do
  n=$(grep -c "^- $campo: " "$CH")
  [ "$n" = "$itens" ] || { echo "divergiu: checagens: campo '$campo' em $n de $itens itens"; FALHAS=$((FALHAS + 1)); }
done
P=$(sed -n "s/^    P='\(.*\)'\$/\1/p" "$CH")
[ -n "$P" ] || { echo "divergiu: checagens sem o padrao de segredo"; FALHAS=$((FALHAS + 1)); }
# os tokens são montados aqui, para este arquivo não casar com o próprio padrão
z=$(printf '%040d' 0)
for tok in "sk-ant-$z" "ghp_$z" "github_pat_$z" "AKIA$(printf '%016d' 0)" "xoxb-$z" "-----BEGIN RSA PRIVATE"" KEY-----"; do
  printf '%s\n' "x = $tok" | grep -Eq "$P" || { echo "divergiu: padrao de segredo nao casou ${tok%%0*}"; FALHAS=$((FALHAS + 1)); }
done
printf '%s\n' 'GITHUB_TOKEN vem do ambiente; ghp_curto; a chave privada fica fora do git' | grep -Eq "$P" \
  && { echo "divergiu: padrao de segredo casou prosa"; FALHAS=$((FALHAS + 1)); }
REPO=$(mktemp -d)
(
  cd "$REPO" && git init -q . && git config user.email t@t && git config user.name t &&
  printf 'limpo\n\nTOKEN=%s\n' "ghp_$z" >conf.txt && git add conf.txt && git commit -qm um &&
  printf 'limpo\n' >conf.txt && git commit -qam dois
) >/dev/null 2>&1
arv=$(cd "$REPO" && git grep -nIE "$P" | cut -d: -f1,2)
his=$(cd "$REPO" && git log --all -G "$P" --format='%h' --name-only | tr -d '\r')
[ -z "$arv" ] || { echo "divergiu: checagem S1 achou segredo ja removido: $arv"; FALHAS=$((FALHAS + 1)); }
[ "$(printf '%s\n' "$his" | grep -c '^conf.txt$')" = 2 ] || { echo "divergiu: checagem S2 nao achou os dois commits: $his"; FALHAS=$((FALHAS + 1)); }
case "$his" in *ghp_*) echo "divergiu: checagem S2 imprimiu o valor"; FALHAS=$((FALHAS + 1)) ;; esac
(cd "$REPO" && git checkout -q HEAD~1) >/dev/null 2>&1
arv=$(cd "$REPO" && git grep -nIE "$P" | cut -d: -f1,2)
[ "$arv" = "conf.txt:3" ] || { echo "divergiu: checagem S1 devolveu '$arv'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"
# S7: a skill com efeito colateral sem disable-model-invocation é a que o comando devolve
REPO=$(mktemp -d); mkdir -p "$REPO/.claude/skills/deploy" "$REPO/.claude/skills/release"
printf -- '---\nname: deploy\n---\nRode o deploy.\n' >"$REPO/.claude/skills/deploy/SKILL.md"
printf -- '---\nname: release\ndisable-model-invocation: true\n---\nCorte a release.\n' >"$REPO/.claude/skills/release/SKILL.md"
s7=$(cd "$REPO" && grep -L '^disable-model-invocation: *true' .claude/skills/*/SKILL.md .claude/commands/*.md 2>/dev/null | tr -d '\r')
[ "$s7" = ".claude/skills/deploy/SKILL.md" ] || { echo "divergiu: checagem S7 devolveu '$s7'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"
# Checagens de padronizacao do arrumar (estrutura de arquivos e versoes fixadas): todo item
# traz os cinco campos, e cada padrao casa os casos que devem virar candidato e nao casa os
# que nao devem; os comandos de E1 e E3 rodam num repositorio de teste.
PD=skills/arrumar/padronizacao.md
itens=$(grep -c '^### [EV][0-9]' "$PD")
[ "$itens" -ge 13 ] || { echo "divergiu: padronizacao com $itens itens"; FALHAS=$((FALHAS + 1)); }
for campo in 'Vale quando' 'Conferir' 'Desvio' 'Gravidade' 'Correção'; do
  n=$(grep -c "^- $campo: " "$PD")
  [ "$n" = "$itens" ] || { echo "divergiu: padronizacao: campo '$campo' em $n de $itens itens"; FALHAS=$((FALHAS + 1)); }
done
pad() { sed -n "s/^    $1='\(.*\)'\$/\1/p" "$PD"; }
# casa NOME OPCOES SIM... -- NAO...: cada linha de SIM tem de casar o padrao, e as de NAO, nao
casa() {
  local nome="$1" op="$2" p lado=sim; shift 2
  p=$(pad "$nome")
  [ -n "$p" ] || { echo "divergiu: padronizacao sem o padrao $nome"; FALHAS=$((FALHAS + 1)); return; }
  for t in "$@"; do
    if [ "$t" = -- ]; then lado=nao; continue; fi
    if printf '%s\n' "$t" | grep -E $op -q -- "$p"; then
      [ "$lado" = sim ] || { echo "divergiu: padrao $nome casou '$t'"; FALHAS=$((FALHAS + 1)); }
    else
      [ "$lado" = nao ] || { echo "divergiu: padrao $nome nao casou '$t'"; FALHAS=$((FALHAS + 1)); }
    fi
  done
}
casa LIXO '' 'a/node_modules/x.js' 'src/__pycache__/m.pyc' 'app.log' '.DS_Store' 'sub/Thumbs.db' 'notas.md~' 'x.orig' \
  -- 'src/app.py' 'docs/catalog.md' 'dist/index.js' 'logs.md' 'src/venvs.py'
casa COPIA -i 'relatorio_final.md' 'app-old.js' 'Documento (2).md' 'handler_v2.py' 'conf.new.json' 'x_BKP.sql' 'notas copia.txt' \
  -- 'api/v2/users.py' 'news.md' 'renew.py' 'final.md' 'README.pt-br.md' 'src/novo/app.py'
casa RAIZ -i 'README.md' 'readme.md' 'README.pt-br.md' 'LICENSE.md' 'CONTRIBUTING.md' 'AGENT_LEARNINGS.md' 'SECURITY.rst' \
  -- 'notas.md' 'README-antigo-de-verdade.txt' 'arquitetura.md' 'TODO.md'
casa LOCK '' 'package-lock.json' 'web/pnpm-lock.yaml' 'uv.lock' 'api/poetry.lock' 'go.sum' 'bun.lockb' \
  -- 'package.json' 'lock.md' 'docs/yarn.lock.md' 'my-package-lock.json'
casa REQ -i 'requirements.txt' 'api/requirements-dev.txt' 'constraints.txt' -- 'docs/requirements.md' 'requirements/base.in'
# FIXA casa a linha que NAO e desvio (comentario, opcao, versao exata, url presa)
casa FIXA '' 'flask==3.0.3' '# comentario' '-r base.txt' '' 'pkg @ git+https://x/y@abc' '--index-url x' \
  -- 'flask' 'flask>=3' 'requests~=2.31' 'uvicorn[standard]'
casa INSTALA '' 'RUN pip install flask' 'run: npm install -g pnpm' '  npx prettier .' 'go install x/y@latest' 'pipx run ruff' \
  -- 'RUN npm ci' 'pnpm install --frozen-lockfile' 'echo instalar' 'uv sync'
casa FLUT '' 'FROM node' 'FROM node:latest' 'FROM node:alpine' '    image: postgres' 'image: "redis:latest"' \
  'FROM --platform=linux/amd64 python AS build' '      - image: nginx:stable' \
  -- 'FROM node:22.11.0-alpine' 'FROM node@sha256:abc' 'image: ghcr.io/x/y:1.2.3' 'FROM python:3.12 AS build' \
  '# FROM node' 'COPY --from=build /a /b' 'image: postgres:16.4'
casa MOVEL '' '      - uses: x/y@main' 'uses: actions/checkout' 'runs-on: ubuntu-latest' '        os: [windows-latest, macos-14]' \
  'uses: docker://alpine' \
  -- 'uses: actions/checkout@v4' 'uses: ./.github/actions/local' 'runs-on: ubuntu-24.04' 'uses: x/y@0123456789abcdef0123456789abcdef01234567 # v1' \
  'uses: x/y@maintenance-1'
# PRESA casa a action que NAO e desvio (SHA inteiro, ou do GitHub por tag)
casa PRESA '' 'uses: x/y@0123456789abcdef0123456789abcdef01234567 # v1' 'uses: actions/checkout@v4' 'uses: github/codeql-action/init@v3' \
  -- 'uses: x/y@v4' 'uses: docker/build-push-action@v6' 'uses: x/y@0123456'
casa VERSAO '' '  "version": "1.2.3",' 'version = "0.4.0"' '__version__ = "2.0.1"' 'appVersion: 1.16.0' 'VERSION = "3.1"' \
  -- '"versions": ["1.2"]' 'python_version = 3' '# version history' '"lockfileVersion": 3'

# NOMES: so saem as pastas com mais de um estilo e 5 ou mais nomes compostos da mesma extensao
N=$(pad NOMES)
n=$(printf '%s\n' src/user_repo.py src/order_repo.py src/stock_item.py src/pay_gateway.py src/checkoutFlow.py src/main.py \
  web/UserCard.tsx web/OrderList.tsx lib/a_b.py lib/c_d.py lib/e_f.py lib/g_h.py lib/i_j.py README.md |
  awk -F/ "$N" | sort | tr '\n' '|')
[ "$n" = 'src/*.py camel=1|src/*.py snake=4|' ] || { echo "divergiu: padrao NOMES devolveu '$n'"; FALHAS=$((FALHAS + 1)); }

# E1 e E3 num repositorio de teste: versionado apesar do .gitignore; documento solto e orfao
REPO=$(mktemp -d)
(
  cd "$REPO" && git init -q . && git config user.email t@t && git config user.name t && mkdir docs &&
  printf 'x\n' >debug.log && printf '# p\nVeja docs/uso.md.\n' >README.md && printf 'u\n' >docs/uso.md &&
  printf 'o\n' >docs/orfao.md && printf 'n\n' >notas.md && git add -A && git commit -qm um &&
  printf '*.log\n' >.gitignore && git add .gitignore && git commit -qm dois
) >/dev/null 2>&1
R=$(pad RAIZ)
e1=$(cd "$REPO" && git ls-files -ci --exclude-standard | tr -d '\r' | tr '\n' ' ')
solto=$(cd "$REPO" && git ls-files | grep -v / | grep -Ei '\.(md|mdx|rst|adoc)$' | grep -Eiv "$R" | tr '\n' ' ')
orfao=$(cd "$REPO" && git ls-files 'docs/*.md' | while IFS= read -r f; do git grep -qIF -- "${f##*/}" -- . ":(exclude)$f" || echo "$f"; done | tr '\n' ' ')
[ "$e1" = 'debug.log ' ] || { echo "divergiu: checagem E1 devolveu '$e1'"; FALHAS=$((FALHAS + 1)); }
[ "$solto" = 'notas.md ' ] || { echo "divergiu: checagem E3 (solto) devolveu '$solto'"; FALHAS=$((FALHAS + 1)); }
[ "$orfao" = 'docs/orfao.md ' ] || { echo "divergiu: checagem E3 (orfao) devolveu '$orfao'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"
# Ênfase na carga fixa (trilha C): o padrão casa a instrução em maiúsculas e não casa a mesma
# palavra em minúsculas, nome de variável nem palavra maior que a contém.
ENF=$(sed -n "s/^    ENF='\(.*\)'\$/\1/p" skills/arrumar/levantar.md)
[ -n "$ENF" ] || { echo "divergiu: levantar.md sem o padrao de enfase"; FALHAS=$((FALHAS + 1)); }
for t in 'IMPORTANTE: rode os testes' 'NUNCA faça push' 'YOU MUST run lint' 'Rode SEMPRE o lint.'; do
  printf '%s\n' "$t" | grep -Eq "$ENF" || { echo "divergiu: padrao de enfase nao casou '$t'"; FALHAS=$((FALHAS + 1)); }
done
for t in 'importante: rode os testes' 'export ALWAYS_ON=1' 'nunca faça push' 'templates MUSTACHE' 'MUST_RUN=1'; do
  printf '%s\n' "$t" | grep -Eq "$ENF" && { echo "divergiu: padrao de enfase casou '$t'"; FALHAS=$((FALHAS + 1)); }
done
# O SKILL.md do arrumar cabe no que volta depois da compactação (5.000 tokens por skill, o
# corte é pelo fim): o teto em bytes é folgado (3 bytes por token); o que passar vai para
# arquivo de apoio (levantar.md, regras-docs.md), que o SKILL.md tem de citar.
tam=$(wc -c <skills/arrumar/SKILL.md)
[ "$tam" -le 15000 ] || { echo "divergiu: skills/arrumar/SKILL.md com $tam bytes (teto 15000): mova texto para arquivo de apoio"; FALHAS=$((FALHAS + 1)); }
for apoio in levantar.md regras-docs.md checagens.md padronizacao.md; do
  [ -s "skills/arrumar/$apoio" ] && grep -q "$apoio" skills/arrumar/SKILL.md skills/arrumar/levantar.md ||
    { echo "divergiu: arrumar: $apoio ausente ou sem citacao"; FALHAS=$((FALHAS + 1)); }
done
# medir: `timeout N` na frente do teste conta como verificação; citado ou na frente de outro comando, não
v=$(sh scripts/py.sh -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(*(int(m.verifica(c)) for c in sys.argv[2:]))' skills/medir/medir-modelos.py \
  'cd x && timeout 540 bash scripts/testar.sh >f 2>&1' 'timeout 60 pytest -q' 'echo timeout 5 pytest' 'timeout 5 cat testar.sh' | tr -d '\r')
[ "$v" = "1 1 0 0" ] || { echo "divergiu: medir: verifica com timeout devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
# medir: o comando de verificação que o projeto declara (env.PADRAO_VERIFICACAO, itens separados
# por `;`) conta como os nomes comuns: no começo do segmento, com lançador e `timeout` na frente;
# citado, lido por outro comando ou como prefixo de outro nome, não. O settings.local.json vence.
PV=$(mktemp -d); mkdir -p "$PV/.claude"
printf '{"env":{"PADRAO_VERIFICACAO":"scripts/validar.sh; make  smoke"}}' >"$PV/.claude/settings.json"
decl() { sh scripts/py.sh -c 'import importlib.util, pathlib, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
itens, extra = m.declarada(pathlib.Path(sys.argv[2]))
print("|".join(itens), *(int(m.verifica(c, extra)) for c in sys.argv[3:]))' skills/medir/medir-modelos.py "$@" | tr -d '\r'; }
v=$(decl "$PV" 'bash scripts/validar.sh --tudo' 'cd x && timeout 60 make smoke' 'cat scripts/validar.sh' 'make smoketest' 'echo "make smoke"' 'pytest -q')
[ "$v" = "scripts/validar.sh|make smoke 1 1 0 0 0 1" ] || { echo "divergiu: medir: verificacao declarada devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
printf '{"env":{"PADRAO_VERIFICACAO":"tools/check"}}' >"$PV/.claude/settings.local.json"
v=$(decl "$PV" 'tools/check' 'scripts/validar.sh')
[ "$v" = "tools/check 1 0" ] || { echo "divergiu: medir: o settings.local.json nao venceu na verificacao declarada: '$v'"; FALHAS=$((FALHAS + 1)); }
# script de PowerShell declarado: com `pwsh` (e opções) na frente, pelo caminho e pelo operador `&`
printf '{"env":{"PADRAO_VERIFICACAO":"testar.ps1"}}' >"$PV/.claude/settings.local.json"
v=$(decl "$PV" 'pwsh ./testar.ps1 glpi' 'pwsh -NoProfile -File ./testar.ps1' '& ./testar.ps1' 'cd x; .\testar.ps1 ad' 'Get-Content testar.ps1' 'pwsh ./outro.ps1')
[ "$v" = "testar.ps1 1 1 1 1 0 0" ] || { echo "divergiu: medir: verificacao declarada em PowerShell devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
# pre-commit do projeto: o medir avisa que a verificação de dentro do commit fica fora da conta
gancho() { sh scripts/py.sh -c 'import importlib.util, pathlib, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.pre_commit(pathlib.Path(sys.argv[2])) or "nenhum")' skills/medir/medir-modelos.py "$1" | tr -d '\r'; }
[ "$(gancho "$PV")" = nenhum ] || { echo "divergiu: medir: pre-commit onde nao ha: $(gancho "$PV")"; FALHAS=$((FALHAS + 1)); }
mkdir -p "$PV/.githooks" && : >"$PV/.githooks/pre-commit"
[ "$(gancho "$PV")" = .githooks/pre-commit ] || { echo "divergiu: medir: pre-commit nao reconhecido: $(gancho "$PV")"; FALHAS=$((FALHAS + 1)); }
printf 'nao e json' >"$PV/.claude/settings.json"; rm "$PV/.claude/settings.local.json"
v=$(decl "$PV" 'scripts/validar.sh' 'npm test')
[ "$v" = " 0 1" ] || { echo "divergiu: medir: settings invalido na verificacao declarada: '$v'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$PV"
# medir: commit de sandbox é o que entra numa pasta temporária (cd, git -C, variável do próprio
# comando) antes de commitar; caminho temporário em outro argumento e a palavra na mensagem, não;
# comando que commita no sandbox e depois no projeto conta como do projeto
v=$(sh scripts/py.sh -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(*(int(m.em_sandbox(c)) for c in sys.argv[2:]))' skills/medir/medir-modelos.py \
  'S="$(cygpath -m -l "$TEMP")/claude/a/scratchpad/s"; cd "$S/proj" && git commit -qm a' \
  'cd "$(mktemp -d)" && git init -q && git commit -qm a' 'git -C /tmp/repo commit -m a' \
  'cd "C:/proj" && git commit -q -F "C:/Users/u/AppData/Local/Temp/claude/scratchpad/msg.txt"' \
  'git commit -m "arruma o sandbox"' 'cd /x && git commit -m a' \
  'cd "$(mktemp -d)" && git init -q && git commit -qm a; cd "C:/proj" && git commit -m real' | tr -d '\r')
[ "$v" = "1 1 1 0 0 0 0" ] || { echo "divergiu: medir: em_sandbox devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
# C5 e C7: os filtros de execução desperdiçada, tirados do arquivo como o padrão de segredo.
# s1 rodou por push e por pull_request (C5 conta a de push); a 1ª de main terminou com a 2ª já
# aberta (C7); a cancelada não conta; outro workflow no mesmo commit não é duplicata.
DUP=$(sed -n "s/^    DUP='\(.*\)'\$/\1/p" "$CH"); SUP=$(sed -n "s/^    SUP='\(.*\)'\$/\1/p" "$CH")
TEMPO=$(sed -n "s/^    TEMPO='\(.*\)'\$/\1/p" "$CH")
[ -n "$DUP" ] && [ -n "$SUP" ] && [ -n "$TEMPO" ] || { echo "divergiu: checagens sem os filtros DUP, SUP ou TEMPO"; FALHAS=$((FALHAS + 1)); }
EXE=$(mktemp)
ex() { printf '{"workflowName":"%s","event":"%s","headSha":"%s","headBranch":"%s","conclusion":"%s","createdAt":"2026-01-01T%s:00Z","updatedAt":"2026-01-01T%s:00Z"}\n' "$@"; }
{ ex ci push s1 f success 10:00 10:01; ex ci pull_request s1 f success 10:00 10:02
  ex ci push s2 main success 11:00 11:05; ex ci push s3 main success 11:02 11:04
  ex ci push s4 main cancelled 12:00 12:03; ex ci push s5 main success 12:01 12:02
  ex rel push s2 main success 11:00 11:10; } | jq -s . >"$EXE"
for par in "C5|$DUP|{\"execucoes\":1,\"segundos\":60}" "C7|$SUP|{\"execucoes\":1,\"segundos\":300}"; do
  id=${par%%|*}; quer=${par##*|}; filtro=${par#*|}; filtro=${filtro%|*}
  tem=$(jq -c "$filtro | $TEMPO" "$EXE" 2>&1 | tr -d '\r')
  [ "$tem" = "$quer" ] || { echo "divergiu: checagem $id devolveu '$tem', esperado '$quer'"; FALHAS=$((FALHAS + 1)); }
done
rm -f "$EXE"
# C6: commit raiz não tem pai — sem `--root` o diff-tree vem vazio e ele contaria como "só
# documentação" (achado na sessão real do arrumar). O comando do arquivo, num repositório de um
# commit com código, não pode devolver o commit.
C6=$(sed -n 's/^  `\(git diff-tree .*\) || echo <sha>`$/\1/p' "$CH")
case "$C6" in *"--root <sha>"*) ;; *) echo "divergiu: checagem C6 sem --root no diff-tree: '$C6'"; FALHAS=$((FALHAS + 1)) ;; esac
REPO=$(mktemp -d)
(cd "$REPO" && git init -q . && git config user.email t@t && git config user.name t &&
  echo x >app.php && echo y >README.md && git add . && git commit -qm um) >/dev/null 2>&1
sha=$(cd "$REPO" && git rev-parse HEAD)
dev=$(cd "$REPO" && eval "$(printf '%s' "$C6" | sed "s/<sha>/$sha/")" || echo so-doc)
[ -z "$dev" ] || { echo "divergiu: checagem C6 tratou o commit raiz como so documentacao"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"

# Linha dos subagents como mod: o hooks.json aponta um módulo que existe, e os testes dele
# passam onde há o Claude Code (o CI não tem: lá fica só a conferência do arquivo).
mod=$(jq -r '.modules // [] | join(" ")' hooks/hooks.json | tr -d '\r')
[ "$mod" = ./register.ts ] && [ -r hooks/register.ts ] && [ -r hooks/register.test.tsx ] ||
  { echo "divergiu: hooks.json sem o modulo da linha dos subagents (modules = '$mod')"; FALHAS=$((FALHAS + 1)); }
if command -v claude >/dev/null 2>&1; then
  claude plugin test . >/dev/null 2>&1 ||
    { echo "divergiu: testes do modulo: $(claude plugin test . 2>&1 | tail -n 6)"; FALHAS=$((FALHAS + 1)); }
fi

# py.sh: o atalho da Store (pasta WindowsApps) fica por último mesmo quando roda (abre o Python
# bem mais devagar que o instalado); sem outro interpretador, é ele.
PYT=$(mktemp -d); mkdir -p "$PYT/WindowsApps" "$PYT/bin"
printf '#!/bin/sh\necho store\n' >"$PYT/WindowsApps/python3"
printf '#!/bin/sh\necho instalado\n' >"$PYT/bin/python"
chmod +x "$PYT/WindowsApps/python3" "$PYT/bin/python"
SH=$(command -v sh)
[ "$(PATH="$PYT/WindowsApps:$PYT/bin" "$SH" "$D/py.sh" x.py 2>&1 | tr -d '\r')" = instalado ] ||
  { echo "divergiu: py.sh nao deixou o atalho da Store por ultimo"; FALHAS=$((FALHAS + 1)); }
[ "$(PATH="$PYT/WindowsApps" "$SH" "$D/py.sh" x.py 2>&1 | tr -d '\r')" = store ] ||
  { echo "divergiu: py.sh nao usou o atalho da Store quando so ha ele"; FALHAS=$((FALHAS + 1)); }
rm -rf "$PYT"

# Avaliação do revisor: os casos aplicam, o gabarito tem linha e os testes de cada diff passam
# (sem chamar o Claude; a rodada de verdade é paga e roda à parte).
sh "$D/py.sh" avaliacao/revisor/avaliar.py --conferir >/dev/null 2>&1 ||
  { echo "divergiu: avaliacao do revisor: $(sh "$D/py.sh" avaliacao/revisor/avaliar.py --conferir 2>&1 | tail -n 3)"; FALHAS=$((FALHAS + 1)); }
# --casos com id que nao existe sai com erro e diz qual (nao filtra para lista vazia e sai 0)
saida=$(sh "$D/py.sh" avaliacao/revisor/avaliar.py --conferir --casos id-que-nao-existe 2>&1) &&
  { echo "divergiu: avaliacao do revisor: --casos com id inexistente saiu com 0"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *"id-que-nao-existe"*) ;; *) echo "divergiu: avaliacao do revisor: --casos nao diz qual id nao existe: $saida"; FALHAS=$((FALHAS + 1)) ;; esac

# Benchmark do ganho: --listar nao precisa de rede nem de cache; --rodar sem --cache recusa (nada que custe)
saida=$(sh "$D/py.sh" avaliacao/ganho/rodar.py --listar 2>&1) || { echo "divergiu: benchmark do ganho: --listar nao saiu com 0: $saida"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *sympy__sympy-*) ;; *) echo "divergiu: benchmark do ganho: --listar nao lista tarefa: $saida"; FALHAS=$((FALHAS + 1)) ;; esac
sh "$D/py.sh" avaliacao/ganho/rodar.py --rodar >/dev/null 2>&1 &&
  { echo "divergiu: benchmark do ganho: --rodar sem --cache saiu com 0"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *sympy-1.8-a*) ;; *) echo "divergiu: benchmark do ganho: --listar nao lista o lote sympy-1.8-a: $saida"; FALHAS=$((FALHAS + 1)) ;; esac
# --lote nao se combina com --piloto (recusa antes de qualquer cache, rede ou sessao)
saida=$(sh "$D/py.sh" avaliacao/ganho/rodar.py --rodar --lote x --piloto 2>&1) &&
  { echo "divergiu: benchmark do ganho: --rodar --lote com --piloto saiu com 0"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *"--lote nao se combina"*|*"--lote não se combina"*) ;; *) echo "divergiu: benchmark do ganho: --lote com --piloto nao diz o motivo: $saida"; FALHAS=$((FALHAS + 1)) ;; esac

# CHANGELOG.md: a versao do plugin.json tem a entrada dela (as releases saem desse arquivo).
# (o jq do Windows termina a linha em CRLF)
versao=$(jq -r .version .claude-plugin/plugin.json | tr -d '\r')
grep -q "^## $versao " CHANGELOG.md ||
  { echo "divergiu: CHANGELOG.md sem a entrada \"## $versao\" da versao do plugin.json"; FALHAS=$((FALHAS + 1)); }

if [ "$FALHAS" -eq 0 ]; then
  echo "hooks: todas as decisoes conferem"
  exit 0
fi
echo "hooks: $FALHAS decisao(oes) divergente(s)"
exit 1
