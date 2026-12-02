# carregado pelo scripts/testar.sh (mesmo shell): opcional.py: Code Mode e advisor
# Opcionais (scripts/opcional.py). Code Mode: a variável mora no settings global, o único em
# que vale; o resto do arquivo, a indentação e o fim de linha ficam como estavam. Advisor: o
# ID do Fable que o padrão fixa, no settings.local.json do projeto.
CASA=$(mktemp -d); PROJ=$(nativo "$(mktemp -d)"); mkdir -p "$CASA/.claude" "$PROJ/.claude"
GLOB="$CASA/.claude/settings.json"; LOC="$PROJ/.claude/settings.local.json"
opc() { HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" scripts/opcional.py "$@" 2>&1 | tr -d '\r'; }
tem() { case "$2" in *"$3"*) ;; *) echo "divergiu: opcional: $1: $2"; FALHAS=$((FALHAS + 1)) ;; esac; }
vale() { jq -e "$2" "$3" >/dev/null 2>&1 || { echo "divergiu: opcional: $1: $(cat "$3" 2>/dev/null)"; FALHAS=$((FALHAS + 1)); }; }
tem "estado sem settings" "$(opc code-mode)" "Code Mode: desligado"
[ ! -e "$GLOB" ] || { echo "divergiu: opcional: consultar o estado criou o settings global"; FALHAS=$((FALHAS + 1)); }
printf '{\r\n    "autoMemoryEnabled": false,\r\n    "env": {\r\n        "OUTRA": "x"\r\n    }\r\n}\r\n' >"$GLOB"
tem "ligar" "$(opc code-mode ligar)" "Code Mode: ligado"
vale "ligar preserva o resto" '.env == {OUTRA: "x", CLAUDE_CODE_EXPERIMENTAL_CODE_MODE: "1"} and .autoMemoryEnabled == false' "$GLOB"
# 7 linhas, 7 CRs (conta os bytes: no Windows o grep tira o CR antes de casar)
grep -q '^    "autoMemoryEnabled": false,' "$GLOB" && [ "$(tr -cd '\r' <"$GLOB" | wc -c)" -eq 7 ] ||
  { echo "divergiu: opcional: ligar mudou a indentacao ou o fim de linha do settings"; FALHAS=$((FALHAS + 1)); }
cp "$GLOB" "$CASA/antes"
tem "ligar de novo" "$(opc code-mode on)" "nada a gravar"
cmp -s "$GLOB" "$CASA/antes" || { echo "divergiu: opcional: ligar de novo regravou o settings"; FALHAS=$((FALHAS + 1)); }
tem "desligar" "$(opc code-mode desligar)" "Code Mode: desligado"
vale "desligar tira so a variavel" '.env == {OUTRA: "x"}' "$GLOB"
printf '{"env":{"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"0"},"statusLine":{"type":"command"}}' >"$GLOB"
tem "0 no global" "$(opc code-mode)" "desligado à força"
opc code-mode off >/dev/null
vale "env vazio sai junto" '(has("env") | not) and .statusLine.type == "command"' "$GLOB"
# JSON inválido: para com erro e não toca no arquivo
printf '{ quebrado' >"$GLOB"
tem "JSON invalido" "$(opc code-mode ligar)" "erro: ~/.claude/settings.json não é JSON válido"
[ "$(cat "$GLOB")" = '{ quebrado' ] || { echo "divergiu: opcional: mexeu em settings invalido"; FALHAS=$((FALHAS + 1)); }
HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" scripts/opcional.py code-mode ligar >/dev/null 2>&1 &&
  { echo "divergiu: opcional: JSON invalido saiu com 0"; FALHAS=$((FALHAS + 1)); }
tem "acao desconhecida" "$(opc code-mode talvez)" "erro: ação 'talvez' desconhecida"
rm -f "$GLOB"
fable=$(jq -r '.env.ANTHROPIC_DEFAULT_FABLE_MODEL' skills/aplicar/modelos/settings.json | tr -d '\r')
tem "advisor desligado" "$(opc advisor --projeto "$PROJ")" "Advisor neste projeto: desligado"
[ ! -e "$LOC" ] || { echo "divergiu: opcional: consultar o advisor criou o settings.local.json"; FALHAS=$((FALHAS + 1)); }
printf '{\n  "syncClaudeAiPlugins": false\n}\n' >"$LOC"
tem "advisor ligar" "$(opc advisor ligar --projeto "$PROJ")" "Advisor neste projeto: $fable · advisorModel em .claude/settings.local.json"
vale "advisor no local, com o resto" ".advisorModel == \"$fable\" and .syncClaudeAiPlugins == false" "$LOC"
tem "advisor desligar" "$(opc advisor desligar --projeto "$PROJ")" "Advisor neste projeto: desligado"
vale "advisor sai do local" '. == {syncClaudeAiPlugins: false}' "$LOC"
# ligar sobre outro valor já gravado: a mensagem diz que trocou
printf '{"advisorModel":"opus"}' >"$LOC"
tem "advisor ligar troca outro valor" "$(opc advisor ligar --projeto "$PROJ")" "trocado de \"opus\" para \"$fable\""
vale "advisor trocado grava o do padrao" ".advisorModel == \"$fable\"" "$LOC"
printf '{"syncClaudeAiPlugins":false}' >"$LOC"
# advisorModel no global (o /advisor grava lá): o estado diz de onde vem e avisa
printf '{"advisorModel":"opus"}' >"$GLOB"
saida=$(opc advisor --projeto "$PROJ")
tem "advisor pelo global" "$saida" "Advisor neste projeto: opus · advisorModel em ~/.claude/settings.json"
tem "aviso do global" "$saida" "aviso: ~/.claude/settings.json tem advisorModel"
# do home o script recusa: lá o settings.local.json seria global
tem "advisor no home" "$(opc advisor ligar --projeto "$(nativo "$CASA")")" "erro: o home não é projeto"
[ ! -e "$CASA/.claude/settings.local.json" ] || { echo "divergiu: opcional: gravou o advisor no home"; FALHAS=$((FALHAS + 1)); }
rm -rf "$CASA" "$PROJ"

