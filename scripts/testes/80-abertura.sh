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
jq '. + {effortLevel: "high", modelSettings: {"claude-opus-5-5": {effortLevel: "xhigh"}}, env: {CLAUDE_CODE_EXPERIMENTAL_CODE_MODE: "1"}}' "$CASA/.claude/settings.json" >"$CASA/s" && mv "$CASA/s" "$CASA/.claude/settings.json"
# o hook acusa estas três no ambiente do processo: quem as tem exportadas no shell veria
# "acusou um ambiente limpo" em todo teste daqui para baixo (os casos que as querem passam inline)
unset CLAUDE_CODE_EFFORT_LEVEL CLAUDE_CODE_SUBAGENT_MODEL_FORCE CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS
conferir() { printf '{}' | HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh"; }
# modelo ou campo de modelSettings que só o projeto tem não conta
jq '.modelSettings["claude-opus-5-5"].extra = 1 | .modelSettings["outro-modelo"] = {effortLevel: "high"}' "$PROJ/.claude/settings.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.json"
# chave do padrão repetida no settings.local.json com o MESMO valor não conta
jq '.model = "claude-opus-5-5[1m]" | .env.CLAUDE_CODE_SUBAGENT_MODEL = "sonnet"' "$PROJ/.claude/settings.local.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou um ambiente limpo: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# PADRAO_DESLIGAR: `abertura` cala tudo; `global` pula so o que mora no ~/.claude e deixa o
# projeto; peca desligada vira uma linha de aviso; valor que nao e peca vira outra (a trava de
# leitura nao se desliga); sem a variavel nenhuma das duas linhas. Global sujo e projeto
# com a regra de deny ausente, os dois voltam ao estado anterior no fim.
cp "$CASA/.claude/settings.json" "$CASA/g.bak"; cp "$PROJ/.claude/settings.json" "$PROJ/p.bak"
jq '. + {foo: 1}' "$CASA/g.bak" >"$CASA/.claude/settings.json"
desl() { printf '{}' | PADRAO_DESLIGAR="$1" HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty'; }
case "$(conferir | jq -r .systemMessage)" in *"chaves fora do padrao: foo"*) ;; *) echo "divergiu: conferir-padrao nao acusou o global sujo"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(conferir | jq -r .systemMessage)" in *"PADRAO_DESLIGAR"*) echo "divergiu: conferir-padrao falou de PADRAO_DESLIGAR sem a variavel"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(desl abertura)" ] || { echo "divergiu: conferir-padrao falou com PADRAO_DESLIGAR=abertura: $(desl abertura)"; FALHAS=$((FALHAS + 1)); }
[ -z "$(desl $'docs\tabertura')" ] || { echo "divergiu: conferir-padrao falou com docs<TAB>abertura"; FALHAS=$((FALHAS + 1)); }
[ -z "$(desl $'docs\nabertura')" ] || { echo "divergiu: conferir-padrao falou com docs<NL>abertura"; FALHAS=$((FALHAS + 1)); }
case "$(desl $'compactacao\tlinha\nmodelo')" in *"desligado neste projeto (PADRAO_DESLIGAR): modelo, compactacao, linha"*) ;; *) echo "divergiu: conferir-padrao nao listou as pecas separadas por tab e quebra de linha: $(desl $'compactacao\tlinha\nmodelo')"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(desl 'docs, abertura')" ] || { echo "divergiu: conferir-padrao falou com 'docs, abertura'"; FALHAS=$((FALHAS + 1)); }
case "$(desl docs)" in *"chaves fora do padrao: foo"*"desligado neste projeto (PADRAO_DESLIGAR): docs"*) ;; *) echo "divergiu: conferir-padrao com PADRAO_DESLIGAR=docs: $(desl docs)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl revisao)" in *"desligado neste projeto (PADRAO_DESLIGAR): revisao"*) ;; *) echo "divergiu: conferir-padrao com PADRAO_DESLIGAR=revisao: $(desl revisao)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl revisao)" in *"valor sem efeito"*) echo "divergiu: conferir-padrao tratou revisao como valor sem efeito"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl 'revisao, docs')" in *"desligado neste projeto (PADRAO_DESLIGAR): docs, revisao"*) ;; *) echo "divergiu: conferir-padrao com 'revisao, docs': $(desl 'revisao, docs')"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl 'compactacao, linha  modelo')" in *"desligado neste projeto (PADRAO_DESLIGAR): modelo, compactacao, linha"*) ;; *) echo "divergiu: conferir-padrao nao listou as pecas na ordem da tabela"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl global)" in *"chaves fora do padrao"*) echo "divergiu: conferir-padrao acusou o global com PADRAO_DESLIGAR=global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl global)" in *"desligado neste projeto (PADRAO_DESLIGAR): global"*) ;; *) echo "divergiu: conferir-padrao sem a linha de desligado com global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl xyz,leitura)" in *"PADRAO_DESLIGAR tem valor sem efeito: xyz, leitura (a trava de leitura nao se desliga)"*) ;; *) echo "divergiu: conferir-padrao com xyz,leitura: $(desl xyz,leitura)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl xyz,leitura)" in *"desligado neste projeto"*) echo "divergiu: conferir-padrao disse desligado sem peca valida"; FALHAS=$((FALHAS + 1)) ;; esac
# o valor sem efeito vem de fora e vai para o modelo: so a 1a linha, 20 caracteres por valor, 6 valores
case "$(desl "xyz
- falso achado")" in *"falso achado"*) echo "divergiu: conferir-padrao deixou passar a 2a linha do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl "xyz
- falso achado")" in *"valor sem efeito: xyz"*) ;; *) echo "divergiu: conferir-padrao perdeu a 1a linha do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl aaaaaaaaaaaaaaaaaaaaZZZ)" in *"sem efeito: aaaaaaaaaaaaaaaaaaaa"*) ;; *) echo "divergiu: conferir-padrao perdeu o valor longo do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl aaaaaaaaaaaaaaaaaaaaZZZ)" in *ZZZ*) echo "divergiu: conferir-padrao deixou passar mais de 20 caracteres num valor do PADRAO_DESLIGAR"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl a1,a2,a3,a4,a5,a6,a7,a8)" in *"sem efeito: a1, a2, a3, a4, a5, a6, ..."*) ;; *) echo "divergiu: conferir-padrao nao limitou os valores sem efeito: $(desl a1,a2,a3,a4,a5,a6,a7,a8)"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl a1,a2,a3,a4,a5,a6,a7,a8)" in *a7*) echo "divergiu: conferir-padrao listou mais de 6 valores sem efeito"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(desl xyz)" in *"valor sem efeito: xyz"*"nao se desliga"*) echo "divergiu: conferir-padrao falou da trava sem leitura na lista"; FALHAS=$((FALHAS + 1)) ;; esac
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
# PADRAO_MODELO_*: nota (nao achado) com os papeis que trocam o padrao, na ordem plano, execucao,
# revisao, coleta; valor igual ao padrao nao gera linha; valor invalido gera a linha "sem efeito";
# `abertura` cala; sem as variaveis, nenhuma linha.
papeis_c() { printf '{}' | env "$@" HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r '.systemMessage // empty' | tr -d '\r'; }
case "$(papeis_c PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_EXECUCAO=opus)" in
  "Configuracao do padrao neste projeto (informativo"*"- modelo por papel neste projeto (PADRAO_MODELO_*): execucao=opus, coleta=sonnet") ;;
  *) echo "divergiu: conferir-padrao com dois papeis fora do padrao: $(papeis_c PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_EXECUCAO=opus)"; FALHAS=$((FALHAS + 1)) ;;
