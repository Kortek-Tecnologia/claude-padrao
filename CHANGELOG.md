# O que mudou

O que cada versão muda para quem usa o plugin, da mais nova para a mais antiga. As marcadas com
**Segurança** fecham furo na trava de leitura: atualize
(`claude plugin update padrao@claude-padrao --scope project`). Onde diz **Rode o
`/padrao:aplicar`**, o texto que ele grava no projeto mudou, e o hook de abertura avisa.

O detalhe de cada mudança (o que foi medido, o que custou) está em
[docs/como-funciona.md](docs/como-funciona.md) e na mensagem do commit da versão.

## 4.13.0 — 2026-12-29

- **A verificação do fim do turno roda em segundo plano.** O turno fecha na hora, sem esperar o
  `PADRAO_VERIFICACAO`; se ela falhar, o Claude é acordado com a saída e volta ao trabalho. Antes
  a sessão ficava parada até a verificação terminar (num projeto, 200 minutos em 14 dias).
- **Turno fechado não quer dizer verificação verde:** o resultado chega depois. Se ela falhar três
  vezes seguidas, ou não terminar, o Claude é acordado para avisar que o código ficou sem verde.
- Se outro turno fechar enquanto ela ainda roda, não começa uma segunda: a que está rodando
  confere de novo, ao terminar, o que mudou no meio. O verde vale só para o código de quando ela
  começou. O limite do hook passa de 10 para 30 minutos.
- Sai o aviso de verificação lenta da 4.12.0: sem a espera, ele perdeu o motivo. Em `claude -p` a
  verificação é cancelada quando a sessão encerra: lá, rode-a no próprio roteiro.

## 4.12.0 — 2026-12-29

- **A verificação do fim do turno deixa de repetir.** Num projeto com `PADRAO_VERIFICACAO` de 6 a
  10 minutos ela rodou 27 vezes em 14 dias (200 minutos de espera). Agora não roda quando o turno
  só mexeu em documentação (`.md`, `.mdx`, `.rst`, `.adoc`), nem quando só commitou o que ela já
  tinha visto, nem duas vezes na mesma árvore: a que falhou e o Claude não corrigiu fecha o turno,
  e a que não terminou (limite de 10 minutos, ou interrompida) avisa uma vez e conta como falha.
- **Verificação lenta avisa.** Verde que levou mais de 60 segundos sai com um aviso: ela roda a
  cada turno que muda código, então o `PADRAO_VERIFICACAO` leva o que fecha em menos de 1 minuto
  (lint, tipos, o teste rápido) e a suíte inteira vai para o CI. O `/padrao:aplicar` passa a
  propor só comando desse tamanho. **Se o seu projeto declara a suíte inteira, troque.**
- Para quem mexe no plugin: `bash scripts/testar.sh 65 96` roda só os temas pedidos.

## 4.11.0 — 2026-12-29

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md` mudou.

- **Comando lento roda uma vez.** Seção nova no bloco: no meio do trabalho, só o teste que a
  mudança afeta; a suíte inteira uma vez, no fim, e depois só o que falhou; sem rodada de base
  antes de mexer; checagens independentes juntas na mesma chamada; script novo em um caso antes da
  rodada inteira; edição, teste lento e commit em
  comandos separados; em lote paralelo, a suíte é da sessão, não de cada subagent.
- **Segundo plano a partir de 1 minuto** (eram 2, e só para CI e build): vale para suíte, build,
  CI e deploy, esperando por condição em vez de `sleep` fixo.
- Entrou pelo relato de suíte repetida em trabalho longo, sem sondagem: em sessão curta a regra já
  tinha sido medida sem efeito.

## 4.10.0 — 2026-12-26

- **O projeto pode trocar a regra `git push *` por um hook próprio.** Com um hook `PreToolUse`
  chamado `confirmar-push` ligado no `.claude/settings.json` ou no `.claude/settings.local.json`, a
  abertura não acusa mais a falta da regra, e o `/padrao:aplicar` não a põe de volta. Serve a quem
  quer push de ramo sem parar e pergunta só no da `main`, de tag ou forçado. As regras de merge
  seguem cobradas.

## 4.9.0 — 2026-12-25

**Rode o `/padrao:aplicar`**: o `docs/agente/padrao-modelos.md` mudou.

- **O `padrao:critico` avalia layout com critérios que se veem na imagem**, tirados dos guias da
  Apple, Material, Fluent, Carbon, Atlassian e Ant: título e rótulo colados no que nomeiam, um só
  botão principal, dois painéis em janela larga, linha de texto confortável, tamanho do que se toca,
  margem na TV e superfícies que se distinguem sem ler o texto. Em telas de teste, apontou 30 de 30
  defeitos plantados (antes, 23) e listou menos da metade dos defeitos nas telas limpas.
- **Não cobra pixel:** diferença que só uma régua acharia não é defeito; a medida entra na correção.
- O `docs/agente/criterio-visual.md` do projeto continua valendo mais que a lista.
- **A compactação guarda o caminho de cada arquivo aberto** e o que foi procurado sem achar. Na
  sessão Opus medida, o resumo citava 72% dos arquivos abertos e passou a citar todos; ele fica até
  22% mais longo.
- **O `padrao-modelos.md` segue a documentação atual do Claude Code**: a troca automática de modelo
  também cobre criptoanálise, pesquisa de LLM e conta sem acesso ao modelo; com
  `switchModelsOnFlag: false` o subagent sinalizado falha; e mudar o effort não perde mais o cache em
  Bedrock, Agent Platform e gateway do Claude.
- **O README avisa que o plugin não carrega na nuvem só pelo clone** e diz o que fica de fora.

## 4.8.0 — 2026-12-22

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md` e o `docs/agente/padrao-modelos.md` mudaram.

