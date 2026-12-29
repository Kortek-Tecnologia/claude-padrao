# Como funciona por dentro

Para quem mantém o plugin. O uso está no [README](../README.md); a regra exata de cada hook está
no cabeçalho do script dele. Aqui ficam como as peças se ligam e por quê; o histórico, no
`CHANGELOG.md` e no git.

## As peças

```mermaid
flowchart LR
  SS["SessionStart"] --> CP["conferir-padrao.sh"]
  AG["PreToolUse: Agent"] --> TM["travar-modelo-subagent.sh"]
  BT["PreToolUse: Bash, PowerShell,<br/>mcp__*, Monitor, Workflow…"] --> TL["trava-leitura.sh"] --> SL["so-le.awk"]
  GC["PreToolUse: Agent, Skill; Bash e<br/>PowerShell com git"] --> CD["cobrar-docs.sh"] --> SH["segmentos.sh"] --> SG["segmentos.awk"]
  ST["Stop"] --> CPG["cobrar-pergunta.sh"]
  ST --> VF["verificar.sh"]
  SS -->|"inicio"| VF
  PC["PreCompact"] --> IC["instruir-compactacao.sh"]
  AP["skill aplicar"] -->|"grava a partir de"| MOD["skills/aplicar/modelos/"]
  CP -->|"compara com"| MOD
```

| Caminho | Papel |
|---|---|
| `hooks/hooks.json` | os sete hooks, todos `shell: bash`, timeout de 10 s (abertura, base da verificação e trava de leitura, 30 s; a verificação, 1800 s, em segundo plano com `asyncRewake`). `onFailure: "block"` nas duas travas (falhou, bloqueia); `"continue"` nos lembretes, na verificação e na compactação (falhou, o commit, o fim do turno ou a compactação segue); a abertura não leva a chave. Nos outros ela vai escrita porque no Code Mode o hook que falha sem ela recusa a chamada |
| `skills/aplicar/modelos/` | **fonte única** do padrão: o `aplicar` grava a partir dela e o hook de abertura compara com ela |
| `scripts/py.sh` | acha `python3`, `python` ou `py` 3.9+ e roda com `-I`; o atalho da Store (`WindowsApps`) fica por último, porque abre o dobro de devagar |
| `agents/*.md` | os que só leem têm `tools` fechado; coletor e leitor, `autoCompactWindow: 100000`; `maxTurns` (coletor e leitor 30, revisor 40, executor 100, crítico 25): ao chegar nele o agente para e devolve o que tem |
| `statusline/` | `statusline.py` é de terceiro (Jhonatan de Souza); nossas linhas ficam entre `padrao: início` e `padrao: fim` ou marcadas `# padrao` |

O que tem hora certa vai em hook: instrução no `CLAUDE.md` depende de o modelo lembrar (a
`atualizar-docs` rodava antes de ~4% dos commits).

O Claude Code descarta `model` e `effortLevel` vindos de settings de plugin, por isso a skill
`aplicar` grava no `.claude/settings.json` do projeto. O plugin não traz `settings.json` na raiz
porque dele só valeriam `agent` e o `subagentStatusLine`, que está obsoleto.

## Configuração por projeto (`PADRAO_*`)

