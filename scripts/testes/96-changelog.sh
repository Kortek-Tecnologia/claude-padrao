# carregado pelo scripts/testar.sh (mesmo shell): CHANGELOG.md
# CHANGELOG.md: a versao do plugin.json tem a entrada dela (as releases saem desse arquivo).
# (o jq do Windows termina a linha em CRLF)
versao=$(jq -r .version .claude-plugin/plugin.json | tr -d '\r')
grep -q "^## $versao " CHANGELOG.md ||
  { echo "divergiu: CHANGELOG.md sem a entrada \"## $versao\" da versao do plugin.json"; FALHAS=$((FALHAS + 1)); }