- **Coleta curta fica na sessão.** O `padrao:coletor` passa a ser para a coleta ampla (muitos
  arquivos, log longo, saída de CI). O texto antigo mandava delegar toda coleta, e abrir um subagent
  para duas leituras custa mais que fazê-las.
- **O `padrao:critico` não tem mais teto de 6 defeitos**: o sétimo ficava de fora sem aviso. O que se
  repete em várias telas conta como um só.
- O resumo final do `/padrao:aplicar` lê modelo, effort e teto de compactação do
  `docs/agente/padrao-modelos.md`, em vez de repeti-los na skill.

## 4.7.0 — 2026-12-22

**Rode o `/padrao:aplicar`**: o `.claude/settings.json` e o `docs/agente/padrao-modelos.md` mudaram.

- **Todo modelo começa em medium e sobe até `max` à mão.** O Sonnet 5.6 e o Haiku 5.5 perdem o teto
  high que a 4.6.0 só tinha tirado do Opus, e o Fable 5.2 e o Mythos 5.2 também passam a abrir em
  medium. Vale só na sessão: a próxima volta a medium.
- **`/effort ultracode`** está documentado: liga os workflows automáticos na sessão, no effort em
  que ela estiver.
- A divisão de tarefas entre subagents não muda, e eles continuam em medium.

## 4.6.0 — 2026-12-22

**Rode o `/padrao:aplicar`**: o `.claude/settings.json` e o `docs/agente/padrao-modelos.md` mudaram.

- **Effort até `max` no Opus 5.6.** A sessão continua abrindo em medium, e o `/effort` agora sobe a
  `xhigh` e a `max`; antes, o que passava de high rodava em high. A próxima sessão volta a medium. No
  Sonnet e no Haiku o teto segue em high.
- **O `/padrao:aplicar` tira as sobras de modelo antigo**: chaves do 5.5 em `modelSettings`, teto de
  effort solto, variáveis de raciocínio que o Opus 5.6 ignora e limite de saída que corta o turno
  longo. O hook de abertura acusa cada uma. No texto (`CLAUDE.md`, rules, skills, agents), propõe
  tirar o que piora o modelo atual, como sacrificar gramática ou escrever o raciocínio na resposta.

## 4.5.0 — 2026-12-22

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md` e o `docs/agente/padrao-modelos.md` mudaram.

- **Agente novo, `padrao:critico`** (Opus, só lê): olha com olhos de fora a tela, a arte ou os quadros
  do vídeo antes da entrega. Quem fez a peça abre a imagem e não vê o defeito; o crítico recebe só a
  imagem, o público e onde ela será vista. O hook de modelo o trava em Opus.
- **O bloco do `CLAUDE.md` manda usá-lo**, em no máximo duas rodadas, e trata "capricha" e "tá feio"
  como essa rodada, em vez de devolver a pergunta.
- **`docs/agente/criterio-visual.md`, opcional, por projeto:** o que o dono já recusou. O crítico o lê.
- **Trabalho longo não espera em silêncio:** avisa com `PushNotification` ao terminar, travar ou parar
  numa confirmação, e a espera de CI vai em segundo plano. Num projeto, a sessão principal ficou 12 h
  em 12 dias presa em espera de CI, teste e confirmação de push.

## 4.4.0 — 2026-12-22

**Rode o `/padrao:aplicar`**: o `.claude/settings.json` e o `docs/agente/padrao-modelos.md` mudaram.

- **Opus e Sonnet passam para o 5.6**; o Haiku segue no 5.5, que não tem sucessor. Mesmo preço, mesma
  janela de 1M, effort medium. O teto de compactação em 400K e o de effort em high vão junto: o
  Claude Code não os leva do 5.5 para o 5.6 sozinho, e sessão no 5.6 em projeto do padrão antigo
  roda sem os dois.
- **Pede o Claude Code 2.1.354 ou mais novo** (`claude update`). No plano Enterprise um admin tem
  de liberar o 5.6, e organização com retenção zero de dados confere antes se pode usar o Opus 5.6.
- **`/padrao:medir`** conhece o preço do 5.6 (sem isso, sairia como "sem preço na tabela"), e a
  status line deixa de pintar o Opus 5.6 de vermelho.

## 4.3.0 — 2026-12-18

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md` mudou.

