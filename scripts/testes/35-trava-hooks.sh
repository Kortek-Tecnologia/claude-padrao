# carregado pelo scripts/testar.sh (mesmo shell): trava de leitura: matcher do hooks.json e a regra do Bash
# O matcher do hooks.json é quem chama a trava: ferramenta que executa, grava ou fala com fora
# tem de casar (fora dele a trava nem roda); as de leitura ficam de fora, para não abrir processo.
m_trava=$(jq -r '.hooks.PreToolUse[] | select(.hooks[0].command | contains("trava-leitura.sh")) | .matcher' hooks/hooks.json | tr -d '\r')
for f in Bash PowerShell Monitor Workflow CronCreate CronDelete RemoteTrigger EnterWorktree ExitWorktree SendMessage SendToProject SendToProjectContext PushNotification TaskStop DesignSync mcp__x__y; do
  printf '%s\n' "$f" | grep -qE "$m_trava" || { echo "divergiu: matcher da trava nao casa $f"; FALHAS=$((FALHAS + 1)); }
done
for f in Read Grep Glob Skill BashOutput; do
  printf '%s\n' "$f" | grep -qE "$m_trava" && { echo "divergiu: matcher da trava casa $f"; FALHAS=$((FALHAS + 1)); }
done

# O que passa: leitor da lista, sem nada para o shell expandir. Aspas simples levam qualquer
# texto; redirecionamento só o inofensivo, como palavra inteira.
rodar trava-leitura.sh ro <<'CASOS'
PASSA	git diff HEAD
PASSA	git diff --stat origin/main...HEAD 2>&1
PASSA	grep -rn "a|b" apps | head
PASSA	git log --oneline -5 >/dev/null
PASSA	ls >/dev/null; echo ok
PASSA	git log -1 2>/dev/null | head
PASSA	git -C sub log --oneline
PASSA	git --no-pager log --oneline -3
PASSA	git --no-pager -C sub diff HEAD
PASSA	git log -c -3 --oneline
PASSA	git diff -Oordem.txt
PASSA	git -C sub diff -c
PASSA	git grep -n --only-matching -e x
PASSA	git grep -n --extended-regexp -e a --or -e b
PASSA	git "log" --format='%an <%ae>' -3
PASSA	git show HEAD:x
PASSA	grep -n 'fim$' x
PASSA	grep -n '=>' x
PASSA	grep -c "<div>" x
PASSA	grep -E '((a|b))' x
PASSA	grep -n 'a\.b' x
PASSA	cat x 2>&1 | grep -c a; echo fim >&2
PASSA	cd src && ls
PASSA	cat a || echo falhou
PASSA	cat *.md | wc -l
PASSA	jq -r '.a[] | select(.b > 1) | "\(.c)"' x.json
PASSA	echo 'it''s' "a > b"
PASSA	head -n 20 "a b.txt"
PASSA	ls # so lista
PASSA	"ls" -la
CASOS

