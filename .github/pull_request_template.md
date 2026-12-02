## O que muda

<!-- O comportamento antes e depois, em uma ou duas frases. Issue relacionada, se houver. -->

## Verificação

- [ ] `bash scripts/testar.sh` passou (regra nova de hook com os casos dela em `scripts/testes/`)
- [ ] `claude plugin validate --strict .` passou
- [ ] `claude plugin test .` passou, se o mod (`hooks/register.ts`) mudou
- [ ] `README.md` e `docs/como-funciona.md` dizem o comportamento novo
- [ ] `version` do `.claude-plugin/plugin.json` subiu, com a entrada dela no `CHANGELOG.md`
- [ ] carimbo e soma atualizados, se mudou um modelo de `skills/aplicar/modelos/`

<!-- Rodou algo que abre sessão do Claude (avaliação, benchmark, ponta a ponta)? Diga o quê e o resultado. -->
