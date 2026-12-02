# carregado pelo scripts/testar.sh (mesmo shell): medir-modelos.py
# medir: modelo em que o subagent rodou, correção do hook e tokens por modelo.
CASA=$(mktemp -d); PROJ=$(nativo "$(mktemp -d)")
# no Windows o print do Python termina em \r\n: tira o \r
chave=$(sh "$D/py.sh" -c 'import re, sys; from pathlib import Path; print(re.sub(r"[^A-Za-z0-9]", "-", str(Path(sys.argv[1]).resolve())))' "$PROJ" | tr -d '\r')
mkdir -p "$CASA/.claude/projects/$chave"
agora=$(date -u +%Y-%m-%dT%H:%M:%S)
{
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m1","model":"claude-opus-5-5","usage":{"input_tokens":2000,"cache_read_input_tokens":5000,"output_tokens":200},"content":[{"type":"tool_use","id":"t1","name":"Agent","input":{"subagent_type":"Explore","prompt":"x"}}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m2","model":"claude-opus-5-5","usage":{"input_tokens":1000,"output_tokens":100},"content":[{"type":"tool_use","id":"t2","name":"Agent","input":{"subagent_type":"padrao:coletor","prompt":"y"}}]}}\n' "$agora"
  # chamada que o hook recusou: não conta como se tivesse rodado
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m3","model":"claude-opus-5-5","content":[{"type":"tool_use","id":"t3","name":"Agent","input":{"subagent_type":"general-purpose","model":"fable","effort":"max","prompt":"z"}}]}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t3","content":"model=fable fora da politica"}]}}\n' "$agora"
  # documentação antes do commit: skill e commit na mesma resposta (conta, com a skill); commit
  # que o hook recusou (lembrete, não conta); a repetição e um `(… git commit)` (contam, sem a
  # skill); lote do arrumar e comando que só cita o commit (fora). Sem model nem usage: não mexem nas outras contas.
  # A última (d3) vem como o Code Mode grava a chamada feita de dentro do código: model
  # `<synthetic>` e uso zerado — os commits dela contam; tokens e turnos, não.
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d1","content":[{"type":"tool_use","id":"k1","name":"Skill","input":{"skill":"padrao:atualizar-docs"}},{"type":"tool_use","id":"k2","name":"Bash","input":{"command":"cd /x && git add -A && git commit -m \\"a (b)\\""}}]}}\n' "$agora"
  # verificação antes do commit: um pytest rodado antes da tentativa que o hook recusa (vale para
  # a repetição dela); `npm test` citado num echo e `cat testar.sh` não são verificação
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d1b","content":[{"type":"tool_use","id":"k2b","name":"Bash","input":{"command":"cd /x && python -m pytest -q 2>&1 | tail -3"}},{"type":"tool_use","id":"k2c","name":"Bash","input":{"command":"echo npm test; cat testar.sh"}}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d2","content":[{"type":"tool_use","id":"k3","name":"Bash","input":{"command":"git commit -m b"}}]}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"k3","is_error":true,"content":"PreToolUse:Bash hook error: padrao: lembrete de rotina: antes deste commit, rode a skill padrao:atualizar-docs"}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"d3","model":"<synthetic>","usage":{"input_tokens":0,"output_tokens":0},"content":[{"type":"tool_use","id":"k4","name":"Bash","input":{"command":"git commit -m b"}},{"type":"tool_use","id":"k5","name":"Bash","input":{"command":"git commit -m \\"arrumar: lote 1 — x\\""}},{"type":"tool_use","id":"k6","name":"Bash","input":{"command":"git log --grep \\"git commit\\""}},{"type":"tool_use","id":"k7","name":"Bash","input":{"command":"(cd y && git commit)"}}]}}\n' "$agora"
  # custo (US$/milhão): o sufixo [1m] casa por prefixo com claude-opus-5-5; m4 repete o id e
  # vale a última linha (10k·4 + 30k·5 + 20k de 1 h·8 + 140k lidos·0,2 + 1k·20 = 0,398, contexto
  # 200.000 exatos = faixa 100–200K); m5 = 300k·4 = 1,2; m6 = 500k·0,2 + 5k·20 = 0,2;
  # m7 = 1k·4 + 700k·0,2 = 0,144. Principal = 0,013 + 0,006 + 1,942 = 1,961.
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m4","model":"claude-opus-5-5[1m]","usage":{"input_tokens":10000,"cache_read_input_tokens":140000,"cache_creation_input_tokens":50000,"cache_creation":{"ephemeral_1h_input_tokens":20000},"output_tokens":1},"content":[{"type":"thinking","thinking":""}]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m4","model":"claude-opus-5-5[1m]","usage":{"input_tokens":10000,"cache_read_input_tokens":140000,"cache_creation_input_tokens":50000,"cache_creation":{"ephemeral_1h_input_tokens":20000},"output_tokens":1000},"content":[{"type":"text","text":"ok"}]}}\n' "$agora"
  # m5 consultou o advisor: os tokens do Fable vêm em usage.iterations, fora do uso de topo
  # (50k·8 + 3k·40 = 0,52; não entra nas faixas de contexto nem nos turnos)
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m5","model":"claude-opus-5-5[1m]","usage":{"input_tokens":300000,"iterations":[{"type":"message","input_tokens":300000},{"type":"advisor_message","model":"claude-fable-5-2","input_tokens":50000,"output_tokens":3000}]},"content":[]}}\n' "$agora"
  # aviso sintético do Claude Code: não é requisição a modelo, não entra em "sem preço"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m9","model":"<synthetic>","usage":{"input_tokens":0,"output_tokens":0},"content":[]}}\n' "$agora"
  # fable: 100k lidos·0,2 + 500·40 = 0,04 (o cache lido do Fable custa o mesmo que o do Opus);
  # contexto de 100.000 = faixa até 100K. Com ele a principal soma 2,001 e o total 2,1215005.
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m10","model":"claude-fable-5-2","usage":{"cache_read_input_tokens":100000,"output_tokens":500},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m6","model":"claude-opus-5-5[1m]","usage":{"cache_read_input_tokens":500000,"output_tokens":5000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m7","model":"claude-opus-5-5[1m]","usage":{"input_tokens":1000,"cache_read_input_tokens":700000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"m8","model":"claude-opus-4-8","usage":{"input_tokens":1000},"content":[]}}\n' "$agora"
  # pendências ao encerrar: a cobrança do hook Stop vem como mensagem do usuário ("Stop hook
  # feedback"). A 1ª teve AskUserQuestion em seguida; a 2ª fechou sem pergunta (veio prompt novo,
  # e o AskUserQuestion de depois é de outro turno); o texto lido de um arquivo não é cobrança.
  printf '{"type":"user","isMeta":true,"timestamp":"%s","message":{"role":"user","content":"Stop hook feedback:\\npadrao: lembrete de rotina: a resposta termina com oferta ou item em aberto em frase solta"}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"p1","content":[{"type":"tool_use","id":"q1","name":"AskUserQuestion","input":{"questions":[]}}]}}\n' "$agora"
  printf '{"type":"user","isMeta":true,"timestamp":"%s","message":{"role":"user","content":"Stop hook feedback:\\npadrao: lembrete de rotina: a resposta termina com oferta ou item em aberto em frase solta"}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":"outra coisa"}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"p2","content":[{"type":"tool_use","id":"q2","name":"AskUserQuestion","input":{"questions":[]}}]}}\n' "$agora"
  printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"q9","content":"a resposta termina com oferta ou item em aberto"}]}}\n' "$agora"
  # commits em sandbox (entra numa pasta temporária antes de commitar): fora das contas de
  # documentação e de verificação, que seguem em 3 commits
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"x1","content":[{"type":"tool_use","id":"x1a","name":"Bash","input":{"command":"S=\\"C:/Users/u/AppData/Local/Temp/claude/a/scratchpad/s\\"; cd \\"$S/proj\\" && git commit -qm a"}},{"type":"tool_use","id":"x1b","name":"Bash","input":{"command":"git -C /tmp/repo commit -m a"}}]}}\n' "$agora"
} >"$CASA/.claude/projects/$chave/s.jsonl"
# subagents: sonnet 10k·2 + 10k escrita 5 min·2,5 + 100k lidos·0,1 + 2,5k·10 = 0,08; haiku com
# 100.000 exatos = faixa baixa (100k·0,1 + 1k·0,5 = 0,0105); com 100.001 = alta (1·0,5 + 100k·0,05
# + 10k·2,5 = 0,0300005; na baixa seria 0,0060001: sobrepreço 0,024). Subagents = 0,1205005;
# com a principal (2,001) e o advisor (0,52), total = 2,6415005 (subagents 5%, advisor 20%).
mkdir -p "$CASA/.claude/projects/$chave/s/subagents"
{
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a1","model":"claude-sonnet-5-5","usage":{"input_tokens":10000,"cache_creation_input_tokens":10000,"cache_read_input_tokens":100000,"output_tokens":2500},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a2","model":"claude-haiku-5-5","usage":{"input_tokens":100000,"output_tokens":1000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a3","model":"claude-haiku-5-5","usage":{"input_tokens":1,"cache_read_input_tokens":100000,"output_tokens":10000},"content":[]}}\n' "$agora"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"a4","model":"claude-opus-4-8","usage":{"input_tokens":1000},"content":[]}}\n' "$agora"
} >"$CASA/.claude/projects/$chave/s/subagents/a.jsonl"
med=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" | tr -d '\r')
for re in '1 correção\(ões\) de papel fixo \(Explore=1\) · 1 recusa\(s\)' '^documentação antes do commit: 3 commit\(s\) · 1 com a atualizar-docs antes · 1 lembrete\(s\) do hook$' '^  general-purpose +fable \(recusada\)=1$' '^  Explore +haiku=1$' '^  padrao:coletor +haiku=1$' '^  principal +claude-opus-5-5 +3k · 5k · 300$' \
  '^  principal  claude-opus-5-5\[1m\]    US\$ 1\.94$' '^  principal  claude-opus-5-5        US\$ 0\.02$' \
  '^  principal  claude-fable-5-2 +US\$ 0\.04$' \
  '^  subagents  claude-sonnet-5-5      US\$ 0\.08$' '^  subagents  claude-haiku-5-5       US\$ 0\.04$' \
  '^advisor: 1 consulta\(s\) · claude-fable-5-2=1$' '^  advisor +claude-fable-5-2 +50k · 0 · 3k$' \
  '^  advisor    claude-fable-5-2 +US\$ 0\.52$' '^  total      US\$ 2\.64 · subagents 5% · advisor 20%$' \
  '^  até 100K         3 · 3%$' '^  100–200K         1 · 20%$' '^  200–400K         1 · 60%$' '^  400–600K         1 · 10%$' '^  acima de 600K    1 · 7%$' \
  '^Haiku acima de 100K: 1 de 2 requisições · sobrepreço US\$ 0\.02$' '^sem preço na tabela \(fora da conta\): claude-opus-4-8=2$'; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
case "$med" in *"<synthetic>"*) echo "divergiu: medir-modelos listou <synthetic> como modelo"; FALHAS=$((FALHAS + 1)) ;; esac
# effort pedido na chamada do subagent (o hook de modelo não olha), a data da tabela de preços e
# a verificação antes do commit: dos 3 commits, só a repetição que veio depois do pytest conta
for re in '^verificação antes do commit: 3 commit\(s\) · 1 com teste ou build · 0 com revisor · 0 com executor · 2 sem nenhuma$' '^effort na chamada do subagent: 1 chamada\(s\) · max=1$' '^pendências ao encerrar: 2 lembrete\(s\) do hook · 1 com pergunta em seguida$' '^commits em sandbox \(fora das contas\): 2$' '^custo estimado a preço de lista de 20[0-9]{2}-[0-9]{2}-[0-9]{2} '; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
# período sem requisição: as seções saem com zeros, sem quebrar
for f in "$CASA/.claude/projects/$chave/s.jsonl" "$CASA/.claude/projects/$chave/s/subagents/a.jsonl"; do
  sed 's/"timestamp":"[^"]*"/"timestamp":"2000-01-01T00:00:00"/' "$f" >"$f.velho" && mv "$f.velho" "$f"
