#!/bin/sh
# SessionStart: confere se o padrão segue de pé e AVISA (não corrige sozinho).
# Roda em toda sessão e a 1ª resposta espera por ele: um jq para as settings e
# versões, outro para o ~/.claude.json (pode ser grande; não vai como argumento). O conteúdo
# dos settings também não: no Windows a linha de comando tem teto de ~32 KB e um settings
# grande faria o jq nem abrir e a conferência se calaria; eles vão pela entrada padrão.
#
# 1. Modelos e env: `model`, `effortLevel`, todo campo que o modelo de
#    settings define em cada chave de `modelSettings` (effort; no Opus, no Fable
#    e no Mythos, o teto de compactação `autoCompactWindow`) — campo ou modelo que só o projeto
#    tenha não conta — e as chaves de `env` do padrão (aliases dos subagents na
#    família 5.5, modelo de subagent sem `model`, memória desligada, subagent
#    sem subagent) do .claude/settings.json iguais aos de modelos/settings.json
#    (fonte única). O .claude/settings.local.json vence o do projeto: a mesma
#    chave lá, com outro valor, é acusada (ausente ou igual, passa).
#    `CLAUDE_CODE_DISABLE_AUTO_MEMORY` vence `autoMemoryEnabled`
#    nos dois sentidos: por isso basta conferir o env. Checkpoints ligados:
#    sem `CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING` (versões antigas o punham).
#    Também no .claude/settings.json: as regras de `permissions.deny` e `permissions.ask` do
#    modelo (o projeto pode ter mais) e o `outputStyle` igual ao do modelo; o `outputStyle` do
#    settings.local.json é preferência pessoal e não é conferido.
# 2. Global limpo: ~/.claude/settings.json só com permissions.defaultMode,
#    skipDangerousModePermissionPrompt, autoMode (o que o usuário decidiu manter: só
#    vale no global), autoMemoryEnabled e statusLine
#    (interface do terminal: vale em qualquer pasta, inclusive no home), com o
#    script em ~/.claude igual ao do plugin. A linha dos subagents vem do
#    mod do plugin (hooks/register.ts): `subagentStatusLine` no global é obsoleta
#    (por isso é chave fora do padrão) e a cópia antiga do script é sobra. Nada
#    de CLAUDE.md, agents, commands, skills, output-styles, rules ou workflows
#    em ~/.claude; nenhum MCP de escopo user nem local deste projeto no
#    ~/.claude.json; nenhuma memória deste projeto em ~/.claude/projects. O
#    `/model` grava no global — por isso o 2. O effort que o `/effort` salva
#    (`modelSettings` só com `effortLevel`, ou o `effortLevel` antigo) passa: o
#    `modelSettings` do projeto vence o do usuário, e toda sessão abre em medium.
#    De `env`, passa só `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (o /padrao:code-mode
#    a grava): o Claude Code a descarta dos settings de projeto, então o Code
#    Mode só liga daqui. `advisorModel` no global (o `/advisor` grava lá) é chave
#    fora do padrão: o /padrao:advisor a põe no settings.local.json do projeto.
# 3. Sem fallback: nenhum `fallbackModel` no settings.json nem no local.
# 4. Nada do app: `disableClaudeAiConnectors: true` no .claude/settings.json
#    (conectores MCP do claude.ai) e `syncClaudeAiPlugins: false` no
#    .claude/settings.local.json (plugins @synced da conta; o settings.json do
#    projeto não aceita essa chave).
# 5. Atualização: `autoUpdate` ligado no marketplace `claude-padrao` do projeto
#    (marketplace de terceiro vem desligado) e a versão instalada igual à do
#    clone do marketplace em ~/.claude/plugins/marketplaces/claude-padrao —
#    compara por diferença, não por ordem: a numeração recomeçou em 1.0.0 e um
#    projeto em 3.x tem de ser avisado da 1.0.0. O
#    auto-update roda até 10 min depois da 1ª mensagem e não troca a versão da
#    sessão aberta: daí o aviso com o comando e o /reload-plugins.
# 6. Modelos em dia: o bloco do padrão no CLAUDE.md e os docs/agente/padrao-*.md
#    do projeto trazem o carimbo `modelo X` da 1ª linha do arquivo de
#    skills/aplicar/modelos de onde saíram. Compara só o carimbo, não o texto:
#    quem grava no projeto é o Claude, e espaço ou CRLF dariam aviso falso.
# 7. Variáveis que furam a política, no `env` do settings do projeto e do local
#    e no ambiente do hook: `CLAUDE_CODE_EFFORT_LEVEL` vence o `effort` do frontmatter
#    e o da chamada; `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` ignora o `model` do
#    frontmatter e da chamada; com `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` o hook
#    recebe o nome do teammate no lugar do tipo do agente (a trava não o reconhece).
#
# Achou algo: avisa o usuário (systemMessage) e o Claude (additionalContext),
# apontando o /padrao:aplicar. Sem jq: silêncio.
#
# Custo: a 1ª resposta da sessão espera por este hook, e no Windows abrir um
# processo custa de 100 a 800 ms. Por isso os arquivos são lidos com o `read`
# do shell, as pastas conferidas por glob e o carimbo tirado sem sed: sobram
# dois jq, um cmp e, quando há o que avisar, o jq que monta a saída.
#
# `PADRAO_DESLIGAR` (env do settings do projeto) desliga peças: `abertura` cala este hook
# inteiro, `global` pula as conferências do que mora no ~/.claude e ~/.claude.json (itens 2
# e a memória do projeto); as do projeto e a de versão nova seguem. Quando há peça desligada
# (e `abertura` não é uma delas), uma linha avisa quais, e outra acusa valor que não é peça.
# `PADRAO_MODELO_PLANO|EXECUCAO|REVISAO|COLETA` (modelo de cada papel) ganham uma nota quando
# trocam o padrão do papel e uma por valor inválido; também são notas, e `abertura` as cala.
# desligada PECA (scripts/desligada.sh): a peça está em PADRAO_DESLIGAR (vírgula, espaço, tab ou
# quebra de linha), sem abrir processo. Sem o arquivo, nada fica desligado.
case "$0" in */*) aqui=${0%/*} ;; *) aqui=. ;; esac
if [ -r "$aqui/desligada.sh" ]; then . "$aqui/desligada.sh"; else desligada() { return 1; }; normaliza_lista() { lista=; }; fi
# (a variável não pode ser `_`: no shell ela vale o último argumento do comando
# anterior, nunca fica vazia, e o laço não terminaria)
while IFS= read -r linha || [ -n "$linha" ]; do :; done
desligada abertura && exit 0
if desligada global; then sem_global=1; else sem_global=; fi
command -v jq >/dev/null 2>&1 || exit 0
raiz=${CLAUDE_PROJECT_DIR:-$PWD}
case "$0" in */*) plugin="${0%/*}/.." ;; *) plugin=.. ;; esac
g="$HOME/.claude"
nl='
'
# ler ARQUIVO: o conteúdo em $LIDO (vazio se não der para ler), sem abrir processo.
ler() {
  LIDO=
  [ -r "$1" ] || return 0
  while IFS= read -r linha || [ -n "$linha" ]; do LIDO="$LIDO$linha$nl"; done <"$1"
}
ler "$raiz/.claude/settings.json"; t_proj=$LIDO
ler "$raiz/.claude/settings.local.json"; t_local=$LIDO
ler "$plugin/skills/aplicar/modelos/settings.json"; t_mod=$LIDO
t_glob=
[ -n "$sem_global" ] || { ler "$g/settings.json"; t_glob=$LIDO; }
ler "$plugin/.claude-plugin/plugin.json"; t_inst=$LIDO
ler "$g/plugins/marketplaces/claude-padrao/.claude-plugin/plugin.json"; t_pub=$LIDO

