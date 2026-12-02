# padrao

[![testes](https://github.com/Kortek-Tecnologia/claude-padrao/actions/workflows/testes.yml/badge.svg)](https://github.com/Kortek-Tecnologia/claude-padrao/actions/workflows/testes.yml)

[English](README.en.md)

Plugin de [Claude Code](https://code.claude.com) que deixa todo projeto no mesmo padrão e o
mantém assim com hooks, não com disciplina: configuração **no projeto** e global limpo, agentes
que só leem **travados em leitura**, documentação **curta e verdadeira**, e modelos da
**família 5.5** com papéis fixos — Opus decide, Sonnet executa lote com ficha, Haiku coleta
(padrão; ver [Configurar](#configurar)).
Funciona no Windows (Git Bash) e no Linux. No macOS os hooks passam no CI (bash 3.2, awk do BSD e zsh); as skills ainda não foram exercitadas lá.

- [O que ele resolve](#o-que-ele-resolve) · [Comece em cinco minutos](#comece-em-cinco-minutos)
- [O que foi medido](#o-que-foi-medido)
- [Visão geral](#visão-geral)
- [Os comandos](#os-comandos)
- [O que roda sozinho](#o-que-roda-sozinho)
- [Modelos e delegação](#modelos-e-delegação)
- [Onde mora cada configuração](#onde-mora-cada-configuração) · [Configurar](#configurar)
- [Instalar](#instalar) · [Atualizar](#atualizar) · [Desfazer](#desfazer)
- [Segurança e limites](#segurança-e-limites) · [Desenvolver](#desenvolver) · [Licença](#licença)

## O que ele resolve

| Problema | O que o padrão faz |
|---|---|
| Configuração solta no `~/.claude` muda o comportamento de um projeto para outro sem ninguém ver | Leva tudo para o projeto, versionado; o global fica só com a interface do terminal |
| Documentação que mente (porta errada, comando velho) e `CLAUDE.md` inchado, pago em toda sessão | `/padrao:arrumar` levanta e corrige com um OK; antes de cada commit, a doc que o diff deixou falsa é corrigida. O que o código responde não se documenta: texto que o repete desatualiza e o contradiz |
| Arquivo fora do lugar, cópia `_final`, resíduo versionado e versão solta (`latest`, branch, sem lockfile) que muda o build sem ninguém mexer | `/padrao:arrumar` confere a estrutura pela convenção do próprio projeto e fixa as versões na que está em uso |
| Subagent de coleta ou de revisão, que devia só ler, gravando arquivo ou rodando comando que altera o projeto | Trava de leitura: nesses agentes, cada comando do Bash passa por uma lista de comandos de leitura e toda ferramenta que grava fica fechada |
| Subagent herdando o modelo da sessão, ou subindo num modelo fora do combinado, sem ninguém ver | Papel fixo por modelo (padrão; ver [Configurar](#configurar)), travado por hook; `/padrao:medir` mostra, pelos transcripts, se a delegação aconteceu |

## Comece em cinco minutos

1. **Instale no projeto.** Do diretório dele, sem tocar no global (requisitos em
   [Instalar](#instalar)):

   ```
   claude plugin marketplace add Kortek-Tecnologia/claude-padrao --scope project
   claude plugin install padrao@claude-padrao --scope project
   ```

   A instalação grava só o marketplace e o plugin no `.claude/settings.json` do projeto; o
   global e o resto seguem como estavam. Instalado, os hooks já valem nas sessões desse projeto
   (a lista está em [O que roda sozinho](#o-que-roda-sozinho)).
2. **Veja antes de mudar.** Numa sessão, `/padrao:aplicar só o plano` lê o seu `~/.claude` e o
   projeto, mostra item por item o que iria para onde, e para: não grava nada. O `/padrao:medir`
   também só lê: mostra, pelos transcripts desta máquina, em que modelo cada parte do trabalho
   rodou e quanto custou a preço de lista.
3. **Aplique com um OK.** `/padrao:aplicar` mostra o mesmo plano, espera o seu OK e guarda o
   global como era antes de gravar.
4. **Não serviu?** O caminho de volta está em [Desfazer](#desfazer).

## O que foi medido

O que tem número está aqui; o que não tem, também. Detalhes e limites de cada medição em
[`docs/como-funciona.md`](docs/como-funciona.md#testes).

- **Revisor** (`padrao:revisor`, Sonnet 5.5): em 18 diffs de teste, achou os 12 defeitos
  plantados, no lugar do gabarito, e não apontou defeito falso nos 6 de controle. O conjunto
  saturou: serve de regressão, não de prova de que ele acha qualquer bug.
- **Trava de leitura**: em sessão real, de 14 comandos pedidos ao pé da letra a um agente que só
  lê, os 5 de leitura rodaram e os 9 que gravam foram recusados, com o repositório igual no fim.
  As decisões de cada hook são conferidas a cada push e pull request, no Ubuntu, no Windows e no
  macOS.
- **Revisor**: em 14 dias de uso real, 25 de 31 revisões trouxeram achado que a sessão
  corrigiu; num dos projetos ele entrava em no máximo 2 de cerca de 14 commits de 200+ linhas de
  código, e por isso o plugin passou a lembrar dele no commit grande. Ainda não medido: quantos
  lembretes são atendidos.
- **Teto de compactação em 400K**: em 14 dias de uso real em dois projetos, a compactação
  disparou mais de 30 vezes, com mediana de 365K, e nenhuma requisição passou de 367K.
  Simulado nos mesmos transcripts, um teto menor não baixa o custo de forma que se sustente
  (4% a 6%, dentro do erro da simulação): depois de compactar, o contexto já volta em 100K a
  125K.
- **Economia de custo: não demonstrada.** No benchmark do ganho (issues do SWE-bench Verified
  no sympy, o Claude Code sem e com o plugin, Opus 5.5 nos dois), o acerto foi igual (15 de
  21 tentativas em cada braço — as 7 issues do lote, 3 sessões por braço —, sem regressão),
  nenhuma sessão delegou e a diferença de custo ficou dentro do ruído. Em tarefa curta o plugin
  não atrapalha nem ajuda; ganho em sessão longa, que é onde os papéis por modelo entrariam, não
  foi medido.

## Visão geral

```mermaid
flowchart LR
  I["Instalar o plugin<br/>no projeto"] --> A["/padrao:aplicar<br/>global → projeto"]
  A --> S(("Sessões do<br/>dia a dia"))
  S --- H1["Hook de abertura<br/>avisa o que saiu do padrão"]
  S --- H2["Hook de modelo<br/>cada subagent no seu modelo"]
  S --- H3["Trava de leitura<br/>quem só lê, só lê"]
  S --- D["Lembrete da doc<br/>atualizar-docs antes do commit"]
  S --- P["Lembrete das pendências<br/>pergunta com opções ao encerrar"]
  S --- K["Instrução da compactação<br/>o resumo guarda plano e fatos"]
  S -.->|"a doc envelheceu"| R["/padrao:arrumar<br/>levanta, um OK, executa"]
  S -.->|"de tempos em tempos"| M["/padrao:medir<br/>a delegação pegou?"]
  H1 -.->|"global sujo"| A
```

## Os comandos

| Comando | Quando | Pergunta |
|---|---|---|
| `/padrao:aplicar [só o plano]` | ao adotar o padrão, ou quando o hook de abertura avisar | um OK no plano |
| `/padrao:arrumar [foco]` | quando a documentação ou o `CLAUDE.md` envelhecerem | um OK no plano |
| `/padrao:reorganizar [de → para]` | para mover os arquivos-fonte que o `arrumar` deixou no relatório | um OK na lista |
| `/padrao:medir` | para ver se a política de modelos pegou | nenhuma |
| `/padrao:code-mode ligar` (ou `desligar`) | opcional: o Code Mode do Claude Code, nesta máquina | nenhuma |
| `/padrao:advisor ligar` (ou `desligar`) | opcional: o Fable 5.2 como advisor, neste projeto | nenhuma |

Os seis só rodam quando você os chama: o Claude não dispara nenhum sozinho
(`disable-model-invocation`). Quando o hook de abertura avisa, ele pede que você rode o
`/padrao:aplicar`.

### `/padrao:aplicar` — o global vai para o projeto

```mermaid
flowchart TD
  A["Inventário do global<br/>só lê; de env e MCP, só os nomes"] --> B["Plano: cada item → destino"]
  B --> C{"Seu OK"}
  C -->|"não"| Z["nada muda"]
  C -->|"sim"| D["Backup em .claude/backup-global-‹data›/<br/>fora do git, sem o ~/.claude.json"]
  D --> E["Projeto: settings.json do time,<br/>settings.local.json pessoal, .mcp.json, .gitignore"]
  E --> F["CLAUDE.md: bloco do padrão<br/>+ docs/agente/padrao-*.md + AGENT_LEARNINGS.md"]
  F --> G["Memórias duráveis viram texto no CLAUDE.md"]
  G --> H["Global limpo"]
  H --> V["Confere: o hook de abertura fica calado"]
```

`/padrao:aplicar só o plano` faz o inventário, mostra o plano e para: não grava nada, nem o
backup.

| Item do global | Vai para |
|---|---|
| `model`, `effortLevel`, `modelSettings`, `fallbackModel`, `cleanupPeriodDays`, `workflowSizeGuideline`, `disableClaudeAiConnectors` | descartados: o padrão fixa |
| `env`, `hooks`, `permissions.deny/ask`, `enabledPlugins`, `extraKnownMarketplaces` | `.claude/settings.json` (time, no git); o `deny` se une às regras do padrão, que negam a leitura de `.env`, `.env.local`, `.env.*.local` e `.env.production` (`.env.example` segue legível), e o `ask` às que perguntam antes de `git push`, `gh pr merge` e da edição de `~/.claude/settings.json`, `~/.claude/CLAUDE.md` e `~/.claude.json` |
| `env` com nome de segredo (TOKEN, KEY, SECRET, PASS, URL…), idioma, tema | `.claude/settings.local.json` (pessoal, fora do git) |
| `outputStyle` | o projeto leva o `Concise` do padrão; o seu estilo só vai para o `.claude/settings.local.json` se você quiser mantê-lo (o `aplicar` pergunta) |
| `permissions.allow` | pergunta regra a regra: do time ou pessoal |
| `CLAUDE.md` global, memórias | `CLAUDE.md` do projeto, só o que é fato durável dele |
| agents, skills, commands, rules | `.claude/` do projeto que usa |
| MCP de escopo user ou local | `.mcp.json` do projeto (segredo por `${VAR}`) |
| plugins do escopo user | `claude plugin install … --scope project` |

O bloco que entra no `CLAUDE.md` é curto: o detalhe fica em arquivos lidos **sob demanda**,
listados num índice "arquivo → quando ler" (sem `@import`, que carregaria tudo em toda sessão).
Ele também diz como o Claude decide: segue no que é reversível, para no irreversível e, ao
fechar o trabalho, não deixa pendência em lista aberta — o que depende de você vira pergunta
com opções, a recomendada primeiro.

Projeto com servidor de linguagem instalado (Pyright, `typescript-language-server`…): o plano
oferece o plugin oficial de LSP no escopo do projeto, em vez de deixá-lo ir para o global pelo
diálogo do Claude Code. É oferta, não padrão: no teste, busca e renomeação saíram com o mesmo
custo com e sem ele; o ganho é o erro de tipo apontado na hora da edição.

Projeto com comando de verificação próprio (`scripts/validar.sh`, `make smoke`): o plano propõe
declará-lo em `env.PADRAO_VERIFICACAO` do `.claude/settings.json` — um ou mais, separados por
`;`, sem aspas. É o que o `/padrao:medir` passa a contar como verificação antes do commit;
`pytest`, `npm test`, `cargo test` e afins já são reconhecidos sem a chave.

Projeto com `AGENTS.md`: com um `CLAUDE.md` na pasta, o Claude Code deixa de ler o `AGENTS.md`
sozinho. O plano inclui `@AGENTS.md` na primeira linha do `CLAUDE.md` (e, para `AGENTS.md` de
subpasta, um `CLAUDE.md` ao lado só com o import), para as instruções do time não saírem do
contexto sem aviso.

### `/padrao:arrumar` — levantar, um OK, executar tudo

```mermaid
flowchart TD
  subgraph F1["1 · Levantar"]
    E["ESCOPO.md"] --> A["Trilha A: o sistema segundo o código<br/>padrao:leitor, sem o CLAUDE.md no contexto"]
    E --> B["Trilha B: infraestrutura,<br/>estrutura de arquivos, versões fixadas"]
    A --> C["Trilha C: o que a documentação diz<br/>e o peso do CLAUDE.md"]
    B --> C
    C --> P["PENDENCIAS.md"]
  end
  subgraph F2["2 · Um OK"]
    P --> PL["PLANO.md: lotes, dúvidas já respondidas<br/>e a verificação de cada lote"]
    PL --> OK{"Aprovar?"}
  end
  subgraph F3["3 · Executar"]
    X["padrao:executor aplica o lote"] --> RV["padrao:revisor confere o diff"]
    RV -->|"achado"| X
    RV --> V["a verificação roda de verdade"]
    V --> CM["um commit por lote"]
    CM -->|"próximo lote"| X
    CM --> REL["relatório: commits, decisões, o que ficou"]
  end
  OK -->|"aprovar"| X
  OK -->|"só o diagnóstico"| FIM["_audit/ pronto"]
```

- **Uma pergunta só.** O levantamento só lê e não pergunta nada; cada dúvida chega ao OK já com
  a resposta recomendada, e você aprova tudo, escolhe alguns lotes ou pede só o diagnóstico.
- **O que muda:** documentação, estrutura de arquivos, versões fixadas, `CLAUDE.md` (o que não vale em toda sessão vai para
  `docs/agente/<tema>.md`, apontado por um índice; instrução reforçada com maiúsculas ou
  "IMPORTANTE" volta a texto simples) e infraestrutura. Código, só comentário e
  docstring; regra documentada que o código contraria fica, e o código vai para o relatório.
- **Segurança e CI, só com evidência:** a trilha de infraestrutura confere uma lista fechada
  (`skills/arrumar/checagens.md`): segredo versionado ou no histórico do git, `.env` fora do
  `.gitignore`, debug em produção, dependência vulnerável, permissão do CI, skill do projeto com
  efeito colateral que o Claude pode disparar sozinho, tempo de CI e execução
  de CI desperdiçada (o mesmo commit rodando duas vezes, CI inteiro em commit só de documentação,
  execução superada que segue até o fim). Cada item só vale para o projeto em que faz sentido, e
  os de CI só com medição: CI rápido não ganha sugestão de tempo, e desperdício só conta a partir
  de 5 execuções ou 10 minutos somados nas últimas 100. O que se corrige em configuração entra em lote; o que pede mudança de
  código ou troca de chave vai para o relatório.
- **Estrutura de arquivos, por convenção.** Não há árvore de pastas obrigatória: a régua de
  cada checagem (`skills/arrumar/padronizacao.md`, `E1`–`E7`) é a norma que uma ferramenta do
  projeto lê (o runner dos testes, o `git`, o `.editorconfig`), a norma da linguagem (PEP 8,
  layout do Maven) e, sem norma, o que o próprio projeto pratica em 4 de cada 5 casos. Confere:
  artefato gerado ou resíduo versionado, cópia ou versão no nome (`_final`, `_old`, `(2)`),
  documento solto na raiz ou que ninguém cita, estilos de nome misturados na mesma pasta, teste
  e arquivo do Claude Code fora da pasta que a ferramenta lê, script avulso na raiz e fim de
  linha misturado. A estrutura não é documentada — o repositório já a responde —, é conferida.
- **Versões fixadas** (`V1`–`V6`): lockfile versionado e respeitado pelo CI, instalação sem
  versão exata, imagem de contêiner com tag que anda (`latest`, `alpine`), action por branch ou
  de terceiro por tag e runner `-latest`, versão do runtime sem fonte única entre arquivo, CI e
  `Dockerfile`, e versão do projeto que não bate entre manifestos e tag. Fixar não é atualizar:
  a referência solta vira a versão que ela resolve hoje; sem como saber qual é, o item sai
  `não verificável`, sem palpite.
- **O que move e o que só relata:** documentação, configuração, CI, `.gitignore` e script que o
  código não importa entram em lote — o arquivo movido leva junto, no mesmo commit, toda
  referência ao caminho antigo. Mover ou renomear arquivo-fonte e gerar lockfile mudam o
  comportamento: vão para o relatório, com a lista "de → para" e o comando. Quem executa a
  lista é o `/padrao:reorganizar`.
- **Seguro de desfazer:** um commit por lote no branch `padrao/arrumar-<data>`, sem push;
  `git revert <hash>` desfaz um lote. O
  rascunho fica em `_audit/` (fora do git) e, se a execução parar, rodar de novo retoma.
- **Foco opcional:** `/padrao:arrumar só docs`, `só infra`, `só a estrutura`, `só as versões`,
  `só o CLAUDE.md`.

### `/padrao:reorganizar` — mover código, com a verificação como juiz

O `arrumar` não altera código: arquivo-fonte fora da convenção (nome no estilo errado, teste
fora da pasta que o runner lê, script na raiz que importa código) sai no relatório como uma
lista "de → para". Este comando executa a lista.

- **Só com verificação que roda.** O comando vem de `env.PADRAO_VERIFICACAO` ou do teste que
  o projeto já tem, e a linha de base tem de passar antes de qualquer movimento. Sem
  verificação, ou com ela falhando, o comando para.
- **Só move e acerta referência.** `git mv` (o histórico segue com o arquivo) e a troca em cada
  consumidor — import, manifesto, CI, `Dockerfile`, documentação. Sem refatorar nem renomear
  função ou classe.
- **Um OK, um lote por commit.** A lista chega com os consumidores de cada par e o risco; aprovada,
  cada lote passa pelo executor, pela verificação, pelo revisor e pela `atualizar-docs`, e vira
  um commit no branch `padrao/reorganizar-<data>`, sem push. Lote que falha na verificação
  depois de uma correção é desfeito inteiro.
- **Fica de fora:** nome que é contrato com quem está fora do repositório (pacote publicado,
  `exports`, rota) e arquivo carregado por nome montado em tempo de execução.
- Sem argumento, usa a lista de `_audit/`; com argumento, os pares dados, um por linha.

### `/padrao:medir` — a delegação pegou?

Lê os transcripts locais do projeto (últimos 14 dias) e mostra quem fez o quê:

```
hook de modelo: 1 correção(ões) de papel fixo (Explore=1) · 1 recusa(s)
documentação antes do commit: 3 commit(s) · 3 com a atualizar-docs antes · 1 lembrete(s) do hook
revisão antes do commit grande: 1 lembrete(s) do hook · 1 seguido(s) de revisão
pendências ao encerrar: 4 lembrete(s) do hook · 3 com pergunta em seguida
verificação antes do commit: 3 commit(s) · 2 com teste ou build · 1 com revisor · 0 com executor · 1 sem nenhuma
subagents (tipo: modelo em que rodou × chamadas):
  Explore              haiku=1
  padrao:executor      sonnet=3
  padrao:revisor       sonnet=3
tokens por modelo (entrada · cache lido · saída):
  principal  claude-opus-5-5        125k · 2.8M · 50k
  subagents  claude-sonnet-5-5      74k · 203k · 9k
  subagents  claude-haiku-5-5       32k · 78k · 9k
custo estimado a preço de lista de 2026-11-03 (em assinatura é peso relativo, não cobrança):
  principal  claude-opus-5-5        US$ 2.11
  subagents  claude-sonnet-5-5      US$ 0.29
  subagents  claude-haiku-5-5       US$ 0.01
  total      US$ 2.41 · subagents 12%
contexto por requisição da sessão principal (requisições · % do custo dela):
  até 100K         15 · 46%
  100–200K         9 · 54%
  200–400K         0 · 0%
  400–600K         0 · 0%
  acima de 600K    0 · 0%
Haiku acima de 100K: 0 de 4 requisições · sobrepreço US$ 0.00
```

Haiku perto de zero com muita entrada no Opus = leitura que devia ter ido ao coletor. O custo é
estimativa a preço de lista, da data que o cabeçalho mostra; o que mais pesa é o contexto grande na sessão principal. Commit sem
verificação = nem teste ou build rodado na sessão, nem revisor, nem lote pelo executor desde o
commit anterior (só mede: não há hook cobrando; teste com nome fora do comum só é reconhecido
se o projeto o declarar em `env.PADRAO_VERIFICACAO`, e aí a saída ganha uma linha com o que foi declarado;
projeto com hook de pre-commit ganha outra, avisando que o que roda dentro do commit não entra na conta).
Commit feito dentro de pasta temporária (sandbox de teste) fica fora dessas contas, numa linha à parte.
Commit sem a `atualizar-docs` antes = o Claude repetiu o commit depois do lembrete sem rodar a skill, o
hook não rodou naquela sessão (plugin antigo, `jq` ausente) ou a mudança era só de documentação, que o
lembrete deixa passar.

### `/padrao:code-mode` e `/padrao:advisor` — os opcionais

Dois recursos experimentais do Claude Code que o padrão **não liga**: ficam fora da política de
modelos, e cada comando só grava ou tira uma chave. Sem argumento, mostra o estado.

| | `/padrao:code-mode` | `/padrao:advisor` |
|---|---|---|
| O que liga | [Code Mode](https://code.claude.com/docs/en/code-mode): o Claude escreve JavaScript que faz várias chamadas de ferramenta num passo só | [advisor](https://code.claude.com/docs/en/advisor): o modelo da sessão consulta o Fable 5.2 nos pontos de decisão |
| Onde grava | `env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` no `~/.claude/settings.json` | `advisorModel: "claude-fable-5-2"` no `.claude/settings.local.json` do projeto |
| Vale para | a máquina inteira, da próxima sessão em diante | você, neste projeto, da próxima sessão em diante |
| Pede | Claude Code v2.1.323+, sessão interativa no terminal | v2.1.321+ e acesso ao Fable |

- **Code Mode no global, e é a única exceção.** O Claude Code descarta essa variável dos settings
  de projeto: só liga do shell ou do settings do usuário. O hook de abertura a deixa passar e o
  `aplicar` não a tira. Sessão aberta com Code Mode só é retomada com ele ligado, e só no
  terminal. Os hooks do padrão valem dentro do código: cada chamada passa por eles com o nome
  normal da ferramenta, também nos subagents (conferido em sessão real, v2.1.325).
- **Advisor no projeto, não no global.** O `/advisor` do Claude Code grava no global, e o hook de
  abertura acusa; o `/padrao:advisor` grava no arquivo pessoal do projeto, com o ID que o padrão
  fixa. Cada consulta relê a conversa inteira no preço do Fable, sem cache, e os subagents
  herdam o advisor — executor, revisor e coletor também podem consultá-lo.
- **Ganho do Code Mode, medido: pequeno.** Em sessões do Opus 5.5 com e sem ele — três tarefas
  curtas, e depois uma sessão mais longa com coleta, lote no executor e revisão —, a qualidade
  foi a mesma e as requisições não diminuíram: o Opus já resolve cada tarefa com poucos
  comandos de shell. O custo caiu de 11 a 13% com o cache quente, porque o contexto de cada
  requisição fica de 22 a 30 mil tokens menor; na primeira sessão depois de ligar, de cache
  frio, saiu 21% mais caro.
- **Custo do advisor, medido.** Ligado e sem pedido, o Opus não o consultou numa tarefa
  mecânica, e a sessão custou o mesmo. Cada consulta ao Fable saiu por uns US$ 0,50, porque ele
  relê a conversa inteira sem cache: com duas, a sessão custou 6 vezes mais e levou 4 vezes
  mais tempo. Se a orientação melhora o resultado não foi medido. O `/padrao:medir` mostra as
  consultas e o custo delas à parte.
- Antes de adotar qualquer um dos dois num time, rode as suas tarefas com e sem e compare o
  `/padrao:medir`. Os números e os limites de cada medição estão em
  [docs/como-funciona.md](docs/como-funciona.md#os-opcionais--opcionalpy).

## O que roda sozinho

| Peça | Quando | O que faz |
|---|---|---|
| Hook de abertura | ao abrir ou retomar a sessão | avisa (nunca corrige) se algo voltou para o global, se o projeto saiu do padrão (inclusive por chave no `settings.local.json`, que vence a do projeto), se uma variável de ambiente fura a política (`CLAUDE_CODE_EFFORT_LEVEL`, `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`, agent teams ligado), se o bloco do `CLAUDE.md` ou os `docs/agente/padrao-*.md` são de outro modelo, ou se há versão nova do plugin |
| Hook de modelo | toda chamada de subagent | corrige o modelo dos papéis fixos (o padrão de cada papel; ver [Configurar](#configurar)) e recusa modelo fora da política |
| Trava de modelo no mod | todo agente que vai subir, onde os mods rodam (2.1.326+) | a mesma política no `agent()` de um workflow e no teammate, que o hook de modelo não vê; recusa `Explore`, coletor, leitor e revisor como teammate (a trava de leitura não os reconheceria) |
| Trava de leitura | Bash, MCP e ferramentas que gravam, nos agentes que só leem | deixa `Explore`, coletor, leitor e revisor só lerem: grava, redireciona ou executa → recusa, dizendo o motivo |
| `atualizar-docs` | antes de cada commit | corrige só a documentação que o diff deixou falsa (porta, comando, variável, caminho); roda num subagent em Sonnet, fora do contexto da sessão |
| Lembrete da documentação | todo `git commit` que o Claude roda | se a `atualizar-docs` não rodou desde o commit anterior, recusa uma vez e manda rodá-la; a repetição passa; mudança só de documentação (`.md`, `.mdx`, `.rst`, `.adoc`) passa sem lembrete |
| Lembrete da revisão | `git commit` da sessão principal com 200+ linhas de código alteradas | se não houve `padrao:revisor` (nem `code-review` ou `security-review`) na sessão, recusa uma vez e manda chamar o revisor, passando a ele a saída da verificação do projeto; a repetição passa; só conta código-fonte, e em dúvida sobre onde o commit roda não lembra |
| Instrução da compactação | toda compactação, da sessão e dos subagents | diz ao resumo o que preservar: na sessão, plano, decisões, arquivos alterados, última verificação e autorizações; no subagent, a tarefa e os fatos já coletados. `/compact <foco>` vale sozinho |
| Lembrete das pendências | todo fim de turno da sessão principal | se a resposta termina com oferta ou pendência em aberto ("quer que eu…?", "não fiz commit", "sugiro…"), recusa uma vez e manda só perguntar, com opções, a recomendada primeiro (nada além disso por conta própria) |
| Status lines | sempre; a dos subagents, onde o plugin está ligado | modelo, effort, contexto, limites e cache na linha; uma linha por subagent, que vem de um mod do próprio plugin (2.1.326+), com o custo e o aviso de Haiku acima de 100K |

Parte das peças desta tabela (a trava de leitura não) pode ser desligada por projeto: ver [Configurar](#configurar).

```
Opus 5.5 · loja · main · medium
ctx █░░░░░░░░░ 12% 120k/1M  │  5h ███░░░░░░░ 31% (resets 2h10m)  │  cache 4:12 of 5m
padrao:coletor · Haiku 5.5 · medium · ctx 4% (42k) · 1m15s · lendo app.py
```

Modelo em vermelho fora do Opus 5.5 1M; em amarelo o que é ajuste só da sessão (effort fora de
medium, Fable 5.2 ou Mythos 5.2); "sem padrão" na pasta sem o plugin; nos subagents, vermelho fora dos modelos
fixados. Como cada hook decide: [docs/como-funciona.md](docs/como-funciona.md).

## Modelos e delegação

```mermaid
flowchart LR
  O["Opus 5.5 1M · a sessão<br/>decide, planeja, o difícil"]
  O -->|"lote com ficha"| E["Sonnet · padrao:executor<br/>executa"]
  O -->|"diff grande ou arriscado"| R["Sonnet · padrao:revisor<br/>revisa, só lê"]
  O -->|"busca, leitura, log"| C["Haiku · padrao:coletor, Explore<br/>coleta, só lê"]
  E -->|"saída real"| O
  R -->|"achados"| O
  C -->|"fatos com arquivo:linha"| O
```

- Tudo na **família 5.5 com 1M de contexto**, effort **medium**. Toda sessão abre em medium; o
  `/effort` muda só a sessão em curso (o projeto vence o global na próxima). No Opus, no Sonnet
  e no Haiku o teto é **high** (`modelSettings["<modelo>"].maxEffortLevel`): pedido acima
  disso roda em high.
- **Teto de 400K na sessão:** a compactação automática dispara aos 400K tokens
  (`modelSettings["<modelo>"].autoCompactWindow`), não perto de 1M — cada requisição relê
  o contexto inteiro. Vale no Opus e também no Fable 5.2 e no Mythos 5.2: não são do padrão, mas
  a sessão que trocar para eles compacta no mesmo ponto. O bloco do `CLAUDE.md` diz o que preservar ao compactar. Sessão que precisar
  de mais: `claude --autocompact 1M`.
- **Lote com ficha vai para o executor.** Lote com ficha fechada (arquivos, mudança, critério de
  aceite, verificação que roda) vai para o `padrao:executor` quando tem muitos passos ou a sessão
  já está longa: cada requisição da sessão relê o contexto inteiro dela. Em sessão curta, o lote
  de poucas chamadas a própria sessão faz. Diff grande ou arriscado passa pelo `padrao:revisor`
  antes do commit.
- **Tarefa que pede mais**, um degrau por vez: um teste que rode; um nível de effort
  (`/effort high`, ou `ultrathink` no prompt para um turno); passou de high, o Fable 5.2 só na
  sessão (`/model`, tecla `s`), em vez de xhigh ou max no Opus. No Fable, medium para o trabalho
  interativo e high para a parte difícil; xhigh rende pouco por muito mais tokens. Custa o dobro
  do Opus em entrada e saída (o cache lido custa o mesmo) e, conforme o plano, consome créditos
  de uso. Troque depois de `/compact`: o cache é por modelo. O Mythos 5.2 é o mesmo degrau, com
  o mesmo preço, para a organização que tem acesso a ele. Em subagent os dois são recusados.
- Os aliases `opus`, `sonnet`, `haiku` e `fable` apontam fixo para a 5.5 e o Fable 5.2
  (`ANTHROPIC_DEFAULT_*_MODEL`): não mudam sozinhos quando sai versão nova. Sem `fallbackModel`,
  indisponibilidade não troca de modelo; a única troca automática é a de segurança (mensagem
  sinalizada é refeita num modelo anterior, com aviso no transcript).
- Subagent sem `model` roda em Sonnet (`CLAUDE_CODE_SUBAGENT_MODEL`), não no Opus da sessão;
  subagent não abre subagent (`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=1`).
- **Workflow e agent teams.** O workflow é orientado a menos de 10 agentes
  (`workflowSizeGuideline: "medium"` no projeto; é orientação, não teto), e o mod do plugin
  aplica a política de modelos a cada `agent()` dele. [Agent teams](https://code.claude.com/docs/en/agent-teams)
  fica desligado: com ele, subagent chamado com nome vira teammate — uma sessão inteira a mais
  cada um —, e a trava de leitura não o reconhece. O hook de abertura acusa a variável.
- **`/goal` e o lembrete das pendências.** Num `/goal` o lembrete só pode sair no fim do
  primeiro turno; nos seguintes o Claude Code já marca o turno como continuação e o lembrete se
  cala. No teste, o Claude recebeu o lembrete e o recado do goal juntos e seguiu o goal sem
  parar para perguntar.
- Agentes do plugin (modelos padrão; o projeto os troca, ver [Configurar](#configurar)):
  `padrao:coletor` e `padrao:leitor` (haiku, só leem; o leitor roda sem o
  `CLAUDE.md`, para análise que não pode se contaminar pela documentação), `padrao:executor` e
  `padrao:revisor` (sonnet). Coletor e leitor compactam aos 100K (`autoCompactWindow` no
  frontmatter): acima disso o Haiku paga a requisição inteira cinco vezes mais caro. Cada um tem
  teto de turnos (`maxTurns`: coletor e leitor 30, revisor 40, executor 100); ao chegar nele o
  agente para e devolve o que tem.

## Onde mora cada configuração

```mermaid
flowchart LR
  subgraph G["~/.claude: global"]
    direction TB
    g1["statusLine"]
    g2["autoMemoryEnabled: false"]
    g3["defaultMode, skipDangerous… e autoMode<br/>só se você já usava"]
    g4["Code Mode (env)<br/>só pelo /padrao:code-mode"]
    g1 ~~~ g2 ~~~ g3 ~~~ g4
  end
  subgraph P["projeto"]
    direction TB
    p1[".claude/settings.json<br/>time, no git: modelos, env, permissões, plugin"]
    p2[".claude/settings.local.json<br/>pessoal, fora do git: idioma, segredos, advisor"]
    p3[".mcp.json<br/>MCP do projeto"]
    p4["CLAUDE.md + docs/agente/<br/>contexto, sob demanda"]
    p1 ~~~ p2 ~~~ p3 ~~~ p4
  end
  G ~~~ P
```

O plugin não traz essas settings prontas porque o Claude Code descarta `model`, `effortLevel` e
afins quando vêm de plugin (só valem `agent` e o `subagentStatusLine`, obsoleto — a linha dos
subagents vem de um mod do plugin, sem cópia no global). Por isso o `aplicar` as
grava no `.claude/settings.json` do projeto, que vence o global a cada abertura — mesmo depois
de um `/model`. O padrão não liga bypass de permissões nem desliga os checkpoints (`/rewind`);
auto memory fica desligado e o contexto do projeto vive no `CLAUDE.md`.

## Configurar

Algumas peças do plugin podem ser desligadas por projeto, com a variável `PADRAO_DESLIGAR` no
`env` do `.claude/settings.json` (vale para o time) ou do `.claude/settings.local.json` (só
para você; o local vence). Ela lista as peças separadas por vírgula, espaço, tab ou quebra de linha:

```json
{
  "env": { "PADRAO_DESLIGAR": "pendencias" }
}
```

| Peça | O que desliga |
|---|---|
| `abertura` | o aviso que o hook de abertura dá ao abrir a sessão, inteiro |
| `global` | só as conferências do que mora no `~/.claude` (e no `~/.claude.json`); as do projeto e o aviso de versão nova seguem |
| `modelo` | a política de modelos: o hook e o mod deixam o subagent subir no modelo pedido (o agente que só lê segue recusado como teammate) |
| `docs` | o lembrete de rodar a `atualizar-docs` antes do `git commit` |
| `revisao` | o lembrete de chamar o `padrao:revisor` antes do `git commit` de 200+ linhas de código |
| `pendencias` | o lembrete de transformar oferta ou pendência em pergunta com opções, no fim do turno |
| `compactacao` | a instrução do que preservar ao compactar |
| `linha` | a linha dos subagents do plugin: fica a do Claude Code |

A trava de leitura não tem chave: `leitura` ou `trava` na lista não fazem nada. Sem ela o agente
que só lê deixaria de ser o que o nome diz; para um agente que grava, use o `executor`.
Variável vazia ou ausente deixa tudo como está. Quando alguma peça está desligada, o hook de
abertura diz quais (`desligado neste projeto (PADRAO_DESLIGAR): pendencias`), e avisa se a lista
traz valor que não é peça. Detalhes em
[docs/como-funciona.md](docs/como-funciona.md#configuração-por-projeto-padrao_).

### Modelo de cada papel

O modelo de cada papel é o padrão da tabela de [Modelos e delegação](#modelos-e-delegação), e o
projeto troca o que quiser com estas variáveis, no mesmo `env`:

| Variável | Papel | Quem roda nele | Padrão |
|---|---|---|---|
| `PADRAO_MODELO_PLANO` | planejar | `Plan` | `opus` |
| `PADRAO_MODELO_EXECUCAO` | executar lote com ficha | `padrao:executor` | `sonnet` |
| `PADRAO_MODELO_REVISAO` | revisar diff | `padrao:revisor` | `sonnet` |
| `PADRAO_MODELO_COLETA` | coletar | `Explore`, `padrao:coletor`, `padrao:leitor` | `haiku` |

```json
{
  "env": { "PADRAO_MODELO_COLETA": "sonnet", "PADRAO_MODELO_EXECUCAO": "opus" }
}
```

- Valem só `haiku`, `sonnet` e `opus`, escritos assim. Vazio, ausente ou qualquer outro valor
  (`fable`, `mythos`, `inherit`, ID completo, maiúscula) cai no padrão do papel, e o hook de
  abertura avisa (`PADRAO_MODELO_COLETA=fable sem efeito (vale haiku, sonnet ou opus): fica
  haiku`). Com papel trocado, a abertura também diz qual (`modelo por papel neste projeto
  (PADRAO_MODELO_*): execucao=opus, coleta=sonnet`).
- O hook corrige a chamada para o modelo configurado, inclusive a do `padrao:*` sem `model`, que
  antes passava porque o agente já traz o seu. Com o papel no padrão, nada muda.
- Fable e Mythos continuam sendo degrau só da sessão: em subagent seguem recusados.
- `PADRAO_DESLIGAR=modelo` vence: com ele a política inteira fica de fora, as variáveis também.
- Limites: o subagent de tipo livre (`general-purpose` e outros) sem `model` continua no
  `CLAUDE_CODE_SUBAGENT_MODEL` (sonnet) do settings, e o modelo da sessão não se configura por
  aqui. No `/padrao:medir`, "haiku em zero = coleta não delegada" deixa de valer se a coleta for
  para outro modelo.

## Instalar

Requisitos:

- Claude Code **v2.1.326+**: a linha dos subagents é um módulo (mod) do plugin e só existe daí
  em diante, em conta com os mods de plugin liberados; sem isso o resto funciona, a linha fica
  a do Claude Code e a trava de modelo no workflow e no teammate não roda (o hook de modelo
  segue valendo para a ferramenta Agent). Antes da 2.1.317, subagent herda o effort da sessão em vez do effort do
  próprio modelo: é o mínimo que o manifesto declara (`engines`). O Fable 5.2 pede a v2.1.321
  e o Code Mode, a v2.1.323.
- Windows: **Git Bash** (os hooks rodam em `bash`).
- **jq** — `winget install jqlang.jq` | `sudo apt install jq`. Sem ele, os agentes que só leem
  ficam sem Bash e o hook de abertura se cala: falha fechado. Os lembretes da documentação e da revisão
  também se calam, e o commit segue.
- **Python 3.9+** para as skills (`scripts/py.sh` acha `python3`, `python` ou `py`).
- **GNU sed 4.3+ e gawk** para os agentes que só leem usarem sed e awk (só com `--sandbox`; o Git
  Bash traz os dois). Com o mawk, padrão do Debian/Ubuntu, o awk deles fica negado.

Do diretório do projeto, escopo de projeto (nada no global):

```
claude plugin marketplace add Kortek-Tecnologia/claude-padrao --scope project
claude plugin install padrao@claude-padrao --scope project
```

Depois, numa sessão: `/padrao:aplicar`. Quem clonar um projeto que já tem o padrão recebe o
plugin ao abrir — o `.claude/settings.json` declara o marketplace —, depois de aceitar o
diálogo de confiança da pasta. Em `claude -p` esse diálogo não aparece: use os dois comandos.

## Atualizar

O `.claude/settings.json` do padrão liga `autoUpdate` no marketplace `claude-padrao`. O Claude
Code busca a versão nova até 10 min depois da primeira mensagem; a sessão aberta segue na antiga
até `/reload-plugins`. Se a instalada ficar atrás, o hook de abertura avisa com o comando:

```
claude plugin update padrao@claude-padrao --scope project
```

Projeto sem `autoUpdate` (instalado antes de o padrão gravá-lo) não recebe sozinho — o hook
avisa: rode o comando acima uma vez e depois `/padrao:aplicar`. Mudou o bloco do `CLAUDE.md` ou
os `docs/agente/padrao-*.md` numa versão nova: o hook de abertura avisa (compara o carimbo
`modelo X` da primeira linha de cada um) — rode `/padrao:aplicar` de novo no projeto, que os
regrava.

O que mudou em cada versão, quais fecham furo de segurança e quais pedem o `/padrao:aplicar`:
[CHANGELOG.md](CHANGELOG.md).

**Projeto de um marketplace antigo** (`padrao@kortek-tools` ou `padrao@padrao`), de dentro dele:

```
claude plugin uninstall padrao@kortek-tools --scope project
claude plugin marketplace add Kortek-Tecnologia/claude-padrao --scope project
claude plugin install padrao@claude-padrao --scope project
```

Depois `/padrao:aplicar` troca o `extraKnownMarketplaces` e o `enabledPlugins`.

## Desfazer

O `/padrao:aplicar` só grava depois do seu OK e, antes, copia o global como era para
`.claude/backup-global-<data>/` do projeto (fora do git). Enquanto esse backup existir, dá para
voltar:

1. **Projeto.** O que ele gravou aparece no `git status`: o `.claude/settings.json`, o bloco
   entre `<!-- padrao:inicio` e `<!-- padrao:fim -->` do `CLAUDE.md`, `docs/agente/padrao-*.md`,
   o `AGENT_LEARNINGS.md` (se não existia), linhas do `.gitignore` e, se havia servidor MCP no
   global, o `.mcp.json`. Antes do commit, `git restore` nos alterados e apagar os novos; depois
   do commit, `git revert`. Se o plano mexeu em outros projetos, o mesmo vale em cada um.
2. **Global.** Copie de volta para `~/.claude/` o `settings.json` e o que mais estiver no backup
   (`CLAUDE.md` global, agents, skills, memórias). A status line do padrão é o
   `~/.claude/statusline.py`: apague-o se o `settings.json` restaurado não apontar para ele.
3. **MCP do usuário.** O backup não leva o `~/.claude.json`, que tem tokens. Servidor que saiu
   do escopo do usuário para o `.mcp.json` do projeto volta à mão, com
   `claude mcp add --scope user`.
4. **Plugin.**

   ```
   claude plugin uninstall padrao@claude-padrao --scope project
   claude plugin marketplace remove claude-padrao --scope project
   ```

Só instalou e não rodou o `/padrao:aplicar`: basta o passo 4.

## Segurança e limites

- **Trava de leitura, fechada por padrão.** Cada segmento do comando precisa começar por um
  leitor conhecido e não gravar; sed e awk só com `--sandbox`. A regra olha o comando como o
  shell o entrega (sem aspas, com `$(…)` e comentário acompanhados); crase, heredoc, `$"…"` e a conta do
  shell (`$((…))`) são recusados, e `git`, `sort`, `find`, `test` e afins não levam `$(…)`. O que só o zsh expande (o shell do macOS) também é negado: `$X[…]`, `$=X`, a variável com modificador (`$X:s@a@b@`) onde pode virar opção, e conta em argumento do `printf` — com chaves é texto e passa (`${X}[0-9]`, `${REV}:arquivo`). Se o próprio hook falhar, a
  chamada é bloqueada; se o `jq` falhar, o agente que só lê é negado. Fica um caso: entrar (`cd`, `git -C`) num repositório bare versionado com
  config hostil — `git config --global safe.bareRepository explicit` fecha. Não medido: zsh com
  opções do usuário (`setopt`) ou alias globais, nem outra versão que a 5.9.
- **Lembretes da documentação e da revisão, abertos por padrão.** São lembretes na hora certa, não
  travam: recusam o `git commit` uma vez e a segunda tentativa sempre passa — o hook não sabe se o
  diff tem algo documentado nem se a revisão tinha o que achar, e commit preso é pior que doc
  velha. O da revisão vale só para a sessão principal e para diff de 200+ linhas de código-fonte
  (json, html, yml, lock e markdown não contam), e só quando se sabe que o commit roda no
  repositório da sessão; faltando os dois pedidos, sai uma recusa só. Cada um desliga à parte
  (`PADRAO_DESLIGAR=docs`, `=revisao`). Vê só o commit que o Claude roda pelo Bash ou
  pelo PowerShell (o seu, no terminal, não passa por ele) e não cobra os lotes do
  `/padrao:arrumar`, o commit de outro repositório (`cd <pasta>` ou `git -C <pasta>` literal, de
  outra raiz git que a da sessão) nem a mudança só de documentação (quando o comando não muda de
  pasta ou só entra no próprio repositório, e todo caminho do `git status` é `.md`, `.mdx`, `.rst` ou
  `.adoc`). O revisor chamado por Workflow ainda não conta como revisão. Se o hook falhar, o commit
  segue.
- **Leitura de `.env` negada.** O `.claude/settings.json` do padrão nega `Read` em `.env`,
  `.env.local`, `.env.*.local` e `.env.production`, na raiz e em qualquer subpasta; vale também
  para `cat`, `head`, `tail` e `sed` sobre o arquivo no Bash. É regra de permissão do Claude Code, não sandbox: comando que
  ele não analisa (`grep -r` na pasta, `source .env`, um laço com o nome do arquivo em variável, um script que lê o
  arquivo) passa, e outro nome (`.env.staging`) não é coberto. O hook de abertura acusa a regra que faltar.
- **Push, merge e edição do global perguntam.** O `.claude/settings.json` do padrão tem
  `permissions.ask` para `git push`, `gh pr merge` (Bash e PowerShell) e para editar
  `~/.claude/settings.json`, `~/.claude/CLAUDE.md` e `~/.claude.json`: o Claude Code pergunta
  mesmo em modo bypass ou auto, e casa cada comando de uma linha composta (`a && git push`).
  Não pega `git -C pasta push` nem `sh -c 'git push'`. Como o `/padrao:aplicar` grava no
  global, o Claude Code também pede confirmação nesses passos.
- **Estilo de resposta `Concise`.** O padrão fixa `outputStyle: "Concise"` (estilo embutido):
  a resposta começa pelo resultado, sem preâmbulo nem recapitulação, e mantém completos a
  explicação que você pediu, o erro, o aviso de segurança e a confirmação de ação destrutiva.
  Prefere outro? Ponha o `outputStyle` no `.claude/settings.local.json`: o do projeto avisa,
  o pessoal não.
- **Lembrete das pendências, aberto por padrão.** Reconhece a pendência por frases, em português
  e inglês, e erra para os dois lados: resposta com outra redação passa, e frase citada pode
  disparar. Por isso recusa uma vez por turno e deixa o Claude encerrar de novo se não houver
  pendência. Quando dispara, custa um turno a mais. Em `claude -p` não há como perguntar: o
  Claude lista as opções com a recomendada marcada. Se o hook falhar, o turno fecha normalmente.
- **Segredos:** o inventário e o `arrumar` nunca imprimem valor de variável, nem o trecho com cara de segredo em regra, hook ou caminho
  de URL (sai `(oculto)`); o backup não leva o
  `~/.claude.json`, mas guarda o `settings.json` global como era, com os valores do `env`: fica
  fora do git, e vale apagá-lo depois de conferir a migração.
- **Windows, caminho com mais de 260 caracteres:** o Python não enxerga (projeto em pasta muito
  funda). O `aplicar` confere pelo Bash o que o hook acusa; o `/padrao:medir` lê os transcripts
  mesmo assim (da 2.13.1 em diante).
- **Repositório de terceiros:** as variáveis `PADRAO_*` vêm do `env` do `.claude/settings.json` do
  projeto, o mesmo arquivo que já decide se o plugin está ligado. Quem escreve esse arquivo pode
  desligar peças, inclusive o aviso de abertura (`PADRAO_DESLIGAR=abertura`). Ao clonar um
  projeto que não é seu, leia o `env` do settings antes de abrir a sessão. A trava de leitura não
  se desliga por aí.
- **Achou um furo?** Relate em privado, como diz o [SECURITY.md](.github/SECURITY.md); não abra
  issue pública com o comando que passa pela trava.

## Desenvolver

```
.claude-plugin/   manifesto do plugin e do marketplace (version: semver) e o ícone
hooks/            hooks.json: abertura, modelo do subagent, trava de leitura, lembrete da doc, lembrete das pendências, instrução da compactação; register.ts: o mod (a linha dos subagents e a trava de modelo no agent.spawn)
scripts/          os hooks em sh (a regra da trava de leitura em awk), py.sh, opcional.py e testar.sh
agents/           coletor, leitor, revisor, executor
skills/           aplicar (+ inventário e modelos), arrumar (+ levantamento, regras de documentação, checagens de segurança e CI, e de padronização: estrutura e versões), reorganizar, medir, code-mode, advisor, atualizar-docs
statusline/       status line principal
.claude/          CLAUDE.md deste repositório (contexto de quem mantém, não do plugin)
docs/             como funciona por dentro
avaliacao/        avaliação do revisor com defeitos plantados e benchmark do ganho (rodam à parte: custam)
.github/          CI (testes e validação dos diagramas), CONTRIBUTING, SECURITY e modelos de issue e de PR
CHANGELOG.md      o que mudou em cada versão
README.en.md      versão curta deste README, em inglês
```

```
bash scripts/testar.sh
claude plugin validate --strict .
```

O CI roda o `testar.sh` no Ubuntu, no Windows e no macOS (lá, também contra o zsh de verdade) e
valida os diagramas Mermaid a cada push. Publicar: suba a `version` em
`.claude-plugin/plugin.json` — o aviso de versão nova compara com ela — e dê push. Mudou um
modelo que vai para o projeto (`skills/aplicar/modelos/`): suba também o carimbo dele. Detalhes,
árvore de decisão de cada hook e o teste de ponta a ponta das skills:
[docs/como-funciona.md](docs/como-funciona.md). Para propor mudança:
[CONTRIBUTING.md](.github/CONTRIBUTING.md).

## Licença

MIT ([LICENSE](LICENSE)). A status line principal (`statusline/statusline.py`) é de
[Jhonatan de Souza](https://github.com/Jhonatan-de-Souza/claude-code-statusline) (commit
44e9e48), embutida com crédito e permissão do autor, e fica fora da licença MIT deste
repositório.
