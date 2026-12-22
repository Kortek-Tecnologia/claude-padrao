#!/bin/sh
# PreToolUse de Agent: trava o modelo do subagent (Opus decide, Sonnet executa e revisa,
# Haiku coleta). Papéis fixos: Plan e padrao:critico opus; Explore, padrao:coletor e padrao:leitor haiku;
# padrao:revisor e padrao:executor sonnet.
# - papel fixo com outro `model`: devolve a chamada reescrita (updatedInput); o `model` da
#   chamada vence o frontmatter, por isso o padrao:* sem `model` passa e o Explore/Plan não;
# - recusa `model` fora de haiku|sonnet|opus (fable, mythos, inherit, ID completo);
# - deixa o `fork` passar (roda no modelo da sessão e ignora `model`).
# Sem jq, ou com o jq falhando (entrada cortada): nega a chamada, qualquer que seja.
# Custo: a entrada vem pelo `read` do shell e um jq só decide e monta a saída.
#
# `PADRAO_DESLIGAR=modelo` (env do settings do projeto) desliga a trava: sai sem decidir nada.
# desligada PECA (scripts/desligada.sh): a peça está em PADRAO_DESLIGAR (vírgula, espaço, tab ou
# quebra de linha), sem abrir processo. Sem o arquivo, nada fica desligado.
case "$0" in */*) aqui=${0%/*} ;; *) aqui=. ;; esac
if [ -r "$aqui/desligada.sh" ]; then . "$aqui/desligada.sh"; else desligada() { return 1; }; fi
nl='
'
entrada=
while IFS= read -r linha || [ -n "$linha" ]; do entrada="$entrada$linha$nl"; done
desligada modelo && exit 0

if command -v jq >/dev/null 2>&1; then
  # Sem saída = a chamada segue. ($q é a aspa simples, que não cabe no programa entre aspas
  # simples do shell.)
  jq -c --arg q "'" '
    def negar(r): {hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny",
      permissionDecisionReason: (r | gsub("[\"\\\\]"; ""))}};
    {Plan: "opus", Explore: "haiku", "padrao:coletor": "haiku", "padrao:leitor": "haiku",
     "padrao:revisor": "sonnet", "padrao:executor": "sonnet",
     "padrao:critico": "opus"} as $papeis
    | (.tool_input.subagent_type // "" | tostring) as $t
    | (.tool_input.model // "" | tostring) as $m
    | $papeis[$t] as $x
    | if $t == "fork" then empty
      elif $x then
        if $m == $x or ($m == "" and ($t | startswith("padrao:"))) then empty
        else {hookSpecificOutput: {
          hookEventName: "PreToolUse",
          permissionDecision: "allow",
          permissionDecisionReason: ("padrao: \($t) travado em model=\($x)"),
          updatedInput: (.tool_input + {model: $x}),
          additionalContext: ("padrao: o subagent \($t) roda em model=\($x) (papel fixo); a chamada foi corrigida.")}}
        end
      elif $m == "" or $m == "haiku" or $m == "sonnet" or $m == "opus" then empty
      else negar("model=\($q)\($m)\($q) fora da politica. Use opus (decidir, planejar, o dificil), sonnet (executar lote com ficha fechada, revisar diff) ou haiku (coletar: busca, leitura, log); sem model o subagent roda em sonnet. Fable e Mythos so na sessao (/model, tecla s), nunca em subagent. Detalhes em docs/agente/padrao-modelos.md.")
      end' 2>/dev/null <<EOF && exit 0
$entrada
EOF
fi

printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"padrao: jq ausente ou com erro, nao da para conferir o modelo do subagent. Instale o jq (obrigatorio para o plugin)."}}'
