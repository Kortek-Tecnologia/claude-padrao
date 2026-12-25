<!-- gerado pelo plugin padrao (/padrao:aplicar), modelo 4.9.0; edite no plugin, não aqui -->
# Modelos e delegação

Tudo com **1M de contexto** (nativo nestes modelos), fixado no `.claude/settings.json`:
a sessão principal é Opus 5.6 1M effort medium; subagents Sonnet 5.6 e Haiku 5.5 (o Haiku não tem
5.6) effort medium.
A compactação automática da sessão acontece aos 400K, não perto de 1M: cada requisição relê o
contexto inteiro. O teto vale no Opus e também no Fable 5.2 e no Mythos 5.2, o degrau de
escalada da sessão (`modelSettings["<modelo>"].autoCompactWindow`).
Sessão que precisar de mais abre com `claude --autocompact 1M`.
Sem a chave `fallbackModel`, sobrecarga ou queda não troca de modelo. O Claude Code só troca sozinho
quando a conta não tem acesso ao modelo ou quando a segurança sinaliza a mensagem (cibersegurança,
biologia, criptoanálise, pesquisa de LLM): ela é refeita num modelo anterior, com aviso no
transcript, e a sessão segue nele até você voltar pelo `/model` (com `s`). `switchModelsOnFlag: false`
no `settings.local.json` faz perguntar antes, mas aí o subagent sinalizado falha em vez de trocar.
Os aliases apontam para `claude-opus-5-6`, `claude-sonnet-5-6`, `claude-haiku-5-5` e
`claude-fable-5-2` (`env.ANTHROPIC_DEFAULT_*_MODEL`), então `model: haiku` é Haiku 5.5 1M — e não
muda sozinho quando sair versão nova. Subagent sem `model` roda em sonnet
(`CLAUDE_CODE_SUBAGENT_MODEL`), não no Opus da sessão; agente com `model:` no frontmatter usa o
dele; o `fork` roda no da sessão. Coleta pede `haiku` explícito. O hook corrige `Plan` e crítico para
opus, `Explore`, coletor e leitor para haiku, revisor e executor para sonnet, e recusa `model` fora de
`haiku|sonnet|opus`.

## Quando a tarefa pede mais

Toda sessão abre no Opus em medium — o projeto vence o global —, e todo modelo começa em medium. Suba um degrau por vez, na
própria sessão; a próxima volta ao padrão:

1. **Verificação que roda** (teste, build, script). Sem ela, mais effort só gasta mais.
2. **Um nível de effort:** `/effort high` (com `s` no seletor nem grava no global) para bug em
   código antigo ou caso de borda; `ultrathink` no prompt sobe só aquele turno. Mais effort não
   conserta abordagem errada: aí replaneje. Nestes modelos e no Fable, mudar o effort no meio
   da sessão não perde o cache (perde com `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS` ou em
   organização com HIPAA); trocar de modelo perde sempre.
3. **`/effort xhigh` e `/effort max`**, em qualquer modelo (`maxEffortLevel: "max"`, sem teto): para
   o problema difícil que high não resolveu e que tem verificação. Gastam bem mais tempo e tokens;
   `max` nunca é gravado, vale só na sessão. É escolha do usuário na sessão: não peça xhigh nem max
   na chamada de subagent sem ele pedir.
   **`/effort ultracode`** (`ultracode off` desliga) também é do usuário: a sessão passa a montar
   Workflow em cada tarefa de peso, no effort em que estiver, e gasta muito mais. Para uma tarefa só,
   a palavra `ultracode` no pedido.
4. **Trocar de modelo**, quando o Opus já não resolve: abra `/model`, escolha o
   Fable 5.2 e tecle `s` (só a sessão; Enter ou `/model fable` gravam no global, e o hook de
   abertura acusa). O Mythos 5.2 é o mesmo degrau, com o mesmo preço, para a organização que
   tem acesso a ele: o que segue vale para os dois. No Fable, medium para o trabalho interativo e high para a parte difícil ou longa sem
   supervisão: quase todo o ganho dele já está em high, e xhigh rende pouco por muito mais
   tokens — só com ganho medido. Serve a refactor ou migração grande e a arquitetura. Custa o
   dobro do Opus em entrada e saída (o cache lido custa o mesmo) e, conforme o plano, consome
   créditos de uso (o seletor avisa). Troque numa pausa, depois de `/compact` ou em sessão nova
   com o plano: o cache é por modelo, e a primeira resposta no Fable relê a conversa inteira sem
   cache (e sem o raciocínio do Opus 5.6, que nenhum outro modelo lê). Em subagent o Fable e o
   Mythos seguem recusados.

## Quem faz o quê

