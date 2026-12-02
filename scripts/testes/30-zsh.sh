# carregado pelo scripts/testar.sh (mesmo shell): trava de leitura: zsh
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

