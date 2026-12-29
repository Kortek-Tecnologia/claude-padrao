# padrao

[![testes](https://github.com/Kortek-Tecnologia/claude-padrao/actions/workflows/testes.yml/badge.svg)](https://github.com/Kortek-Tecnologia/claude-padrao/actions/workflows/testes.yml)

Plugin de [Claude Code](https://code.claude.com) que deixa todo projeto no mesmo padrão e o
mantém assim com hooks, não com disciplina: configuração **no projeto** e global limpo, agentes
que só leem **travados em leitura**, documentação **curta e verdadeira**, e modelos com
**papéis fixos** (Opus 5.6 decide, Sonnet 5.6 executa lote com ficha, Haiku 5.5 coleta).
Funciona no Windows (Git Bash) e no Linux.

[O que ele resolve](#o-que-ele-resolve) · [Comece em cinco minutos](#comece-em-cinco-minutos) ·
[O que foi medido](#o-que-foi-medido) · [Os comandos](#os-comandos) ·
[O que roda sozinho](#o-que-roda-sozinho) · [Modelos e delegação](#modelos-e-delegação) ·
[Onde mora cada configuração](#onde-mora-cada-configuração) · [Configurar](#configurar) ·
[Instalar](#instalar) · [Atualizar](#atualizar) · [Desfazer](#desfazer) ·
[Segurança e limites](#segurança-e-limites) · [Desenvolver](#desenvolver) · [Licença](#licença)

## O que ele resolve

| Problema | O que o padrão faz |
|---|---|
| Configuração solta no `~/.claude` muda o comportamento de um projeto para outro sem ninguém ver | Leva tudo para o projeto, versionado; o global fica só com a interface do terminal |
| Documentação que mente (porta errada, comando velho) e `CLAUDE.md` inchado, pago em toda sessão | `/padrao:arrumar` levanta e corrige com um OK; antes de cada commit, a doc que o diff deixou falsa é corrigida. O que o código responde não se documenta |
| Arquivo fora do lugar, cópia `_final`, resíduo versionado e versão solta (`latest`, branch, sem lockfile) | `/padrao:arrumar` confere a estrutura pela convenção do próprio projeto e fixa as versões na que está em uso |
| Subagent de coleta ou de revisão, que devia só ler, gravando arquivo ou rodando comando que altera o projeto | Trava de leitura: nesses agentes o Bash só aceita comando de leitura sem nada para o shell expandir, e toda ferramenta que grava fica fechada |
| Subagent herdando o modelo da sessão, ou subindo num modelo fora do combinado | Papel fixo por modelo, travado por hook; `/padrao:medir` mostra, pelos transcripts, se a delegação aconteceu |

## Comece em cinco minutos

1. **Instale no projeto**, com os dois comandos e os requisitos de [Instalar](#instalar); os
   hooks já valem nas sessões dele ([o que roda sozinho](#o-que-roda-sozinho)).
2. **Veja antes de mudar:** `/padrao:aplicar só o plano` mostra o que iria para onde, e para.
3. **Aplique com um OK:** `/padrao:aplicar` guarda o global como era antes de gravar. **Não
   serviu?** [Desfazer](#desfazer).

## O que foi medido

O que tem número está aqui; o que não tem, também. Recusas medidas: [`docs/como-funciona.md`](docs/como-funciona.md#o-que-ficou-de-fora).

- **Revisor** (`padrao:revisor`, Sonnet 5.5): em 18 diffs de teste achou os 12 defeitos
  plantados, no lugar do gabarito, sem defeito falso nos 6 de controle (o conjunto saturou: serve
  de regressão, não de prova). Em 14 dias de uso real, 25 de 31 revisões trouxeram achado que a
  sessão corrigiu; num projeto ele entrava em no máximo 2 de ~14 commits de 200+ linhas, e por
  isso o plugin lembra dele no commit grande (quantos lembretes são atendidos: não medido).
- **Teto de compactação em 400K:** em 14 dias de uso real, mais de 30 compactações, mediana de
  365K, nenhuma requisição acima de 367K. Um teto menor não baixa o custo de forma que se
  sustente (4% a 6% na simulação, dentro do erro): o contexto volta em 100K a 125K.
- **Economia de custo: não demonstrada.** Num benchmark de issues do SWE-bench Verified no sympy
  (Opus 5.5, sem e com o plugin), o acerto foi igual (15 de 21 em cada braço), nenhuma sessão
  delegou e a diferença de custo ficou no ruído. O ganho em sessão longa não foi medido.
- Os números do revisor e do benchmark são da 2.21 ou anteriores, de um harness que saiu do
  repositório na 3.0.0. As decisões de cada hook são conferidas a cada push, no Ubuntu e no
  Windows (a trava, no bash e no zsh de verdade).

## Os comandos

| Comando | Quando | Pergunta |
|---|---|---|
| `/padrao:aplicar [só o plano]` | ao adotar o padrão, ou quando o hook de abertura avisar | um OK no plano |
| `/padrao:arrumar [foco]` | quando a documentação ou o `CLAUDE.md` envelhecerem | um OK no plano |
| `/padrao:medir` | para ver se a política de modelos pegou | nenhuma |

Só rodam quando você os chama (`disable-model-invocation`); quando a abertura avisa, o Claude
pede que você rode o `/padrao:aplicar`.

### `/padrao:aplicar` — o global vai para o projeto

Inventário do global (só lê; de `env` e MCP, só os nomes) → plano, item por item → seu OK →
backup em `.claude/backup-global-<data>/` (fora do git, sem o `~/.claude.json`) → projeto →
global limpo → o hook de abertura confere e fica calado. `só o plano` para antes de gravar, nem o
backup. Cada item vai para um destino:

- **Descartados** (o padrão fixa): `model`, `effortLevel`, `modelSettings`, `fallbackModel`,
  `cleanupPeriodDays`, `workflowSizeGuideline`, `disableClaudeAiConnectors`. E as sobras de modelo antigo:
  `maxEffortLevel` solto, `alwaysThinkingEnabled` e, de `env`, `MAX_THINKING_TOKENS`,
  `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING` e `CLAUDE_CODE_MAX_OUTPUT_TOKENS`.
- **`.claude/settings.json`** (time, no git): `env`, `hooks`, `permissions.ask`,
  `enabledPlugins`, `extraKnownMarketplaces`. O projeto ganha o `deny` do padrão (leitura de
  `.env`, `.env.local`, `.env.*.local`, `.env.production`, com `.env.example` legível; `~/.ssh` e `~/.aws`; o git que descarta trabalho), uma regra para cada
  arquivo de segredo ignorado que o projeto tenha (o plano propõe), e o `ask` que pergunta antes
  de editar o global e os settings e hooks do projeto.
- **`.claude/settings.local.json`** (pessoal, fora do git): `env` com nome de segredo (TOKEN, KEY,
  SECRET, PASS, URL…), idioma, tema, e o `ask` de `git push` e de merge (`gh pr merge`, `gh api *merge*`). `outputStyle`: o projeto leva o `Concise`, e o seu só vai
  para o local se você quiser. `permissions.allow`: pergunta regra a regra, time ou pessoal.
- **`CLAUDE.md` do projeto:** só o fato durável do `CLAUDE.md` global e das memórias; preferência
  pessoal vai para o `CLAUDE.local.md`, fora do git. Agents, skills, commands e rules vão para o
  `.claude/` do projeto; MCP do escopo user ou local, para o `.mcp.json` (segredo por `${VAR}`);
  plugins do escopo user, para `claude plugin install … --scope project`.

O bloco que entra no `CLAUDE.md` é curto: o detalhe fica em arquivos lidos **sob demanda**, num
índice "arquivo → quando ler" (sem `@import`, que carregaria tudo em toda sessão). Ele diz como o
Claude decide: segue no reversível, para no irreversível e, ao fechar, não deixa pendência em
lista aberta (vira pergunta com opções). Extras: servidor de linguagem já instalado ganha a
oferta do plugin de LSP; comando de verificação próprio vai em `env.PADRAO_VERIFICACAO`
(separados por `;`; o `/padrao:medir` o conta e o `/padrao:arrumar` o usa como juiz ao mover código); com
`AGENTS.md`, o plano põe `@AGENTS.md` na primeira linha do `CLAUDE.md`.

### `/padrao:arrumar` — levantar, um OK, executar tudo

O levantamento só lê e não pergunta: cada dúvida chega ao OK já com a resposta recomendada, e você
aprova tudo, escolhe lotes ou pede só o diagnóstico. Aprovado, cada lote passa pelo
`padrao:executor` e pela verificação de verdade e vira um commit no branch `padrao/arrumar-<data>`;
no fim, o `padrao:revisor` confere o conjunto. Sem push (`git revert <hash>` desfaz um lote).
O rascunho fica em `_audit/`, fora dos commits, e se a execução parar, rodar de novo retoma.
Foco opcional: `só docs`, `só infra`, `só a estrutura`, `só as versões`, `só o CLAUDE.md`.

- **O que muda:** documentação, estrutura de arquivos, versões fixadas (a stack em dia só é relatada), `CLAUDE.md` (o que não
  vale em toda sessão vai para `docs/agente/<tema>.md`; instrução em maiúsculas volta a texto
  simples, e o "nunca" que uma regra de permissão segura vira regra no `deny`) e infraestrutura. Código, só comentário, docstring e o lugar do arquivo (abaixo).
- **Segurança, só com evidência** (`S1`–`S8`): segredo versionado ou no histórico, `.env` fora do
  `.gitignore`, debug em produção, dependência vulnerável, permissão larga do CI, skill do projeto
  com efeito colateral que o Claude pode disparar sozinho, branch padrão sem proteção no GitHub. Mudança de código ou troca de chave vai
  para o relatório.
- **Estrutura, por convenção** (`E1`–`E7`): sem árvore obrigatória; a régua é a norma que uma
  ferramenta do projeto lê, a da linguagem ou o que o projeto pratica em 4 de cada 5 casos.
- **Versões fixadas** (`V1`–`V6`): lockfile, instalação sem versão exata, tag de imagem que anda,
  action por branch. Fixar não é atualizar: a referência solta vira a versão que resolve hoje.
- **Stack em dia, só relatada** (`D1`–`D3`): runtime ou framework fora de suporte (pelo
  [endoflife.date](https://endoflife.date)), dependência direta duas ou mais versões maiores
  atrás, pacote que o registro marca como depreciado. Subir versão muda comportamento: vai para
  o relatório com o destino de menor salto, nunca em lote.
- **Move, com a verificação como juiz:** documentação, configuração, CI e script que o código não
  importa entram em lote, com toda referência ao caminho antigo no mesmo commit. Arquivo-fonte
  fora da convenção entra em lote de mover, por último, **só com verificação que roda**
  (`env.PADRAO_VERIFICACAO` ou o teste do projeto) e passando antes: só `git mv` e a troca em cada
  consumidor, sem refatorar; lote cuja verificação falha duas vezes é desfeito com `git revert`.
  Sem verificação, ou nome que é contrato externo (pacote publicado, `exports`, rota), o par
  "de → para" fica no relatório.

### `/padrao:medir` — a delegação pegou?

Lê os transcripts locais do projeto (últimos 14 dias) e mostra: as correções e recusas do hook de
modelo; por commit, se houve `atualizar-docs`, revisão e verificação antes (e quantos lembretes
do hook foram seguidos); subagents por tipo e modelo; tokens e custo por modelo; contexto por
requisição da sessão principal; Haiku acima de 100K. Haiku perto de zero com muita entrada no Opus
= leitura que devia ter ido ao coletor. O custo é estimativa a preço de lista, na data do
cabeçalho. Commit sem verificação = nem teste ou build, nem revisor, nem lote pelo executor desde
o commit anterior (só mede; o hook de verificação do fim do turno é à parte, e o que roda num pre-commit não entra na conta).

## O que roda sozinho

| Peça | Quando | O que faz |
|---|---|---|
| Hook de abertura | ao abrir ou retomar a sessão | avisa (nunca corrige) se algo voltou para o global, se o projeto saiu do padrão, se uma variável de ambiente fura a política (`CLAUDE_CODE_EFFORT_LEVEL`, `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`, agent teams ligado), se o bloco do `CLAUDE.md` ou os `docs/agente/padrao-*.md` são de outro modelo, ou se há versão nova do plugin |
| Hook de modelo | toda chamada de subagent | corrige o modelo dos papéis fixos e recusa modelo fora da política; sem `jq`, nega a chamada |
| Trava de leitura | Bash, MCP e ferramentas que gravam, nos agentes que só leem | `Explore`, coletor, leitor e revisor só leem: o que grava, redireciona ou executa é recusado, com o motivo ([Segurança e limites](#segurança-e-limites)) |
| `atualizar-docs` e lembrete | antes de cada `git commit` | corrige só a doc que o diff deixou falsa (num subagent em Sonnet); se não rodou desde o commit anterior, o commit é recusado uma vez e a repetição passa; mudança só de documentação passa sem lembrete |
| Lembrete da revisão | `git commit` da sessão principal com 200+ linhas de código | se não houve revisão na sessão, recusa uma vez e manda chamar o `padrao:revisor` |
| Instrução da compactação | toda compactação, da sessão e dos subagents | diz ao resumo o que preservar (plano, decisões, cada caminho de arquivo por extenso, última verificação, autorizações; no subagent, a tarefa e os fatos coletados); `/compact <foco>` vale sozinho |
| Lembrete das pendências | fim de turno da sessão principal | se a resposta termina com oferta ou pendência em aberto, recusa uma vez e manda só perguntar, com opções |
| Verificação do projeto | fim de turno da sessão principal que mudou código (documentação e commit do que já foi verificado não contam) | roda o `env.PADRAO_VERIFICACAO` em segundo plano (o turno fecha sem esperar); falhou, acorda o Claude com a saída, até a 3ª falha seguida da sessão; a mesma árvore não roda duas vezes |
| Status line | sempre | modelo, effort, contexto, limites e cache |

Parte delas se desliga por projeto, menos a trava de leitura ([Configurar](#configurar)).
```
Opus 5.6 · loja · main · medium
ctx █░░░░░░░░░ 12% 120k/1M  │  5h ███░░░░░░░ 31% (resets 2h10m)  │  cache 4:12 of 5m
```

Modelo em vermelho fora do Opus 5.6 1M; em amarelo o que é ajuste só da sessão (effort fora de
medium, Fable 5.2 ou Mythos 5.2). Como cada hook decide: [docs/como-funciona.md](docs/como-funciona.md).

## Modelos e delegação

| Papel | Agente | Modelo |
|---|---|---|
| decidir, planejar, o difícil | a sessão; `Plan` | Opus 5.6 (1M) |
| executar lote com ficha fechada | `padrao:executor` | Sonnet |
| revisar diff grande ou arriscado, antes do commit (só lê) | `padrao:revisor` | Sonnet |
| criticar o que alguém vai ver (tela, arte, vídeo), antes de entregar (só lê) | `padrao:critico` | Opus |
| coletar o que é amplo: muitos arquivos, log longo, saída de CI (só leem) | `padrao:coletor`, `padrao:leitor`, `Explore` | Haiku |

- Opus e Sonnet 5.6 e Haiku 5.5, com **1M de contexto** e effort **medium**; o `/effort` muda só a sessão em
  curso, em qualquer modelo **até `max`**, e `/effort ultracode` liga os workflows automáticos. Os papéis são fixos: o hook corrige a chamada que traga outro modelo. Subagent de tipo
  livre sem `model` roda em Sonnet; subagent não abre subagent.
- **Teto de 400K na sessão:** a compactação dispara aos 400K, não perto de 1M, porque cada
  requisição relê o contexto inteiro (vale também no Fable 5.2 e no Mythos 5.2); sessão que
  precisar de mais: `claude --autocompact 1M`. **Lote com ficha vai para o executor** quando tem
  muitos passos ou a sessão já está longa; em sessão curta, a própria sessão o faz.
- **Tarefa que pede mais**, um degrau por vez: um teste que rode; um nível de effort (`/effort
  high`, ou `ultrathink` por um turno); `/effort xhigh` ou `max` para o difícil que tem
  verificação; por fim, o Fable 5.2 só na sessão (`/model`, tecla `s`), que custa o dobro do
  Opus; troque depois de `/compact` (o cache é por modelo). O Mythos 5.2 é o mesmo degrau. Em subagent os dois são recusados. Os
  aliases (`opus`, `sonnet`, `haiku`, `fable`) apontam fixo para o 5.6, o Haiku 5.5 e o Fable 5.2.
- **Coletor e leitor** (o leitor roda sem o `CLAUDE.md`, para análise que não pode se contaminar
  pela documentação) compactam aos 100K: acima disso o Haiku paga a requisição inteira cinco
  vezes mais caro. `maxTurns`: coletor e leitor 30, revisor 40, executor 100, crítico 25.
- **Crítico:** recebe só as imagens, o público e onde a peça será vista, passa por uma lista tirada
  de defeitos reais e dos guias de layout (Apple, Material, Fluent, Carbon, Atlassian, Ant), e lê o
  `docs/agente/criterio-visual.md` do projeto, se houver: o que o dono já recusou.
- **Workflow e agent teams.** No `agent()` de um workflow vale o `model` que o script der (o hook
  de modelo só vê a ferramenta `Agent`). [Agent teams](https://code.claude.com/docs/en/agent-teams)
  fica desligado: o subagent com nome vira teammate, que a trava de leitura não reconhece.

## Onde mora cada configuração

- **`~/.claude` (global):** `statusLine` e `autoMemoryEnabled: false`; `defaultMode`,
  `skipDangerous…`, `autoMode`, `permissions.deny` e `sandbox` só se você já usava; a variável do
  Code Mode, se a usa (o Claude Code só a lê dali).
- **`.claude/settings.json` (time, no git):** modelos, `env`, permissões, plugin.
  **`.claude/settings.local.json` (pessoal, fora do git):** idioma, segredos, `outputStyle` próprio.
  **`.mcp.json`:** MCP do projeto. **`CLAUDE.md` + `docs/agente/`:** contexto, sob demanda.

O plugin não traz essas settings porque o Claude Code descarta `model`, `effortLevel` e afins
quando vêm de plugin; por isso o `aplicar` as grava no `.claude/settings.json`, que vence o global
a cada abertura, mesmo depois de um `/model`. O padrão não liga bypass de permissões nem desliga os
checkpoints (`/rewind`); auto memory fica desligado e o contexto vive no `CLAUDE.md`.

## Configurar

Peças do plugin podem ser desligadas por projeto com `PADRAO_DESLIGAR`, no `env` do
`.claude/settings.json` (time) ou do `.claude/settings.local.json` (só você; vence), separadas por
vírgula, espaço, tab ou quebra de linha:

```json
{ "env": { "PADRAO_DESLIGAR": "pendencias" } }
```

| Peça | O que desliga |
|---|---|
| `abertura` | o aviso do hook de abertura, inteiro |
| `global` | só as conferências do que mora no `~/.claude` e no `~/.claude.json`; as do projeto e o aviso de versão nova seguem |
| `modelo` | a política de modelos: o hook deixa o subagent subir no modelo pedido |
| `docs` | o lembrete de rodar a `atualizar-docs` antes do `git commit` |
| `revisao` | o lembrete de chamar o `padrao:revisor` antes do `git commit` de 200+ linhas |
| `pendencias` | o lembrete de transformar pendência em pergunta com opções |
| `compactacao` | a instrução do que preservar ao compactar |
| `verificacao` | a verificação do projeto no fim do turno |

A trava de leitura não tem chave: sem ela o agente que só lê deixaria de ser o que o nome diz
(para um agente que grava, use o `executor`). Com peça desligada, a abertura diz quais
(`desligado neste projeto (PADRAO_DESLIGAR): pendencias`). Os papéis de modelo são fixos.

## Instalar

- Claude Code **v2.1.354+** (o mínimo do manifesto: o Opus e o Sonnet 5.6 pedem essa versão).
  No plano Enterprise, um admin tem de liberar os dois antes.
- Windows: **Git Bash** (os hooks rodam em `bash`). Um `awk` qualquer (gawk, mawk) para a
  trava de leitura; o Git Bash e as distribuições já trazem.
- **jq** — `winget install jqlang.jq` | `sudo apt install jq`. **Obrigatório**: sem ele (ou com
  ele falhando) o hook de modelo nega a chamada e os agentes que só leem ficam sem Bash; a
  abertura e os lembretes se calam e o resto segue.
- **Python 3.9+** para as skills e a status line (`scripts/py.sh` acha `python3`, `python` ou `py`).

Do diretório do projeto, escopo de projeto (nada no global):

```
claude plugin marketplace add Kortek-Tecnologia/claude-padrao --scope project
claude plugin install padrao@claude-padrao --scope project
```

Depois, numa sessão: `/padrao:aplicar`. Quem clona um projeto que já tem o padrão recebe o
plugin ao abrir, depois de aceitar o diálogo de confiança da pasta (em `claude -p` esse diálogo
não aparece: use os dois comandos).

**Na nuvem (claude.ai/code) o plugin não vem com o clone:** a sessão lê o `CLAUDE.md` e o
`.claude/settings.json`, mas não adiciona o marketplace declarado nele. Ficam de fora os hooks (trava
de leitura, modelo do subagent, lembretes, verificação), os agentes `padrao:*` e as skills. A
documentação manda adicionar o plugin à conta em
[claude.ai/customize/plugins](https://claude.ai/customize/plugins) e abrir sessão nova (não testado
aqui). Sessão com mais de um repositório e thread de um Project também não aplicam `permissions`, hooks
nem `env` do `.claude/settings.json`: ali quem segura é o CI e a proteção da branch.

## Atualizar

O `.claude/settings.json` do padrão liga `autoUpdate` no marketplace `claude-padrao`. O Claude
Code busca a versão nova até 10 min depois da primeira mensagem; a sessão aberta segue na antiga
até `/reload-plugins`. Se a instalada ficar atrás, o hook de abertura avisa com o comando
`claude plugin update padrao@claude-padrao --scope project`. Projeto sem `autoUpdate` (instalado
antes de o padrão gravá-lo) não recebe sozinho: rode esse comando uma vez e depois
`/padrao:aplicar`. Mudou o bloco do `CLAUDE.md` ou os `docs/agente/padrao-*.md` numa versão nova:
a abertura avisa (compara o carimbo `modelo X` da primeira linha) e o `/padrao:aplicar` os
regrava. O que mudou em cada versão, quais fecham furo de segurança e quais pedem o
`/padrao:aplicar`: [CHANGELOG.md](CHANGELOG.md).

**Projeto de um marketplace antigo** (`padrao@kortek-tools` ou `padrao@padrao`): de dentro dele,
`claude plugin uninstall` do antigo (`--scope project`), os dois comandos de [Instalar](#instalar)
e o `/padrao:aplicar`, que troca o `extraKnownMarketplaces` e o `enabledPlugins`.

## Desfazer

O `/padrao:aplicar` só grava depois do seu OK e, antes, copia o global como era para
`.claude/backup-global-<data>/` do projeto (fora do git; rodando do home, vai para
`~/Documents/backup-claude-global-<data>/`). Enquanto o backup existir, dá para voltar:

1. **Projeto.** O que ele gravou aparece no `git status` (`.claude/settings.json`, o bloco entre
   `<!-- padrao:inicio` e `<!-- padrao:fim -->` do `CLAUDE.md`, `docs/agente/padrao-*.md`,
   `AGENT_LEARNINGS.md`, `.gitignore`, `.mcp.json`). O `CLAUDE.local.md` e o
   `.claude/settings.local.json` (fora do git e do backup) desfaça à mão. Antes do commit, `git
   restore` e apagar os novos (rode você: o Claude tem o `git restore` negado); depois, `git revert`.
2. **Global.** Copie de volta para `~/.claude/` o `settings.json` e o que mais estiver no backup.
   A status line do padrão é o `~/.claude/statusline.py`: apague-o se o `settings.json`
   restaurado não apontar para ele.
3. **MCP do usuário.** O backup não leva o `~/.claude.json` (tem tokens): o que foi para o
   `.mcp.json` volta à mão, com `claude mcp add --scope user`.
4. **Plugin:** `claude plugin uninstall padrao@claude-padrao --scope project` e
   `claude plugin marketplace remove claude-padrao --scope project`.

Só instalou e não rodou o `/padrao:aplicar`: basta o passo 4.

## Segurança e limites

- **Trava de leitura, fechada por padrão.** No Bash dos agentes que só leem, ela não acompanha o
  shell: **nega o que teria de interpretar**. Só passa comando de uma linha sem `$`, crase, barra
  invertida, `<`, `>`, parênteses, chaves nem `&` sozinho (aspas simples levam qualquer texto),
  com redirecionamento só `2>&1`, `>&2` e `[2]>/dev/null`, e cada comando de uma lista curta de
  leitores (`cat`, `head`, `tail`, `wc`, `ls`, `grep`, `jq`, `cut`, `tr`, `diff`, `echo`, `git` de
  leitura…). `sort`, `find`, `sed`, `awk`, `rg`, `printf` e `test` ficam de fora: gravam ou
  executam por opção. Se o hook ou o `jq` falhar, a chamada é negada. Risco que fica: `cd` ou
  `git -C` para um repositório bare versionado com config hostil (`core.fsmonitor`); `git config
  --global safe.bareRepository explicit` fecha. Não medido: zsh com `setopt` ou alias do usuário.
  A lista e o porquê: [docs/como-funciona.md](docs/como-funciona.md).
- **Lembretes da documentação e da revisão, abertos por padrão.** Não travam: recusam o `git
  commit` uma vez e a segunda tentativa passa, porque o hook não sabe se o diff tem algo
  documentado e commit preso é pior que doc velha. O da revisão vale para a sessão principal e
  diff de 200+ linhas de código-fonte (json, html, yml, lock e markdown não contam);
  `code-review` e `security-review` contam como revisão. Veem só o commit que o Claude roda e não
  cobram os lotes do `/padrao:arrumar`, commit de outro repositório nem mudança só de
  documentação. Se o hook falhar, o commit segue.
- **Leitura de `.env` negada.** O `.claude/settings.json` nega `Read` em `.env`, `.env.local`,
  `.env.*.local` e `.env.production`, também em subpasta, e `cat` e afins no Bash. É regra de
  permissão, não sandbox: o que o Claude Code não analisa (`grep -r`, `source .env`, laço com o
  nome em variável) passa, e outro nome (`.env.staging`) não é coberto: o `aplicar` propõe a regra
  de cada arquivo de segredo ignorado que achar. `~/.ssh` e `~/.aws` também são negados.
- **Git que descarta trabalho negado** (`permissions.deny`): `git * --hard*`, `git checkout -- `,
  `git clean`, `git stash drop` e `clear`, `git restore`. Casa o texto: `git checkout .` e
  `sh -c '…'` passam. Regra de `allow` ampla (`Bash(*)`, `Bash(python*)`) o `aplicar` propõe tirar.
- **Push, merge e edição do global perguntam** (`permissions.ask`), mesmo em modo bypass ou auto:
  `git push`, `gh pr merge` e `gh api *merge*` pelo `.claude/settings.local.json` (a sessão na nuvem não o leva e
  não para esperando; lá, quem segura o merge é a proteção da branch), a edição de
  `~/.claude/settings.json`, `~/.claude/CLAUDE.md` e `~/.claude.json` pelo do projeto, e também a
  de `.claude/settings.json`, `.claude/settings.local.json` e `.claude/hooks/` (onde moram o `deny`
  e o `PADRAO_VERIFICACAO`: afrouxar a verificação não passa calado). Não pega
  `git -C pasta push` nem `sh -c 'git push'`. Projeto que prefere perguntar conforme o destino do
  push troca a regra por um hook `PreToolUse` próprio chamado `confirmar-push`: o plugin confere
  que ele está ligado, não o que ele decide. O padrão fixa também
  `outputStyle: "Concise"`; outro estilo vai no `.claude/settings.local.json`.
- **Lembrete das pendências, aberto por padrão.** Reconhece a pendência por frases ("quer que
  eu…?", "não fiz commit"), em português e inglês, e erra para os dois lados; por isso recusa uma
  vez por turno e deixa o Claude encerrar de novo se não houver pendência. Num `/goal`, só sai no
  fim do primeiro turno. Se o hook falhar, o turno fecha.
- **Segredos:** o inventário e o `arrumar` nunca imprimem valor de variável, de opção de MCP nem
  trecho com cara de segredo (sai `(oculto)`). O backup guarda o `settings.json` global com os
  valores do `env` (fora do git): vale apagá-lo depois de conferir a migração.
- **Verificação no fim do turno, só com `PADRAO_VERIFICACAO`.** Roda o comando declarado com `sh -c`,
  fora de sandbox, só quando o código mudou desde a abertura ou desde o último verde
  (documentação e commit do que já foi verificado não contam). Roda em segundo plano: o turno
  fecha na hora e, se ela falhar, o Claude é acordado com a saída e volta ao trabalho; na 3ª falha
  seguida o hook desiste naquela sessão e o Claude avisa. Turno fechado não quer dizer verificação
  verde: o resultado chega depois, e o commit feito antes dele sai sem ela. Enquanto uma roda, não
  começa outra, e a mesma árvore não roda duas vezes, tenha falhado ou não terminado. Ela disputa a máquina com o turno seguinte:
  prefira o que fecha em menos de 1 min (lint, tipos, o teste rápido) e deixe a suíte inteira no
  CI; aos 30 min o Claude Code a abandona. Em `claude -p` ela é cancelada quando a sessão encerra.
- **Repositório de terceiros:** o `env` do `.claude/settings.json` pode desligar peças, inclusive
  o aviso de abertura, e o `PADRAO_VERIFICACAO` é comando que o hook roda; leia-o antes de abrir a sessão. **Achou um furo?** Relate em privado, como
  diz o [SECURITY.md](.github/SECURITY.md); não abra issue pública com o comando que passa pela trava.

## Desenvolver

```
bash scripts/testar.sh
claude plugin validate --strict .
```

No meio do trabalho, só o tema que a mudança afeta: `bash scripts/testar.sh 65` (o número do
arquivo em `scripts/testes/`). A rodada inteira leva de 4 a 8 minutos no Windows.

O CI roda o `testar.sh` no Ubuntu e no Windows e valida o plugin e os diagramas
Mermaid. As peças, a decisão de cada hook, o roteiro das skills e como publicar estão em
[docs/como-funciona.md](docs/como-funciona.md). Para propor mudança:
[CONTRIBUTING.md](.github/CONTRIBUTING.md).

## Licença

MIT ([LICENSE](LICENSE)). A status line principal (`statusline/statusline.py`) é de
[Jhonatan de Souza](https://github.com/Jhonatan-de-Souza/claude-code-statusline) (commit
44e9e48), embutida com crédito e permissão do autor, e fica fora da licença MIT deste
repositório.