- **Bloco do `CLAUDE.md` mais curto** (4,6 KB → 3,7 KB). Sai o que hook ou permissão já garante:
  a lista do git negado (o `deny` recusa), o "antes de todo commit, `padrao:atualizar-docs`" (o
  hook cobra) e o detalhe da regra de encerrar (o hook lembra; fica uma frase). Sai também o
  "dúvida que um comando responde, rode o comando", que o modelo atual já faz. A tabela e a
  linha de delegação ficam: vieram de medição (2.1.0).

## 4.2.0 — 2026-12-18

**Rode o `/padrao:aplicar`**: o `.claude/settings.json` e o `docs/agente/padrao-configuracao.md`
mudaram. O que o artigo da Anthropic "Rethinking Claude Code best practices" recomenda e o padrão
ainda não levava aos projetos:

- **Chaves do home negadas.** O `deny` do `.claude/settings.json` ganha `Read(~/.ssh/**)` e
  `Read(~/.aws/**)`. O `ssh` e a CLI da nuvem seguem lendo; só o Claude deixa de abri-las. O hook
  de abertura acusa a regra que faltar.
- **Editar os settings e hooks do projeto pergunta.** O `ask` ganha `.claude/settings.json`,
  `.claude/settings.local.json` e `.claude/hooks/`: é ali que moram o `deny` e o
  `PADRAO_VERIFICACAO`, e afrouxar a verificação para fechar o turno passa pelo usuário. O próprio
  `/padrao:aplicar` passa a pedir confirmação ao gravar ali.
- **O `aplicar` propõe negar o segredo próprio do projeto.** Arquivo ignorado com cara de segredo
  (`.env.staging`, `*.pem`, `credentials*.json`…) entra no plano como `Read(**/<nome>)`; e o
  `autoMode` mantido no global sem `"$defaults"` (que troca as regras embutidas em vez de somar)
  entra com a correção.
- **O `arrumar` confere a branch padrão** (`S8`): sem proteção no GitHub (aceita push direto, ou
  nenhum job do CI exigido) é desvio relatado; só a branch protegida segura o merge de uma sessão
  na nuvem.
- **O `arrumar` enxuga o `CLAUDE.md` pelo modelo atual:** maiúsculas viram frase com o porquê, "pense
  bem" e formato que o linter impõe saem, e o "nunca" que uma regra de permissão segura vira
  regra no `deny`, com uma frase simples no texto.

## 4.1.0 — 2026-12-17

**Rode o `/padrao:aplicar`**: o `docs/agente/padrao-configuracao.md` mudou, e o plano passa a
propor o `env.PADRAO_VERIFICACAO` para todo projeto com teste ou build rápido.

- **A verificação do projeto roda no fim do turno.** Com `env.PADRAO_VERIFICACAO`, o hook a roda
  quando o turno da sessão principal mudou a árvore (desde a abertura ou desde o último verde);
  falhou, devolve o turno ao Claude com o fim da saída, para corrigir. Na 3ª falha seguida desiste
  naquela sessão, com um aviso. Desliga com `PADRAO_DESLIGAR=verificacao`. Até 10 min: o que
  passa disso vai para o CI.
- **Quem já tinha `PADRAO_VERIFICACAO`:** o valor agora é executado com `sh -c`, um comando por
  `;`. Confira que ele roda assim (`testar.ps1` sozinho não roda: `pwsh -File testar.ps1`), ou o
  turno volta ao Claude com "not found".

