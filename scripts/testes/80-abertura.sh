# carregado pelo scripts/testar.sh (mesmo shell): conferir-padrao.sh: hook de abertura, carimbos e cópias do padrão
# Guarda do global: HOME e projeto falsos.
CASA=$(mktemp -d); PROJ=$(mktemp -d)
mkdir -p "$CASA/.claude" "$PROJ/.claude"
cp skills/aplicar/modelos/settings.json "$PROJ/.claude/settings.json"
cp skills/aplicar/modelos/settings.local.json "$PROJ/.claude/settings.local.json"
cp skills/aplicar/modelos/global.json "$CASA/.claude/settings.json"
cp statusline/statusline.py "$CASA/.claude/"
# o bloco e os docs gerados, com o carimbo do modelo; o CLAUDE.md em CRLF (checkout
# do Windows), com texto do projeto em volta e com prosa que cita o marcador antes
# do bloco não pode dar aviso falso
mkdir -p "$PROJ/docs/agente"
cp skills/aplicar/modelos/agente/padrao-*.md "$PROJ/docs/agente/"
{ printf '# Projeto\n\nO bloco do plugin fica entre `<!-- padrao:inicio` e `<!-- padrao:fim -->`.\n\n'
  cat skills/aplicar/modelos/claude-md.md; } | sed 's/$/\r/' >"$PROJ/CLAUDE.md"