done
med=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" | tr -d '\r')
for re in '^  total      US\$ 0\.00 · subagents 0%$' '^  acima de 600K    0 · 0%$' '^Haiku acima de 100K: 0 de 0 requisições · sobrepreço US\$ 0\.00$'; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos (vazio) sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
case "$med" in *"sem preço"*) echo "divergiu: medir-modelos (vazio) listou modelo sem preço"; FALHAS=$((FALHAS + 1)) ;; esac
# Windows: caminho com mais de 260 caracteres só abre com o prefixo \\?\ (o medir o põe); sem
# ele a pasta dos transcripts "não existe". Os mesmos transcripts num HOME de 230 caracteres:
# o HOME fica abaixo do limite (acima dele o cygpath já devolve o caminho com o prefixo, e o
# teste passaria sem o medir fazer nada) e a pasta dos transcripts, acima.
base=$(nativo "$CASA"); n=$((230 - ${#base} - 1)); [ "$n" -gt 0 ] || n=1
FUNDO="$CASA/$(awk -v n="$n" 'BEGIN { for (i = 0; i < n; i++) printf "f" }')"
mkdir -p "$FUNDO" && cp -R "$CASA/.claude" "$FUNDO/"
med=$(HOME="$FUNDO" USERPROFILE="$(nativo "$FUNDO")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" 2>&1 | tr -d '\r')
printf '%s\n' "$med" | grep -Eq '^  total      US\$ 0\.00 · subagents 0%$' ||
  { echo "divergiu: medir-modelos em caminho de mais de 260 caracteres: $med"; FALHAS=$((FALHAS + 1)); }
rm -rf "$CASA" "$PROJ"
# medir: o lembrete de revisao do cobrar-docs.sh. c1 recusado e seguido do revisor antes da
# proxima tentativa (conta); c3 recusado e ignorado (a revisao que vem depois de c4 nao conta);
# c5 recusado com o texto das duas (conta nos dois lembretes, sem revisao em seguida); c7 recusado e
# seguido da skill code-review (conta). Dos 8 commits tentados, 4 recusados: 4 commits.
CASA=$(mktemp -d); PROJ=$(nativo "$(mktemp -d)")
chave=$(sh "$D/py.sh" -c 'import re, sys; from pathlib import Path; print(re.sub(r"[^A-Za-z0-9]", "-", str(Path(sys.argv[1]).resolve())))' "$PROJ" | tr -d '\r')
mkdir -p "$CASA/.claude/projects/$chave"
agora=$(date -u +%Y-%m-%dT%H:%M:%S)
# os textos de recusa vem da saida real do cobrar-docs.sh sobre um diff grande (nao de parafrase)
MD=$(mktemp -d); MR=$(mktemp -d)
git -C "$MR" init -q && git -C "$MR" config user.email t@t && git -C "$MR" config user.name t
printf 'a\n' >"$MR/a.txt"; git -C "$MR" add -A 2>/dev/null && git -C "$MR" commit -qm base
awk 'BEGIN { for (i = 1; i <= 250; i++) print "x=" i }' >"$MR/big.py"
hook_de() { jq -cn --arg s "$1" --arg d "$(cygpath -w "$MR" 2>/dev/null || printf '%s' "$MR")" '{session_id: $s, cwd: $d, tool_name: "Bash", tool_input: {command: "git commit -m x"}}' |
  CLAUDE_PLUGIN_DATA="$MD" sh "$D/cobrar-docs.sh" | jq -r '.hookSpecificOutput.permissionDecisionReason' | tr -d '\r'; }
duas_tx=$(hook_de mdA)
jq -cn '{session_id: "mdB", tool_name: "Skill", tool_input: {skill: "padrao:atualizar-docs"}}' | CLAUDE_PLUGIN_DATA="$MD" sh "$D/cobrar-docs.sh"
rev_tx=$(hook_de mdB)
case "$duas_tx" in *"chame o padrao:revisor"*"rode a skill padrao:atualizar-docs"*) ;; *) echo "divergiu: medir: texto das duas vazio ou diferente: $duas_tx"; FALHAS=$((FALHAS + 1)) ;; esac
case "$rev_tx" in *"chame o padrao:revisor"*) ;; *) echo "divergiu: medir: texto so da revisao vazio: $rev_tx"; FALHAS=$((FALHAS + 1)) ;; esac
case "$rev_tx" in *"atualizar-docs"*) echo "divergiu: medir: texto so da revisao cita a skill"; FALHAS=$((FALHAS + 1)) ;; esac
rm -rf "$MD" "$MR"
tentativa() { printf '{"type":"assistant","timestamp":"%s","message":{"id":"%s","content":[{"type":"tool_use","id":"%s","name":"Bash","input":{"command":"git commit -m x"}}]}}\n' "$agora" "m$1" "$1"; }
recusa() { printf '{"type":"user","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"%s","is_error":true,"content":"%s"}]}}\n' "$agora" "$1" "$2"; }
{
  tentativa c1; recusa c1 "$rev_tx"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"r1","content":[{"type":"tool_use","id":"a1","name":"Agent","input":{"subagent_type":"padrao:revisor","prompt":"x"}}]}}\n' "$agora"
  tentativa c2
  tentativa c3; recusa c3 "$rev_tx"
  tentativa c4
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"r2","content":[{"type":"tool_use","id":"a2","name":"Agent","input":{"subagent_type":"padrao:revisor","prompt":"x"}}]}}\n' "$agora"
  tentativa c5; recusa c5 "$duas_tx"
  tentativa c6
  tentativa c7; recusa c7 "$rev_tx"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"r3","content":[{"type":"tool_use","id":"s1","name":"Skill","input":{"skill":"code-review"}}]}}\n' "$agora"
  tentativa c8
} >"$CASA/.claude/projects/$chave/s.jsonl"
med=$(HOME="$CASA" USERPROFILE="$(nativo "$CASA")" sh "$D/py.sh" skills/medir/medir-modelos.py --projeto "$PROJ" | tr -d '\r')
for re in '^revisão antes do commit grande: 4 lembrete\(s\) do hook · 2 seguido\(s\) de revisão$' '^documentação antes do commit: 4 commit\(s\) · 0 com a atualizar-docs antes · 1 lembrete\(s\) do hook$'; do
  printf '%s\n' "$med" | grep -Eq "$re" || { echo "divergiu: medir-modelos (revisao) sem /$re/: $med"; FALHAS=$((FALHAS + 1)); }
done
rm -rf "$CASA" "$PROJ"

