---
paths:
  - "scripts/**"
  - "hooks/hooks.json"
---

# Scripts e hooks (sh, bash e awk)

- Scripts em sh/bash POSIX com awk e sed; no Windows rodam no **Git Bash**. Os hooks são sh
  POSIX, porque no CI do Ubuntu o `sh` é dash: sem `[[ ]]` nem array. `jq` é
  obrigatório: sem ele a trava fecha os agentes que só leem (falha fechado), o hook de modelo
  nega a chamada e a conferência do padrão se cala — mantenha esse comportamento. Os lembretes da
  documentação, da revisão e das pendências são o contrário de propósito: falha aberto, porque
  commit ou turno preso é pior que doc velha.
- Hook roda em toda chamada, e no Windows abrir um processo custa de 100 a 800 ms: leia a
  entrada com o `read` do shell e não abra `cat`, `sed` ou `ls` onde um `case` ou um glob resolve.
- O hook lê `PADRAO_DESLIGAR` do ambiente, sem abrir processo, antes de
  qualquer `jq`/`git`/`awk`; a trava de leitura não tem chave.
  `PADRAO_VERIFICACAO`: o `verificar.sh` a lê do ambiente; o `medir-modelos.py` e a skill
  `arrumar`, do `.claude/settings.json` e do `.claude/settings.local.json`, que vence.
- A trava de leitura (`so-le.awk`) não acompanha o shell: nega o que teria de interpretar
  (variável, substituição, várias linhas). Comando novo na lista só se nenhum argumento dele
  grava nem executa, com caso em `scripts/testes/30-trava-shell.sh`, que roda no shell de verdade.
- awk POSIX: sem `[[:classe:]]` nem `{n}` (o CI roda em mawk).
