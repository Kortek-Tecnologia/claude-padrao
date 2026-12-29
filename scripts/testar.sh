#!/usr/bin/env bash
# Confere as decisões dos hooks do plugin. Cada caso é "esperado<TAB>entrada";
# PASSA = o hook fica calado. Sai 0 só se tudo conferir.
#
#   scripts/testar.sh            tudo
#   scripts/testar.sh 65 96      só os temas cujo arquivo começa por 65 ou 96 (no meio do
#                                trabalho; a rodada inteira, uma vez, antes de publicar)
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
command -v jq >/dev/null || { echo "jq ausente"; exit 1; }
D=scripts

FALHAS=0
# rodar HOOK MODO: MODO=cmd embrulha a linha em {tool_input:{command}}; MODO=ro, no Bash de um
# agente que só lê (padrao:coletor); MODO=raw usa a linha como está.
rodar() {
  local hook="$1" modo="$2" esperado entrada saida obtido
  while IFS=$'\t' read -r esperado entrada; do
    [ -n "$esperado" ] || continue
    if [ "$modo" = cmd ]; then
      saida=$(printf '%s' "$entrada" | jq -Rs '{tool_input:{command:.}}' | sh "$D/$hook")
    elif [ "$modo" = ro ]; then
      saida=$(printf '%s' "$entrada" | jq -Rs '{agent_type:"padrao:coletor",tool_name:"Bash",tool_input:{command:.}}' | sh "$D/$hook")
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

# Os temas pedidos saem dos argumentos antes de carregar: o arquivo de casos roda no mesmo
# shell e veria os argumentos do script.
TEMAS=" $* "
set --
if [ "$TEMAS" != "  " ]; then
  for t in $TEMAS; do
    ls "$D"/testes/"$t"-*.sh >/dev/null 2>&1 || { echo "nenhum tema comeca por $t"; exit 1; }
  done
fi
for f in "$D"/testes/*.sh; do
  if [ "$TEMAS" != "  " ]; then
    tema=${f##*/}
    # O 40 entra sempre: ele monta o PATH sem jq que o 60 e o 75 usam.
    case "$TEMAS 40 " in *" ${tema%%-*} "*) ;; *) continue ;; esac
  fi
  . "$f"
done
if [ "$FALHAS" -eq 0 ]; then
  if [ "$TEMAS" = "  " ]; then echo "hooks: todas as decisoes conferem"; else echo "hooks: conferem os temas$TEMAS(rodada parcial)"; fi
  exit 0
fi
echo "hooks: $FALHAS decisao(oes) divergente(s)"
exit 1