mkdir -p "$CASA/.claude/skills/synced/x" "$CASA/.claude/skills/.trash/1-x/morning"
# o effort que o /effort salva no global não conta: o projeto vence ao abrir; a variável do
# Code Mode também não (o Claude Code a descarta dos settings de projeto: só liga do global)
jq '. + {effortLevel: "high", modelSettings: {"claude-opus-5-6": {effortLevel: "xhigh"}}, env: {CLAUDE_CODE_EXPERIMENTAL_CODE_MODE: "1"}}' "$CASA/.claude/settings.json" >"$CASA/s" && mv "$CASA/s" "$CASA/.claude/settings.json"
# o hook acusa estas três no ambiente do processo: quem as tem exportadas no shell veria
# "acusou um ambiente limpo" em todo teste daqui para baixo (os casos que as querem passam inline)
unset CLAUDE_CODE_EFFORT_LEVEL CLAUDE_CODE_SUBAGENT_MODEL_FORCE CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS
conferir() { printf '{}' | HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh"; }
# modelo ou campo de modelSettings que só o projeto tem não conta
jq '.modelSettings["claude-opus-5-6"].extra = 1 | .modelSettings["outro-modelo"] = {effortLevel: "high"}' "$PROJ/.claude/settings.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.json"
# chave do padrão repetida no settings.local.json com o MESMO valor não conta
jq '.model = "claude-opus-5-6[1m]" | .env.CLAUDE_CODE_SUBAGENT_MODEL = "sonnet"' "$PROJ/.claude/settings.local.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou um ambiente limpo: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# PADRAO_DESLIGAR: `abertura` cala tudo; `global` pula so o que mora no ~/.claude e deixa o
# projeto; peca desligada vira uma linha de aviso; sem a variavel nenhuma linha. Global sujo e projeto
# com a regra de deny ausente, os dois voltam ao estado anterior no fim.
cp "$CASA/.claude/settings.json" "$CASA/g.bak"; cp "$PROJ/.claude/settings.json" "$PROJ/p.bak"
jq '. + {foo: 1}' "$CASA/g.bak" >"$CASA/.claude/settings.json"
desl() { printf '{}' | PADRAO_DESLIGAR="$1" HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty'; }
case "$(conferir | jq -r .systemMessage)" in *"chaves fora do padrao: foo"*) ;; *) echo "divergiu: conferir-padrao nao acusou o global sujo"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(conferir | jq -r .systemMessage)" in *"PADRAO_DESLIGAR"*) echo "divergiu: conferir-padrao falou de PADRAO_DESLIGAR sem a variavel"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(desl abertura)" ] || { echo "divergiu: conferir-padrao falou com PADRAO_DESLIGAR=abertura: $(desl abertura)"; FALHAS=$((FALHAS + 1)); }
[ -z "$(desl $'docs\tabertura')" ] || { echo "divergiu: conferir-padrao falou com docs<TAB>abertura"; FALHAS=$((FALHAS + 1)); }
[ -z "$(desl $'docs\nabertura')" ] || { echo "divergiu: conferir-padrao falou com docs<NL>abertura"; FALHAS=$((FALHAS + 1)); }
case "$(desl $'compactacao\tdocs\nmodelo')" in *"desligado neste projeto (PADRAO_DESLIGAR): modelo, docs, compactacao"*) ;; *) echo "divergiu: conferir-padrao nao listou as pecas separadas por tab e quebra de linha: $(desl $'compactacao\tdocs\nmodelo')"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(desl 'docs, abertura')" ] || { echo "divergiu: conferir-padrao falou com 'docs, abertura'"; FALHAS=$((FALHAS + 1)); }
case "$(desl docs)" in *"chaves fora do padrao: foo"*"desligado neste projeto (PADRAO_DESLIGAR): docs"*) ;; *) echo "divergiu: conferir-padrao com PADRAO_DESLIGAR=docs: $(desl docs)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl revisao)" in *"desligado neste projeto (PADRAO_DESLIGAR): revisao"*) ;; *) echo "divergiu: conferir-padrao com PADRAO_DESLIGAR=revisao: $(desl revisao)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl 'revisao, docs')" in *"desligado neste projeto (PADRAO_DESLIGAR): docs, revisao"*) ;; *) echo "divergiu: conferir-padrao com 'revisao, docs': $(desl 'revisao, docs')"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl 'compactacao, docs  modelo')" in *"desligado neste projeto (PADRAO_DESLIGAR): modelo, docs, compactacao"*) ;; *) echo "divergiu: conferir-padrao nao listou as pecas na ordem da tabela"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl global)" in *"chaves fora do padrao"*) echo "divergiu: conferir-padrao acusou o global com PADRAO_DESLIGAR=global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl global)" in *"desligado neste projeto (PADRAO_DESLIGAR): global"*) ;; *) echo "divergiu: conferir-padrao sem a linha de desligado com global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl xyz,leitura)" in *"desligado neste projeto"*) echo "divergiu: conferir-padrao disse desligado sem peca valida"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$CASA/g.bak" "$CASA/.claude/settings.json"
jq 'del(.permissions)' "$PROJ/p.bak" >"$PROJ/.claude/settings.json"
case "$(desl global)" in *"permissions.deny do projeto sem Read(**/.env)"*"desligado neste projeto (PADRAO_DESLIGAR): global"*) ;; *) echo "divergiu: conferir-padrao com global desligado nao acusou o defeito do projeto"; FALHAS=$((FALHAS + 1)) ;; esac
# so as linhas novas, sem mais nada a avisar: a saida existe mesmo assim
cp "$PROJ/p.bak" "$PROJ/.claude/settings.json"
case "$(desl pendencias)" in "Configuracao do padrao neste projeto (informativo"*"- desligado neste projeto (PADRAO_DESLIGAR): pendencias"*) ;; *) echo "divergiu: conferir-padrao calou com so a peca desligada: $(desl pendencias)"; FALHAS=$((FALHAS + 1)) ;; esac
# só a nota: não é "fora do lugar" nem pede o aplicar (o Claude pediria o comando em toda sessão)
case "$(desl pendencias)" in *"fora do lugar"*) echo "divergiu: conferir-padrao tratou peca desligada como fora do lugar"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl pendencias)" in *"Rode /padrao:aplicar"*) echo "divergiu: conferir-padrao pediu o aplicar por peca desligada"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ambiente depois dos casos de PADRAO_DESLIGAR: $(conferir)"; FALHAS=$((FALHAS + 1)); }
rm -f "$CASA/g.bak" "$PROJ/p.bak"
# variaveis de env que furam a politica: so no ambiente do processo do hook (o env dos settings
# chega por la); com `env` que nao e objeto o relato segue; o projeto volta ao estado anterior
cp "$PROJ/.claude/settings.json" "$PROJ/bak.json"
amb() { printf '{}' | env "$@" HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty' | tr -d '\r'; }
case "$(amb CLAUDE_CODE_EFFORT_LEVEL=high)" in *"CLAUDE_CODE_EFFORT_LEVEL no ambiente da sessao"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_EFFORT_LEVEL no ambiente"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(amb CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1)" in *"CLAUDE_CODE_SUBAGENT_MODEL_FORCE no ambiente da sessao"*"poe todo subagent"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_SUBAGENT_MODEL_FORCE no ambiente"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(amb CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1)" in *"agent teams ligado (CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS no ambiente da sessao)"*) ;; *) echo "divergiu: conferir-padrao nao acusou os agent teams no ambiente"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(amb CLAUDE_CODE_SUBAGENT_MODEL_FORCE=0)" ] || { echo "divergiu: conferir-padrao acusou CLAUDE_CODE_SUBAGENT_MODEL_FORCE=0"; FALHAS=$((FALHAS + 1)); }
[ -z "$(amb CLAUDE_CODE_SUBAGENT_MODEL_FORCE=false)" ] || { echo "divergiu: conferir-padrao acusou CLAUDE_CODE_SUBAGENT_MODEL_FORCE=false"; FALHAS=$((FALHAS + 1)); }
[ -z "$(amb CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=0)" ] || { echo "divergiu: conferir-padrao acusou agent teams com valor 0"; FALHAS=$((FALHAS + 1)); }
# no settings (sem o ambiente) o hook nao as le: o Claude Code as entrega pelo ambiente
jq '.env.CLAUDE_CODE_EFFORT_LEVEL = "high"' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao leu CLAUDE_CODE_EFFORT_LEVEL do settings: $(conferir)"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/bak.json" "$PROJ/.claude/settings.json"
jq '.env = "x" | .extraKnownMarketplaces = "x" | .fallbackModel = []' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"fallbackModel em .claude/settings.json"*) ;; *) echo "divergiu: env que nao e objeto calou o hook"; FALHAS=$((FALHAS + 1)) ;; esac
# o jq nao pode morrer no meio: o que vem depois do env e do marketplace tem de sair
case "$saida" in *"atualizacao automatica do padrao desligada"*) ;; *) echo "divergiu: env ou extraKnownMarketplaces que nao e objeto cortou o relato"; FALHAS=$((FALHAS + 1)) ;; esac
# settings do projeto acima de 40 KB: o conteudo vai pela entrada padrao do jq, nao por --arg (no
# Windows a linha de comando passa de ~32 KB e o jq nem abria: a conferencia se calava). A regra
# com barra invertida, aspas, crase e `$` prova que o heredoc entrega o texto como esta.
jq --arg r 'Bash(echo $HOME \n \\ "q"`x` $(y) \u00e9)' '.fallbackModel = "x" | .permissions.allow = ([range(2000) | "Bash(comando-longo-numero-\(.):*)"] + [$r])' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
[ "$(wc -c <"$PROJ/.claude/settings.json")" -gt 40000 ] || { echo "divergiu: o settings grande do teste ficou abaixo de 40 KB"; FALHAS=$((FALHAS + 1)); }
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"fallbackModel em .claude/settings.json"*) ;; *) echo "divergiu: conferir-padrao calou com o settings do projeto acima de 40 KB: $saida"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$PROJ/bak.json" "$PROJ/.claude/settings.json"; rm "$PROJ/bak.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ambiente limpo depois dos casos de env: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# permissions.ask e outputStyle do modelo no settings.json do projeto: regra de ask que falta
# acusa (a que o projeto tem a mais, não); tudo presente cala; outputStyle ausente ou diferente
# acusa; o do settings.local.json é preferência pessoal e não acusa. O ask de push e merge mora
# no settings.local.json (o da sessão na nuvem não o leva): falta acusa, no do projeto também vale.
cp "$PROJ/.claude/settings.json" "$PROJ/ask.bak"; cp "$PROJ/.claude/settings.local.json" "$PROJ/ask-local.bak"
jq '.permissions.ask |= map(select(. != "Edit(~/.claude.json)"))' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do projeto sem Edit(~/.claude.json) (o padrao pergunta antes de editar o global e os settings e hooks do projeto)"*) ;; *) echo "divergiu: conferir-padrao nao acusou o ask ausente: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq 'del(.permissions.ask)' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do projeto sem Edit(~/.claude/settings.json), "*) ;; *) echo "divergiu: conferir-padrao nao acusou o projeto sem ask"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$PROJ/ask.bak" "$PROJ/.claude/settings.json"
jq '.permissions.ask -= ["Bash(git push *)"]' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do .claude/settings.local.json sem Bash(git push *) (o padrao pergunta antes de push e merge)"*) ;; *) echo "divergiu: conferir-padrao nao acusou o ask de push ausente: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.ask += ["Bash(git push *)"]' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ask de push que esta no projeto: $(conferir)"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/ask.bak" "$PROJ/.claude/settings.json"
jq 'del(.permissions)' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do .claude/settings.local.json sem Bash(git push *), Bash(gh pr merge *), Bash(gh api *merge*), PowerShell(git push *), PowerShell(gh pr merge *), PowerShell(gh api *merge*) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou o local sem ask: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.ask = "x"' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do .claude/settings.local.json sem Bash(git push *), "*) ;; *) echo "divergiu: ask que nao e lista no local calou o hook: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions = "x"' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do .claude/settings.local.json sem Bash(git push *), "*) ;; *) echo "divergiu: permissions que nao e objeto no local calou o hook: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
# hook confirmar-push no lugar da regra de push: cala só a de push e só da ferramenta que o matcher pega
sem_push() { jq --arg m "$1" --arg c "$2" '.permissions.ask -= ["Bash(git push *)", "PowerShell(git push *)"]
  | .hooks.PreToolUse = [{matcher: $m, hooks: [{type: "command", command: $c}]}]' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"; }
for m in 'Bash|PowerShell' '*' ''; do
  sem_push "$m" 'node .claude/hooks/confirmar-push.js'
  [ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o push com o hook confirmar-push (matcher '$m'): $(conferir)"; FALHAS=$((FALHAS + 1)); }
done
sem_push Bash 'node .claude/hooks/confirmar-push.js'
case "$(conferir | jq -r .systemMessage)" in *"settings.local.json sem PowerShell(git push *) (o padrao"*) ;; *) echo "divergiu: confirmar-push so no Bash calou o PowerShell: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
for m in Edit '('; do
  sem_push "$m" 'node .claude/hooks/confirmar-push.js'
  case "$(conferir | jq -r .systemMessage)" in *"settings.local.json sem Bash(git push *), PowerShell(git push *) (o padrao"*) ;; *) echo "divergiu: confirmar-push com matcher '$m' calou o push: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
