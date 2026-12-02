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

- Linux, macOS, ou Windows com Git Bash.
- `jq`, Python 3.9+ e Claude Code 2.1.326+ (para `claude plugin validate` e `claude plugin test`).

## Regras do código

- Hooks em sh POSIX com awk e sed: no CI do Ubuntu o `sh` é dash e o awk pode ser mawk; no do
  macOS o `sh` é o bash 3.2 e o awk e o sed são os do BSD. Sem
  `[[ ]]`, sem array, sem `[[:classe:]]` nem `{n}` no awk.
- Hook roda em toda chamada, e no Windows abrir um processo custa de 100 a 800 ms: onde um
  `case` ou um glob resolve, não abra `cat`, `sed` nem `ls`.
- A trava de leitura e a conferência do padrão falham fechadas (sem `jq`, negam ou se calam). Os
  lembretes da documentação e da revisão e o das pendências falham abertos. Mantenha cada um como está.
- Python só com a biblioteca padrão, rodado por `scripts/py.sh`.
- TypeScript só no mod (`hooks/register.ts`), sem dependência.
- Arquivos em LF.

## Verificação

```
bash scripts/testar.sh
claude plugin validate --strict .
claude plugin test .
```

O `testar.sh` confere as decisões dos hooks e leva alguns minutos. Regra nova num hook vem com
os casos dela em `scripts/testes/` (um arquivo por tema, que o `testar.sh` carrega em ordem, no mesmo
shell): o que passa e o que é recusado. Regra da trava de leitura vem
também com o caso no bloco do zsh, que roda o comando no shell de verdade quando ele existe. O
CI roda o mesmo no Ubuntu, no Windows e no macOS e valida o plugin e os diagramas Mermaid.

O que abre sessão do Claude custa e não é exigido em PR: a avaliação do revisor
(`avaliacao/revisor/`), o benchmark do ganho (`avaliacao/ganho/`) e o teste de ponta a ponta
das skills. Se rodou, diga no PR o que rodou e o resultado.

## No mesmo commit

A lista do que entra junto (docs, `version`, `CHANGELOG.md`, carimbo dos modelos) está no
[modelo de PR](pull_request_template.md) (a `version` sobe porque o aviso de versão nova compara
com ela; o teste cobra a entrada do CHANGELOG). O `CHANGELOG.md` é para quem usa: o que muda, se fecha
furo (**Segurança**) e se pede o `/padrao:aplicar`. Se o trecho alterado também está no
`README.en.md` (a versão curta em inglês), acerte lá. Carimbo: suba o `modelo X` da primeira
linha, registre a soma em `scripts/testes/80-abertura.sh` e copie o arquivo para `docs/agente/` (o teste
cobra as três coisas).

## Segurança

Furo na trava de leitura ou vazamento de segredo não vai em issue pública: veja o
[SECURITY.md](SECURITY.md).

## Licença

O que você contribui entra sob a licença MIT do repositório. O `statusline/statusline.py` é
código de terceiro, usado com permissão e fora da MIT: mudança nele mantém o crédito.
