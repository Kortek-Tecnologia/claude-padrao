# carregado pelo scripts/testar.sh (mesmo shell): inventario do global
# Inventário: do env global saem só os nomes (o JSON vai para o transcript); nome
# de segredo vai para o local, o que o modelo define é descartado, allow pergunta.
# Os opcionais: a variável do Code Mode fica no global (só vale lá) e o advisorModel
# vai para o settings.local.json do projeto. O deny e o sandbox ficam no global: valem para toda
# pasta.
# Path.home() lê HOME no Linux e USERPROFILE no Windows.
CASA=$(mktemp -d); mkdir -p "$CASA/.claude"
printf '%s' '{"env":{"GITHUB_TOKEN":"ghp_SEGREDO_DE_TESTE","MEU_MODO":"x9z_VALOR","ANTHROPIC_DEFAULT_HAIKU_MODEL":"claude-haiku-4-5","CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"1"},"advisorModel":"fable","sandbox":{"enabled":true},"permissions":{"allow":["Bash(rm:*)"],"deny":["Read(~/.ssh/**)"],"defaultMode":"default"}}' >"$CASA/.claude/settings.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SEGREDO_DE_TESTE* | *x9z_VALOR*) echo "divergiu: inventariar imprimiu valor do env"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[.settings_global[] | {(.chave): .destino}] | add
  | [."env.GITHUB_TOKEN" == "local", ."env.MEU_MODO" == "time", ."env.ANTHROPIC_DEFAULT_HAIKU_MODEL" == "padrao",
     ."permissions.allow" == "avaliar", ."permissions.defaultMode" == "global",
     ."permissions.deny" == "global", .sandbox == "global",
     ."env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE" == "global", .advisorModel == "local"] | all')
[ "$ok" = true ] || { echo "divergiu: inventariar: $(printf '%s' "$inv" | jq -c .settings_global)"; FALHAS=$((FALHAS + 1)); }
# sobras de modelo antigo no global: descartadas, em vez de migrar para o projeto
printf '%s' '{"maxEffortLevel":"high","alwaysThinkingEnabled":true,"env":{"MAX_THINKING_TOKENS":"1","CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING":"1","CLAUDE_CODE_MAX_OUTPUT_TOKENS":"8000"}}' >"$CASA/.claude/settings.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
ok=$(printf '%s' "$inv" | jq -r '[.settings_global[].destino] | length == 5 and all(. == "descartar")')
[ "$ok" = true ] || { echo "divergiu: inventariar (sobras de modelo antigo): $(printf '%s' "$inv" | jq -c .settings_global)"; FALHAS=$((FALHAS + 1)); }
# settings.json com BOM (editor do Windows) não pode contar como global vazio; a URL de MCP sai
# sem usuário, senha nem query
printf '\357\273\277{"model":"x"}' >"$CASA/.claude/settings.json"
printf '%s' '{"mcpServers":{"a":{"type":"http","url":"https://u:SENHA_DE_TESTE@mcp.exemplo.dev/sse?api_key=CHAVE_DE_TESTE"}}}' >"$CASA/.claude.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SENHA_DE_TESTE* | *CHAVE_DE_TESTE*) echo "divergiu: inventariar imprimiu credencial da URL do MCP"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[(.settings_global | map(.chave)) == ["model"], .mcp_user[0].url == "https://mcp.exemplo.dev/sse?(oculto)"] | all')
[ "$ok" = true ] || { echo "divergiu: inventariar (BOM ou URL do MCP): $(printf '%s' "$inv" | jq -c '[.settings_global, .mcp_user]')"; FALHAS=$((FALHAS + 1)); }
# segredo escrito em regra, hook, chave desconhecida e caminho de URL também não sai; o resto da
# regra segue reconhecível
cat >"$CASA/.claude/settings.json" <<'JSON'
{"permissions":{"allow":["Bash(curl -H \"Authorization: Bearer SEGREDO_NA_REGRA\" https://api.exemplo.dev:*)","Bash(npm run test:*)"]},
 "hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"sh x.sh --token=SEGREDO_NO_HOOK"}]}]},
 "apiKeyHelper":"echo sk-ant-SEGREDODETESTE1234567890"}
JSON
printf '%s' '{"mcpServers":{"a":{"type":"http","url":"https://h.exemplo.dev/s/CHAVE9NO9CAMINHO9abcdef1234/mcp"}}}' >"$CASA/.claude.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SEGREDO_NA_REGRA* | *SEGREDO_NO_HOOK* | *SEGREDODETESTE* | *CHAVE9NO9CAMINHO*) echo "divergiu: inventariar imprimiu segredo de regra, hook, chave ou caminho de URL"; FALHAS=$((FALHAS + 1)) ;; esac
case "$inv" in *'Bash(curl'*) ;; *) echo "divergiu: inventariar escondeu a regra com segredo inteira em vez do trecho"; FALHAS=$((FALHAS + 1)) ;; esac
case "$inv" in *'Bash(npm run test:*)'*) ;; *) echo "divergiu: inventariar alterou a regra sem segredo"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[.mcp_user[0].url == "https://h.exemplo.dev/s/(oculto)/mcp"] | all')
[ "$ok" = true ] || { echo "divergiu: inventariar (caminho da URL do MCP): $(printf '%s' "$inv" | jq -c .mcp_user)"; FALHAS=$((FALHAS + 1)); }
# env que não é objeto (settings inválido): o valor não sai, e o item vai para "avaliar"
printf '%s' '{"env":"SEGREDO_NO_ENV_TEXTO"}' >"$CASA/.claude/settings.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *SEGREDO_NO_ENV_TEXTO*) echo "divergiu: inventariar imprimiu o env que nao e objeto"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[.settings_global[] | select(.chave == "env") | .destino == "avaliar" and .valor == "(oculto)"] | any')
[ "$ok" = true ] || { echo "divergiu: inventariar (env que nao e objeto): $(printf '%s' "$inv" | jq -c .settings_global)"; FALHAS=$((FALHAS + 1)); }
# args do servidor MCP: o valor na palavra seguinte da opcao e o `--opcao=valor` saem ocultos; o resto fica legivel
printf '%s' '{"mcpServers":{"a":{"command":"npx","args":["-y","srv","--api-key","VALORSECRETO123"]},"b":{"command":"npx","args":["--token=ghp_AAAAAAAAAAAAAAAAAAAAAAAA"]},"c":{"command":"npx","args":["-y","srv"]}}}' >"$CASA/.claude.json"
inv=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/aplicar/inventariar.py --projeto "$(nativo "$CASA")")
case "$inv" in *VALORSECRETO123* | *ghp_AAAA*) echo "divergiu: inventariar imprimiu segredo dos args do MCP"; FALHAS=$((FALHAS + 1)) ;; esac
ok=$(printf '%s' "$inv" | jq -r '[(.mcp_user[] | select(.nome == "a") | .args | contains("--api-key (oculto)")), (.mcp_user[] | select(.nome == "c") | .args == "-y srv")] | all')
[ "$ok" = true ] || { echo "divergiu: inventariar (args do MCP): $(printf '%s' "$inv" | jq -c .mcp_user)"; FALHAS=$((FALHAS + 1)); }
rm -rf "$CASA"

