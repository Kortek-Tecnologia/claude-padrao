# carregado pelo scripts/testar.sh (mesmo shell): trava de leitura: matcher do hooks.json, varias linhas e sandbox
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

