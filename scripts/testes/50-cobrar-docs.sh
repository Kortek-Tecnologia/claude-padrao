# carregado pelo scripts/testar.sh (mesmo shell): cobrar-docs.sh: documentacao e revisao antes do commit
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
# separador tab ou quebra de linha entre as pecas (scripts/desligada.sh, o mesmo em todos os hooks que a usam)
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
