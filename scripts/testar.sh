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

for f in "$D"/testes/*.sh; do . "$f"; done
if [ "$FALHAS" -eq 0 ]; then
  echo "hooks: todas as decisoes conferem"
  exit 0
fi
echo "hooks: $FALHAS decisao(oes) divergente(s)"
exit 1