esac
case "$(papeis_c PADRAO_MODELO_PLANO=haiku PADRAO_MODELO_REVISAO=opus PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_EXECUCAO=opus)" in
  *"(PADRAO_MODELO_*): plano=haiku, execucao=opus, revisao=opus, coleta=sonnet") ;;
  *) echo "divergiu: conferir-padrao nao pos os quatro papeis na ordem"; FALHAS=$((FALHAS + 1)) ;;
esac
[ -z "$(papeis_c PADRAO_MODELO_PLANO=opus PADRAO_MODELO_EXECUCAO=sonnet PADRAO_MODELO_REVISAO=sonnet PADRAO_MODELO_COLETA=haiku)" ] ||
  { echo "divergiu: conferir-padrao falou de papel igual ao padrao: $(papeis_c PADRAO_MODELO_COLETA=haiku)"; FALHAS=$((FALHAS + 1)); }
[ -z "$(papeis_c PADRAO_MODELO_COLETA= PADRAO_MODELO_PLANO=)" ] || { echo "divergiu: conferir-padrao falou de variavel vazia"; FALHAS=$((FALHAS + 1)); }
case "$(papeis_c PADRAO_MODELO_COLETA=fable)" in
  *"- PADRAO_MODELO_COLETA=fable sem efeito (vale haiku, sonnet ou opus): fica haiku") ;;
  *) echo "divergiu: conferir-padrao sem a linha de valor invalido: $(papeis_c PADRAO_MODELO_COLETA=fable)"; FALHAS=$((FALHAS + 1)) ;;
