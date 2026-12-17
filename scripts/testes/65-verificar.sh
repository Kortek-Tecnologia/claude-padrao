# carregado pelo scripts/testar.sh (mesmo shell): verificar.sh: verificação do projeto no fim do turno
# Sem PADRAO_VERIFICACAO, desligado ou fora do git, sai calado; árvore igual à da abertura ou à
# do último verde, não roda; mudou e falhou, exit 2 com a saída no stderr, até a 3ª falha da
# sessão, que solta com systemMessage; sessão nova recomeça a contagem.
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
zera; vfy s1 "$ruim"
[ "$vc" = 2 ] || diverge "segunda falha nao devolveu o turno"
zera; vfy s1 "$ruim"
{ [ "$vc" = 0 ] && case "$vo" in *systemMessage*"3 vezes"*) true ;; *) false ;; esac && printf '%s' "$vo" | jq -e . >/dev/null; } || diverge "terceira falha nao soltou com systemMessage valido"
zera; vfy s1 "$ruim"
{ [ "$vc" = 0 ] && ! rodou && [ -z "$vo" ]; } || diverge "depois de desistir rodou de novo"
# sessão nova recomeça; o verde zera as tentativas
zera; vfy s2 "$ruim"
[ "$vc" = 2 ] || diverge "sessao nova nao recomecou a contagem"
zera; vfy s2 "$ok"
{ [ "$vc" = 0 ] && rodou && [ ! -f "$VR/.git/padrao-verificacao/tentativas.s2" ]; } || diverge "verde nao zerou as tentativas"
# a base é da sessão: outra sessão que abre depois não esconde a mudança desta
zera; vfy s3 "$ok" inicio
printf 'd\n' >>"$VR/a.txt"
zera; vfy s4 "$ok" inicio
zera; vfy s3 "$ok"
rodou || diverge "a base de outra sessao escondeu a mudanca"
# o que a verificação gera fora do .gitignore não a faz rodar de novo
printf 'e\n' >>"$VR/a.txt"
gera="echo g >'$VR/gerado.txt' && echo ok >>'$VM/rodou'"
zera; vfy s3 "$gera"; rodou || diverge "verificacao que gera arquivo nao rodou"
zera; vfy s3 "$gera"
! rodou || diverge "o arquivo que a verificacao gerou a fez rodar de novo"
# comando que o sh não acha: falha como qualquer outra
printf 'f\n' >>"$VR/a.txt"
zera; vfy s5 "./nao-existe.ps1"
[ "$vc" = 2 ] || diverge "comando inexistente nao devolveu o turno"
# session_id com espaço depois dos dois pontos; sem a chave, o teto vale do mesmo jeito
sp() { vo=$(printf '%s\n' "$1" | CLAUDE_PROJECT_DIR="$VR" PADRAO_VERIFICACAO="$ruim" sh "$VH" 2>/dev/null); vc=$?; }
printf 'h\n' >>"$VR/a.txt"
sp '{"session_id": "s6", "hook_event_name": "Stop"}'
{ [ "$vc" = 2 ] && [ -f "$VR/.git/padrao-verificacao/tentativas.s6" ]; } || diverge "session_id com espaco nao foi lido"
for i in 1 2 3 4; do sp '{"hook_event_name":"Stop"}'; done
[ "$vc" = 0 ] || diverge "sem session_id o teto de 3 nao valeu"
# o hooks.json: Stop com 600 s e continue; a base no SessionStart, com o clear
jq -e '[.hooks.Stop[].hooks[] | select(.command | test("verificar.sh\"$")) | select(.timeout == 600 and .onFailure == "continue")] | length == 1' hooks/hooks.json >/dev/null ||
  diverge "hooks.json sem o Stop da verificacao (600 s, continue)"
jq -e '[.hooks.SessionStart[] | select(.matcher | test("clear")) | .hooks[] | select(.command | test("verificar.sh\" inicio$"))] | length == 1' hooks/hooks.json >/dev/null ||
  diverge "hooks.json sem a base da verificacao no SessionStart"
rm -rf "$VR" "$VM" "$VN"
unset VR VM VN VH VD vo vc ve ok ruim gera
