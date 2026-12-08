# carregado pelo scripts/testar.sh (mesmo shell): hooks sem jq
# Sem jq: a trava de leitura nega o coletor e o hook de modelo nega toda chamada; os demais seguem.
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
for caso in 'deny|trava-leitura.sh|{"agent_type":"Explore","tool_input":{"command":"ls"}}'   'PASSA|trava-leitura.sh|{"agent_type":"general-purpose","tool_input":{"command":"touch f"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"haiku"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x \"model\": \"opus\""}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Explore"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"Plan","model":"sonnet"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:coletor"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:leitor","model":"sonnet"}}'   'deny|travar-modelo-subagent.sh|{"tool_input":{"prompt":"x","subagent_type":"padrao:executor","model":"opus"}}'; do
  esperado=${caso%%|*}; resto=${caso#*|}; hook=${resto%%|*}; entrada=${resto#*|}
  confere "$esperado" "$hook $entrada" "$(semjq "$hook" "$entrada")"
done
# PADRAO_DESLIGAR=modelo vence o jq ausente; a recusa diz o motivo.
confere PASSA "sem jq desligado" "$(PADRAO_DESLIGAR=modelo semjq travar-modelo-subagent.sh '{"tool_input":{"prompt":"x","subagent_type":"Explore","model":"opus"}}')"
case "$(printf '%s' '{"tool_input":{"prompt":"x"}}' | PATH="$SEMJQ_PATH" sh "$D/travar-modelo-subagent.sh")" in *"jq ausente ou com erro"*) ;; *) echo "divergiu (sem jq): recusa sem o motivo do jq"; FALHAS=$((FALHAS + 1)) ;; esac
