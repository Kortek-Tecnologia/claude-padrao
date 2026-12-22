# carregado pelo scripts/testar.sh (mesmo shell): skills, frontmatter e onFailure do hooks.json
# Toda skill do menu só roda quando o usuário chama (gravam no global, commitam, movem código);
# a atualizar-docs é a única que o modelo dispara, e fica fora do menu.
for s in skills/*/SKILL.md; do
  case "$s" in
    skills/atualizar-docs/SKILL.md) grep -q '^user-invocable: false$' "$s" || { echo "divergiu: $s sem user-invocable: false"; FALHAS=$((FALHAS + 1)); } ;;
    *) grep -q '^disable-model-invocation: true$' "$s" || { echo "divergiu: $s sem disable-model-invocation: true"; FALHAS=$((FALHAS + 1)); } ;;
  esac
done
# Frontmatter que a política depende: coletor e leitor compactam aos 100K (acima disso o Haiku
# paga a requisição inteira no preço alto), e a atualizar-docs roda num subagent em Sonnet.
for a in coletor leitor; do
  grep -q '^autoCompactWindow: 100000$' "agents/$a.md" || { echo "divergiu: agents/$a.md sem autoCompactWindow: 100000"; FALHAS=$((FALHAS + 1)); }
done
# O `model:` de cada agente e o padrao do papel no travar-modelo-subagent.sh: o hook deixa passar
# `padrao:*` sem `model` contando com o frontmatter.
for par in coletor:haiku leitor:haiku revisor:sonnet critico:sonnet executor:sonnet; do
  grep -q "^model: ${par#*:}\$" "agents/${par%%:*}.md" || { echo "divergiu: agents/${par%%:*}.md sem model: ${par#*:}"; FALHAS=$((FALHAS + 1)); }
done
grep -q '^context: fork$' skills/atualizar-docs/SKILL.md && grep -q '^model: sonnet$' skills/atualizar-docs/SKILL.md ||
  { echo "divergiu: skills/atualizar-docs/SKILL.md sem context: fork e model: sonnet"; FALHAS=$((FALHAS + 1)); }
# O critico nao passa pela trava de leitura (nao tem Bash): so le porque o `tools` dele e fechado.
grep -q '^tools: Read, Grep, Glob$' agents/critico.md || { echo "divergiu: agents/critico.md com ferramenta alem de Read, Grep e Glob"; FALHAS=$((FALHAS + 1)); }
[ -z "$SEMJQ" ] || rm -rf "$SEMJQ"
# onFailure no hooks.json: as travas bloqueiam se o hook falhar; o lembrete da documentação
# deixa seguir, e por extenso — no Code Mode, hook que falha sem a chave recusa a chamada.
falha_de() { jq -c --arg s "$1" '[.hooks.PreToolUse[].hooks[] | select(.command | contains($s)) | .onFailure] | unique' hooks/hooks.json | tr -d '\r'; }
[ "$(falha_de cobrar-docs.sh)" = '["continue"]' ] && [ "$(falha_de trava-leitura.sh)" = '["block"]' ] &&
  [ "$(falha_de travar-modelo-subagent.sh)" = '["block"]' ] ||
  { echo "divergiu: onFailure do hooks.json (travas = block, cobrar-docs = continue)"; FALHAS=$((FALHAS + 1)); }