done
sem_push Bash 'node .claude/hooks/outro.js'
case "$(conferir | jq -r .systemMessage)" in *"settings.local.json sem Bash(git push *), PowerShell(git push *) (o padrao"*) ;; *) echo "divergiu: outro hook calou o push: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
sem_push 'Bash|PowerShell' 'node .claude/hooks/confirmar-push.js'
jq 'del(.permissions)' "$PROJ/.claude/settings.local.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.local.json"
case "$(conferir | jq -r .systemMessage)" in *"settings.local.json sem Bash(gh pr merge *), Bash(gh api *merge*), PowerShell(gh pr merge *), PowerShell(gh api *merge*) (o padrao"*) ;; *) echo "divergiu: confirmar-push calou o merge: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
# o hook no settings.json do projeto vale igual
jq '.permissions.ask -= ["Bash(git push *)", "PowerShell(git push *)"]' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"
jq '.hooks.PreToolUse = [{matcher: "Bash|PowerShell", hooks: [{type: "command", command: "node .claude/hooks/confirmar-push.js"}]}]' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o push com o hook no projeto: $(conferir)"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/ask-local.bak" "$PROJ/.claude/settings.local.json"
jq '.permissions.ask += ["Bash(rm *)"]' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou ask a mais no projeto: $(conferir)"; FALHAS=$((FALHAS + 1)); }
jq 'del(.outputStyle)' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"outputStyle do projeto e '', o padrao e 'Concise'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o outputStyle ausente"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.outputStyle = "Explanatory"' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"outputStyle do projeto e 'Explanatory', o padrao e 'Concise'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o outputStyle diferente"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$PROJ/ask.bak" "$PROJ/.claude/settings.json"
jq '.outputStyle = "Explanatory"' "$PROJ/ask-local.bak" >"$PROJ/.claude/settings.local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou outputStyle so no settings.local.json: $(conferir)"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/ask-local.bak" "$PROJ/.claude/settings.local.json"; rm "$PROJ/ask.bak" "$PROJ/ask-local.bak"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ambiente limpo depois dos casos de ask: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# autoMode que o usuário decidiu manter fica no global (só vale lá): não é chave fora do padrão;
# deny e sandbox também não (valem para toda pasta); allow e ask, sim
cp "$CASA/.claude/settings.json" "$CASA/bak-global.json"
jq '. + {autoMode: {x: 1}, sandbox: {enabled: true}, permissions: {defaultMode: "auto", deny: ["Read(~/.ssh/**)"]}}' "$CASA/bak-global.json" >"$CASA/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou autoMode, sandbox ou deny no global: $(conferir)"; FALHAS=$((FALHAS + 1)); }
jq '. + {permissions: {deny: [], allow: ["Bash(x)"], ask: []}}' "$CASA/bak-global.json" >"$CASA/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"chaves fora do padrao: permissions.allow, permissions.ask"*) ;; *) echo "divergiu: conferir-padrao nao acusou allow e ask no global: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq '. + {model: "x", autoMode: {}}' "$CASA/bak-global.json" >"$CASA/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"chaves fora do padrao: model"*) ;; *) echo "divergiu: conferir-padrao nao listou so o model com autoMode no global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(conferir | jq -r .systemMessage)" in *"fora do padrao: "*autoMode*) echo "divergiu: conferir-padrao listou autoMode como fora do padrao"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$CASA/bak-global.json" "$CASA/.claude/settings.json"; rm "$CASA/bak-global.json"
jq '.fallbackModel = [] | .modelSettings["claude-sonnet-5-6"].effortLevel = "high" | .modelSettings["claude-opus-5-6"].autoCompactWindow = 200000 | del(.env.ANTHROPIC_DEFAULT_HAIKU_MODEL) | del(.extraKnownMarketplaces["claude-padrao"].autoUpdate) | del(.disableClaudeAiConnectors) | del(.env.CLAUDE_CODE_SUBAGENT_MODEL)' "$PROJ/.claude/settings.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.json"
# modelSettings com mais que effort já é configuração no global; outra variável de env também
jq '. + {model: "opus", fallbackModel: [], subagentStatusLine: {type: "command", command: "x"}, advisorModel: "fable"} | .modelSettings["claude-opus-5-6"].autoCompactWindow = 100000 | .env.OUTRA = "x"' "$CASA/.claude/settings.json" >"$CASA/s" && mv "$CASA/s" "$CASA/.claude/settings.json"
mkdir -p "$CASA/.claude/projects/$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')/memory" && touch "$CASA/.claude/projects/$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')/memory/MEMORY.md"
printf '# velha\n' >"$CASA/.claude/statusline.py"
mkdir -p "$CASA/.claude/skills/minha"
# marketplace com versão mais nova que a instalada
mkdir -p "$CASA/.claude/plugins/marketplaces/claude-padrao/.claude-plugin"
printf '{"version":"0.9.0"}' >"$CASA/.claude/plugins/marketplaces/claude-padrao/.claude-plugin/plugin.json"
# o settings.local.json vence o do projeto: modelo, effort e env do padrão com outro valor lá
jq '.fallbackModel = "x" | del(.syncClaudeAiPlugins) | .model = "sonnet" | .env.CLAUDE_CODE_SUBAGENT_MODEL = "opus" | .modelSettings = {"claude-opus-5-6": {effortLevel: "max"}}' "$PROJ/.claude/settings.local.json" >"$PROJ/s" &&
  mv "$PROJ/s" "$PROJ/.claude/settings.local.json"
