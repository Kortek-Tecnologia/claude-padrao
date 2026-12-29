# carregado pelo scripts/testar.sh (mesmo shell): verificar.sh: verificação do projeto no fim do turno
# Sem PADRAO_VERIFICACAO, desligado ou fora do git, sai calado; árvore igual à da abertura ou à
# do último verde, não roda; mudou e falhou, exit 2 com a saída no stderr, até a 3ª falha da
# sessão, que manda avisar o usuário e desiste; sessão nova recomeça a contagem. Documentação e commit do
# que já foi verificado não contam como mudança; a mesma árvore não roda duas vezes (falhou ou
# não terminou); com outra verificação da sessão viva, não roda.
VR=$(mktemp -d)
VM=$(mktemp -d)
VH="$PWD/$D/verificar.sh"
git -C "$VR" init -q
git -C "$VR" config user.email t@t
git -C "$VR" config user.name t
printf 'a\n' >"$VR/a.txt"
git -C "$VR" add a.txt
git -C "$VR" commit -q -m base
# vfy SESSAO VERIFICACAO [inicio]: roda o hook no repositório de teste; deixa o código em $vc, o
# stdout em $vo e o stderr em $ve. Cada comando da verificação anota em $VM/rodou.
vfy() {
  vo=$(printf '{"session_id":"%s","hook_event_name":"Stop","stop_hook_active":false}\n' "$1" |
    CLAUDE_PROJECT_DIR="$VR" PADRAO_VERIFICACAO="$2" PADRAO_DESLIGAR="${VD:-}" sh "$VH" ${3:-} 2>"$VM/err")
  vc=$?
  ve=$(cat "$VM/err")
}
rodou() { [ -f "$VM/rodou" ]; }
zera() { rm -f "$VM/rodou"; }
ok="echo ok >>'$VM/rodou'"
ruim="echo quebrou && echo ruim >>'$VM/rodou' && false"
diverge() { echo "divergiu: verificar.sh: $1 (codigo $vc, stdout '$vo', stderr '${ve%%$nl*}')"; FALHAS=$((FALHAS + 1)); }
nl='
'

