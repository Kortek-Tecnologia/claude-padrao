# Lote de mover código do /padrao:arrumar

Lido pelo `SKILL.md` ao lado, ao montar o plano (fase 2) e antes do primeiro lote de mover
(fase 3); as regras de toda a execução de lá valem aqui. Mover arquivo-fonte quebra import:
por isso só entra em lote com uma verificação que roda como juiz, e o lote muda onde o arquivo
mora e quem aponta para ele, nunca o que o código faz.

## Quando o par vira lote

O par "de → para" das checagens `E2`, `E4`, `E5` e `E6` com correção `código` vira lote só se:

- o projeto é repositório git (sem git, o lote falho não tem como ser desfeito);
- há **verificação que roda**: `env.PADRAO_VERIFICACAO` do `.claude/settings.local.json` ou do
  `.claude/settings.json` (o local vence), senão o comando de teste que o projeto já tem
  (manifesto, CI, README). Não invente comando nem instale nada;
- nem o arquivo do par nem um consumidor têm alteração sem commit, e o índice está vazio
  (`git diff --cached --quiet`): com algo no índice, o `git revert` que desfaz o lote recusa.

Faltou uma condição: o par vai para o "Fica de fora", com o que o destrava (declarar
`env.PADRAO_VERIFICACAO`, commitar o trabalho em aberto ou tirá-lo do índice). Também fica de fora, com o motivo: nome
que é contrato com quem está fora do repositório (módulo de pacote publicado, entrada de
`exports`, rota, arquivo que outro sistema lê pelo nome); arquivo carregado por nome montado em
tempo de execução (`importlib.import_module(nome)`, `require(variavel)`, glob de plugin) quando
o `git grep` não mostra como o nome se forma; código gerado e de terceiros; destino que já existe
com outro conteúdo.

O destino é o que a régua do item manda: a norma que a ferramenta lê (`testpaths`,
`testMatch`), a norma da linguagem para o nome, ou o que a maioria da pasta pratica.

## A ficha

Antes de planejar, levante quem consome cada par (o `padrao:coletor`, quando forem muitos):
`git grep -nF` do caminho antigo, do nome do arquivo e do nome do módulo sem a extensão; os
imports relativos dos vizinhos; a configuração que cita caminho — manifesto (`main`, `bin`,
`exports`, `scripts`, `packages`), CI, `Dockerfile`, compose, `Makefile`, `tsconfig` (`paths`,
`include`), configuração do runner e do linter; e a documentação que cita o caminho.

Pares que mexem nos mesmos consumidores ficam no mesmo lote. Os lotes de mover vão por último
no plano, depois dos de documentação e infra. Ficha: os pares; cada consumidor com
`arquivo:linha` e a troca exata; a verificação — o comando do projeto e o `git grep -nF` do
caminho antigo e do nome antigo do módulo saindo vazio (ou cada ocorrência que fica com razão
dita, como histórico citado em documento); o risco.

Regras para o executor, além das do `SKILL.md`: `git mv`, nunca copiar e apagar; só mover e
trocar referência — sem refatorar, reformatar nem renomear função, classe ou variável;
consumidor que a ficha não listou e a verificação revelou → pare e devolva.

## Na execução

- **Linha de base:** antes do primeiro lote de mover, confira de novo o índice vazio e rode a
  verificação, guardando a saída. Índice com algo ou verificação falhando → todo lote de mover
  fica `pulado`, com o motivo e a saída: o projeto já está quebrado, e o movimento esconderia isso.
- **Falhou depois do executor:** devolva a saída a ele uma vez (`SendMessage`). Falhou de novo →
  desfaça: commit do lote como no passo 4 do `SKILL.md`, com `(desfeito)` no fim da mensagem, e
  `git revert --no-edit HEAD` (a tentativa fica no histórico, e o trabalho em aberto do usuário
  não é tocado; `git restore` é negado e o `git stash` com caminho não desfaz o `git mv`).
  Grave já a situação `desfeito (<hash>, <hash do revert>)`, com a saída das duas rodadas; na
  retomada, HEAD com `(desfeito)` na mensagem e sem o revert dele → reverta antes de seguir. O
  revert recusou → bloqueio, com o hash do lote no `BLOQUEIO.md`. Não se afrouxa teste para o
  lote passar.
- **Commit:** `arrumar: lote <n> — mover <de> → <para>` (com o prefixo, o lembrete do commit
  deixa passar), com o caminho antigo e o novo na lista do `--`: sem o antigo, a remoção fica no
  índice.
