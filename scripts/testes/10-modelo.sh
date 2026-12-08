# carregado pelo scripts/testar.sh (mesmo shell): trava de modelo dos subagents
# Subagent sem model segue (o CLAUDE_CODE_SUBAGENT_MODEL do padrão o põe em
# sonnet); Plan, Explore e os agentes do plugin com outro model são corrigidos
# (allow + updatedInput); model fora de haiku|sonnet|opus é recusado.
rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"fork"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"fork","model":"fable"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"haiku"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor","model":"sonnet"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"sonnet"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"opus"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}
PASSA	{"tool_input":{"prompt":"usa \"model\": \"opus\" aqui","subagent_type":"general-purpose"}}
PASSA	{"tool_input":{"prompt":"x"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"sonnet"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"haiku"}}
deny	{"tool_input":{"prompt":"x","model":"fable"}}
deny	{"tool_input":{"prompt":"x","model":"mythos"}}
deny	{"tool_input":{"prompt":"x","model":"inherit"}}
deny	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"claude-opus-5-5"}}
CASOS

# jq que falha (entrada cortada, sem a chave de fechamento) vale como jq ausente: cai no caminho por regex.
rodar travar-modelo-subagent.sh raw <<'CASOS'
deny	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}
deny	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"sonnet"}
CASOS
printf '%s' '{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}' | sh "$D/travar-modelo-subagent.sh" |
  jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'model=haiku' ||
  { echo "divergiu: entrada cortada do Explore sem model=haiku na recusa"; FALHAS=$((FALHAS + 1)); }

# A correção mantém o resto da chamada e só troca o model.
corrigida=$(printf '%s' '{"tool_input":{"prompt":"p","description":"d","subagent_type":"Explore","model":"opus"}}' |
  sh "$D/travar-modelo-subagent.sh" | jq -c '.hookSpecificOutput.updatedInput')
[ "$corrigida" = '{"prompt":"p","description":"d","subagent_type":"Explore","model":"haiku"}' ] ||
  { echo "divergiu: Explore corrigido para $corrigida"; FALHAS=$((FALHAS + 1)); }
# A recusa do fable diz onde ele vale (o medir reconhece a recusa por "fora da politica").
printf '%s' '{"tool_input":{"prompt":"x","model":"fable"}}' | sh "$D/travar-modelo-subagent.sh" |
  jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'fora da politica.*Fable e Mythos so na sessao' ||
  { echo "divergiu: recusa do fable sem o texto esperado"; FALHAS=$((FALHAS + 1)); }
# PADRAO_DESLIGAR=modelo: a trava sai sem decidir (nem corrige nem recusa); com outra peca
# desligada, as duas decisoes de sempre.
PADRAO_DESLIGAR=modelo rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
PADRAO_DESLIGAR="docs, modelo" rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"haiku"}}
CASOS
PADRAO_DESLIGAR=docs rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
deny	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
# separador tab ou quebra de linha entre as pecas (scripts/desligada.sh, o mesmo nos cinco hooks)
PADRAO_DESLIGAR=$'docs\tmodelo' rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
CASOS
PADRAO_DESLIGAR=$'docs\nmodelo' rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
CASOS
PADRAO_DESLIGAR=$'docs\trevisao' rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}
CASOS
# sem o desligada.sh ao lado (instalacao quebrada) a trava segue decidindo, como sem a variavel
SD=$(mktemp -d)
cp "$D/travar-modelo-subagent.sh" "$D/cobrar-pergunta.sh" "$SD/"
[ "$(printf '%s' '{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}' | sh "$SD/travar-modelo-subagent.sh" | jq -r '.hookSpecificOutput.permissionDecision')" = allow ] ||
  { echo "divergiu: travar-modelo sem o desligada.sh deixou de decidir"; FALHAS=$((FALHAS + 1)); }
[ "$(printf '%s' "$(jq -cn '{session_id: "s", last_assistant_message: "Não fiz commit."}')" | PADRAO_DESLIGAR=pendencias sh "$SD/cobrar-pergunta.sh" | jq -r '.decision // empty' | tr -d '\r')" = block ] ||
  { echo "divergiu: cobrar-pergunta sem o desligada.sh deixou de cobrar"; FALHAS=$((FALHAS + 1)); }
rm -rf "$SD"
# PADRAO_MODELO_*: o modelo de cada papel. Papel fora do padrao corrige tambem o padrao:* sem
# `model` (o `model` da chamada vence o frontmatter); papel no padrao segue como sempre; valor
# invalido (fable, maiuscula) vale o padrao; tipo livre segue recusado; PADRAO_DESLIGAR=modelo vence.
PADRAO_MODELO_COLETA=sonnet rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"Explore"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}
deny	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
PADRAO_MODELO_PLANO=sonnet rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
CASOS
PADRAO_MODELO_EXECUCAO=opus rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"sonnet"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor"}}
CASOS
for invalido in fable Opus mythos inherit claude-opus-5-5 ""; do
  PADRAO_MODELO_REVISAO=$invalido rodar travar-modelo-subagent.sh raw <<'CASOS'
allow	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"opus"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"sonnet"}}
CASOS
done
PADRAO_DESLIGAR=modelo PADRAO_MODELO_COLETA=sonnet rodar travar-modelo-subagent.sh raw <<'CASOS'
PASSA	{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}
PASSA	{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}
CASOS
# o modelo da correcao e o configurado (e o resto da chamada fica)
corrigida=$(printf '%s' '{"tool_input":{"prompt":"p","subagent_type":"padrao:coletor"}}' |
  PADRAO_MODELO_COLETA=sonnet sh "$D/travar-modelo-subagent.sh" | jq -c '.hookSpecificOutput.updatedInput')
[ "$corrigida" = '{"prompt":"p","subagent_type":"padrao:coletor","model":"sonnet"}' ] ||
  { echo "divergiu: padrao:coletor sem model com PADRAO_MODELO_COLETA=sonnet corrigido para $corrigida"; FALHAS=$((FALHAS + 1)); }
corrigida=$(printf '%s' '{"tool_input":{"prompt":"p","subagent_type":"Plan","model":"opus"}}' |
  PADRAO_MODELO_PLANO=sonnet sh "$D/travar-modelo-subagent.sh" | jq -r '.hookSpecificOutput.updatedInput.model + "|" + .hookSpecificOutput.permissionDecisionReason')
case "$corrigida" in "sonnet|padrao: Plan travado em model=sonnet") ;; *) echo "divergiu: Plan com PADRAO_MODELO_PLANO=sonnet: $corrigida"; FALHAS=$((FALHAS + 1)) ;; esac