# modelos antigos: bloco de outro carimbo, doc gerado antes do carimbo, doc ausente
sed 's/modelo [0-9][0-9.]*/modelo 0.9.0/' skills/aplicar/modelos/claude-md.md >"$PROJ/CLAUDE.md"
printf '<!-- gerado pelo plugin padrao (/padrao:aplicar); edite no plugin, não aqui -->\n' >"$PROJ/docs/agente/padrao-modelos.md"
rm "$PROJ/docs/agente/padrao-configuracao.md"
saida=$(conferir | jq -r .systemMessage)
for esperado in "bloco do padrao no CLAUDE.md ausente ou de outro modelo do padrao (tem '0.9.0'" "docs/agente/padrao-modelos.md ausente ou de outro modelo do padrao (tem 'nenhum'" "docs/agente/padrao-configuracao.md ausente ou de outro modelo" "chaves fora do padrao: advisorModel, fallbackModel, model, modelSettings, subagentStatusLine, env.OUTRA" "statusline.py ausente ou diferente" "fallbackModel em .claude/settings.local.json" "model em .claude/settings.local.json e 'sonnet' e vence o do projeto (o padrao e 'claude-opus-5-6[1m]')" "env.CLAUDE_CODE_SUBAGENT_MODEL em .claude/settings.local.json e 'opus'" "modelSettings[\"claude-opus-5-6\"].effortLevel em .claude/settings.local.json e 'max'" "fallbackModel em .claude/settings.json" "modelSettings[\"claude-sonnet-5-6\"].effortLevel do projeto e 'high', o padrao e 'medium'" "modelSettings[\"claude-opus-5-6\"].autoCompactWindow do projeto e '200000', o padrao e '400000'" "memoria deste projeto" "env.ANTHROPIC_DEFAULT_HAIKU_MODEL do projeto e ''" "env.CLAUDE_CODE_SUBAGENT_MODEL do projeto e ''" "atualizacao automatica do padrao desligada" "0.9.0 disponivel" "conectores MCP do claude.ai ligados" "plugins do app (claude.ai) sincronizados" "skills tem skills pessoais"; do
  case "$saida" in *"$esperado"*) ;; *) echo "divergiu: conferir-padrao nao acusou '$esperado'"; FALHAS=$((FALHAS + 1)) ;; esac
