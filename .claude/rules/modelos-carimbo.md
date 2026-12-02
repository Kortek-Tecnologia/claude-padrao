---
paths:
  - "skills/aplicar/modelos/**"
---

# Modelos do `/padrao:aplicar`

Mudou `claude-md.md` ou `agente/padrao-*.md`: suba o carimbo `modelo X` da 1ª linha para a
versão nova e registre-o com a soma em `scripts/testes/80-abertura.sh` (o teste cobra). O hook de abertura
compara só o carimbo: sem subir, projeto antigo não é avisado. As cópias (`.claude/settings.json`,
o bloco no fim do `.claude/CLAUDE.md`, `docs/agente/padrao-*.md`) seguem o modelo: copie de novo.