esac
case "$(papeis_c PADRAO_MODELO_COLETA=fable PADRAO_MODELO_PLANO=Opus PADRAO_MODELO_REVISAO=opus)" in
  *"modelo por papel neste projeto (PADRAO_MODELO_*): revisao=opus"*"- PADRAO_MODELO_PLANO=Opus sem efeito (vale haiku, sonnet ou opus): fica opus"*"- PADRAO_MODELO_COLETA=fable sem efeito"*) ;;
  *) echo "divergiu: conferir-padrao com validos e invalidos juntos"; FALHAS=$((FALHAS + 1)) ;;
esac
# valor de fora: so a 1a linha e no maximo 40 caracteres
longo=$(printf 'x%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50)
case "$(papeis_c "PADRAO_MODELO_COLETA=${longo}ZZZ")" in
  *"PADRAO_MODELO_COLETA=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx sem efeito"*) ;;
  *) echo "divergiu: conferir-padrao nao cortou o valor em 40 caracteres: $(papeis_c "PADRAO_MODELO_COLETA=${longo}ZZZ")"; FALHAS=$((FALHAS + 1)) ;;
esac
case "$(papeis_c "PADRAO_MODELO_COLETA=${longo}ZZZ")" in *ZZZ*) echo "divergiu: conferir-padrao deixou passar mais de 40 caracteres"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(papeis_c "PADRAO_MODELO_COLETA=ruim
- falso achado")" in *"falso achado"*) echo "divergiu: conferir-padrao deixou passar a 2a linha do valor"; FALHAS=$((FALHAS + 1)) ;; esac
# so nota: nao e "fora do lugar" e nao pede o aplicar
for v in PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_COLETA=fable; do
  case "$(papeis_c "$v")" in *"fora do lugar"* | *"Rode /padrao:aplicar"*) echo "divergiu: conferir-padrao tratou $v como fora do lugar"; FALHAS=$((FALHAS + 1)) ;; esac
done
# `abertura` cala as notas; outra peca desligada nao
[ -z "$(papeis_c PADRAO_DESLIGAR=abertura PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_PLANO=fable)" ] ||
  { echo "divergiu: conferir-padrao falou de PADRAO_MODELO_* com abertura desligada"; FALHAS=$((FALHAS + 1)); }
case "$(papeis_c PADRAO_DESLIGAR=docs PADRAO_MODELO_COLETA=sonnet)" in
  *"desligado neste projeto (PADRAO_DESLIGAR): docs"*"modelo por papel neste projeto (PADRAO_MODELO_*): coleta=sonnet") ;;
  *) echo "divergiu: conferir-padrao com docs desligado e papel trocado: $(papeis_c PADRAO_DESLIGAR=docs PADRAO_MODELO_COLETA=sonnet)"; FALHAS=$((FALHAS + 1)) ;;
esac
# `modelo` desligado: a trava nao age, entao a abertura nao anuncia PADRAO_MODELO_* (nem o "sem efeito"),
# e segue listando a peca desligada
saida_m=$(papeis_c PADRAO_DESLIGAR=modelo PADRAO_MODELO_COLETA=sonnet PADRAO_MODELO_PLANO=fable)
case "$saida_m" in
  *"modelo por papel"* | *"sem efeito"*) echo "divergiu: conferir-padrao anunciou PADRAO_MODELO_* com modelo desligado: $saida_m"; FALHAS=$((FALHAS + 1)) ;;
esac
case "$saida_m" in
  *"desligado neste projeto (PADRAO_DESLIGAR): modelo"*) ;;
  *) echo "divergiu: conferir-padrao sem a linha de desligado com modelo: $saida_m"; FALHAS=$((FALHAS + 1)) ;;
esac
# sem jq o script segue calado
[ -z "$(printf '{}' | PADRAO_MODELO_COLETA=sonnet HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" PATH="$SEMJQ_PATH" sh "$D/conferir-padrao.sh")" ] ||
  { echo "divergiu: conferir-padrao falou sem jq com PADRAO_MODELO_COLETA"; FALHAS=$((FALHAS + 1)); }