done
case "$saida" in *CLAUDE_CODE_EXPERIMENTAL_CODE_MODE*) echo "divergiu: conferir-padrao acusou a variavel do Code Mode no global"; FALHAS=$((FALHAS + 1)) ;; esac
# bloco de modelo MAIS NOVO que o do plugin da sessão: manda atualizar o plugin, não o aplicar
sed 's/modelo [0-9][0-9.]*/modelo 99.0.0/' skills/aplicar/modelos/claude-md.md >"$PROJ/CLAUDE.md"
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"CLAUDE.md e de um modelo mais novo ('99.0.0')"*) ;; *) echo "divergiu: conferir-padrao nao tratou o carimbo mais novo"; FALHAS=$((FALHAS + 1)) ;; esac
case "$saida" in *"CLAUDE.md ausente ou de outro modelo"*) echo "divergiu: carimbo mais novo tratado como antigo"; FALHAS=$((FALHAS + 1)) ;; esac
# projeto sem CLAUDE.md
rm "$PROJ/CLAUDE.md"
case "$(conferir | jq -r .systemMessage)" in *"bloco do padrao no CLAUDE.md ausente ou de outro modelo do padrao (tem 'nenhum'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o CLAUDE.md ausente"; FALHAS=$((FALHAS + 1)) ;; esac
# teto ausente no projeto: acusado com o valor vazio
jq 'del(.modelSettings["claude-opus-5-6"].autoCompactWindow)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"modelSettings[\"claude-opus-5-6\"].autoCompactWindow do projeto e '', o padrao e '400000'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto ausente"; FALHAS=$((FALHAS + 1)) ;; esac
# o teto vale também nos modelos fora do padrão que a sessão pode escolher (Fable, Mythos):
# projeto de antes dele, sem as duas chaves, é acusado
jq 'del(.modelSettings["claude-fable-5-2"]) | del(.modelSettings["claude-mythos-5-2"])' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
for m in claude-fable-5-2 claude-mythos-5-2; do
  case "$saida" in *"modelSettings[\"$m\"].autoCompactWindow do projeto e '', o padrao e '400000'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto ausente em $m"; FALHAS=$((FALHAS + 1)) ;; esac