## 4.0.0 — 2026-12-17

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md`, o `docs/agente/padrao-configuracao.md` e
o `.claude/settings.json` mudaram.

- **O `/padrao:reorganizar` sai; o `/padrao:arrumar` move o código.** O par "de → para" de
  arquivo-fonte entra no mesmo OK como lote de mover, por último, só com verificação que roda
  (`env.PADRAO_VERIFICACAO` ou o teste do projeto) e passando antes. Só `git mv` e troca de
  referência; lote que falha duas vezes é desfeito com `git revert`, e a tentativa fica no
  histórico. Sem verificação, o par segue no relatório, com o que o destrava.
- **O `/padrao:arrumar` confere se a stack está em dia** (`D1`–`D3`): runtime ou framework fora
  de suporte (pelo endoflife.date), dependência direta duas ou mais versões maiores atrás e
  pacote depreciado pelo registro. Só relata, com o destino de menor salto: atualizar muda
  comportamento. Entra no foco `só as versões`.
- **`git restore` é negado.** O `deny` do `.claude/settings.json` ganha `git restore *` (Bash e
  PowerShell): descarta mudança não commitada sem volta, como o `git checkout --`. Para tirar do
  stage, `git reset -- <arquivo>`. O hook de abertura acusa a regra que faltar.
- **O `aplicar` propõe tirar `allow` amplo.** `Bash`, `Bash(*)`, `PowerShell(*)` e interpretador
  com curinga (`Bash(python*)`, `Bash(sh *)`) entram no plano com "descartar" como recomendada:
  liberam qualquer comando, inclusive o `sh -c '…'` que passa por fora do `deny`.

## 3.1.1 — 2026-12-17

**Rode o `/padrao:aplicar`**: o `docs/agente/padrao-configuracao.md` e o
`.claude/settings.local.json` mudaram.

- **Merge pela API também pergunta.** O `ask` do `.claude/settings.local.json` ganha
  `gh api *merge*` (Bash e PowerShell): `gh api .../pulls/N/merge` fazia o merge sem passar pelo
  `ask` do `gh pr merge`. O hook de abertura acusa a regra que faltar.

## 3.1.0 — 2026-12-17

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md`, o `docs/agente/padrao-configuracao.md` e
os settings do projeto mudaram.

- **Git que descarta trabalho é negado.** O `.claude/settings.json` ganha `deny` para
  `git * --hard*`, `git checkout -- *`, `git clean *`, `git stash drop*` e `git stash clear*`
  (Bash e PowerShell): trabalho não commitado apagado não volta, e a regra só no texto do
  `CLAUDE.md` não segurava. `git restore` segue liberado (o `/padrao:reorganizar` desfaz lote
  com ele).
- **O `ask` de `git push` e `gh pr merge` vai para o `.claude/settings.local.json`.** No settings
  do projeto, a sessão na nuvem parava esperando uma resposta que ninguém dava. O `aplicar` tira
  as duas regras do projeto e as põe no pessoal; o hook de abertura aceita nos dois lugares.
- **`permissions.deny` e `sandbox` podem ficar no global.** Valem para toda pasta (negar
  `~/.ssh`, `~/.aws`, isolar o shell) e são escolha de quem usa a máquina: o hook de abertura não os acusa mais, e o
  `aplicar` os deixa lá.
- **Sem macOS.** O CI deixa de rodar no macOS e a documentação não promete mais suporte lá; o
  zsh de verdade dos casos da trava passa a rodar no Ubuntu.