# sem a variável: nem estado no git
zera; vfy s1 ''
{ [ "$vc" = 0 ] && ! rodou && [ ! -d "$VR/.git/padrao-verificacao" ]; } || diverge "sem PADRAO_VERIFICACAO nao saiu calado"
# desligado
zera; VD=verificacao vfy s1 "$ok"
{ [ "$vc" = 0 ] && ! rodou; } || diverge "PADRAO_DESLIGAR=verificacao rodou"
# fora do git
VN=$(mktemp -d)
zera
vo=$(printf '{"session_id":"s1"}\n' | CLAUDE_PROJECT_DIR="$VN" PADRAO_VERIFICACAO="$ok" sh "$VH" 2>/dev/null); vc=$?
{ [ "$vc" = 0 ] && ! rodou; } || diverge "fora do git rodou"
# abertura grava a base, calada; turno sem mudança não roda
zera; vfy s1 "$ok" inicio
{ [ "$vc" = 0 ] && [ -z "$vo$ve" ] && [ -s "$VR/.git/padrao-verificacao/base.s1" ] && ! rodou; } || diverge "inicio nao gravou a base calado"
zera; vfy s1 "$ok"
{ [ "$vc" = 0 ] && ! rodou; } || diverge "arvore igual a da abertura rodou"
# mudou e passa: roda, grava o verde; de novo sem mudar, não roda
printf 'b\n' >>"$VR/a.txt"
zera; vfy s1 "$ok"
{ [ "$vc" = 0 ] && rodou && [ -s "$VR/.git/padrao-verificacao/verde" ]; } || diverge "arvore mudada e verde"
zera; vfy s1 "$ok"
{ [ "$vc" = 0 ] && ! rodou; } || diverge "arvore igual a do verde rodou"
# arquivo novo e mudança só no conteúdo dele também contam
printf 'x\n' >"$VR/novo.txt"
zera; vfy s1 "$ok"; rodou || diverge "arquivo novo nao rodou"
printf 'y\n' >>"$VR/novo.txt"
zera; vfy s1 "$ok"; rodou || diverge "conteudo do arquivo novo nao rodou"
# falha: exit 2 com a saída; para no primeiro comando que falha
printf 'c\n' >>"$VR/a.txt"
zera; vfy s1 "$ruim ; $ok"
{ [ "$vc" = 2 ] && [ "$(grep -c ruim "$VM/rodou")" = 1 ] && [ "$(grep -c ok "$VM/rodou")" = 0 ]; } || diverge "falha nao parou no primeiro comando"
case "$ve" in *"falhou em \`echo quebrou"*"tentativa 1 de 3"*quebrou*) ;; *) diverge "stderr sem o motivo e a saida" ;; esac
# a mesma árvore que falhou não roda de novo: o turno fecha calado e a conta não sobe
zera; vfy s1 "$ruim"
{ [ "$vc" = 0 ] && ! rodou && [ -z "$vo" ] && [ "$(cat "$VR/.git/padrao-verificacao/tentativas.s1")" = 1 ]; } || diverge "arvore que ja falhou rodou de novo"
printf 'c2\n' >>"$VR/a.txt"
zera; vfy s1 "$ruim"
[ "$vc" = 2 ] || diverge "segunda falha nao devolveu o turno"
printf 'c3\n' >>"$VR/a.txt"
zera; vfy s1 "$ruim"
{ [ "$vc" = 2 ] && case "$ve" in *"3 vezes"*"Avise o usuario"*) true ;; *) false ;; esac; } || diverge "terceira falha nao acordou o Claude com a desistencia"
printf 'c4\n' >>"$VR/a.txt"
zera; vfy s1 "$ruim"
{ [ "$vc" = 0 ] && ! rodou && [ -z "$vo" ]; } || diverge "depois de desistir rodou de novo"
# sessão nova recomeça; o verde zera as tentativas
zera; vfy s2 "$ruim"
[ "$vc" = 2 ] || diverge "sessao nova nao recomecou a contagem"
printf 'c5\n' >>"$VR/a.txt"
zera; vfy s2 "$ok"
{ [ "$vc" = 0 ] && rodou && [ ! -f "$VR/.git/padrao-verificacao/tentativas.s2" ]; } || diverge "verde nao zerou as tentativas"
# a base é da sessão: outra sessão que abre depois não esconde a mudança desta
zera; vfy s3 "$ok" inicio
printf 'd\n' >>"$VR/a.txt"
zera; vfy s4 "$ok" inicio
zera; vfy s3 "$ok"
rodou || diverge "a base de outra sessao escondeu a mudanca"
# o verde vale para a árvore de antes: o que muda enquanto a verificação roda (aqui, um arquivo
# que ela gera) roda mais uma vez, e só uma
printf 'e\n' >>"$VR/a.txt"
gera="echo g >'$VR/gerado.txt' && echo ok >>'$VM/rodou'"
zera; vfy s3 "$gera"; rodou || diverge "verificacao que gera arquivo nao rodou"
zera; vfy s3 "$gera"; rodou || diverge "o que mudou enquanto a verificacao rodava saiu como verificado"
zera; vfy s3 "$gera"
! rodou || diverge "o arquivo que a verificacao gerou a fez rodar pela terceira vez"
# comando que o sh não acha: falha como qualquer outra
printf 'f\n' >>"$VR/a.txt"
zera; vfy s5 "./nao-existe.ps1"
[ "$vc" = 2 ] || diverge "comando inexistente nao devolveu o turno"
# session_id com espaço depois dos dois pontos; sem a chave, o teto vale do mesmo jeito
sp() { vo=$(printf '%s\n' "$1" | CLAUDE_PROJECT_DIR="$VR" PADRAO_VERIFICACAO="$ruim" sh "$VH" 2>/dev/null); vc=$?; }
printf 'h\n' >>"$VR/a.txt"
sp '{"session_id": "s6", "hook_event_name": "Stop"}'
{ [ "$vc" = 2 ] && [ -f "$VR/.git/padrao-verificacao/tentativas.s6" ]; } || diverge "session_id com espaco nao foi lido"
for i in 1 2 3 4; do printf '%s\n' "$i" >>"$VR/a.txt"; sp '{"hook_event_name":"Stop"}'; done
[ "$vc" = 0 ] || diverge "sem session_id o teto de 3 nao valeu"
# documentação não é mudança: .md alterado e .md novo não rodam; código junto, roda
zera; vfy d1 "$ok" inicio
printf 'doc\n' >"$VR/LEIA.md"
mkdir -p "$VR/docs"
printf 'doc\n' >"$VR/docs/Guia.MD"
printf 'doc\n' >"$VR/docs/a.mdx"
printf 'doc\n' >"$VR/docs/b.rst"
printf 'doc\n' >"$VR/docs/c.adoc"
zera; vfy d1 "$ok"
{ [ "$vc" = 0 ] && ! rodou; } || diverge "mudanca so de documentacao rodou"
printf 'i\n' >>"$VR/a.txt"
zera; vfy d1 "$ok"; rodou || diverge "codigo junto da documentacao nao rodou"
# commit do que já foi verificado (arquivo alterado, novo e apagado) não roda de novo
printf 'x\n' >"$VR/outro.txt"
git -C "$VR" add -A 2>/dev/null
git -C "$VR" commit -q -m meio
zera; vfy c1 "$ok" inicio
printf 'j\n' >>"$VR/a.txt"
printf 'n\n' >"$VR/criado.txt"
rm -f "$VR/outro.txt"
zera; vfy c1 "$ok"; rodou || diverge "alterado, novo e apagado nao rodou"
git -C "$VR" add -A 2>/dev/null
git -C "$VR" commit -q -m trabalho
zera; vfy c1 "$ok"
{ [ "$vc" = 0 ] && ! rodou; } || diverge "commit do que ja foi verificado rodou de novo"
# arquivo apagado conta como mudança
rm -f "$VR/criado.txt"
zera; vfy c1 "$ok"; rodou || diverge "arquivo apagado nao rodou"
# renome verificado e depois commitado não roda de novo (o git não pode esconder o nome antigo)
mv "$VR/novo.txt" "$VR/renomeado.txt"
zera; vfy c1 "$ok"; rodou || diverge "renome nao rodou"
git -C "$VR" add -A 2>/dev/null
git -C "$VR" commit -q -m renome
zera; vfy c1 "$ok"
{ [ "$vc" = 0 ] && ! rodou; } || diverge "commit do renome ja verificado rodou de novo"
# sessão sem base (a chave entrou com ela aberta): o turno que edita e commita roda, e o
# seguinte que edita e commita também
printf 'r\n' >>"$VR/a.txt"
git -C "$VR" commit -q -a -m semb1
zera; vfy b1 "$ok"; rodou || diverge "sem base, o primeiro turno com commit nao rodou"
printf 'r2\n' >>"$VR/a.txt"
git -C "$VR" commit -q -a -m semb2
zera; vfy b1 "$ok"; rodou || diverge "sem base, o segundo turno com commit nao rodou"
zera; vfy b1 "$ok"
! rodou || diverge "sem base, a arvore igual rodou de novo"
# sessão na subpasta do repositório vê a mudança de fora dela
mkdir -p "$VR/sub"
printf 's\n' >"$VR/sub/s.txt"
VRAIZ=$VR
VR="$VRAIZ/sub"; zera; vfy p1 "$ok" inicio
printf 'k\n' >>"$VRAIZ/a.txt"
zera; vfy p1 "$ok"; rodou || diverge "da subpasta, a mudanca na raiz nao rodou"
zera; vfy p1 "$ok"
! rodou || diverge "da subpasta, a arvore igual rodou de novo"
printf 'k2\n' >>"$VRAIZ/a.txt"
zera; vfy p1 "$ok"; rodou || diverge "da subpasta, a segunda mudanca no mesmo arquivo da raiz nao rodou"
printf 'n\n' >"$VRAIZ/na-raiz.txt"
zera; vfy p1 "$ok"; rodou || diverge "da subpasta, o arquivo novo na raiz nao rodou"
VR=$VRAIZ
# verificação que não termina (o hook morre no meio, como no limite de 10 min): a mesma árvore
# não roda de novo, avisa uma vez e conta como tentativa
printf 'l\n' >>"$VR/a.txt"
morre="echo m >>'$VM/rodou' && kill -9 \$PPID"
zera; vfy m1 "$morre"
{ rodou && [ "$(sed -n 2p "$VR/.git/padrao-verificacao/tentada.m1")" = rodando ]; } || diverge "hook morto no meio nao deixou a tentativa anotada"
zera; vfy m1 "$ok"
{ [ "$vc" = 2 ] && ! rodou && case "$ve" in *"nao terminou"*"Avise o usuario"*) true ;; *) false ;; esac; } || diverge "verificacao que nao terminou rodou de novo ou nao avisou"
{ [ "$(cat "$VR/.git/padrao-verificacao/tentativas.m1")" = 1 ]; } || diverge "verificacao que nao terminou nao contou como tentativa"
zera; vfy m1 "$ok"
{ [ "$vc" = 0 ] && ! rodou && [ -z "$vo" ]; } || diverge "verificacao que nao terminou avisou duas vezes"
# a que não terminou e deixou arquivo na árvore também não roda no turno seguinte
printf 'l1\n' >>"$VR/a.txt"
zera; vfy m2 "echo sobra >'$VR/sobra.tmp' && $morre"
zera; vfy m2 "$ok"
{ [ "$vc" = 2 ] && ! rodou && case "$ve" in *"nao terminou"*) true ;; *) false ;; esac; } || diverge "a que nao terminou e deixou arquivo rodou de novo"
zera; vfy m2 "$ok"
{ [ "$vc" = 0 ] && ! rodou && [ -z "$vo" ]; } || diverge "a que deixou arquivo avisou duas vezes"
printf 'l2\n' >>"$VR/a.txt"
zera; vfy m1 "$ok"
{ [ "$vc" = 0 ] && rodou && [ ! -f "$VR/.git/padrao-verificacao/tentada.m1" ]; } || diverge "depois de mudar o codigo, a que nao terminou nao rodou"
# outra verificação da sessão ainda rodando (processo vivo, começou agora): não roda, não conta
# e deixa a marca; processo vivo de número reaproveitado (começou há mais que o timeout): não terminou
printf 'o\n' >>"$VR/a.txt"
printf 'x\nrodando\n%s\n%s\n' "$$" "$(date +%s)" >"$VR/.git/padrao-verificacao/tentada.v1"
zera; vfy v1 "$ok"
{ [ "$vc" = 0 ] && ! rodou && [ -z "$vo" ] && [ -e "$VR/.git/padrao-verificacao/outra.v1" ] && [ ! -e "$VR/.git/padrao-verificacao/tentativas.v1" ]; } || diverge "com outra verificacao viva, rodou ou contou"
printf 'x\nrodando\n%s\n1\n' "$$" >"$VR/.git/padrao-verificacao/tentada.v1"
zera; vfy v1 "$ok"
{ [ "$vc" = 2 ] && ! rodou && case "$ve" in *"nao terminou"*) true ;; *) false ;; esac; } || diverge "processo vivo mais velho que o timeout nao contou como nao terminou"
rm -f "$VR/.git/padrao-verificacao/tentada.v1" "$VR/.git/padrao-verificacao/outra.v1" "$VR/.git/padrao-verificacao/tentativas.v1"
# de verdade: o hook chamado de dentro da verificação (outro fim de turno da mesma sessão) não
# roda a segunda, e o número de processo anotado é o do hook que está rodando
printf '{"session_id":"v2"}\n' >"$VM/entrada"
printf 'echo fora >>"%s/rodou"\nCLAUDE_PROJECT_DIR="%s" PADRAO_VERIFICACAO="echo dentro >>%s/rodou" sh "%s" <"%s/entrada"\n' "$VM" "$VR" "$VM" "$VH" "$VM" >"$VM/dentro.sh"
zera; vfy v2 "sh '$VM/dentro.sh'"
{ [ "$vc" = 0 ] && [ "$(grep -c fora "$VM/rodou")" = 1 ] && [ "$(grep -c dentro "$VM/rodou")" = 0 ]; } || diverge "duas verificacoes da mesma sessao rodaram ao mesmo tempo"
# outro turno fechou enquanto ela rodava (a marca) e mudou o código: roda de novo no mesmo
# processo, e o fim de turno seguinte não roda
printf 'p\n' >>"$VR/a.txt"
printf '[ -e "%s/ja" ] || { : >"%s/ja"; echo meio >>"%s/a.txt"; : >"%s/.git/padrao-verificacao/outra.v3"; }\necho ok >>"%s/rodou"\n' "$VM" "$VM" "$VR" "$VR" "$VM" >"$VM/meio.sh"
zera; vfy v3 "sh '$VM/meio.sh'"
{ [ "$vc" = 0 ] && [ "$(grep -c ok "$VM/rodou")" = 2 ] && [ ! -e "$VR/.git/padrao-verificacao/outra.v3" ]; } || diverge "o que mudou com outro turno no meio nao rodou de novo no mesmo processo"
zera; vfy v3 "$ok"
! rodou || diverge "depois da segunda rodada no mesmo processo, rodou de novo"
# o código muda enquanto ela roda, sem outro fim de turno (sem a marca): o verde é o de antes, e
# o fim de turno seguinte roda
printf 'q\n' >>"$VR/a.txt"
zera; vfy v3 "echo sem-marca >>'$VR/a.txt' && echo ok >>'$VM/rodou'"
zera; vfy v3 "$ok"; rodou || diverge "edicao durante a verificacao, sem a marca, saiu como verificada"
# falha com a marca: acorda o Claude e não fica marca para a rodada seguinte
printf 'q2\n' >>"$VR/a.txt"
zera; vfy v3 ": >'$VR/.git/padrao-verificacao/outra.v3' && $ruim"
[ "$vc" = 2 ] || diverge "falha com a marca de outro turno nao acordou o Claude"
# o hooks.json: Stop com 1800 s, continue e em segundo plano; a base no SessionStart, com o clear
jq -e '[.hooks.Stop[].hooks[] | select(.command | test("verificar.sh\"$")) | select(.timeout == 1800 and .onFailure == "continue" and .asyncRewake == true)] | length == 1' hooks/hooks.json >/dev/null ||
  diverge "hooks.json sem o Stop da verificacao (1800 s, continue, asyncRewake)"
jq -e '[.hooks.SessionStart[] | select(.matcher | test("clear")) | .hooks[] | select(.command | test("verificar.sh\" inicio$"))] | length == 1' hooks/hooks.json >/dev/null ||
  diverge "hooks.json sem a base da verificacao no SessionStart"
rm -rf "$VR" "$VM" "$VN"
unset VR VM VN VH VD vo vc ve ok ruim gera morre VRAIZ