done
# modelSettings do projeto que não é objeto: acusa campo a campo e NÃO cala os avisos seguintes
jq '.modelSettings = "x"' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"modelSettings[\"claude-sonnet-5-6\"].effortLevel do projeto e ''"*"chaves fora do padrao"*) ;; *) echo "divergiu: modelSettings que nao e objeto calou o hook"; FALHAS=$((FALHAS + 1)) ;; esac
# teto de effort: projeto de antes dele é acusado, modelo a modelo
jq 'del(.modelSettings[].maxEffortLevel)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
for par in claude-opus-5-6:max claude-sonnet-5-6:max claude-haiku-5-5:max; do
  case "$saida" in *"modelSettings[\"${par%:*}\"].maxEffortLevel do projeto e '', o padrao e '${par#*:}'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto de effort ausente em ${par%:*}"; FALHAS=$((FALHAS + 1)) ;; esac
done
# o teto high que as versões até a 4.6.0 gravavam é acusado, modelo a modelo
jq '.modelSettings[] |= (if has("maxEffortLevel") then .maxEffortLevel = "high" else . end)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
for m in claude-opus-5-6 claude-sonnet-5-6 claude-haiku-5-5; do
  case "$saida" in *"modelSettings[\"$m\"].maxEffortLevel do projeto e 'high', o padrao e 'max'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto high antigo em $m"; FALHAS=$((FALHAS + 1)) ;; esac
