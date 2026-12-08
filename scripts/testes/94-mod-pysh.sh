# carregado pelo scripts/testar.sh (mesmo shell): mod da linha dos subagents e py.sh
# Linha dos subagents como mod: o hooks.json aponta um módulo que existe, e os testes dele
# passam onde há o Claude Code (os jobs do testar.sh no CI não têm: lá fica só a conferência do
# arquivo, e quem roda o `claude plugin test .` é o job `plugin`).
mod=$(jq -r '.modules // [] | join(" ")' hooks/hooks.json | tr -d '\r')
[ "$mod" = ./register.ts ] && [ -r hooks/register.ts ] && [ -r hooks/register.test.tsx ] ||
  { echo "divergiu: hooks.json sem o modulo da linha dos subagents (modules = '$mod')"; FALHAS=$((FALHAS + 1)); }
if command -v claude >/dev/null 2>&1; then
  claude plugin test . >/dev/null 2>&1 ||
    { echo "divergiu: testes do modulo: $(claude plugin test . 2>&1 | tail -n 6)"; FALHAS=$((FALHAS + 1)); }
fi

# py.sh: o atalho da Store (pasta WindowsApps) fica por último mesmo quando roda (abre o Python
# bem mais devagar que o instalado); sem outro interpretador, é ele.
PYT=$(mktemp -d); mkdir -p "$PYT/WindowsApps" "$PYT/bin"
printf '#!/bin/sh\necho store\n' >"$PYT/WindowsApps/python3"
printf '#!/bin/sh\necho instalado\n' >"$PYT/bin/python"
chmod +x "$PYT/WindowsApps/python3" "$PYT/bin/python"
SH=$(command -v sh)
[ "$(PATH="$PYT/WindowsApps:$PYT/bin" "$SH" "$D/py.sh" x.py 2>&1 | tr -d '\r')" = instalado ] ||
  { echo "divergiu: py.sh nao deixou o atalho da Store por ultimo"; FALHAS=$((FALHAS + 1)); }
[ "$(PATH="$PYT/WindowsApps" "$SH" "$D/py.sh" x.py 2>&1 | tr -d '\r')" = store ] ||
  { echo "divergiu: py.sh nao usou o atalho da Store quando so ha ele"; FALHAS=$((FALHAS + 1)); }
rm -rf "$PYT"

