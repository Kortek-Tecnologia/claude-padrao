#!/bin/sh
# PreCompact: o que o resumo da compactação tem de preservar. O Claude Code usa o stdout
# deste hook (saída 0, sem bloquear) como instrução do resumo. Vale na sessão principal e
# nos subagents (a entrada do subagent traz `agent_type`), na compactação automática e no
# `/compact`.
#
# - Sessão principal: a lista da seção `Compact instructions` do bloco do CLAUDE.md mais as
#   autorizações (commit, push, deploy) com o escopo de cada uma; o CLAUDE.md é texto e depende
#   de o modelo que resume segui-lo; aqui a instrução chega na hora.
# - Nos dois, cada caminho citado por extenso e o que não deu em nada: sem pedir, o resumo solta o
#   arquivo que parecia sem importância, e a sessão o abre de novo.
# - Subagent: o que ele já coletou ou fez. O coletor e o leitor compactam aos 100K
#   (`autoCompactWindow` no frontmatter: acima disso o Haiku paga a requisição inteira no
#   preço alto), e um resumo que solta os fatos já lidos devolve a coleta pela metade.
# - `/compact <foco>` (o usuário passou instrução: `custom_instructions` não é null nem vazio) → cala:
#   o foco pedido vale sozinho.
# - Nunca bloqueia nem falha: sem entrada legível, imprime a lista da sessão do mesmo jeito.
#   No hooks.json leva `onFailure: "continue"`.
# Sem jq e sem abrir processo: a entrada é lida com o `read` do shell.
# `PADRAO_DESLIGAR=compactacao` (env do settings do projeto) cala o hook.
# desligada PECA (scripts/desligada.sh): a peça está em PADRAO_DESLIGAR (vírgula, espaço, tab ou
# quebra de linha), sem abrir processo. Sem o arquivo, nada fica desligado.
case "$0" in */*) aqui=${0%/*} ;; *) aqui=. ;; esac
if [ -r "$aqui/desligada.sh" ]; then . "$aqui/desligada.sh"; else desligada() { return 1; }; fi
nl='
'
entrada=
while IFS= read -r linha || [ -n "$linha" ]; do entrada="$entrada$linha$nl"; done
desligada compactacao && exit 0
case "$entrada" in
  *'"custom_instructions":null'* | *'"custom_instructions": null'* | *'"custom_instructions":""'* | *'"custom_instructions": ""'*) ;;
  *'"custom_instructions"'*) exit 0 ;;
esac
case "$entrada" in
  *'"agent_type"'*)
    printf '%s\n' 'Ao resumir, preserve por extenso e sem parafrasear: a tarefa recebida, com o formato de resposta pedido; cada caminho de arquivo e pasta citado ate aqui, completo, com o que foi feito ou decidido em cada um; cada fato ja coletado, com arquivo:linha e o trecho exato; o que foi procurado, aberto, rodado ou pulado, inclusive o que nao deu em nada; o que ja foi alterado e a saida real das verificacoes; e a lista do que ainda falta ler ou fazer.'
    ;;
  *)
    printf '%s\n' 'Ao resumir, preserve por extenso: o plano aprovado e o que falta dele; as decisoes tomadas, com as que o usuario pode querer desfazer; cada caminho de arquivo e pasta citado ate aqui, completo, com o que foi feito ou decidido em cada um; o que foi procurado, aberto, rodado ou pulado, inclusive o que nao deu em nada; os arquivos alterados; a saida real da ultima verificacao (comando e resultado); e as autorizacoes que o usuario deu (commit, push, deploy), com o escopo de cada uma.'
    ;;
esac
exit 0