# variaveis de env que furam a politica: nos settings (arquivo nomeado), no ambiente do
# processo, nos dois (uma linha so) e com `env` que nao e objeto; o projeto volta ao estado anterior
cp "$PROJ/.claude/settings.json" "$PROJ/bak.json"; cp "$PROJ/.claude/settings.local.json" "$PROJ/bak-local.json"
jq '.env.CLAUDE_CODE_EFFORT_LEVEL = "high" | .env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE = "1"' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
case "$saida" in *"env.CLAUDE_CODE_EFFORT_LEVEL em .claude/settings.json vence o effort"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_EFFORT_LEVEL no settings do projeto"; FALHAS=$((FALHAS + 1)) ;; esac
case "$saida" in *"env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE em .claude/settings.json poe todo subagent"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_SUBAGENT_MODEL_FORCE no settings do projeto"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE = "0"' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou CLAUDE_CODE_SUBAGENT_MODEL_FORCE=0"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/bak.json" "$PROJ/.claude/settings.json"
jq '.env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1"' "$PROJ/bak-local.json" >"$PROJ/.claude/settings.local.json"
case "$(conferir | jq -r .systemMessage)" in *"agent teams ligado (env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS em .claude/settings.local.json)"*) ;; *) echo "divergiu: conferir-padrao nao acusou os agent teams no settings.local.json"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "0"' "$PROJ/bak-local.json" >"$PROJ/.claude/settings.local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou agent teams com valor 0"; FALHAS=$((FALHAS + 1)); }
cp "$PROJ/bak-local.json" "$PROJ/.claude/settings.local.json"
saida=$(printf '{}' | CLAUDE_CODE_EFFORT_LEVEL=high HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r .systemMessage)
case "$saida" in *"CLAUDE_CODE_EFFORT_LEVEL no ambiente da sessao"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_EFFORT_LEVEL no ambiente"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.env.CLAUDE_CODE_EFFORT_LEVEL = "high"' "$PROJ/bak.json" >"$PROJ/.claude/settings.json"
saida=$(printf '{}' | CLAUDE_CODE_EFFORT_LEVEL=high HOME="$CASA" CLAUDE_PROJECT_DIR="$PROJ" sh "$D/conferir-padrao.sh" | jq -r .systemMessage)
case "$saida" in *"env.CLAUDE_CODE_EFFORT_LEVEL em .claude/settings.json"*) ;; *) echo "divergiu: conferir-padrao nao acusou CLAUDE_CODE_EFFORT_LEVEL no settings com a variavel no ambiente"; FALHAS=$((FALHAS + 1)) ;; esac
case "$saida" in *"no ambiente da sessao"*) echo "divergiu: conferir-padrao repetiu CLAUDE_CODE_EFFORT_LEVEL que o settings ja acusou"; FALHAS=$((FALHAS + 1)) ;; esac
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
cp "$PROJ/bak.json" "$PROJ/.claude/settings.json"; rm "$PROJ/bak.json" "$PROJ/bak-local.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou o ambiente limpo depois dos casos de env: $(conferir)"; FALHAS=$((FALHAS + 1)); }
# permissions.ask e outputStyle do modelo no settings.json do projeto: regra de ask que falta
# acusa (a que o projeto tem a mais, não); tudo presente cala; outputStyle ausente ou diferente
# acusa; o do settings.local.json é preferência pessoal e não acusa.
cp "$PROJ/.claude/settings.json" "$PROJ/ask.bak"; cp "$PROJ/.claude/settings.local.json" "$PROJ/ask-local.bak"
jq '.permissions.ask |= map(select(. != "Bash(git push *)" and . != "Edit(~/.claude.json)"))' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do projeto sem Bash(git push *), Edit(~/.claude.json) (o padrao pergunta"*) ;; *) echo "divergiu: conferir-padrao nao acusou o ask ausente: $(conferir)"; FALHAS=$((FALHAS + 1)) ;; esac
jq 'del(.permissions.ask)' "$PROJ/ask.bak" >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.ask do projeto sem Bash(git push *), "*) ;; *) echo "divergiu: conferir-padrao nao acusou o projeto sem ask"; FALHAS=$((FALHAS + 1)) ;; esac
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
# autoMode que o usuário decidiu manter fica no global (só vale lá): não é chave fora do padrão
cp "$CASA/.claude/settings.json" "$CASA/bak-global.json"
jq '. + {autoMode: {x: 1}}' "$CASA/bak-global.json" >"$CASA/.claude/settings.json"
[ -z "$(conferir)" ] || { echo "divergiu: conferir-padrao acusou autoMode no global: $(conferir)"; FALHAS=$((FALHAS + 1)); }
jq '. + {model: "x", autoMode: {}}' "$CASA/bak-global.json" >"$CASA/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"chaves fora do padrao: model"*) ;; *) echo "divergiu: conferir-padrao nao listou so o model com autoMode no global"; FALHAS=$((FALHAS + 1)) ;; esac
case "$(conferir | jq -r .systemMessage)" in *"fora do padrao: "*autoMode*) echo "divergiu: conferir-padrao listou autoMode como fora do padrao"; FALHAS=$((FALHAS + 1)) ;; esac
cp "$CASA/bak-global.json" "$CASA/.claude/settings.json"; rm "$CASA/bak-global.json"
jq '.fallbackModel = [] | .modelSettings["claude-sonnet-5-5"].effortLevel = "high" | .modelSettings["claude-opus-5-5"].autoCompactWindow = 200000 | del(.env.ANTHROPIC_DEFAULT_HAIKU_MODEL) | del(.extraKnownMarketplaces["claude-padrao"].autoUpdate) | del(.disableClaudeAiConnectors) | del(.env.CLAUDE_CODE_SUBAGENT_MODEL) | .env.CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING = "1"' "$PROJ/.claude/settings.json" >"$PROJ/s" && mv "$PROJ/s" "$PROJ/.claude/settings.json"
# modelSettings com mais que effort já é configuração no global; outra variável de env e o
# advisorModel (o /advisor grava lá) também
jq '. + {model: "opus", fallbackModel: [], subagentStatusLine: {type: "command", command: "x"}, advisorModel: "fable"} | .modelSettings["claude-opus-5-5"].autoCompactWindow = 100000 | .env.OUTRA = "x"' "$CASA/.claude/settings.json" >"$CASA/s" && mv "$CASA/s" "$CASA/.claude/settings.json"
mkdir -p "$CASA/.claude/projects/$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')/memory" && touch "$CASA/.claude/projects/$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')/memory/MEMORY.md"
printf '# velha\n' >"$CASA/.claude/statusline.py"
# a linha dos subagents vem do mod do plugin: a chave no global (obsoleta) e a cópia antiga do script são sobra
: >"$CASA/.claude/subagent-statusline.py"
mkdir -p "$CASA/.claude/skills/minha"
# marketplace com versão mais nova que a instalada
mkdir -p "$CASA/.claude/plugins/marketplaces/claude-padrao/.claude-plugin"
printf '{"version":"0.9.0"}' >"$CASA/.claude/plugins/marketplaces/claude-padrao/.claude-plugin/plugin.json"
# o settings.local.json vence o do projeto: modelo, effort e env do padrão com outro valor lá
jq '.fallbackModel = "x" | del(.syncClaudeAiPlugins) | .model = "sonnet" | .env.CLAUDE_CODE_SUBAGENT_MODEL = "opus" | .modelSettings = {"claude-opus-5-5": {effortLevel: "max"}}' "$PROJ/.claude/settings.local.json" >"$PROJ/s" &&
  mv "$PROJ/s" "$PROJ/.claude/settings.local.json"
