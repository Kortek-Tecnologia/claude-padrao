# carregado pelo scripts/testar.sh (mesmo shell): hooks sem jq
# Sem jq: o coletor é negado; os demais seguem; o hook de modelo cai na regex.
# PATH sem jq: tira as pastas que têm jq; se algum comando sumir junto (Linux, tudo em
# /usr/bin), monta uma pasta de symlinks só com o que os hooks usam.
SEMJQ_PATH=$(printf '%s' "$PATH" | tr ':' '
' | while IFS= read -r d; do
  [ -x "$d/jq" ] || [ -x "$d/jq.exe" ] || printf '%s:' "$d"; done)
SEMJQ=
# (no macOS o jq mora em /usr/bin e o sh em /bin: o sh sobra, mas tr, sed e head somem —
# por isso a conferência é de todos os que os hooks usam, não só do sh)
semjq_falta=
for b in sh cat grep sed tr head find awk dirname printf cut; do
  PATH="$SEMJQ_PATH" command -v "$b" >/dev/null 2>&1 || semjq_falta=1
done
if [ -n "$semjq_falta" ]; then
  SEMJQ=$(mktemp -d)
  for b in sh cat grep sed tr head find awk dirname printf cut; do
    ln -s "$(command -v "$b")" "$SEMJQ/$b"
  done
  SEMJQ_PATH=$SEMJQ
fi
semjq() { printf '%s' "$2" | PATH="$SEMJQ_PATH" sh "$D/$1" | grep -o '"permissionDecision":"[a-z]*"' | cut -d'"' -f4; }
confere() { [ "${3:-PASSA}" = "$1" ] || { echo "divergiu (sem jq): esperado $1, veio ${3:-PASSA} - $2"; FALHAS=$((FALHAS + 1)); }; }
for caso in 'deny|trava-leitura.sh|{"agent_type":"Explore","tool_input":{"command":"ls"}}'   'PASSA|trava-leitura.sh|{"agent_type":"general-purpose","tool_input":{"command":"touch f"}}'   'PASSA|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}'   'PASSA|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x \"model\": \"opus\""}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Explore"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"sonnet"}}'   'PASSA|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"sonnet"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"opus"}}'; do
  esperado=${caso%%|*}; resto=${caso#*|}; hook=${resto%%|*}; entrada=${resto#*|}
  confere "$esperado" "$hook $entrada" "$(semjq "$hook" "$entrada")"
done
# PADRAO_MODELO_* sem jq: o papel configurado vale na regex tambem (recusa com o modelo certo);
# padrao:* sem model so passa com o papel no padrao; valor invalido vale o padrao.
sj_coleta='{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}'
confere deny "sem jq coleta=sonnet, coletor sem model" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh "$sj_coleta")"
confere deny "sem jq coleta=sonnet, Explore haiku" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}')"
confere PASSA "sem jq coleta=sonnet, coletor sonnet" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor","model":"sonnet"}}')"
confere PASSA "sem jq coleta=sonnet, executor sem model" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}')"
confere deny "sem jq coleta=sonnet, tipo livre fable" "$(PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"general-purpose","model":"fable"}}')"
confere deny "sem jq plano=sonnet, Plan opus" "$(PADRAO_MODELO_PLANO=sonnet semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"opus"}}')"
confere deny "sem jq execucao=opus, executor sem model" "$(PADRAO_MODELO_EXECUCAO=opus semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:executor"}}')"
confere deny "sem jq revisao=Opus (invalido), revisor opus" "$(PADRAO_MODELO_REVISAO=Opus semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor","model":"opus"}}')"
confere PASSA "sem jq revisao=fable (invalido), revisor sem model" "$(PADRAO_MODELO_REVISAO=fable semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"padrao:revisor"}}')"
confere PASSA "sem jq desligado, coleta=sonnet, coletor sem model" "$(PADRAO_DESLIGAR=modelo PADRAO_MODELO_COLETA=sonnet semjq travar-modelo-subagent.sh "$sj_coleta")"
case "$(printf '%s' "$sj_coleta" | PADRAO_MODELO_COLETA=sonnet PATH="$SEMJQ_PATH" sh "$D/travar-modelo-subagent.sh")" in *"model=sonnet (papel fixo)"*) ;; *) echo "divergiu (sem jq): recusa sem o modelo configurado na mensagem"; FALHAS=$((FALHAS + 1)) ;; esac
