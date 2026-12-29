# Como contribuir

O `padrao` é um plugin de Claude Code com opinião: a política de modelos, o que cada hook
recusa e o que o `/padrao:aplicar` grava são escolhas do padrão. Correção de defeito entra
direto por PR. Mudança de comportamento começa por uma issue, para a conversa vir antes do
código.

## Antes de mexer

- [`docs/como-funciona.md`](../docs/como-funciona.md): como as peças se ligam, a árvore de
  decisão de cada hook e como testar. Leia antes de mexer em hook, skill ou teste.
- [`.claude/CLAUDE.md`](../.claude/CLAUDE.md): o mapa do repositório e as regras que o código
  segue.

## Ambiente

- Linux, ou Windows com Git Bash.
- `jq`, Python 3.9+ e Claude Code 2.1.354+ (para `claude plugin validate`).

## Regras do código

As regras estão nas rules, que são a fonte:
[scripts-sh.md](../.claude/rules/scripts-sh.md) (sh e awk POSIX, custo de abrir processo, quem
falha aberto e quem falha fechado), [python.md](../.claude/rules/python.md) e
[modelos-carimbo.md](../.claude/rules/modelos-carimbo.md). Arquivos em LF.

## Verificação

```
bash scripts/testar.sh
claude plugin validate --strict .
```

O `testar.sh` confere as decisões dos hooks e leva alguns minutos; `bash scripts/testar.sh 65`
roda só um tema (o número do arquivo em `scripts/testes/`). Regra nova num hook vem com
os casos dela em `scripts/testes/` (um arquivo por tema, que o `testar.sh` carrega em ordem, no mesmo
shell): o que passa e o que é recusado. Regra da trava de leitura vem
também com o caso em `scripts/testes/30-trava-shell.sh`, que roda o comando de verdade no bash
e, onde houver, no zsh. O
CI roda o mesmo no Ubuntu e no Windows e valida o plugin e os diagramas Mermaid.

O que abre sessão do Claude custa e não é exigido em PR: o teste de ponta a ponta
das skills. Se rodou, diga no PR o que rodou e o resultado.

## No mesmo commit

A lista do que entra junto está no [modelo de PR](pull_request_template.md); o como e o porquê
de cada item (`version`, `CHANGELOG.md`, carimbo), na seção
[Publicar](../docs/como-funciona.md#publicar).

## Segurança

Furo na trava de leitura ou vazamento de segredo não vai em issue pública: veja o
[SECURITY.md](SECURITY.md).

## Licença

O que você contribui entra sob a licença MIT do repositório. O `statusline/statusline.py` é
código de terceiro, usado com permissão e fora da MIT: mudança nele mantém o crédito.
