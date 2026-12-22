# Regras de documentação do /padrao:arrumar

Valem para o plano (fase 2) e para o executor (fase 3).

- Não documente o que o código já responde: texto que duplica o código desatualiza.
- Sem histórico de alterações dentro da documentação ("mudou em", "antes era"): o histórico
  está no git. O `CHANGELOG` que o projeto publica para quem usa (notas de versão, ou o que
  uma ferramenta de release gera) fica: não é Excesso.
- Regra só fica com o porquê explícito e o código atual a confirmando.
- Uma fonte de verdade por assunto. Conteúdo sem dono claro: prefira remover a reescrever.
- `CLAUDE.md`/`AGENTS.md` só com o que vale em toda sessão. Tema de parte do trabalho →
  `docs/agente/<tema>.md`, com uma linha no índice `## Contexto sob demanda` do `CLAUDE.md`, fora
  do bloco do padrão:
  `| docs/agente/deploy.md | antes de fazer deploy ou mexer no CI |` — gatilho concreto, verbo +
  objeto. Regra presa a caminhos → `.claude/rules/<tema>.md` com `paths:`. Procedimento de vários
  passos → skill em `.claude/skills/`. `@import` não enxuga: carrega sempre.
- No `CLAUDE.md`/`AGENTS.md`, o modelo atual segue instrução em tom normal; a gritada ele aplica
  onde não cabe. Sai ou se reescreve:
  - `IMPORTANTE`, `NUNCA`, `SEMPRE` e afins em maiúsculas → frase simples, com o porquê, que diz
    também onde a regra não vale;
  - "pense bem", "seja minucioso" → nada: é o effort que controla isso;
  - sacrificar gramática ou escrever em estilo telegráfico → sai: o modelo atual já é conciso;
  - mandar escrever o raciocínio na resposta → sai: o Opus 5.6 pode recusar a mensagem;
  - formato que linter ou formatador do projeto já impõe → sai;
  - correção de erro de modelo antigo, sem recorrência no histórico → sai;
  - "nunca" que uma regra de permissão segura (ler arquivo de segredo, comando que publica ou
    apaga sem volta) → a regra entra no `deny` do `.claude/settings.json` no mesmo lote, e no
    texto fica uma frase simples (o modo auto e as sessões na nuvem leem o `CLAUDE.md`). O que só
    um hook ou o CI segura vai para o relatório.
- Arquivo apontado: um tema por arquivo, nome que diga o tema; tema com menos de ~5 linhas não
  vira arquivo; índice com até ~15 linhas; o conteúdo sai do `CLAUDE.md`.
- Rules atômicas, sem sobreposição, com nome que diga quando valem.
- Em código, só comentários e docstrings. Docstring consumida por ferramenta (OpenAPI do
  FastAPI/Pydantic, gerador de docs) no máximo se reduz.
- Antes de remover ou mover um arquivo, confira quem o consome: release-please,
  semantic-release, `readme` do pyproject.toml/package.json, links, badges, CI.
- O lote do `CLAUDE.md` deixa, fora do bloco do padrão, uma regra curta contra documentação
  desnecessária (ajuste a que já houver): não documentar o que o código responde; sem
  histórico de alterações na documentação; regra nova com porquê; tema que não vale em toda sessão vai para `docs/agente/`.