# O que é negado: comando fora da lista, git que grava ou executa, e toda forma que o shell
# expande ou redireciona. Os de `--output` e `-O` valem com aspas, que somem antes de rodar.
rodar trava-leitura.sh ro <<'CASOS'
deny	git commit -m x
deny	git add .
deny	git branch -D x
deny	git stash
deny	'git' commit -m x
deny	git diff --output=x
deny	git log --outp=saida
deny	git -C sub diff --outp=f
deny	git log -c --output=f
deny	git log "--output=f"
deny	git log '--output=f'
deny	git log --out\put=f
deny	git log $"--output=f"
deny	git diff --ext-diff
deny	git log -p --ext
deny	git -c core.fsmonitor=./evil status
deny	git "-c" core.pager=./evil log
deny	git -C sub -c core.pager=x log
deny	git --config-env=core.pager=X log
deny	git --git-dir=x log
deny	git --work-tree=x status
deny	git --namespace log commit -m x
deny	git --namespace=log commit -m x
deny	git -C sub --namespace log commit -m x
deny	git grep -O./evil x
deny	git grep --open-files-in-pager=./evil x
deny	git grep --op=./evil -e x
deny	git grep -nO./evil -e x
deny	git grep x -O./prog
deny	git grep "-O./evil" x
deny	touch f
deny	"tou"ch f
deny	./git log
deny	env git log
deny	command touch f
deny	time ls
deny	FOO=1 git diff
deny	bash -c "git diff"
deny	sh x.sh
deny	sort x
deny	sort -o saida x
deny	uniq x saida
deny	find . -name x
deny	sed -n 1,20p x
deny	sed --sandbox -n 1,20p x
deny	awk --sandbox '{print $1}' x
deny	rg -n foo src
deny	printf '%s\n' a
deny	test -v 'a[$(touch f)]'
deny	[ -f x ]
deny	echo x > f
deny	echo a>f
deny	echo "a > b" > f
deny	echo 'a' > f 'b'
deny	cat x >/dev/nullX
deny	cat x >/dev/null/../f
deny	cat x >&1saida
deny	cat x &>saida
deny	cat x 2>erro
deny	cat x 2>&1>f
deny	cat < x
deny	cat <<EOF
deny	jq . <<< "{}"
deny	cat $(touch f)
deny	cat "$(touch f)"
deny	echo `touch f`
deny	echo "`touch f`"
deny	echo $HOME
deny	echo "$HOME"
deny	echo ${x:-$(touch f)}
deny	echo $((1 + 1))
deny	echo $'a'
deny	cat x \2>&1; touch f
deny	cat x >/dev/null\; y; touch f
deny	(cd src && ls)
deny	{ ls; }
deny	ls & touch f
deny	ls &
deny	cat x |& sh
deny	cat x | sh
deny	cat x | xargs touch
deny	cat x; touch f
deny	cat x && touch f
deny	cat x || touch f
deny	ls 'a
CASOS

# Várias linhas: negado sempre (um comentário ou uma aspa numa linha esconderia o comando da
# de baixo). A quebra de linha no fim não conta; tab e quebra de linha no comando recusado
# não podem deixar a recusa com JSON inválido (senão não recusa).
trava() { printf '%s' "$1" | jq -Rs '{agent_type:"Explore",tool_name:"Bash",tool_input:{command:.}}' | sh "$D/trava-leitura.sh" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null; }
varias() { [ "$(trava "$2")" = "${1#PASSA}" ] || { echo "divergiu: trava-leitura.sh (varias linhas): esperado $1 - $(printf '%s' "$2" | tr '\n' '~')"; FALHAS=$((FALHAS + 1)); }; }
varias deny $'echo a # it\'s\ncat a; touch f'
varias deny $'ls\ntouch f'
varias deny $'# lista\nls -la'
varias deny $'grep -n \'a\nb\' x'
varias deny $'touch\ta'
varias deny $'cat a\r\ntouch f'
varias PASSA $'ls -la\n'
varias PASSA $'ls\t-la'

# Achados da revisão da 3.0.0: curinga fora de aspas no git (um arquivo chamado `-Obash` ou
# `--output=x` viraria opção), um PASSA por subcomando de leitura e a regra de opção sem negar
# a mais.
rodar trava-leitura.sh ro <<'CASOS'
deny	git grep foo *
deny	git diff HEAD~1 *
deny	git log -p [a-z]*
deny	git -C sub show HEAD:a?.txt
PASSA	git log --oneline -- '*.md'
PASSA	git grep -n 'a[0-9]*' -- src
PASSA	ls *.md; git status --short
PASSA	git status
PASSA	git blame -L 1,5 x
PASSA	git ls-files
PASSA	git ls-tree -r HEAD
PASSA	git rev-parse --show-toplevel
PASSA	git rev-list --count HEAD
PASSA	git cat-file -p HEAD
PASSA	git shortlog -sn HEAD
PASSA	git merge-base HEAD main
PASSA	git name-rev HEAD
PASSA	git describe --tags
PASSA	git log -p --no-ext-diff -1
PASSA	git ls-files --exclude-standard -o
PASSA	ls | wc -l
deny	git
deny	git -C sub
deny	git --no-pager
deny	cat x 2>&1x
CASOS