done
# sobras de modelo antigo: cada uma no aviso, no projeto e no local; modelo de fora da família, versão
# maior que a do modelo, teto solto em max e variável alheia não contam
jq '.modelSettings["claude-opus-5-5"] = {effortLevel: "medium"} | .modelSettings["claude-fable-5-1"] = {} | .maxEffortLevel = "high" | .alwaysThinkingEnabled = true | .env.MAX_THINKING_TOKENS = "1" | .env.CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING = "1" | .env.OUTRA = "1"' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
cp "$PROJ/.claude/settings.local.json" "$PROJ/l.bak"
jq '.env.CLAUDE_CODE_MAX_OUTPUT_TOKENS = "8000"' "$PROJ/l.bak" >"$PROJ/.claude/settings.local.json"
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *'sobras de modelo antigo em .claude/settings.json: modelSettings["claude-opus-5-5"], maxEffortLevel, alwaysThinkingEnabled, env.CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING, env.MAX_THINKING_TOKENS (tire'*) ;; *) echo "divergiu: conferir-padrao nao listou as sobras do projeto: $saida"; FALHAS=$((FALHAS + 1)) ;; esac
case "$saida" in *'sobras de modelo antigo em .claude/settings.local.json: env.CLAUDE_CODE_MAX_OUTPUT_TOKENS (tire'*) ;; *) echo "divergiu: conferir-padrao nao listou a sobra do local"; FALHAS=$((FALHAS + 1)) ;; esac
mv "$PROJ/l.bak" "$PROJ/.claude/settings.local.json"
jq '.modelSettings["claude-fable-5-1"] = {} | .modelSettings["claude-opus-99-0"] = {} | .maxEffortLevel = "max" | .env.OUTRA = "1"' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"sobras de modelo antigo"*) echo "divergiu: conferir-padrao acusou sobra onde nao ha"; FALHAS=$((FALHAS + 1)) ;; esac
# permissions.deny: as regras do modelo têm de estar no projeto; as que ele tem a mais (e o
# allow dele) não contam; faltando uma, ou a chave inteira, o aviso diz quais
jq '.permissions.deny += ["Read(./segredos/**)"] | .permissions.allow = ["WebSearch"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto"*) echo "divergiu: conferir-padrao acusou o deny completo"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.deny -= ["Read(**/.env)"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou a regra de deny ausente"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.deny -= ["PowerShell(git clean *)"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem PowerShell(git clean *) (o padrao nega a leitura de .env e das chaves do home e o git que descarta trabalho)"*) ;; *) echo "divergiu: conferir-padrao nao acusou o deny de git ausente: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.deny -= ["Read(~/.ssh/**)"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(~/.ssh/**) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou o deny das chaves do home"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.ask -= ["Edit(**/.claude/settings.json)"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do projeto sem Edit(**/.claude/settings.json) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou o ask dos settings do projeto"; FALHAS=$((FALHAS + 1)) ;; esac
jq 'del(.permissions)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env), Read(**/.env.local), Read(**/.env.*.local), Read(**/.env.production), Read(~/.ssh/**), Read(~/.aws/**), Bash(git * --hard*), "*) ;; *) echo "divergiu: conferir-padrao nao acusou o deny ausente"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions = "x"' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env), "*"chaves fora do padrao"*) ;; *) echo "divergiu: permissions que nao e objeto calou o hook"; FALHAS=$((FALHAS + 1)) ;; esac
rm -rf "$CASA" "$PROJ"

# Carimbo dos modelos: o hook de abertura compara só o `modelo X` da 1ª linha.
# Mudou o texto de um modelo: suba o carimbo dele para a versão do plugin e
# registre a soma aqui — sem isso, o projeto com o texto velho não é avisado.
while read -r arq carimbo soma; do
  tem_c=$(sed -n '1s/.*modelo \([0-9][0-9.]*\).*/\1/p' "skills/aplicar/modelos/$arq")
  tem_s=$(tail -n +2 "skills/aplicar/modelos/$arq" | cksum | cut -d' ' -f1)
  [ "$tem_c $tem_s" = "$carimbo $soma" ] ||
    { echo "divergiu: modelo $arq mudou (carimbo '$tem_c', soma $tem_s): suba o 'modelo X' da 1a linha e registre os dois em scripts/testes/80-abertura.sh"; FALHAS=$((FALHAS + 1)); }
done <<'CARIMBOS'
claude-md.md 4.11.0 1241222275
agente/padrao-modelos.md 4.9.0 1259087551
agente/padrao-configuracao.md 4.2.0 1890756850
CARIMBOS