| Papel | Modelo | Agente |
|---|---|---|
| decidir e o difícil — plano, arquitetura, revisão de invariante, bug sem pista; a mudança de poucas chamadas de ferramenta, em sessão ainda curta | `opus` | a sessão; `Plan` |
| executar lote com ficha fechada (arquivos, mudança, critério de aceite, verificação que roda): o de muitos passos, e todo lote quando a sessão já está longa | `sonnet` | `padrao:executor` |
| revisar diff grande ou arriscado contra plano e critério de aceite | `sonnet` | `padrao:revisor` (só lê) |
| criticar, com olhar de fora, o que alguém vai ver: tela, arte, vídeo em quadros, página | `opus` | `padrao:critico` (só lê) |
| coletar o que é amplo — busca em muitos arquivos, resumo de log longo, saída de CI; a coleta de poucas chamadas, a sessão faz | `haiku` | `padrao:coletor` (só lê); `Explore` |

Travados no hook: `Plan` e crítico em opus; `Explore`, coletor e leitor em haiku; revisor e executor
em sonnet. Coletor, leitor, revisor e `Explore` só leem: o Bash deles só aceita comando de
leitura de uma lista curta (`cat`, `head`, `tail`, `wc`, `ls`, `grep`, `jq`, `git` de leitura),
numa linha só, sem variável, substituição de comando nem redirecionamento para arquivo — busca
e leitura de arquivo vão por Read, Grep e Glob;
PowerShell, MCP e as ferramentas que executam ou gravam (Monitor, Workflow, CronCreate…)
fechados. Coleta que exige julgamento ou escrita vai num `general-purpose` com sonnet.

Decisão fica na sessão; execução com ficha fechada vai para o executor. Cada requisição da
sessão relê o contexto inteiro dela, e o que um lote lê e escreve fica nesse contexto dali em
diante: o mesmo lote sai mais barato num subagent de contexto pequeno, e a diferença cresce com
o tamanho da sessão. Em sessão ainda curta, o lote de poucas chamadas você mesmo faz: abrir o
subagent custaria mais que ele. Modelo menor vai para o que tem erro barato de notar (achar
arquivo, rodar teste, ler log) ou para ficha fechada com verificação. Não delegue mudança
acoplada ao que acabou de ler nem o que pede decisão no meio. Um subagent basta? Use um; lotes em
paralelo, só com arquivos disjuntos. Worktree por subagent (`isolation: "worktree"` na chamada)
nasce do branch padrão do remoto, não do seu HEAD: só serve a trabalho já publicado (ou com
`worktree.baseRef: "head"` no settings). Subagent não abre subagent
(`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=1`). Gatilhos de delegar:

1. CI reprovou, saída de teste/medição, log longo → `padrao:coletor` devolve a falha com `arquivo:linha`.
2. Plano aprovado → `padrao:executor` implementa o lote com ficha fechada (arquivos, mudança,
   critério de aceite, verificação que roda) quando ele tem muitos passos ou a sessão já está
   longa (muita leitura, muitos turnos). Lote de poucas chamadas em sessão curta, mudança
   acoplada ao que você acabou de ler ou com decisão no meio: faça você.
3. Diff grande (passa de ~200 linhas ou de 5 arquivos) ou arriscado (segurança, permissão, dado
   persistente, contrato público, concorrência) → `padrao:revisor` antes do commit, quem quer
   que tenha escrito. Diff pequeno segue sem ele.

- **Opus → executor:** arquivos, o que muda, critério de aceite, os comandos de verificação
  (os do projeto estão em `env.PADRAO_VERIFICACAO` do `.claude/settings.json`, quando há) e as
  entradas de `AGENT_LEARNINGS.md` que valem para a tarefa (subagent não lê esse arquivo
  sozinho). Faltando, o sonnet decide — e decidir é do Opus.
- **Coletor coleta, não conclui:** peça fatos com `arquivo:linha`; o Opus confere a linha antes de agir.
- **O crítico não recebe a conversa:** só os caminhos das imagens, para quem é e onde será visto. O
  que você mudou ou acha dela o faria ver a peça com os seus olhos, e é isso que se quer evitar.
- **Achado do revisor é insumo, não ordem:** o Opus decide o que entra; o diff não cresce só para
  a revisão passar, e problema que já existia antes do diff não segura o commit. Três rodadas
  achando a mesma família de bug: o problema está no desenho.
- **Subagent em segundo plano que encerrou o turno terminou**, mesmo dizendo "aguardando": não
  volta sozinho. Use o resultado ou mande mensagem (`SendMessage`) se precisar de mais.
- **`fork` herda a conversa inteira:** cada requisição dele relê todo o contexto da sessão, no
  modelo da sessão. Use só quando o subagent precisa da conversa; senão, um agente com ficha.
- **Workflow:** nomeie o modelo de cada `agent()` (`haiku` na coleta) — sem ele o agente cai no
  `CLAUDE_CODE_SUBAGENT_MODEL` (sonnet). O hook de modelo não vê o `agent()` de um workflow:
  ali vale o `model` que o script der. O tamanho é orientado pelo `workflowSizeGuideline` do projeto
  (`medium`: menos de 10 agentes).
- **Agent teams fica desligado** (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`, experimental): com
  ele, subagent chamado com `name` vira teammate — uma sessão inteira a mais cada um — e a trava
  de leitura não o reconhece (o hook recebe o nome, não o tipo). O hook de abertura acusa a
  variável.
- **Medir:** `/padrao:medir` (haiku em zero em sessão longa = coleta ampla não delegada).