# A 1ª linha da saída é a chave do projeto em ~/.claude/projects (todo caractere
# não alfanumérico do caminho vira "-"), seguida de "|"; as demais, os achados.
# As duas variáveis desligam, só nesta chamada, a conversão de caminho do Git
# Bash: sem elas um $raiz como /tmp/x chegaria ao jq do Windows já trocado.
# Os seis conteúdos entram pela entrada padrão (fd 3, aberto fora do `$(...)`: o bash 3.2 do
# macOS erra o fim de um `$(...)` com heredoc de parênteses ou aspas soltas), separados por uma
# linha `#padrao#fim#`, que JSON válido não tem (quebra de linha não cabe em string JSON). O
# heredoc sem aspas não reprocessa o valor expandido: barra invertida e `$` dos settings ficam
# como estão. Marcador no meio de um arquivo (que então não é JSON) muda a conta das partes: o
# jq falha e cai no `*)` abaixo, como com qualquer outro erro.
exec 3<<EOF
$t_proj
#padrao#fim#
$t_local
#padrao#fim#
$t_mod
#padrao#fim#
$t_glob
#padrao#fim#
$t_inst
#padrao#fim#
$t_pub
EOF
saida=$(MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -Rrn --arg raiz "$raiz" '
  def obj: (try fromjson catch null) | if type == "object" then . else null end;
  # valor de env presente (qualquer um) / ligado (nao vazio, 0 nem false)
  def preenchida: . != null and (tostring != "");
  def ligada: . != null and (tostring | . != "" and . != "0" and . != "false");
  # modelSettings que só guarda effort por modelo (o que o /effort grava)
  def so_effort: type == "object"
    and ([.[] | if type == "object" then keys[] else "?" end] - ["effortLevel"] | length) == 0;
  # `env` do global: fora a variável do Code Mode, cada nome é chave fora do padrão
  def env_fora: if type == "object"
    then keys - ["CLAUDE_CODE_EXPERIMENTAL_CODE_MODE"] | map("env." + .) else ["env"] end;
  ([inputs] | join("\n") | split("\n#padrao#fim#\n")
    | if length == 6 then . else error("partes") end) as [$proj, $local, $mod, $glob, $inst, $pub]
  | (($raiz | gsub("[^A-Za-z0-9]"; "-")) + "|"),
  (($proj | obj) as $P | ($local | obj) as $L | ($mod | obj) as $M | ($glob | obj) as $G
  | (($inst | obj) // {} | .version // "") as $vi
  | (($pub | obj) // {} | .version // "") as $vp
  # as chaves que o padrão fixa: [nome no aviso, caminho]
  | (if $M then
      [["model", ["model"]], ["effortLevel", ["effortLevel"]]]
      + ($M.env // {} | keys | map(["env.\(.)", ["env", .]]))
      + ($M.modelSettings // {} | to_entries | map(.key as $m | .value
          | if type == "object" then keys else [] end
          | map(["modelSettings[\"\($m)\"].\(.)", ["modelSettings", $m, .]])) | add // [])
    else [] end) as $campos
  | ([[$P, ".claude/settings.json"], [$L, ".claude/settings.local.json"]][]
    | select(.[0] != null and (.[0] | has("fallbackModel")))
    | "fallbackModel em \(.[1]) (o padrao e sem fallback: tire a chave)"),
  # variaveis de env que furam a politica; `env` que nao e objeto vale como vazio
  ([[$P, ".claude/settings.json"], [$L, ".claude/settings.local.json"]][]
    | select(.[0] != null) | .[1] as $f
    | (.[0].env | if type == "object" then . else {} end) as $e
    | (if ($e.CLAUDE_CODE_EFFORT_LEVEL | preenchida) then
        "env.CLAUDE_CODE_EFFORT_LEVEL em \($f) vence o effort do projeto e o dos agentes: tire a chave" else empty end),
      (if ($e.CLAUDE_CODE_SUBAGENT_MODEL_FORCE | ligada) then
        "env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE em \($f) poe todo subagent num modelo so (coletor e leitor saem do haiku): tire a chave" else empty end),
      (if ($e.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS | ligada) then
        "agent teams ligado (env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS em \($f)): subagent com nome vira teammate, que a trava de leitura nao reconhece, e cada um e uma sessao a mais: tire a chave" else empty end)),
  (if ($P.disableClaudeAiConnectors // false) != true then
    "conectores MCP do claude.ai ligados (disableClaudeAiConnectors: true no .claude/settings.json)" else empty end),
  (if ($L.syncClaudeAiPlugins | tostring) != "false" then
    "plugins do app (claude.ai) sincronizados (syncClaudeAiPlugins: false no .claude/settings.local.json)" else empty end),
  (if $M then
    $campos[]
    | .[1] as $c
    | ($M | getpath($c) | if . == null then "" else tostring end) as $quer
    # o `try`: `modelSettings` do projeto que não é objeto não pode derrubar o jq e calar o resto
    | (($P // {}) | (try getpath($c) catch null) | if . == null then "" else tostring end) as $tem
    | select($tem != $quer)
    | "\(.[0]) do projeto e '\''\($tem)'\'', o padrao e '\''\($quer)'\''"
  else empty end),
  # o settings.local.json vence o do projeto: a mesma chave lá, com outro valor
  (if $M and $L then
    $campos[]
    | .[1] as $c
    | ($M | getpath($c) | tostring) as $quer
    | ($L | (try getpath($c) catch null)) as $v
    | select($v != null and ($v | tostring) != $quer)
    | "\(.[0]) em .claude/settings.local.json e '\''\($v | tostring)'\'' e vence o do projeto (o padrao e '\''\($quer)'\''): tire a chave"
  else empty end),
  # as regras de `permissions.deny` do modelo (leitura de .env): o projeto une as dele, mas
  # tem de trazer estas; a comparação é por regra, e o que o projeto tem a mais não conta
  (if $M and $P then
    (($M.permissions.deny // []) - (try ($P.permissions.deny | if type == "array" then . else [] end) catch []))
    | select(length > 0)
    | "permissions.deny do projeto sem \(join(", ")) (o padrao nega a leitura de .env)"
  else empty end),
  # `permissions.ask` do modelo (push, merge e edição do global): mesma comparação por regra
  (if $M and $P then
    (($M.permissions.ask // []) - (try ($P.permissions.ask | if type == "array" then . else [] end) catch []))
    | select(length > 0)
    | "permissions.ask do projeto sem \(join(", ")) (o padrao pergunta antes de push, merge e edicao do global)"
  else empty end),
  # `outputStyle` do modelo no settings do projeto; o do settings.local.json é preferência
  # pessoal e não é conferido
  (if $M and $P and (($M.outputStyle // "") != "") then
    ($M.outputStyle | tostring) as $quer
    | (($P.outputStyle // "") | tostring) as $tem
    | select($tem != $quer)
    | "outputStyle do projeto e '\''\($tem)'\'', o padrao e '\''\($quer)'\'' (.claude/settings.json)"
  else empty end),
  (if $P and (try ($P.env | has("CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING")) catch false) then
    "checkpoints (/rewind) desligados: tire env.CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING do .claude/settings.json" else empty end),
  (if $P and ((try $P.extraKnownMarketplaces["claude-padrao"].autoUpdate catch false) != true) then
    "atualizacao automatica do padrao desligada (extraKnownMarketplaces.claude-padrao.autoUpdate no .claude/settings.json)" else empty end),
  (if $vi != "" and $vp != "" and $vi != $vp then
    "padrao \($vi) instalado, \($vp) disponivel: rode '\''claude plugin update padrao@claude-padrao --scope project'\'' e depois /reload-plugins" else empty end),
  (if $G then
    ((($G | keys) - ["permissions", "autoMemoryEnabled", "skipDangerousModePermissionPrompt", "autoMode", "statusLine", "effortLevel", "env"]
        - (if ($G.modelSettings | so_effort) then ["modelSettings"] else [] end))
      + (if ($G | has("env")) then ($G.env | env_fora) else [] end)
      + (($G.permissions // {}) | keys - ["defaultMode"] | map("permissions." + .))
    | select(length > 0) | "~/.claude/settings.json tem chaves fora do padrao: \(join(", "))")
  else empty end)
  | "- " + .)
  ' <&3 2>/dev/null)
exec 3<&-
case "$saida" in
  *"|"*)
    chave_projeto=${saida%%|*}
    case "$saida" in *"$nl"*) bruto=${saida#*"$nl"} ;; *) bruto= ;; esac
    # O jq do Windows termina a linha em CRLF: o que sobra da 1ª linha depois do
    # "|" é esse CR (ou nada, no Linux), e ele sai do fim de cada achado.
    cr=${saida#*|}; cr=${cr%%"$nl"*}
    achados=
    if [ -n "$bruto" ]; then
      while IFS= read -r linha || [ -n "$linha" ]; do
        [ -n "$cr" ] && linha=${linha%"$cr"}
        [ -n "$linha" ] && achados="${achados:+$achados$nl}$linha"
      done <<EOF
$bruto
EOF
    fi
    ;;
  *) # o jq falhou: sem os achados dele, mas as conferências de pasta seguem
    achados=
    chave_projeto=$(printf '%s' "$raiz" | sed 's/[^A-Za-z0-9]/-/g')
    ;;
esac

anota() { achados="${achados:+$achados
}- $1"; }
# nota: informativo (peça desligada por configuração); não pede o /padrao:aplicar.
notas=
nota() { notas="${notas:+$notas
}- $1"; }

# Variaveis no ambiente deste processo (export no shell, ou env de um settings): o jq
# so ve o que esta nos settings do projeto; o que ele ja citou nao se repete.
case "${CLAUDE_CODE_EFFORT_LEVEL:-}" in
  "") ;;
  *) case "$achados" in *CLAUDE_CODE_EFFORT_LEVEL*) ;; *)
       anota "CLAUDE_CODE_EFFORT_LEVEL no ambiente da sessao (exportada no shell ou no env de um settings) vence o effort do projeto e o dos agentes: tire de onde ela vem" ;; esac ;;
esac
case "${CLAUDE_CODE_SUBAGENT_MODEL_FORCE:-}" in
  ""|0|false) ;;
  *) case "$achados" in *CLAUDE_CODE_SUBAGENT_MODEL_FORCE*) ;; *)
       anota "CLAUDE_CODE_SUBAGENT_MODEL_FORCE no ambiente da sessao (exportada no shell ou no env de um settings) poe todo subagent num modelo so (coletor e leitor saem do haiku): tire de onde ela vem" ;; esac ;;
esac
case "${CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS:-}" in
  ""|0|false) ;;
  *) case "$achados" in *CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS*) ;; *)
       anota "agent teams ligado (CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS no ambiente da sessao): subagent com nome vira teammate, que a trava de leitura nao reconhece, e cada um e uma sessao a mais: tire de onde ela vem" ;; esac ;;
esac

orig="$plugin/statusline/statusline.py"
if [ -z "$sem_global" ] && [ -r "$orig" ] && ! cmp -s "$orig" "$g/statusline.py"; then
  anota "~/.claude/statusline.py ausente ou diferente da do plugin"
fi
[ -z "$sem_global" ] && [ -e "$g/subagent-statusline.py" ] &&
  anota "~/.claude/subagent-statusline.py sobrou (a linha dos subagents agora vem do plugin)"
# carimbo ARQUIVO MARCA: o X de `modelo X` na 1ª linha do arquivo que casa com a
# marca. A marca vem ancorada no começo da linha: prosa do projeto que cite o
# marcador ("o bloco fica entre <!-- padrao:inicio e ...") não pode valer por ele.
# O resultado sai em $CARIMBO, pelo `read` do shell: a 1ª linha que começa pela
# marca e, nela, o que segue o último `modelo ` que vem antes de um dígito.
carimbo() {
  CARIMBO=
  [ -r "$1" ] || return 0
  while IFS= read -r linha || [ -n "$linha" ]; do
    case "$linha" in "$2"*) ;; *) continue ;; esac
    resto=$linha
    while :; do
      case "$resto" in *"modelo "*) resto=${resto#*modelo } ;; *) break ;; esac
      case "$resto" in [0-9]*) CARIMBO=${resto%%[!0-9.]*} ;; esac
    done
    return 0
  done <"$1"
}
# maior A B: a versão A é maior que a B (campo a campo, numérico)
maior() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    n = split(a, x, "."); m = split(b, y, ".")
    for (i = 1; i <= (n > m ? n : m); i++) {
      if (x[i] + 0 > y[i] + 0) exit 0
      if (x[i] + 0 < y[i] + 0) exit 1
    }
    exit 1 }'
}
em_dia() { # em_dia MODELO ARQUIVO_DO_PROJETO MARCA NOME_NO_AVISO
  carimbo "$plugin/skills/aplicar/modelos/$1" "$3"; quer=$CARIMBO
  [ -n "$quer" ] || return 0
  carimbo "$raiz/$2" "$3"; tem=$CARIMBO
  [ "$tem" = "$quer" ] && return 0
  # Carimbo do projeto mais novo: um colega aplicou com o plugin já atualizado e
  # esta sessão ainda roda o antigo — rodar o aplicar aqui rebaixaria o texto.
  if [ -n "$tem" ] && maior "$tem" "$quer"; then
    anota "$4 e de um modelo mais novo ('$tem') que o do plugin desta sessao ('$quer'): atualize o plugin em vez de rodar o /padrao:aplicar"
  else
    anota "$4 ausente ou de outro modelo do padrao (tem '${tem:-nenhum}', o plugin traz '$quer')"
  fi
}
# O Claude Code lê o CLAUDE.md da raiz ou o `.claude/CLAUDE.md`: projeto que só tem o segundo
# (a raiz de um plugin não pode ter CLAUDE.md, que o `claude plugin validate` acusa) leva o
# bloco lá.
md=CLAUDE.md
[ -r "$raiz/CLAUDE.md" ] || { [ -r "$raiz/.claude/CLAUDE.md" ] && md=.claude/CLAUDE.md; }
em_dia claude-md.md "$md" '<!-- padrao:inicio' "bloco do padrao no CLAUDE.md"
for doc in padrao-modelos.md padrao-configuracao.md; do
  em_dia "agente/$doc" "docs/agente/$doc" '<!-- gerado pelo plugin padrao' "docs/agente/$doc"