# Este repositório usa o próprio padrão: as cópias seguem iguais aos modelos, e o hook de
# abertura, com um global limpo, fica calado nele (o settings.local.json é pessoal e fica fora do
# git: sem ele só podem sair os avisos dele, o do syncClaudeAiPlugins e o do ask de push e merge). O bloco mora em .claude/CLAUDE.md,
# porque a raiz do plugin não pode ter CLAUDE.md.
for doc in padrao-modelos.md padrao-configuracao.md; do
  cmp -s "skills/aplicar/modelos/agente/$doc" "docs/agente/$doc" ||
    { echo "divergiu: docs/agente/$doc difere do modelo: copie de skills/aplicar/modelos/agente/"; FALHAS=$((FALHAS + 1)); }
done
cmp -s skills/aplicar/modelos/settings.json .claude/settings.json ||
  { echo "divergiu: .claude/settings.json difere do modelo: copie de skills/aplicar/modelos/"; FALHAS=$((FALHAS + 1)); }
bloco=$(awk '/^<!-- padrao:inicio/ { d = 1 } d { print } /^<!-- padrao:fim -->/ { d = 0 }' .claude/CLAUDE.md)
[ "$bloco" = "$(cat skills/aplicar/modelos/claude-md.md)" ] ||
  { echo "divergiu: o bloco do padrao em .claude/CLAUDE.md difere de skills/aplicar/modelos/claude-md.md"; FALHAS=$((FALHAS + 1)); }
CASA=$(mktemp -d); mkdir -p "$CASA/.claude"
cp skills/aplicar/modelos/global.json "$CASA/.claude/settings.json"; cp statusline/statusline.py "$CASA/.claude/"
saida=$(printf '{}' | HOME="$CASA" CLAUDE_PROJECT_DIR="$PWD" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty' | tr -d '\r' |
  grep '^- ' | grep -v -e 'syncClaudeAiPlugins' -e 'permissions.ask do .claude/settings.local.json')
[ -z "$saida" ] || { echo "divergiu: o hook de abertura acusa este repositorio: $saida"; FALHAS=$((FALHAS + 1)); }
# projeto sem CLAUDE.md na raiz e sem o bloco no .claude/CLAUDE.md: acusado; com CLAUDE.md na
# raiz, é ele que vale
PROJ=$(mktemp -d); mkdir -p "$PROJ/.claude" "$PROJ/docs/agente"
cp skills/aplicar/modelos/settings.json skills/aplicar/modelos/settings.local.json "$PROJ/.claude/"
cp skills/aplicar/modelos/agente/padrao-*.md "$PROJ/docs/agente/"
printf '# Projeto\n' >"$PROJ/.claude/CLAUDE.md"
conf_proj() { printf '{}' | HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty'; }
case "$(conf_proj)" in *"bloco do padrao no CLAUDE.md ausente"*) ;; *) echo "divergiu: conferir-padrao nao acusou o .claude/CLAUDE.md sem o bloco"; FALHAS=$((FALHAS + 1)) ;; esac
cat skills/aplicar/modelos/claude-md.md >>"$PROJ/.claude/CLAUDE.md"
[ -z "$(conf_proj)" ] || { echo "divergiu: conferir-padrao acusou o bloco em .claude/CLAUDE.md: $(conf_proj)"; FALHAS=$((FALHAS + 1)); }
printf '# Raiz sem bloco\n' >"$PROJ/CLAUDE.md"
case "$(conf_proj)" in *"bloco do padrao no CLAUDE.md ausente"*) ;; *) echo "divergiu: conferir-padrao nao deu preferencia ao CLAUDE.md da raiz"; FALHAS=$((FALHAS + 1)) ;; esac
rm -rf "$CASA" "$PROJ"

# O SKILL.md do aplicar segue o mesmo teto do arrumar (volta inteiro depois da compactação);
# os destinos do plano e o que gravar no projeto moram em plano.md e projeto.md, que ele cita.
tam=$(wc -c <skills/aplicar/SKILL.md)
[ "$tam" -le 15000 ] || { echo "divergiu: skills/aplicar/SKILL.md com $tam bytes (teto 15000): mova texto para arquivo de apoio"; FALHAS=$((FALHAS + 1)); }
for apoio in plano.md projeto.md; do
  [ -s "skills/aplicar/$apoio" ] && grep -q "$apoio" skills/aplicar/SKILL.md ||
    { echo "divergiu: aplicar: $apoio ausente ou sem citacao"; FALHAS=$((FALHAS + 1)); }
done
