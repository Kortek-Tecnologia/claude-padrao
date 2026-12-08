---
paths:
  - "scripts/**"
  - "hooks/hooks.json"
---

# Scripts e hooks (sh, bash e awk)

- Scripts em sh/bash POSIX com awk e sed; no Windows rodam no **Git Bash**. `jq` é
  obrigatório: sem ele a trava fecha os agentes que só leem (falha fechado), o hook de modelo
  decide por regex e a conferência do padrão se cala — mantenha esse comportamento. Os lembretes da documentação e da revisão são o
  contrário de propósito: falha aberto, porque commit preso é pior que doc velha.
- Hook roda em toda chamada, e no Windows abrir um processo custa de 100 a 800 ms: leia a
  entrada com o `read` do shell e não abra `cat`, `sed` ou `ls` onde um `case` ou um glob resolve.
- O hook lê `PADRAO_DESLIGAR` e `PADRAO_MODELO_*` do ambiente, sem abrir processo, antes de
  qualquer `jq`/`git`/`awk` (o jq usa `env.NOME`); a trava de leitura não tem chave.
  `PADRAO_VERIFICACAO` é outra coisa: o `medir-modelos.py` e a skill `reorganizar` a leem do
  `.claude/settings.json`, não é do ambiente de hook. `PADRAO_DIR` e `PADRAO_ESPERADO` são nomes
  internos dos testes (`scripts/testes/85-statusline.sh`).
- awk POSIX: sem `[[:classe:]]` nem `{n}` (o CI roda em mawk e no awk do BSD).
