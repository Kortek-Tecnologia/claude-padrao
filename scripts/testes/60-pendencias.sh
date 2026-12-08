# carregado pelo scripts/testar.sh (mesmo shell): cobrar-pergunta.sh: pendencia no fim do turno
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
We haven't committed yet.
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
I did not run the tests.
DIDN'T RUN IT.
Did not test the build.
I didn’t run it.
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