# modelos antigos: bloco de outro carimbo, doc gerado antes do carimbo, doc ausente
sed 's/modelo [0-9][0-9.]*/modelo 0.9.0/' skills/aplicar/modelos/claude-md.md >"$PROJ/CLAUDE.md"
printf '<!-- gerado pelo plugin padrao (/padrao:aplicar); edite no plugin, não aqui -->\n' >"$PROJ/docs/agente/padrao-modelos.md"
rm "$PROJ/docs/agente/padrao-configuracao.md"
saida=$(conferir | jq -r .systemMessage)
for esperado in "bloco do padrao no CLAUDE.md ausente ou de outro modelo do padrao (tem '0.9.0'" "docs/agente/padrao-modelos.md ausente ou de outro modelo do padrao (tem 'nenhum'" "docs/agente/padrao-configuracao.md ausente ou de outro modelo" "chaves fora do padrao: advisorModel, fallbackModel, model, modelSettings, subagentStatusLine, env.OUTRA" "subagent-statusline.py sobrou" "checkpoints (/rewind) desligados" "statusline.py ausente ou diferente" "fallbackModel em .claude/settings.local.json" "model em .claude/settings.local.json e 'sonnet' e vence o do projeto (o padrao e 'claude-opus-5-5[1m]')" "env.CLAUDE_CODE_SUBAGENT_MODEL em .claude/settings.local.json e 'opus'" "modelSettings[\"claude-opus-5-5\"].effortLevel em .claude/settings.local.json e 'max'" "fallbackModel em .claude/settings.json" "modelSettings[\"claude-sonnet-5-5\"].effortLevel do projeto e 'high', o padrao e 'medium'" "modelSettings[\"claude-opus-5-5\"].autoCompactWindow do projeto e '200000', o padrao e '400000'" "memoria deste projeto" "env.ANTHROPIC_DEFAULT_HAIKU_MODEL do projeto e ''" "env.CLAUDE_CODE_SUBAGENT_MODEL do projeto e ''" "atualizacao automatica do padrao desligada" "0.9.0 disponivel" "conectores MCP do claude.ai ligados" "plugins do app (claude.ai) sincronizados" "skills tem skills pessoais"; do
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
jq 'del(.modelSettings["claude-opus-5-5"].autoCompactWindow)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"modelSettings[\"claude-opus-5-5\"].autoCompactWindow do projeto e '', o padrao e '400000'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto ausente"; FALHAS=$((FALHAS + 1)) ;; esac
# o teto vale também nos modelos fora do padrão que a sessão pode escolher (Fable, Mythos):
# projeto de antes dele, sem as duas chaves, é acusado
jq 'del(.modelSettings["claude-fable-5-2"]) | del(.modelSettings["claude-mythos-5-2"])' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
for m in claude-fable-5-2 claude-mythos-5-2; do
  case "$saida" in *"modelSettings[\"$m\"].autoCompactWindow do projeto e '', o padrao e '400000'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto ausente em $m"; FALHAS=$((FALHAS + 1)) ;; esac
