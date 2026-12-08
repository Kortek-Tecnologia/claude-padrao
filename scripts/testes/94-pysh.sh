# carregado pelo scripts/testar.sh (mesmo shell): py.sh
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