## 3.0.2 — 2026-12-16

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md` mudou.

- **`AGENT_LEARNINGS.md` só com o erro que se repete.** Entra o erro que custou retrabalho e se
  repetiria em outra sessão; tropeço de uma vez só não vira regra lida em toda tarefa.

## 3.0.1 — 2026-12-09

- **`/padrao:arrumar` não trata mais o `CHANGELOG` de quem usa como excesso.** A regra "sem
  CHANGELOG" passa a valer só para histórico de alterações dentro da documentação ("mudou em",
  "antes era"); as notas de versão que o projeto publica ficam.
- **`/padrao:reorganizar` revisa uma vez, no fim.** O `padrao:revisor` confere o conjunto dos
  lotes, como no `/padrao:arrumar`; achado real volta ao executor do lote e vira um commit de
  correção.
- Sem mudança de comportamento: o corte de comando do lembrete do commit ficou só com o que o
  lembrete usa (saiu a análise herdada da trava de leitura), e o relatório do
  `/padrao:arrumar` foi para um arquivo de apoio da skill.

## 3.0.0 — 2026-12-08

**Rode o `/padrao:aplicar`**: o bloco do `CLAUDE.md` e os `docs/agente/padrao-*.md` mudaram.

Versão de simplificação: sai o que não é padrão de trabalho e organização, e cada política fica
numa peça só. Os padrões do `settings.json`, os papéis por modelo, os lembretes e o
`/padrao:arrumar` seguem os mesmos.

- **Trava de leitura mais curta e mais fechada.** Em vez de interpretar o shell, a trava nega
  o que teria de interpretar. Nos agentes que só leem (`Explore`, coletor, leitor, revisor) o
  Bash passa a aceitar só comando de uma linha, sem variável, substituição de comando nem
  redirecionamento para arquivo, começando por um leitor de lista curta (`cat`, `head`, `tail`,
  `wc`, `ls`, `stat`, `diff`, `grep`, `jq`, `cut`, `tr`, `git` de leitura). Deixam de passar
  `sort`, `uniq`, `find`, `sed`, `awk`, `rg`, `printf`, `test` e `[`: busca e leitura vão por
  Read, Grep e Glob.
- **Sai o mod** (`hooks/register.ts`): a linha de custo por subagent e a trava de modelo no
  `agent()` de workflow e no teammate. No workflow vale o `model` que o script der; agent teams
  segue desligado no padrão e acusado na abertura. A peça `linha` do `PADRAO_DESLIGAR` fica
  sem efeito.
- **Sai `PADRAO_MODELO_*`.** Os papéis voltam a ser fixos (Plan opus; Explore, coletor e leitor
  haiku; revisor e executor sonnet). No projeto que as usava, as variáveis ficam sem efeito.
- **Hook de modelo sem `jq` nega a chamada**, com o aviso de instalar o `jq`; antes decidia
  por regex.
- **Abertura com menos casos especiais.** `CLAUDE_CODE_EFFORT_LEVEL`,
  `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` e agent teams são conferidas só no ambiente da sessão
  (o `env` dos settings chega por ele); saem a nota de valor sem efeito do `PADRAO_DESLIGAR` e
  as conferências de `subagent-statusline.py` e dos checkpoints.
- **Saem `/padrao:code-mode` e `/padrao:advisor`.** O que eles gravaram continua valendo:
  `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` segue aceita no `env` do global e `advisorModel` no
  `.claude/settings.local.json` do projeto. Para ligar ou desligar, edite a chave.
- **`/padrao:arrumar` sem as checagens de desempenho do CI** (C1 a C7). Ficam documentação,
  estrutura, versões e segurança.
- **`/padrao:arrumar` revisa uma vez, no fim.** O `padrao:revisor` confere o conjunto dos lotes,
  não cada lote; achado real volta ao executor do lote e vira um commit de correção.
- **Sai `avaliacao/`**, o harness do benchmark do ganho e da avaliação do revisor (segue no
  histórico do git).
- **Documentação menor.** README e `docs/como-funciona.md` enxutos; o `README.en.md` saiu.

## 2.21.2 — 2026-12-08

- **MCP com segredo nos argumentos.** O inventário do `/padrao:aplicar` passa a mostrar os
  `args` de cada servidor MCP, com o valor de `--token X`, `--api-key=X` e afins como `(oculto)`.
  Servidor assim entra na regra do MCP com segredo e não vai para o `.mcp.json` versionado com o valor.
- **Hook de modelo com `jq` que falha.** Binário quebrado ou entrada cortada passam a valer como
  `jq` ausente: o hook decide pelos campos lidos por regex, em vez de deixar a chamada seguir.
- **`PADRAO_DESLIGAR` com tab ou quebra de linha no mod.** Vale para a trava de modelo no
  workflow e no teammate e para a linha dos subagents, como já valia nos hooks em sh.
- **Abertura com `PADRAO_DESLIGAR=modelo`.** O hook de abertura não anuncia mais as
  `PADRAO_MODELO_*`.
- **Lembrete das pendências em inglês.** "did not run/test" e "haven't run/tested" deixam de
  disparar o lembrete (seguem "didn't commit" e "haven't committed"), como já era em português.
- Documentação conferida contra o código (README, README.en e `docs/como-funciona.md`).

## 2.21.1 — 2026-12-03

**Rode o `/padrao:aplicar`** se o projeto mostra, na abertura, `Ask rule Write(...) never matches`.

- **Sem aviso de regra que nunca casa.** O `.claude/settings.json` do padrão deixa de trazer
  `Write(~/.claude/settings.json)`, `Write(~/.claude/CLAUDE.md)` e `Write(~/.claude.json)` em
  `permissions.ask`: o Claude Code acusa essas regras na abertura, e a `Edit` do mesmo caminho já
  pergunta antes de gravar nele. O `/padrao:aplicar` as tira do projeto (ou apague as três linhas à mão).

## 2.21.0 — 2026-12-03

**Rode o `/padrao:aplicar`**: o `docs/agente/padrao-configuracao.md` muda (o hook de abertura avisa).

- **Instrução pessoal no `CLAUDE.local.md`.** Ao levar o `~/.claude/CLAUDE.md` e as memórias para o
  projeto, o `/padrao:aplicar` põe o que é preferência do usuário (idioma, jeito de responder)
  no `CLAUDE.local.md` da raiz, fora do git, em vez de só no backup; o `CLAUDE.md` fica com o que
  é do time. O `.gitignore` ganha `CLAUDE.local.md`, como a página de boas práticas do Claude Code
  recomenda.

## 2.20.0 — 2026-12-02

**Rode o `/padrao:aplicar`**: o `.claude/settings.json` ganha `permissions.ask` e `outputStyle`,
o bloco do `CLAUDE.md` e o `padrao-configuracao.md` mudam, e a `statusline.py` do `~/.claude`
fica diferente da do plugin (o hook de abertura avisa até você rodar).

- **Push, merge e edição do global perguntam.** O padrão traz `permissions.ask` para `git push`,
  `gh pr merge` (Bash e PowerShell) e para editar `~/.claude/settings.json`,
  `~/.claude/CLAUDE.md` e `~/.claude.json`. O Claude Code pergunta mesmo em modo bypass ou auto
  e olha cada comando de uma linha composta (`a && git push`); não pega `git -C pasta push` nem
  `sh -c 'git push'`. O `/padrao:aplicar` grava no global, então o Claude Code também pede
  confirmação nesses passos. O `aplicar` une as regras às do projeto, como faz com o `deny`.
- **Estilo de resposta `Concise`.** O padrão fixa `outputStyle: "Concise"`: a resposta começa
  pelo resultado, sem preâmbulo nem recapitulação, e mantém completos a explicação pedida, o
  erro, o aviso de segurança e a confirmação de ação destrutiva. O `outputStyle` que você tinha
  no global só vai para o `.claude/settings.local.json` se você quiser manter outro estilo (o
  `aplicar` pergunta).
- **O hook de abertura confere o `permissions.ask` e o `outputStyle`** do `.claude/settings.json`
  (regra de `ask` que falta; estilo ausente ou diferente do padrão). O `outputStyle` do
  `settings.local.json` é preferência pessoal e não avisa.
- **Settings grandes não calam mais o hook de abertura no Windows.** Eles iam por argumento do
  `jq` e, acima de ~32 KB, a conferência se calava; agora vão pela entrada padrão.
- **`PADRAO_DESLIGAR` aceita tab e quebra de linha** entre as peças, além de vírgula e espaço.
- **O lembrete das pendências** abre o `jq` bem menos (o pré-filtro olha só a última resposta,
  não o caminho nem o transcript), não bloqueia mais o turno por "dependências:" e reconhece as
  frases também em maiúsculas (`SUGIRO`, `FIZ`, `FALTA`, `HAVEN'T`…).
- **A trava de leitura** deixa passar `git log`, `git show` e `git diff` com `-c` e `git diff -O`;
  só o `-O` do `git grep` (que executa programa) segue negado.
- **Status line:** não some mais com entrada vazia, e o `git branch` tem timeout de 2 s.
- **Avaliação do revisor** (`avaliacao/revisor/avaliar.py`): roda com HOME próprio, exige token e
  tem timeout.
- **`/padrao:aplicar` mais leve no contexto.** O `SKILL.md` caiu de 22,6 KB para 11 KB: os
  destinos do plano e o que gravar no projeto foram para `plano.md` e `projeto.md`, lidos na hora
  do passo 2 e do 4. Depois de uma compactação, o corpo da skill volta inteiro (o teto é de
  5.000 tokens e corta pelo fim). O que a skill faz não muda.

## 2.19.0 — 2026-12-01

- **Lembrete da revisão antes do commit grande.** O `git commit` que o Claude roda na sessão
  principal, com 200 ou mais linhas de código alteradas (diff contra o `HEAD` mais os arquivos
  novos; só conta código-fonte: json, html, yml, lock e markdown ficam de fora) e sem revisão
  na sessão, é recusado uma vez, com o pedido de chamar o `padrao:revisor` e passar a ele a saída
  da verificação do projeto. A revisão vale se vier do `padrao:revisor` ou das skills `code-review`
  e `security-review`. A repetição do commit passa sempre; faltando também a documentação, sai
  uma recusa só, com os dois pedidos. Em dúvida sobre onde o commit roda (`cd` com variável,
  pasta inexistente), não lembra. Desliga com `PADRAO_DESLIGAR=revisao`. O revisor chamado por
  Workflow ainda não conta como revisão. Medido em 14 dias de uso real em três projetos: de 31
  relatos do revisor, 25 trouxeram achado corrigido; se o lembrete é atendido, ainda não.
- `PADRAO_DESLIGAR=docs` passa a desligar só o lembrete da documentação (antes o script inteiro
  se calava, e a peça nova ficaria junto).
- A mudança só de documentação passa sem lembrete também no comando que abre com `cd <pasta>`
  (ou `git -C <pasta>`) literal para o próprio repositório. Antes o lembrete saía nesses
  commits.
- `/padrao:medir`: linha nova, `revisão antes do commit grande`, com os lembretes do hook e
  quantos foram seguidos de revisão.

Não pede o `/padrao:aplicar`.

## 2.18.3 — 2026-12-01

- README em inglês (`README.en.md`, removido na 3.0.0): versão curta, com o essencial (o que resolve, cinco minutos,
  o que foi medido, configurar, desfazer, segurança). O plugin segue em português: comandos,
  mensagens dos hooks e o texto gravado no projeto.

## 2.18.2 — 2026-12-01

- Este arquivo, e as releases no GitHub a partir dele. O `testar.sh` cobra uma entrada aqui para
  a versão do `plugin.json`.

## 2.18.1 — 2026-12-01

**Segurança (macOS).** No macOS o comando do agente roda em zsh, que expande mais que o bash, e a
trava de leitura tinha sido escrita e testada só contra o bash. Estes comandos passavam por ela
e gravavam ou executavam no zsh 5.9; no bash são inofensivos:

- `sort $HOME:s@/root@-oX@ a.txt`: o modificador depois da variável monta a opção `-o`;
- `echo $PWD['$(comando)']`: o zsh expande de novo o que está no subscrito, em qualquer comando;
- `sort $é-oX a.txt` e `sort $10-oX a.txt`: nome acentuado e posicional de dois dígitos somem no
  zsh, e sobra a opção;
- `printf '%d' 'path[$(comando)]'` e `[ -t 'path[$(comando)]' ]`: o zsh faz a conta do argumento;
- `printf '%s %d' $X 1 'path[$(comando)]'`: a palavra que some desloca os argumentos.

A trava nega essas formas. Passam a ser recusados também `git show "$REV:arquivo"`,
`grep -E "$P[0-9]+" f` e `printf '%d\n' "$(wc -l <f)"`; com chaves passam (`${REV}:arquivo`,
`${P}[0-9]+`), e no `printf` use `%s`.

- O CI roda também no macOS (bash 3.2, awk e sed do BSD), e lá os casos da trava rodam no zsh de
  verdade: o que ela deixa passar não pode gravar.
- Não medido: zsh com opções do usuário (`setopt`) ou alias globais, e versão diferente da 5.9.

## 2.18.0 — 2026-11-30

**Rode o `/padrao:aplicar`** (o bloco do `CLAUDE.md` e o `padrao-modelos.md` mudaram).

- **Peças desligáveis por projeto.** `PADRAO_DESLIGAR`, no `env` do `.claude/settings.json`,
  desliga `abertura`, `global`, `modelo`, `docs`, `pendencias`, `compactacao` e `linha`. A trava
  de leitura não tem chave.
- **Modelo de cada papel.** `PADRAO_MODELO_PLANO`, `_EXECUCAO`, `_REVISAO` e `_COLETA` trocam o
  modelo do papel (`haiku`, `sonnet` ou `opus`).
- O hook de abertura diz o que o projeto configurou, como nota que não pede o `/padrao:aplicar`.
- Como usar: [Configurar](README.md#configurar).

## 2.17.6 — 2026-11-30

- README: "Comece em cinco minutos" e "Desfazer" (o caminho de volta do `/padrao:aplicar`).
- `/padrao:aplicar só o plano` mostra o que mudaria e não grava nada; o OK do plano virou
  pergunta com opções.
- `CONTRIBUTING`, `SECURITY`, formulários de issue e modelo de PR; o relato privado de
  vulnerabilidade está ligado no repositório.

## 2.17.5 — 2026-11-30

- O README diz o que foi medido e deixa de prometer economia de custo, que o benchmark não
  demonstrou.

## 2.17.4 — 2026-11-30

- Benchmark do ganho (`avaliacao/ganho/`): o Claude Code sem e com o plugin nas mesmas tarefas do
  SWE-bench Verified. Na primeira rodada, acerto igual nos dois braços, nenhuma delegação e
  diferença de custo dentro do ruído.

## 2.17.3 — 2026-11-30

- O lembrete da documentação não cobra o commit de outro repositório (`cd <pasta> && git commit`
  ou `git -C <pasta> commit`, com a pasta escrita).
- Acertos menores no `arrumar`, no `reorganizar`, no `advisor`, na avaliação do revisor e na
  instrução da compactação.

## 2.17.2 — 2026-11-30

**Rode o `/padrao:aplicar`** (o `padrao-configuracao.md` mudou).

- O `reorganizar` aceita a lista do `arrumar` quando só há commits `arrumar: lote` depois dela.
- `autoMode` que você decidiu manter fica no global, sem aviso.
- O inventário do `aplicar` oculta o trecho com cara de credencial em regra de permissão, comando
  de hook, `command` de MCP e caminho de URL.
- O texto sobre o `.env` diz o que a regra `Read(...)` cobre e o que passa por fora.

## 2.17.1 — 2026-11-30

**Segurança.** A trava de leitura fecha formas que gravavam, apagavam ou executavam num bash de
verdade: `$_` e `$BASH…`, `printf -v` e `%n`, `test -v`, a conta do shell (`$((…))`, `$[…]`,
`((…))`) e `uniq -`. Custo: `echo $((1 + 1))` e `[ -z "$(git status --porcelain)" ]` são
recusados.

- Correções vindas de uma revisão do plugin inteiro: lembrete das pendências, hook de abertura,
  `medir`, status line, `opcional.py`.

## 2.17.0 — 2026-11-30

**Rode o `/padrao:aplicar`** (os dois `padrao-*.md` e o `.claude/settings.json` mudaram).

- A política de modelos vale também no `agent()` de workflow e no teammate (pelo mod), e o
  agente que só lê não sobe como teammate.
- O hook de abertura acusa variável de ambiente que fura a política
  (`CLAUDE_CODE_EFFORT_LEVEL`, `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`,
  `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`).
- `workflowSizeGuideline` em `medium` no settings do padrão.

## 2.16

- **2.16.1** (2026-11-24): o hook de modelo abre um `jq` só; o `py.sh` deixa o atalho da Store
  por último.
- **2.16.0** (2026-11-24): o `arrumar` acusa estrutura fora da convenção e versão não fixada; o
  `/padrao:reorganizar` executa a lista "de → para"; instrução do resumo da compactação.

## 2.15

- **2.15.2** (2026-11-23): **Segurança.** A trava de leitura fecha `$"…"`, `git --namespace`,
  `uniq` com variável, `awk -W` e o `jq` que falha.
- **2.15.1** (2026-11-23): o `medir` separa os commits de sandbox dos do projeto.
- **2.15.0** (2026-11-23): lembrete das pendências (hook `Stop`): a resposta que termina com
  oferta vira pergunta com opções. O `medir` conta os lembretes; o `arrumar` foi repartido para
  voltar inteiro depois da compactação.

## 2.12 a 2.14

- **2.14.0** (2026-11-23): o `/padrao:aplicar` só roda quando o usuário chama.
- **2.13.1** (2026-11-23): o `medir` lê transcripts em caminho de mais de 260 caracteres no
  Windows.
- **2.13.0** (2026-11-23): `claude plugin validate --strict` passa sem aviso; sai a reserva
  `subagentStatusLine`.
- **2.12.1** (2026-11-23): o plugin declara os hosts que as skills alcançam.
- **2.12.0** (2026-11-23): **Segurança.** A trava de leitura decide sobre o que o shell roda
  (palavras sem aspas, `$(…)` acompanhado), e não sobre o texto do comando.

## 2.6 a 2.11

- **2.11.1** (2026-11-17): acerto na checagem C6 do `arrumar`.
- **2.11.0** (2026-11-17): Mythos 5.2 como degrau de escalada da sessão, ao lado do Fable 5.2.
- **2.10.0** (2026-11-17): o `arrumar` acusa execução de CI desperdiçada.
- **2.9.0** (2026-11-17): teto de compactação em 400K também no Fable 5.2 e no Mythos 5.2.
- **2.8.0** (2026-11-17): o `medir` conta a verificação antes do commit.
- **2.7.2** (2026-11-17): o hook de abertura e o lembrete da documentação abrem menos processos.
- **2.7.1** (2026-11-17): descrições do marketplace.
- **2.7.0** (2026-11-17): a linha dos subagents passa a ser um mod.
- **2.6.0** (2026-11-17): a trava de leitura decide num `awk` só; o CI do Windows passa a reprovar.

## 2.0 a 2.5

- **2.5.2** (2026-11-17): avaliação do revisor com defeitos plantados; tempo-limite da trava.
- **2.5.1** (2026-11-17): o hook de abertura acusa o `settings.local.json`; CI no Windows.
- **2.5.0** (2026-11-17): checagens de segurança e de CI no `arrumar`.
- **2.4.2** (2026-11-17): **Segurança.** A trava de leitura recusa opção longa abreviada.
- **2.4.1** (2026-11-16): o `medir` conta o advisor.
- **2.4.0** (2026-11-16): Code Mode e Fable como advisor, opcionais e desligados por padrão.
- **2.3.0** (2026-11-10): linha dos subagents pelo plugin; oferta de LSP no `aplicar`.
- **2.2.1** (2026-11-10): o `AGENTS.md` continua carregando depois do `aplicar`.
- **2.2.0** (2026-11-10): lembrete da documentação antes do commit, por hook.
- **2.1.0** (2026-11-10): delegação pela evidência, teto de contexto e carimbo dos modelos.
- **2.0.2** (2026-11-03): documentação organizada, com fluxogramas.
- **2.0.1** (2026-11-03): correções do teste de ponta a ponta.
- **2.0.0** (2026-11-03): o `arrumar` com um OK só; trava de leitura fechada por padrão; global
  sem `bypassPermissions`.

## 1.0

- **1.0.4** (2026-11-03): decidir e seguir no que é reversível.
- **1.0.3** (2026-10-21): licença MIT e repositório público.
- **1.0.2** (2026-10-21): revisor e executor travados em Sonnet.
- **1.0.1** (2026-10-21): trava de modelo do coletor e do leitor.
- **1.0.0** (2026-10-21): primeira versão.