done

# tem_algo CAMINHO: arquivo que existe, ou pasta com alguma entrada (ocultas
# também) — o `ls -A` não vazio, por glob, sem abrir processo.
tem_algo() {
  [ -d "$1" ] || { [ -e "$1" ]; return; }
  for entrada in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    if [ -e "$entrada" ] || [ -L "$entrada" ]; then return 0; fi
  done
  return 1
}
if [ -z "$sem_global" ]; then
for item in CLAUDE.md agents commands output-styles rules workflows; do
  tem_algo "$g/$item" && anota "~/.claude/$item existe"
done
# synced/ e as pastas ocultas (a .trash, lixeira do sync do claude.ai) sao estado do app
for entrada in "$g/skills"/*; do
  if [ -e "$entrada" ] || [ -L "$entrada" ]; then
    [ "${entrada##*/}" = synced ] && continue
    anota "~/.claude/skills tem skills pessoais"
    break
  fi
done

tem_algo "$g/projects/$chave_projeto/memory" &&
  anota "memoria deste projeto em ~/.claude/projects/$chave_projeto/memory"
fi

if [ -z "$sem_global" ] && [ -r "$HOME/.claude.json" ]; then
  mcp=$(jq -r --arg c "$chave_projeto" '
    ((.mcpServers // {}) | keys | map("user:" + .)) +
    ((.projects // {}) | to_entries
      | map(select((.key | gsub("[^A-Za-z0-9]"; "-")) == $c))
      | map(.value.mcpServers // {} | keys | map("local:" + .)) | add // [])
    | join(", ")' "$HOME/.claude.json" 2>/dev/null)
  [ -n "$mcp" ] && anota "MCP fora do projeto (~/.claude.json): $mcp"
fi

# Peças desligadas por PADRAO_DESLIGAR: o que está desligado e o que não é peça. Sai mesmo
# sem mais nada a avisar (quem desligou não pode esquecer). `abertura` já saiu lá em cima.
if [ -n "${PADRAO_DESLIGAR:-}" ]; then
  validas=
  for peca in global modelo docs revisao pendencias compactacao linha; do
    desligada "$peca" && validas="${validas:+$validas, }$peca"
  done
  [ -n "$validas" ] && nota "desligado neste projeto (PADRAO_DESLIGAR): $validas"
  sem_efeito=
  trava=
  # O texto vem de fora (o env do settings de um repositório clonado) e vai para o modelo: só a
  # 1ª linha (normalizada em só vírgulas, em $lista), cada valor em até 20 caracteres e no
  # máximo 6 valores, sem abrir processo. As peças válidas das outras linhas já valeram acima.
  normaliza_lista "${PADRAO_DESLIGAR%%"$nl"*}"
  resto=$lista
  quantos=0
  while [ -n "$resto" ]; do
    item=${resto%%,*}
    case "$resto" in *,*) resto=${resto#*,} ;; *) resto= ;; esac
    corte=${item#????????????????????}
    [ "$corte" = "$item" ] || item=${item%"$corte"}
    case "$item" in
      "" | abertura | global | modelo | docs | revisao | pendencias | compactacao | linha) ;;
      leitura | trava) trava=1; sem_efeito="${sem_efeito:+$sem_efeito, }$item" ;;
      *)
        quantos=$((quantos + 1))
        if [ "$quantos" -le 6 ]; then sem_efeito="${sem_efeito:+$sem_efeito, }$item"
        elif [ "$quantos" -eq 7 ]; then sem_efeito="$sem_efeito, ..."; fi ;;
    esac
  done
  if [ -n "$sem_efeito" ]; then
    [ -n "$trava" ] && sem_efeito="$sem_efeito (a trava de leitura nao se desliga)"
    nota "PADRAO_DESLIGAR tem valor sem efeito: $sem_efeito"
  fi
fi

# Modelo de cada papel (PADRAO_MODELO_*, no env do projeto): o que difere do padrão numa linha
# só, na ordem plano, execucao, revisao, coleta; valor que não é haiku|sonnet|opus, uma linha
# cada (o texto vem de fora: só a 1ª linha dele e no máximo 40 caracteres, sem abrir processo).
diferem=
invalidas=
# papel_modelo PAPEL VARIAVEL PADRAO VALOR
papel_modelo() {
  case "$4" in
    "" | "$3") ;;
    haiku | sonnet | opus) diferem="${diferem:+$diferem, }$1=$4" ;;
    *)
      valor=${4%%"$nl"*}
      corte=${valor#????????????????????????????????????????}
      # (valor com menos de 40 caracteres: o padrão não casa e $corte volta igual a ele)
      [ "$corte" = "$valor" ] || valor=${valor%"$corte"}
      invalidas="${invalidas:+$invalidas$nl}- $2=$valor sem efeito (vale haiku, sonnet ou opus): fica $3" ;;
  esac
}
if ! desligada modelo; then
  papel_modelo plano PADRAO_MODELO_PLANO opus "${PADRAO_MODELO_PLANO:-}"
  papel_modelo execucao PADRAO_MODELO_EXECUCAO sonnet "${PADRAO_MODELO_EXECUCAO:-}"
  papel_modelo revisao PADRAO_MODELO_REVISAO sonnet "${PADRAO_MODELO_REVISAO:-}"
  papel_modelo coleta PADRAO_MODELO_COLETA haiku "${PADRAO_MODELO_COLETA:-}"
  [ -z "$diferem" ] || nota "modelo por papel neste projeto (PADRAO_MODELO_*): $diferem"
  [ -z "$invalidas" ] || notas="${notas:+$notas$nl}$invalidas"
fi

[ -n "$achados" ] || [ -n "$notas" ] || exit 0
# As notas são informativas: saem à parte, sem o pedido do /padrao:aplicar.
titulo_notas="Configuracao do padrao neste projeto (informativo, nao pede o /padrao:aplicar):"
if [ -n "$achados" ]; then
  texto="Padrao fora do lugar:
${achados}
Rode /padrao:aplicar para levar ao projeto e limpar o global (so o usuario chama esse comando)."
  [ -z "$notas" ] || texto="$texto
$titulo_notas
${notas}"
else
  texto="$titulo_notas
${notas}"
fi
jq -cn --arg t "$texto" '{systemMessage: $t, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $t}}'