done
# modelSettings do projeto que não é objeto: acusa campo a campo e NÃO cala os avisos seguintes
jq '.modelSettings = "x"' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"modelSettings[\"claude-sonnet-5-5\"].effortLevel do projeto e ''"*"chaves fora do padrao"*) ;; *) echo "divergiu: modelSettings que nao e objeto calou o hook"; FALHAS=$((FALHAS + 1)) ;; esac
# teto de effort: projeto de antes dele é acusado, modelo a modelo
jq 'del(.modelSettings[].maxEffortLevel)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
saida=$(conferir | jq -r .systemMessage)
for m in claude-opus-5-5 claude-sonnet-5-5 claude-haiku-5-5; do
  case "$saida" in *"modelSettings[\"$m\"].maxEffortLevel do projeto e '', o padrao e 'high'"*) ;; *) echo "divergiu: conferir-padrao nao acusou o teto de effort ausente em $m"; FALHAS=$((FALHAS + 1)) ;; esac
done
# permissions.deny: as regras do modelo têm de estar no projeto; as que ele tem a mais (e o
# allow dele) não contam; faltando uma, ou a chave inteira, o aviso diz quais
jq '.permissions.deny += ["Read(./segredos/**)"] | .permissions.allow = ["WebSearch"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto"*) echo "divergiu: conferir-padrao acusou o deny completo"; FALHAS=$((FALHAS + 1)) ;; esac
jq '.permissions.deny -= ["Read(**/.env)"]' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou a regra de deny ausente"; FALHAS=$((FALHAS + 1)) ;; esac
jq 'del(.permissions)' skills/aplicar/modelos/settings.json >"$PROJ/.claude/settings.json"
case "$(conferir | jq -r .systemMessage)" in *"permissions.deny do projeto sem Read(**/.env), Read(**/.env.local), Read(**/.env.*.local), Read(**/.env.production) (o padrao"*) ;; *) echo "divergiu: conferir-padrao nao acusou o deny ausente"; FALHAS=$((FALHAS + 1)) ;; esac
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
claude-md.md 2.20.0 4124397940
agente/padrao-modelos.md 2.18.0 485076645
agente/padrao-configuracao.md 2.21.0 538448056
CARIMBOS

# Este repositório usa o próprio padrão: as cópias seguem iguais aos modelos, e o hook de
# abertura, com um global limpo, fica calado nele (o settings.local.json é pessoal e fica fora do
# git: sem ele só pode sair o aviso do syncClaudeAiPlugins). O bloco mora em .claude/CLAUDE.md,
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
  grep '^- ' | grep -v 'syncClaudeAiPlugins')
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
