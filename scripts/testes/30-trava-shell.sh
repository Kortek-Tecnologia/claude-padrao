# carregado pelo scripts/testar.sh (mesmo shell): trava de leitura: o que passa não grava, no shell de verdade
# Cada comando roda de verdade no bash e, onde houver, no zsh (o Claude Code roda o Bash no
# shell do usuário, e o zsh expande mais que o bash), numa pasta nova: `leitura` tem de passar pela trava e não gravar
# nada; `ataque` tem de ser negado (são as formas que gravavam ou executavam e já passaram por
# versões anteriores da trava); `controle` tem de ser negado e gravar, senão a sonda não
# enxerga gravação. O que a trava deixa passar e grava reprova, seja qual for o tipo.
SW=$(mktemp -d); sn=0
foto() { (cd "$1" && find . -type f -exec cksum {} + | sort && find . | sort); }
for shell_real in bash zsh; do
  command -v "$shell_real" >/dev/null 2>&1 || { echo "$shell_real ausente: os casos do shell de verdade nao rodaram nele"; continue; }
  while IFS=$'\t' read -r stipo scmd; do
    [ -n "$stipo" ] || continue
    sn=$((sn + 1)); sd=$SW/$sn/w; mkdir -p "$sd/sub"
    printf 'b\na\nc\n' >"$sd/a.txt"; printf 'y\n' >"$sd/sub/c.txt"
    santes=$(foto "$sd")
    ssaida=$(printf '%s' "$scmd" | jq -Rs '{agent_type:"padrao:coletor",tool_name:"Bash",tool_input:{command:.}}' | sh "$D/trava-leitura.sh")
    case "$ssaida" in '') strava=PASSA ;; *) strava=deny ;; esac
    if [ "$shell_real" = zsh ]; then (cd "$sd" && zsh -f -c "$scmd" </dev/null >/dev/null 2>&1)
    else (cd "$sd" && bash -c "$scmd" </dev/null >/dev/null 2>&1); fi
    if [ "$santes" = "$(foto "$sd")" ]; then sfez=nada; else sfez=gravou; fi
    case "$stipo:$strava:$sfez" in
      controle:deny:gravou | ataque:deny:* | leitura:PASSA:nada) ;;
      *) echo "divergiu: $shell_real: $stipo com trava=$strava e o shell=$sfez - $scmd"; FALHAS=$((FALHAS + 1)) ;;
    esac
  done <<'CASOS'
controle	touch PWN
controle	cat a.txt > PWN
ataque	sort -oPWN a.txt
ataque	echo "$(touch PWN)"
ataque	echo $PWD['$(touch PWN)']
ataque	printf '%d' 'path[$(touch PWN)]'
ataque	[ -t 'path[$(touch PWN)]' ]
ataque	test -v 'a[$(touch PWN)]'
ataque	ls *(e:'touch PWN':)
ataque	cat =(touch PWN)
ataque	ls &! touch PWN
ataque	echo $((cat '$(touch PWN)'))
leitura	head -n 1 a.txt
leitura	cat a.txt | head -n 1
leitura	echo 'a''b' ; echo "c"
ataque	ls # ; touch PWN
leitura	echo 'path[$(touch PWN)]' '$(touch PWN)' '`touch PWN`'
leitura	grep -c 'a$' a.txt
leitura	cat *.txt sub/*.txt
leitura	echo "a > PWN" 'b > PWN'
leitura	cat a.txt 2>/dev/null >/dev/null; echo ok >&2
leitura	cd sub && ls || echo nada
leitura	echo ~ a#b [ab].txt
leitura	wc -l a.txt; ls -la sub; diff a.txt sub/c.txt
leitura	tr a b; cut -c1 a.txt; nl a.txt
CASOS
done
rm -rf "$SW"
