# carregado pelo scripts/testar.sh (mesmo shell): instruir-compactacao.sh
# Instrução da compactação (instruir-compactacao.sh, evento PreCompact): o stdout vira instrução
# do resumo. Sai na automática e no /compact sem foco; cala quando o usuário passou o foco dele;
# entrada vazia não o cala (nunca falha nem bloqueia).
comp() { printf '%s' "$1" | sh "$D/instruir-compactacao.sh"; }
for e in '{"hook_event_name":"PreCompact","trigger":"auto","custom_instructions":null}' '{"trigger": "manual", "custom_instructions": null}' '{"trigger":"manual","custom_instructions":""}' '{"trigger": "manual", "custom_instructions": ""}' ''; do
  case "$(comp "$e")" in *"plano aprovado"*"decisoes tomadas"*"arquivos alterados"*"ultima verificacao"*) ;; *) echo "divergiu: instruir-compactacao calou em: $e"; FALHAS=$((FALHAS + 1)) ;; esac
done
# no subagent (a entrada traz agent_type) a instrução é outra: os fatos já coletados e o que falta
case "$(comp '{"agent_id":"a1","agent_type":"padrao:coletor","hook_event_name":"PreCompact","trigger":"auto","custom_instructions":null}')" in
  *"plano aprovado"*) echo "divergiu: instruir-compactacao deu ao subagent a instrucao da sessao"; FALHAS=$((FALHAS + 1)) ;;
  *"tarefa recebida"*"fato ja coletado"*"arquivo:linha"*"falta ler"*) ;;
  *) echo "divergiu: instruir-compactacao sem a instrucao do subagent"; FALHAS=$((FALHAS + 1)) ;;
esac
# os dois textos pedem cada caminho por extenso e o que nao deu em nada
for e in '' '{"agent_type":"padrao:executor","trigger":"auto","custom_instructions":null}'; do
  case "$(comp "$e")" in *"cada caminho de arquivo"*completo*"nao deu em nada"*) ;; *) echo "divergiu: instruir-compactacao sem os caminhos por extenso em: $e"; FALHAS=$((FALHAS + 1)) ;; esac
done
# PADRAO_DESLIGAR=compactacao: nada impresso; com outra peca desligada, a lista de sempre
[ -z "$(PADRAO_DESLIGAR=compactacao comp '{"trigger":"auto","custom_instructions":null}')" ] ||
  { echo "divergiu: instruir-compactacao falou com PADRAO_DESLIGAR=compactacao"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR="docs, compactacao" comp '')" ] ||
  { echo "divergiu: instruir-compactacao falou com 'docs, compactacao'"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR=$'docs\tcompactacao' comp '{"trigger":"auto","custom_instructions":null}')" ] ||
  { echo "divergiu: instruir-compactacao falou com docs<TAB>compactacao"; FALHAS=$((FALHAS + 1)); }
[ -z "$(PADRAO_DESLIGAR=$'docs\ncompactacao' comp '{"trigger":"auto","custom_instructions":null}')" ] ||
  { echo "divergiu: instruir-compactacao falou com docs<NL>compactacao"; FALHAS=$((FALHAS + 1)); }
case "$(PADRAO_DESLIGAR=docs comp '{"trigger":"auto","custom_instructions":null}')" in *"plano aprovado"*) ;; *) echo "divergiu: instruir-compactacao calou com PADRAO_DESLIGAR=docs"; FALHAS=$((FALHAS + 1)) ;; esac
[ -z "$(comp '{"trigger":"manual","custom_instructions":"so o plano de migracao"}')" ] ||
  { echo "divergiu: instruir-compactacao falou por cima do foco do usuario"; FALHAS=$((FALHAS + 1)); }
[ "$(jq -c '[.hooks.PreCompact[].hooks[] | select(.command | contains("instruir-compactacao.sh")) | .onFailure]' hooks/hooks.json | tr -d '\r')" = '["continue"]' ] ||
  { echo "divergiu: hooks.json: PreCompact sem o instruir-compactacao.sh com onFailure continue"; FALHAS=$((FALHAS + 1)); }