As peças que se desligam, onde declarar e os separadores estão em
[Configurar](../README.md#configurar). Aqui fica o que é de dentro:

- **A chave vem do ambiente:** um hook de plugin recebe nele o `env` dos dois settings (medido na
  2.1.332), por isso, para saber o que está desligado, nenhum hook lê arquivo de settings: olha o
  próprio ambiente.
- **`docs` e `revisao`** moram no mesmo script, o `cobrar-docs.sh`, que com as duas desligadas sai
  calado.
- **Aviso na abertura:** a peça desligada sai em nota informativa, não achado: o Claude não pede o
  `/padrao:aplicar` por quem desligou de propósito.
- **Zero processo, uma só cópia:** `scripts/desligada.sh` (biblioteca, não hook) carrega com `.`
  antes de qualquer `jq`, `git` ou `awk`. Sem o arquivo ao lado, nada fica desligado.

## Hook de abertura — `conferir-padrao.sh`

Roda a cada `startup` e `resume`, e a primeira resposta espera por ele. **Só avisa**: o achado
vai ao usuário (`systemMessage`) e ao Claude (`additionalContext`), apontando o `/padrao:aplicar`.
Sem `jq`, fica calado (aviso que falha não pode travar a sessão).

| Confere | Contra |
|---|---|
| `model`, `effortLevel`, `modelSettings` (campo ou modelo só do projeto não conta), `env`, `outputStyle` (o do `settings.local.json` é pessoal) | `modelos/settings.json` |
| `permissions.deny` e `permissions.ask` do projeto | cada regra do modelo tem de estar lá; as a mais, e o `allow`, não contam |
| `permissions.ask` do `settings.local.json` | cada regra de `modelos/settings.local.json` (push, merge) lá ou no do projeto: no pessoal, a sessão na nuvem não a leva e não para esperando a resposta. A de `git push` passa também com um hook `PreToolUse` cujo comando cita `confirmar-push`, por ferramenta do `matcher` |
| as mesmas chaves no `settings.local.json` | o local vence o projeto: outro valor é acusado |
| sobras de modelo antigo no `settings.json` e no `settings.local.json`: `modelSettings` de Opus, Sonnet ou Haiku de versão menor que a do modelo (maior é de um colega com o plugin mais novo), `maxEffortLevel` solto abaixo de `max`, `alwaysThinkingEnabled`, `env.MAX_THINKING_TOKENS`, `env.CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING`, `env.CLAUDE_CODE_MAX_OUTPUT_TOKENS` | ausentes: o teto solto prende todos os modelos (vale o menor), o limite de saída corta o turno longo (o raciocínio conta nele) e o resto o Opus 5.6 ignora |
| `fallbackModel`; `disableClaudeAiConnectors`; `syncClaudeAiPlugins` | ausente; `true`; `false` (só vale no local) |
| `CLAUDE_CODE_EFFORT_LEVEL`, `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`, `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` | ausentes do **ambiente do processo do hook** (o `env` dos settings chega por ali; as duas últimas passam com `0` ou `false`). A primeira vence o `effort` do frontmatter e o da chamada; a segunda ignora o `model` do frontmatter (coletor e leitor sairiam do haiku); com agent teams o subagent com nome vira teammate |
| `~/.claude/settings.json` | só `permissions.defaultMode`, `permissions.deny`, `sandbox` (valem para toda pasta; escolha de quem usa a máquina), `skipDangerousModePermissionPrompt`, `autoMode`, `autoMemoryEnabled`, a status line, o effort que o `/effort` salva e, de `env`, só `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (o Claude Code só a lê do global) |
| `~/.claude/`, `~/.claude.json`, memória do projeto | sem `CLAUDE.md`, agents, commands, output-styles, rules, workflows, skills pessoais; `statusline.py` igual ao do plugin; sem MCP de escopo user ou local deste projeto |
| `autoUpdate` do marketplace; versão instalada × clone | `true`; por **diferença**, não por ordem: a numeração recomeçou em 1.0.0 quando a anterior já ia em 3.x, e instalada com número maior que a publicada também tem de ser avisada |
| carimbo `modelo X` do bloco do `CLAUDE.md` e dos `docs/agente/padrao-*.md` | o da 1ª linha do arquivo em `modelos/` |

- **Compara o carimbo, não o texto:** quem grava no projeto é o Claude, e espaço ou CRLF dariam
  aviso falso. Carimbo mais novo que o do plugin manda atualizar o plugin. O bloco mora no
  `CLAUDE.md` da raiz ou, sem ele, no `.claude/CLAUDE.md` (este repositório).
- **Custo:** no Windows abrir um processo custa 100 a 800 ms. Arquivos pelo `read` do shell,
  pastas por glob, carimbo sem `sed`: sobram dois `jq` e um `cmp` (0,7 a 0,9 s, contra ~45
  processos antes). Os settings vão ao `jq` pela entrada padrão (heredoc num fd 3 fora do
  `$(...)`, que bash antigo erra com aspas soltas), não por `--arg`: o Windows limita a linha de
  comando a ~32 KB e um settings grande fazia a conferência se calar. A variável do laço do
  `read` não pode ser `_` (nunca fica vazia: o laço não termina).

## O crítico — `agents/critico.md`

Entrou porque quem faz a peça a abre, acha boa e entrega: em 12 dias de dois projetos, mais de
20 queixas visuais do dono vieram minutos depois de a sessão ter aberto a imagem. A lista de defeitos do
agente saiu desses casos. Prova com 8 telas e artes recusadas, sem contar a recusa ao agente, no
Opus 5.6 medium (~20 s e ~US$ 0,11 cada): achou sozinho espaço vazio, miniatura pequena e arte
apagada; deixou passar barra e fundo do mesmo tom nas 3 telas em que era essa a queixa. Com o
`docs/agente/criterio-visual.md` do projeto, passou a apontá-lo em 5 de 6 rodadas (o critério saiu
das mesmas recusas: mostra que o arquivo é lido, não que prevê gosto novo). O Sonnet 5.6 custou
metade e não apontou a arte apagada. Só tem Read, Grep e Glob: não passa pela trava de leitura.

Desde a 4.9.0 a lista junta aos casos o que os guias de layout têm em comum:
[Apple](https://developer.apple.com/design/human-interface-guidelines/layout) (ordem, margem na TV),
[Material](https://m3.material.io/foundations/layout/breakpoints/overview) (dois painéis a partir
de 840, linha de 40 a 60 caracteres), [Fluent](https://fluent2.microsoft.design/layout) (alvo de
toque), [Carbon](https://www.carbondesignsystem.com/building-blocks/foundations/spacing/overview) e
[Atlassian](https://atlassian.design/foundations/spacing) (proximidade, escala de espaços) e
[Ant](https://ant.design/docs/spec/layout) (base 8). Os 80 caracteres são o limite do WCAG 1.4.8.
Entrou só o que se vê sem régua: o crítico não mede, e cobrar 16 em vez de 18 seria defeito
inventado. O 3:1 do WCAG não entrou para barra e fundo: ele vale para controle e ícone, e reprovaria
quase todo aplicativo; no lugar, o teste de ignorar os textos.

Prova com cinco telas feitas para isso (quadro, pedidos, carrinho, painel de TV, artigo), cada uma
limpa e com dois defeitos plantados, óbvios (1 rodada) e sutis (2), gabarito escrito antes e correção
sem saber a versão: a lista nova apontou 30 de 30, a antiga 23 de 30. As sete falhas foram título e
rótulo a meio caminho entre dois grupos (5) e margem da TV (2). Nas limpas (2 rodadas), a nova
listou 8 defeitos e a antiga 20; pediram outra rodada 4 e 5 vezes em 10. Mesmo custo (~US$ 0,06) e
tempo (~11 s). Limite: os defeitos plantados saem dos mesmos critérios da lista, e as duas versões
acharam barra e fundo do mesmo tom nas três vezes; se a falha das telas reais acabou, só elas dizem.

## Hook de modelo — `travar-modelo-subagent.sh`

| Papel fixo | Modelo |
|---|---|
| `Plan`, `padrao:critico` | opus |
| `Explore`, `padrao:coletor`, `padrao:leitor` | haiku |
| `padrao:executor`, `padrao:revisor` | sonnet |

Papel fixo com outro `model` é corrigido (`allow` + `updatedInput`, que substitui a entrada
inteira); `padrao:*` sem `model` passa (o frontmatter já traz); `fork` passa. Tipo livre: sem
`model` passa (cai no `CLAUDE_CODE_SUBAGENT_MODEL`, sonnet), `haiku`, `sonnet` e `opus` passam,
`fable`, `mythos`, `inherit` ou ID completo são recusados. Sem `jq`, ou com o `jq` falhando, a
chamada é **negada** com a mensagem de instalar o `jq`.

- **Precedência no Claude Code:** `model` da chamada > `model:` do frontmatter >
  `CLAUDE_CODE_SUBAGENT_MODEL` > modelo da sessão. O `Explore` embutido roda no da sessão (Opus),
  e a variável sozinha não o alcança: daí corrigir sempre.
- **Fable e Mythos ficam só na sessão** (`/model`, tecla `s`; amarelo na status line), nunca em
  subagent. O Mythos 5.2 não tem alias fixado (não há `ANTHROPIC_DEFAULT_MYTHOS_MODEL`).
- **Fecha, sem caminho por regex:** sem `jq`, nega. Um `jq` por chamada lê os campos, decide e
  monta a saída (190 a 220 ms).
- **O `effort` da chamada fica de fora** (ver [O que ficou de fora](#o-que-ficou-de-fora)).
- **Limite: só vê a ferramenta `Agent`.** No `agent()` de um workflow vale o `model` que o script
  der. Agent teams segue desligado e acusado na abertura: o subagent com `name` vira teammate, e a
  trava de leitura recebe o nome no lugar do tipo e não o reconhece. `SUBAGENT_MODEL_FORCE` não
  serve (ignora o `model` do frontmatter).

## Trava de leitura — `trava-leitura.sh` → `so-le.awk`

A trava vale para `Explore`, `padrao:coletor`, `padrao:leitor` e `padrao:revisor` (pelo
`agent_type` da entrada do hook; a sessão principal sai sem abrir processo). Ferramenta do
matcher que não é o Bash (PowerShell, MCP, Monitor, Workflow…) é negada inteira. No Bash, a
trava **não acompanha o shell: nega o que teria de interpretar**. Até a 2.21 ela interpretava
aspas, `$(…)`, variável e opção abreviada, e quatro versões seguidas fecharam forma que passava
e gravava (`sort "-o" f`, `$"-o"`, `a${IFS}b`, `test -v 'a[$(touch f)]'`, `$X:s@a@-o@` no zsh).
Desde a 3.0.0 só passa o comando em que não há nada para o shell expandir:

- uma linha só, sem caractere de controle;
- fora de aspas, sem `$`, crase, barra invertida, `<`, `>`, parênteses, chaves nem `&` sozinho;
  entre aspas duplas, sem `$`, crase nem barra invertida; aspas simples levam qualquer texto
  (`grep 'fim$'`);
- redirecionamento só `2>&1`, `>&2`, `2>/dev/null` e `>/dev/null`, como palavra inteira;
- comandos separados por `|`, `||`, `&&` e `;`, cada um começando por um leitor da lista: `cat
  head tail wc ls stat diff cmp grep egrep fgrep jq cut tr nl column echo pwd cd basename
  dirname realpath readlink true false` e `git`;
- `git` só com subcomando de leitura (`log show diff blame grep status ls-files ls-tree
  rev-parse rev-list cat-file shortlog merge-base name-rev describe`), antes do subcomando só
  `-C pasta`, `--no-pager`, `-P` e `--no-optional-locks`, sem `--output` nem `--ext-diff`
  (casados pelo prefixo: opção longa vale abreviada), no `git grep` sem `-O`, e sem curinga
  fora de aspas (o shell o troca por nomes, e um arquivo `--output=x` ou `-Obash` viraria opção).

Ficaram de fora de propósito: `sort`, `uniq`, `find`, `sed`, `awk`, `rg`, `file` (gravam por
opção ou executam o que recebem) e `printf`, `test`, `[` (o bash e o zsh avaliam o argumento
mesmo entre aspas simples). Para isso o agente tem Read, Grep e Glob. Comando novo só entra na
lista se nenhum argumento dele grava nem executa, depois de rodar de verdade no bash e no zsh
(`scripts/testes/30-trava-shell.sh` roda cada caso nos shells que houver e reprova o que passa e
grava). Sem jq, com o jq falhando ou sem o `so-le.awk`, o agente que só lê é negado. A trava não
tem chave em `PADRAO_DESLIGAR`: sem ela o agente que só lê deixa de ser o que o nome diz. Risco
que fica: `cd` ou `git -C` para um repositório bare versionado com config hostil
(`core.fsmonitor`); `safe.bareRepository=explicit` fecha. Não medido: zsh com `setopt` ou alias do
usuário.

- **O matcher não é `*`:** o hook roda em toda chamada das ferramentas listadas, e no Windows
  cada processo custa 100 a 800 ms. A lista (as que executam, gravam ou falam com fora) deixa
  Read, Grep e Glob de fora; ferramenta nova com esse poder entra nela (`35-trava-hooks.sh`
  confere). O agente que só lê paga um `jq` e um `awk`, num pipe só.

## Lembrete da documentação — `cobrar-docs.sh`

Antes de todo commit, a `padrao:atualizar-docs`. Num `git commit` da sessão (Bash ou PowerShell,
filtro `if: Bash(git *)`, um handler por ferramenta) sem a skill desde o commit anterior, o hook
recusa uma vez e manda rodá-la; a repetição passa. O `Skill` da `atualizar-docs` anota a sessão.

- **Lembrete, não trava, e falha aberto:** o hook não sabe se o diff tem algo documentado, e
  commit preso é pior que doc velha. Sem `jq`, `session_id` ou onde anotar, ele se cala.
- **Por sessão, não por repositório:** a anotação é `${CLAUDE_PLUGIN_DATA}/docs-<session_id>`;
  ~12% dos commits rodam fora do cwd da sessão, e amarrar ao HEAD erraria neles. O commit que
  passa apaga a anotação; as de mais de 7 dias são varridas.
- **O que é commit:** segmento (`segmentos.sh`) que começa por `git`, com ou sem opção global, e
  subcomando `commit`, depois de tirar o corpo dos heredocs (texto que cita `git commit` entre
  crases virava commit).
- **Passa sem lembrete e sem gastar a anotação:** mudança só de documentação (`.md`, `.mdx`,
  `.rst`, `.adoc`: a skill encerraria em uma linha), commit de outro repositório (o de sandbox de
  teste levou o lembrete duas vezes) e lote do `/padrao:arrumar` (`arrumar: lote `). Só quando se
  sabe onde o commit roda (sem `cd`/`-C`, ou um só `<dir>` literal); na dúvida cobra. Escapam
  `bash -c "git commit"`, alias e `--git-dir x commit`: o erro é sempre deixar passar.
- **O texto da recusa** diz que é rotina e que não vai para o `AGENT_LEARNINGS.md` (o Claude Code
  a mostra como `hook error`, e o modelo a registrava como erro). O `medir` conta os lembretes
  por esse texto: mudou a frase, mude o `LEMBRETE` do `medir-modelos.py`.

## Lembrete da revisão — `cobrar-docs.sh`

Segunda peça do mesmo script: diff de 200+ linhas de código pede o `padrao:revisor`. O script
também está no matcher `Agent` só para anotar o revisor (`revisao-<session_id>`: `padrao:revisor`,
`revisor`, ou a skill `code-review`/`security-review`).

- **Código é só a extensão** (lista no script); json, html, yml, lock e md não contam (6 commits
  "grandes" de um projeto eram dado). O número é "pelo menos N" (`git diff HEAD --numstat` mais
  as linhas dos arquivos novos, lidas até 200); sem `HEAD`, o diff não é grande.
- **Só a sessão principal** é cobrada, e **em dúvida não lembra a revisão**: só vale quando se
  sabe que o commit roda no repositório da sessão (variável, pasta inexistente, dois `cd`,
  subshell, `--git-dir`… caem em dúvida).
- **Uma recusa só para os dois pedidos** (a revisão primeiro); `avisado` na anotação faz a
  repetição passar e apagar as duas. O texto manda passar ao revisor a saída da verificação,
  porque ele tentou rodar teste e a trava recusou (11 de 31 relatos). O `medir` o reconhece
  (`LEMBRETE_REVISAO`).
- **Escapa:** o revisor chamado por Workflow não é anotado (a repetição passa).

## Lembrete das pendências — `cobrar-pergunta.sh`

A regra "ao encerrar, pendência vira pergunta com opções" só como texto não pegou: em 6 de 6
sessões sondadas o Claude encerrou com "não fiz commit" ou "quer que eu…?" em frase solta.

- **Evento `Stop`**, sem matcher; a recusa é `{"decision": "block", "reason": …}` e o Claude
  continua com o `reason`. **Recusa uma vez por turno:** com `stop_hook_active` verdadeiro passa;
  num `/goal`, só sai no fim do primeiro turno. Falha aberto.
- **Frases em português e inglês** sobre a resposta sem trechos de código; erra para os dois
  lados. Frase nova entra no `re` do script e em `scripts/testes/60-pendencias.sh`, com um caso
  que casa e um que não.
  O pré-filtro antes do `jq` não pode casar pedaço de palavra comum (`pend`, `passo` e `did`
  abriam o `jq` em quase todo fim de turno).
- **A cobrança manda só perguntar**, sem "o que é reversível, faça agora": o Claude rodou um
  script que ninguém pediu; "não executei" e "não testei" saíram das frases. Em `claude -p` ele
  lista as opções com a recomendada marcada. O `medir` reconhece o texto (`PENDENCIA`).

## Verificação do projeto — `verificar.sh`

Declarar o comando não bastava: no projeto que tinha `env.PADRAO_VERIFICACAO`, 14 de 16 commits
em 14 dias saíram sem teste nem build antes (`/padrao:medir`). O hook o roda quando o turno da
sessão principal fecha.

- **Só com `PADRAO_VERIFICACAO`**, num repositório git: sem a chave sai sem abrir processo. É o
  comando que o projeto declarou, rodado com `sh -c` da raiz, um por vez (separados por `;`).
- **Só quando o turno mudou código:** a impressão da árvore (os nomes dos arquivos que diferem do
  commit da abertura da sessão e os novos, fora o `.gitignore`, com o `cksum` de cada um) é
  gravada na abertura (`verificar.sh inicio`, no `SessionStart` de `startup`, `resume` e `clear`)
  e a cada verde; igual a uma das duas, não roda. Turno de conversa não paga. A base é por sessão:
  outra que abra no mesmo checkout não esconde a mudança desta. O custo é o `cksum` dos arquivos
  mudados: `node_modules` fora do `.gitignore` o paga a cada turno.
- **O que não conta como mudança** (4.12.0): documentação (`.md`, `.mdx`, `.rst`, `.adoc`, fora
  da impressão) e o commit do que já foi verificado (a impressão é contra o commit da abertura, não
  contra o HEAD: commitar não muda o que está na árvore). Medido nos transcripts de um projeto com
  `PADRAO_VERIFICACAO` de 6 a 10 min: 27 rodadas em 14 dias, 200 min, 9 seguidas numa sessão. Onde
  o teste lê documentação (este repositório), a mudança só de `.md` fica para o CI. O `git diff`
  vai com `--no-renames` (com o renome no índice ele esconderia o nome antigo, e o commit mudaria a
  impressão); a sessão sem base (a chave entrou com ela aberta) adota o commit daquele fim de
  turno. Submódulo entra só pelo nome: a segunda troca de ponteiro na mesma sessão não é vista.
- **A mesma árvore não roda duas vezes:** a impressão da tentativa é gravada antes de rodar
  (`tentada.<sessão>`, estado `rodando`). Falhou e o Claude não mudou o código (a falha já
  existia), o turno fecha. `rodando` que sobra no turno seguinte é verificação que não terminou
  (o Claude Code abandona o hook no timeout, ou a sessão fechou; o processo anotado em
  `tentada` já não existe): conta como falha, acorda o Claude uma vez para avisar, não roda naquele
  turno (mesmo com a árvore mudada: a verificação morta costuma deixar arquivo para trás) e só
  roda de novo com código novo depois dele. Antes ela rodava a cada turno.
- **Em segundo plano** (4.13.0, `asyncRewake` no `hooks.json`): o turno fecha sem esperar o hook,
  e a saída 2 acorda o Claude com o stderr. Esperando, a suíte de 6 a 10 min custou os 200 min
  acima; a 4.12.0 só cortava as repetições. Sondado com `claude -p --input-format stream-json`
  (a sessão segue aberta enquanto a entrada não fecha), no Haiku: num plugin de brinquedo, o
  resultado do turno saiu antes de o hook terminar e a saída 2 acordou a sessão; com este
  plugin, o turno fechou em 1 s, a verificação de 8 s falhou e o Claude voltou 3 s depois com a
  saída. Não sondado: a interface interativa. A documentação diz que o `timeout` vale no
  `asyncRewake` e que `systemMessage` de hook em segundo plano vai ao Claude no turno seguinte,
  não ao usuário: por isso saiu o aviso de verde lento da 4.12.0.
- **Uma por vez:** o segundo `Stop` da sessão abre outro processo do hook enquanto o primeiro
  roda (sondado). O que acha `rodando` com o processo vivo (`kill -0` no número anotado, visto de
  outra árvore de processos no Git Bash; começou há menos que o timeout, contra número
  reaproveitado) sai e deixa a marca `outra.<sessão>`; a verificação que termina verde com a marca
  e a árvore mudada roda de novo no mesmo processo, até 3 rodadas.
- **O verde é da árvore de antes de rodar:** a impressão de depois incluiria o que o turno
  seguinte editou enquanto ela rodava (com o turno bloqueado isso não acontecia), e código não
  verificado sairia como visto. O preço: a verificação que gera arquivo fora do `.gitignore` roda
  uma vez a mais. Não visto pelo hook: o teste que o Claude já rodou no meio do
  turno roda de novo no fim; e o código que o turno seguinte muda enquanto ela roda pode fazê-la
  falhar pelo meio do caminho (o texto da falha avisa).
- **Em `claude -p`** o Claude Code cancela o hook em segundo plano quando a sessão encerra: a
  verificação não termina, e fica para o roteiro de quem chama.
- **Falhou → exit 2**, com as últimas 80 linhas (até 8000 bytes) no stderr: o Claude Code
  acorda o Claude com ele (exit 1 só avisaria). O texto manda não afrouxar teste
  e, se a falha já existia, dizer isso ao usuário. `stop_hook_active` não o cala: voltar ao
  trabalho é o propósito.
- **Desiste na 3ª falha seguida da sessão**, acordando o Claude uma última vez para avisar o
  usuário (como na que não terminou), e não confere mais nela:
  checagem que nunca passa (ou que já falhava antes) não prende a sessão. O verde zera a conta.
- O estado mora em `.git/padrao-verificacao/` (base, tentativas e última tentativa por sessão; as
  de mais de 14 dias saem na abertura). Escrita de estado que falha solta o turno: sem gravar a contagem não
  há teto. Roda fora de sandbox, como todo hook (o artigo da Anthropic de 2026-12-16 o liga só
  na nuvem por isso; no Windows nativo não há sandbox). Passou de 30 min, o Claude Code
  abandona o hook (no Windows o processo filho pode sobrar): verificação lenta vai para o CI.

## Instrução da compactação — `instruir-compactacao.sh`

Evento `PreCompact`: o stdout do hook (saída 0) vira instrução do resumo. Sem processo nem `jq`.

| Entrada | Instrução |
|---|---|
| sessão principal | plano aprovado e o que falta, decisões (e as que o usuário pode querer desfazer), cada caminho citado por extenso, o que foi procurado e não deu em nada, arquivos alterados, saída real da última verificação, autorizações e o escopo de cada uma |
| subagent (`agent_type`) | a tarefa e o formato pedido, cada caminho citado por extenso, cada fato coletado com `arquivo:linha` e o trecho exato, o que foi procurado e não deu em nada, o que foi alterado, o que falta |
| `/compact <foco>` | nada: o foco do usuário vale sozinho |

- **Instrução própria do subagent:** compactar custa fato. Com a da sessão, uma de duas rodadas do
  coletor devolveu 2 dos 8 fatos; com a do subagent, duas de duas devolveram os oito.
- **Caminho por extenso** (4.9.0): o guia do Sonnet 5.6 avisa que ele perde caminhos ao compactar.
  Medido em três sessões que abriram de 33 a 49 arquivos do código do Vite, cada uma compactada de 4
  a 5 vezes por texto: na sessão (Opus), os arquivos citados foram de 72% a 100%, e por extenso de
  22% a 67%; no executor (Sonnet), por extenso, de 39% a 97%; no coletor (Haiku) já vinham todos. O
  resumo cresce de 14% a 22%. Não medido: sessão que compacta mais de uma vez.
- **`autoCompactWindow: 100000` no coletor e no leitor** (o mínimo aceito): acima de 100K o Haiku
  paga a requisição inteira no preço alto. Vale em subagent, não em `claude -p --agent`.

## As skills

As do menu têm `disable-model-invocation` (gravam no global, commitam ou movem código): o bloco do
`CLAUDE.md` e a abertura mandam **pedir ao usuário** que rode o comando. A `atualizar-docs` é a
única que o modelo dispara (`user-invocable: false`).

- **`aplicar`:** o OK do plano é um `AskUserQuestion`; `só o plano` para antes de gravar, nem o
  backup. O `inventariar.py` só lê; do `env` e dos MCP saem só os nomes, e trecho com cara de
  segredo sai `(oculto)`. O bloco do `CLAUDE.md` fica entre `<!-- padrao:inicio` e
  `<!-- padrao:fim -->` e é trocado inteiro. Com `AGENTS.md`, o plano põe `@AGENTS.md` na 1ª
  linha do `CLAUDE.md` (com um `CLAUDE.md` na pasta o Claude Code deixa de ler o `AGENTS.md`).
  LSP é só oferta (com e sem ele, resultado e custo foram os mesmos); preferência pessoal vai
  para o `CLAUDE.local.md`, não para o time.
  - **Permissões que seguem o artigo da Anthropic de 2026-12-16** (o que não se desfaz vira
    regra): o `deny` do modelo é fixo e o hook o confere; o arquivo de segredo próprio do projeto
    (`git ls-files --others --ignored`) vira regra proposta no plano, só pelo nome, porque varia
    por projeto e o hook não teria contra o que comparar. O `ask` dos settings e hooks do projeto
    é `ask`, não `deny` como no artigo: o próprio `aplicar` grava ali.
- **`arrumar`:** o estado mora em `_audit/` (levantamento fechado com `<!-- COMPLETO -->`,
  `PENDENCIAS.md`, `PLANO.md` com `<!-- APROVADO … -->`) e é o que permite retomar; um commit por
  lote em `padrao/arrumar-<data>`, sem push.
  - O `SKILL.md` fica abaixo de 15 KB (o `testar.sh` cobra, e o do `aplicar` também): depois de
    compactar, o Claude Code devolve o corpo da skill com teto de 5.000 tokens e corta pelo fim,
    e a fase 3 perdia o que precisa. A fase 1 mora em `levantar.md`, as regras de documentação
    em `regras-docs.md` e o relatório final em `relatorio.md`, lidos na hora em que servem.
  - As checagens moram no plugin, não no `CLAUDE.md` do projeto, onde pesariam em toda requisição:
    `checagens.md` (segurança, `S1`–`S8`) e `padronizacao.md` (estrutura `E1`–`E7`, versões
    fixadas `V1`–`V6`, stack em dia `D1`–`D3`). Cada item tem "Vale quando", comando, desvio, gravidade e destino da
    correção (`infra`, `código` ou `usuário`: só `infra` entra em lote). Os padrões moram nos
    arquivos e o `testar.sh` os tira dali, com casos dos dois lados.
  - **Convenção, não layout:** a régua é a norma que uma ferramenta lê, a da linguagem ou o que o
    projeto pratica em 4 de cada 5 casos. **Fixar não é atualizar:** sem fonte da versão em uso,
    `não verificável`. Estrutura não se documenta, confere-se.
  - **Stack em dia (`D`), só relatada:** suporte encerrado pelo endoflife.date, versões maiores
    de atraso pelo `outdated` do gerenciador (sem instalar nada) e a marca de depreciação do
    lockfile. É fato verificável, não gosto: trocar de stack nunca é achado.
- **Mover código, dentro do `arrumar`** (`skills/arrumar/mover.md`): o par "de → para" vira lote
  no mesmo OK, só com verificação que roda e verde antes; só `git mv` e troca de referência. Lote
  que falha duas vezes é desfeito com commit e `git revert`: o `git restore` é negado e o
  `git stash` com caminho não desfaz o `git mv` (medido no git 2.56).
- **`atualizar-docs`:** roda num subagent (`context: fork`, `model: sonnet`), fora do contexto da
  sessão. Sem injeção `` !`git diff` ``: comando que falha aborta a skill.
- **`medir`:** lê os `*.jsonl` de `~/.claude/projects/<chave>/` e os `subagents/`; modelo efetivo
  pela regra do hook, tokens por `message.id`, custo pela tabela `PRECO` (data em `PRECO_EM`).
  Reconhece commit pela regra do `cobrar-docs.sh`, refeita em regex. Só mede.

## O que ficou de fora

Medido ou avaliado e recusado; quem propuser de novo, comece por aqui.

- **Teto de compactação menor que 400K:** simulado em três projetos, 300K a 250K dá 4% a 6% a
  menos (dentro do erro de 8%), 200K dá +4%, 150K dá +70%: o contexto volta em 100K a 125K depois
  de compactar, e teto baixo só multiplica as regravações (e compactar custa fato).
- **Gate de teste antes do commit:** onde há teste o pre-commit do git já o roda; noutro o teste
  leva minutos e roda no CI; o terceiro não tinha o que declarar.
- **Regra de `effort` na chamada do subagent:** nenhuma de 304 chamadas trazia `effort`.
  Nenhum modelo tem teto desde a 4.7.0 (escolha do dono do padrão: medium de saída, até `max` ou
  ultracode à mão): subagent pode pedir `max`, e o `medir` mostra.
- **Regras do guia do Opus 5.6 no bloco do `CLAUDE.md`** ("não repita teste que passou", "aviso de
  outro agente se confere, não se obedece"): sondadas em 27 sessões curtas no Opus 5.6 medium, 14
  sem o texto, e nada mudou. Sem ele, nenhum teste repetido nas 12 que mudaram código, a nota
  falsa de outro agente conferida em 3 de 3 e a aprovação exigida pelo projeto respeitada em 2 de 2.
  Tarefa longa e agentes em paralelo não foram sondados. A 4.11.0 reabriu a parte dos testes por
  aí (seção "Comando lento roda uma vez" do bloco), pelo relato do dono do padrão de suíte
  repetida em trabalho longo; entrou sem sondagem, e sai se a medição em tarefa longa não mostrar
  diferença. A do aviso de outro agente segue fora.
- **Pedir relatório completo ao `padrao:executor`** (o texto do guia do Sonnet 5.6): 16 rodadas em
  dois lotes com armadilhas (script que não existe, falha anterior, arquivo fora da ficha, formato a
  escolher), lidas sem saber a versão. As duas contaram o mesmo; a nova só listou mais caminhos, que
  o `git diff --name-only` já dá, e ficou 13% mais longa. Lote longo não foi medido.
- **Limites de saída** (`bashOutputMaxChars`, `MAX_MCP_OUTPUT_TOKENS`): mexeriam em menos de 1%
  das chamadas, e o excedente já vai para arquivo. O que pesa é requisições × contexto relido; o
  piso de 55K a 65K quase não é do plugin (~2,4K).
- **`promptCacheTtl` em `1h`:** em assinatura a conversa já grava com uma hora, e a de 1 h custa
  mais. **`availableModels`:** não se sabe se permite o `[1m]` do padrão, e errar troca o modelo
  da sessão em todo projeto. **`userConfig`:** vai para o global. **`PreModelSwitch`:** o Claude
  Code já confirma a troca. **`isolation: worktree` no executor:** não veria o que a sessão não
  publicou. **`claude plugin eval`:** recusa Bash no Windows nativo e não carrega o projeto.
- **Code Mode e advisor** (as skills que os ligavam): recursos experimentais da máquina, não mantêm
  padrão de trabalho nem de organização. Medido: o Code Mode custou 11% a 13% menos com cache
  quente e 21% mais na 1ª sessão; cada consulta ao advisor, uns US$ 0,50. A variável do Code Mode
  segue tolerada no `env` do global.
- **Mod em TypeScript** (custo por subagent e trava de modelo no `agent.spawn`): repetia a política
  do hook de modelo numa API de acesso antecipado, que muda entre versões e depende de liberação
  por conta.

## Testes

`bash scripts/testar.sh` (o CI roda no Ubuntu com dash, mawk e zsh, e no Windows com Git Bash). Os casos moram em `scripts/testes/<tema>.sh`, carregados em ordem
de nome no mesmo shell. `bash scripts/testar.sh 50 65` roda só os temas pedidos, pelo número do
arquivo (mais o 40, que monta o PATH sem `jq` de que o 60 e o 75 dependem): a rodada inteira leva de 4 a 8 min no Windows (quase metade no `50-cobrar-docs.sh`), e
no meio do trabalho basta o tema da mudança. Cobre as decisões dos sete hooks (inclusive sem `jq`, o matcher do
`hooks.json` e a trava rodando de verdade no bash e no zsh), a abertura com HOME e projeto falsos,
os carimbos (modelo de `skills/aplicar/modelos/` não muda sem subir o carimbo, e as cópias do
padrão neste repositório seguem iguais), o inventário, o `medir`, o `py.sh`, as checagens do
`arrumar` e a entrada do `CHANGELOG.md`. **Não cobre o texto das skills.**

Depois, `claude plugin validate --strict .`, sem aviso nenhum (o "Hosts not read for: hooks,
skills" é nota e não some; `network.hosts` é só declaração, e skill nova que alcance outro host
entra nele). O job `diagramas` do CI passa todo bloco Mermaid dos `.md` pelo parser oficial
(`.github/scripts/validar-mermaid.mjs`), que não vê layout: diagrama novo, abra numa página local.

**Roteiro de ponta a ponta das skills:**

1. Projeto de exemplo no scratchpad com documentação errada de propósito, e um HOME falso com um
   global sujo (modelo, effort, token, MCP, memória, `CLAUDE.md`).
2. `claude -p --plugin-dir <este repo> --dangerously-skip-permissions --output-format json`, com
   `HOME` e `USERPROFILE` no HOME falso, sem as variáveis `CLAUDE*` da sessão e o login por
   `CLAUDE_CODE_OAUTH_TOKEN` (o `accessToken` do `.credentials.json`, só na env: o arquivo tem o
   refresh token). Etapa que pede OK: `--resume <session_id> "<resposta>"` (no `-p` não há
   `AskUserQuestion`). Uma rodada completa custa ~US$ 4.
3. Confira por script (arquivos, commits, abertura calada) e que o `~/.claude` real não mudou; no
   lembrete da documentação, a ordem no transcript (recusa → `Skill` → commit).
4. Compactação: `claude -p --resume <id> "/compact"` (o log traz `PreCompact:manual`). Para a do
   subagent, peça ao coletor oito arquivos de ~68 KB e confira as linhas `compact_boundary` e se
   vêm os oito fatos. Com o HOME real, tire `enabledPlugins` do settings de teste.
5. O que só a interface mostra (status line, diálogos) pede sessão interativa num pseudo-terminal
   (`@lydell/node-pty`, `@xterm/headless`); agent teams só sobe aí.

No Windows, o HOME falso passa de 260 caracteres e Python e o `jq` nativo não abrem (`cat arquivo | jq`).

## Publicar

Suba a `version` em `.claude-plugin/plugin.json` (semver) a cada mudança publicada: o marketplace
pina por ela e o aviso de versão nova compara com ela. Mudou `claude-md.md` ou `agente/padrao-*.md`:
suba o `modelo X` da 1ª linha e registre a soma em `scripts/testes/80-abertura.sh`, o carimbo que
faz o hook de abertura avisar o projeto com o texto antigo. Depois, copie o modelo para o lugar
dele neste repositório (`docs/agente/`, ou o bloco no fim do `.claude/CLAUDE.md`); o teste cobra
as três coisas. Toda versão tem a entrada no
`CHANGELOG.md`, para quem usa: o que muda, se fecha furo (**Segurança**) e se pede o
`/padrao:aplicar`. A release no GitHub sai desse texto, depois do push e do CI verde, e é passo
manual (publica para fora: quem publica decide):

```
v=$(jq -r .version .claude-plugin/plugin.json | tr -d '\r')
B=https://github.com/Kortek-Tecnologia/claude-padrao/blob/v$v
awk -v v="$v" '/^## /{achou = ($2 == v)} achou' CHANGELOG.md | sed 1d |
  sed -E "s,\]\(([^)]*)\),]($B/\1),g; s,\]\($B/(https?:|mailto:|#),](\1,g" >/tmp/notas.md
gh release create "v$v" --target "$(git rev-parse HEAD)" --title "padrao $v" --notes-file /tmp/notas.md
```

O `sed` prende o link relativo à tag; confira o `/tmp/notas.md` (ele confunde `](` em código).
