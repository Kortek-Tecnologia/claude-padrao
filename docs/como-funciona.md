# Como funciona por dentro

Para quem mantém o plugin. O uso está no [README](../README.md); a regra exata de cada hook está
no cabeçalho do script dele — aqui fica como as peças se ligam e por quê.

## As peças

```mermaid
flowchart LR
  subgraph CC["Claude Code"]
    SS["SessionStart"]
    AG["PreToolUse: Agent"]
    BT["PreToolUse: Bash, PowerShell,<br/>mcp__*, Monitor, Workflow…"]
    GC["PreToolUse: Agent e Skill; Bash e<br/>PowerShell com git"]
  end
  SS --> CP["conferir-padrao.sh"]
  AG --> TM["travar-modelo-subagent.sh"]
  BT --> TL["trava-leitura.sh"] --> SL["so-le.awk"] --> SG["segmentos.awk"]
  GC --> CD["cobrar-docs.sh"] --> SH["segmentos.sh"] --> SG
  ST0["Stop"] --> CPG["cobrar-pergunta.sh"]
  PC["PreCompact"] --> IC["instruir-compactacao.sh"]
  AP["skill aplicar"] -->|"grava a partir de"| MOD["skills/aplicar/modelos/"]
  CP -->|"compara com"| MOD
  AP -->|"copia para ~/.claude/"| ST["statusline/statusline.py"]
  CP -->|"confere a cópia"| ST
  UI["ui.render: AgentRow"] --> RT["hooks/register.ts<br/>(mod)"]
  SP["agent.spawn"] --> RT
```

| Caminho | Papel |
|---|---|
| `hooks/hooks.json` | liga os seis hooks; todos com `shell: bash` e timeout de 10 s (a trava de leitura e o hook de abertura, 30 s); as duas travas com `onFailure: "block"` (falhou, bloqueia), os dois lembretes — o da documentação e o das pendências — e a instrução da compactação com `onFailure: "continue"` (falhou, o commit, o fim do turno ou a compactação segue — por extenso, porque no Code Mode o hook que falha sem a chave recusa a chamada) |
| `skills/aplicar/modelos/` | **fonte única** do padrão: o `aplicar` grava a partir dela e o hook de abertura compara com ela |
| `scripts/desligada.sh` | biblioteca (lida com `.`, não é hook): `desligada PECA` e `normaliza_lista`, do `PADRAO_DESLIGAR`, para os cinco scripts que a usam — ver [Configuração por projeto](#configuração-por-projeto-padrao_) |
| `scripts/py.sh` | acha `python3`, `python` ou `py` 3.9+ (no Windows o `python3` costuma ser o atalho quebrado da Store) e roda com `-I`; o que mora na pasta `WindowsApps` fica por último mesmo quando roda — ver [Status line principal](#status-line-principal--o-interpretador) |
| `agents/*.md` | os quatro agentes; os que só leem têm `tools` fechado e `disallowedTools`; coletor e leitor, `autoCompactWindow: 100000` — ver [Instrução da compactação](#instrução-da-compactação--instruir-compactacaosh); cada agente tem teto de turnos (`maxTurns`: coletor e leitor 30, revisor 40, executor 100): ao chegar nele o agente para e devolve o que tem, e a sessão o retoma com `SendMessage` |
| `statusline/` | `statusline.py` é de terceiro (Jhonatan de Souza); nossas linhas ficam entre `padrao: início` e `padrao: fim` ou marcadas `# padrao` |
| `scripts/opcional.py` | liga, desliga e mostra os dois opcionais (Code Mode e Fable como advisor); as skills `code-mode` e `advisor` só o chamam — ver [Os opcionais](#os-opcionais--opcionalpy) |
| `hooks/register.ts` | o mod, declarado em `modules` no `hooks.json`: a linha dos subagents (hook `ui.render` em `AgentRow`) e a política de modelos no `agent.spawn` — ver [Trava de modelo no mod](#trava-de-modelo-no-mod--agentspawn); testes em `hooks/register.test.tsx` |
| `.claude/CLAUDE.md` | contexto deste repositório para quem o mantém; fica em `.claude/` porque a raiz é a raiz do plugin, e `CLAUDE.md` ali o validador acusa |

## Configuração por projeto (`PADRAO_*`)

`PADRAO_DESLIGAR` desliga peças do plugin num projeto (e, desde a 2.18.0, quatro variáveis
`PADRAO_MODELO_*` trocam o modelo de cada papel: [mais abaixo](#modelo-de-cada-papel-2180)). Mora no `env` do
`.claude/settings.json` (do time, versionado) ou do `.claude/settings.local.json` (pessoal; o
local vence o do projeto):

```json
{ "env": { "PADRAO_DESLIGAR": "docs, pendencias" } }
```

**Como ela chega.** Medido no Claude Code 2.1.332: um hook de plugin recebe no ambiente as
variáveis do `env` do `.claude/settings.json` do projeto e do `.claude/settings.local.json`, e o
local vence. Por isso nenhum hook lê arquivo de settings para isso: cada um olha o próprio
ambiente. O mod lê com `$.env.get("PADRAO_DESLIGAR")` (o nome tem de ser literal), a cada
evento; erro ao ler vale como nada desligado, e a política de modelos segue (falha fechado). A
lista é separada por vírgula, espaço, tab ou quebra de linha; vazia ou ausente, nada muda, byte a byte.

| Valor | Efeito |
|---|---|
| `abertura` | `conferir-padrao.sh` sai calado, logo depois de ler a entrada |
| `global` | `conferir-padrao.sh` pula o que mora em `~/.claude` e `~/.claude.json` (`settings.json` global, sobras, `statusline.py`, memória do projeto, MCP de escopo user e local); o projeto e a versão nova seguem conferidos |
| `modelo` | `travar-modelo-subagent.sh` sai sem decidir; no mod, o `agent.spawn` não aplica a política de modelos, mas segue recusando o agente que só lê como teammate (essa recusa é da trava de leitura) |
| `docs` | `cobrar-docs.sh` não cobra nem anota a skill da documentação (desde a 2.19.0 só essa peça; antes saía calado o script inteiro) |
| `revisao` | `cobrar-docs.sh` não cobra nem anota a revisão do commit grande (2.19.0); com `docs` e `revisao` juntas, ele sai calado |
| `pendencias` | `cobrar-pergunta.sh` sai calado |
| `compactacao` | `instruir-compactacao.sh` sai sem imprimir |
| `linha` | no mod, o `ui.render` de `AgentRow` devolve `next(e)`: a linha é a do Claude Code |

**A trava de leitura não tem chave.** `trava-leitura.sh` e `so-le.sh` não leem a variável, e
`leitura` ou `trava` na lista são valores sem efeito. Sem a trava o agente que só lê deixa de ser
o que o nome diz; quem quer um agente que grava usa o `executor`.

**O aviso na abertura.** Quando há peça desligada e `abertura` não é uma delas, o hook de
abertura acrescenta uma linha, `desligado neste projeto (PADRAO_DESLIGAR): docs, pendencias`
(as peças na ordem da tabela acima: `global`, `modelo`, `docs`, `revisao`, `pendencias`, `compactacao`, `linha`), e, para valor que não é peça, outra: `PADRAO_DESLIGAR tem
valor sem efeito: xyz, leitura (a trava de leitura nao se desliga)` — a frase entre parênteses
só quando `leitura` ou `trava` está na lista. São notas, não achados: saem num bloco à parte,
"Configuracao do padrao neste projeto (informativo, nao pede o /padrao:aplicar):", depois dos
achados ou sozinhas, para o Claude não pedir o `/padrao:aplicar` em toda sessão de um projeto
que desligou uma peça de propósito. Sem `jq` o hook segue calado. O texto vai sem acento, como
o resto das linhas do script.

### Modelo de cada papel (2.18.0)

Quatro variáveis, no mesmo `env`, trocam o modelo dos papéis que o hook de modelo e o mod fixam:

| Variável | Papel | Tipos de subagent | Padrão |
|---|---|---|---|
| `PADRAO_MODELO_PLANO` | planejar | `Plan` | `opus` |
| `PADRAO_MODELO_EXECUCAO` | executar lote | `padrao:executor` | `sonnet` |
| `PADRAO_MODELO_REVISAO` | revisar diff | `padrao:revisor` | `sonnet` |
| `PADRAO_MODELO_COLETA` | coletar | `Explore`, `padrao:coletor`, `padrao:leitor` | `haiku` |

- **Validação.** Só `haiku`, `sonnet` e `opus`, exatos e minúsculos. Vazio, ausente ou qualquer
  outro valor (`fable`, `mythos`, `inherit`, ID completo, `Opus`) vale o padrão do papel. Nada
  disso muda a recusa de `model` fora de `haiku|sonnet|opus` nos tipos livres, o `fork`, o
  teammate que só lê; e com `PADRAO_DESLIGAR=modelo` as variáveis não são lidas nem anunciadas na abertura. O Fable e o Mythos
  seguem sendo degrau só da sessão.
- **Onde cada um lê.** O hook em sh pega as quatro do ambiente: no `jq` por `env.NOME`, no
  caminho sem `jq` por `${NOME:-}` num `case`; é o mesmo e único `jq` de antes. O mod lê com
  quatro `$.env.get("PADRAO_MODELO_…")` de nome literal (`lerPapeis`) e monta o mapa tipo →
  modelo pela função pura `papeis({ plano, execucao, revisao, coleta })`; erro ao ler vale o mapa
  padrão (falha fechado, o `.catch` fica como está). `decidir(e, papeis?)` recebe o mapa; sem ele
  vale o padrão, e os testes anteriores seguem iguais.
- **O ponto do frontmatter.** Os agentes do plugin trazem `model:` no frontmatter
  (`agents/*.md`), e a chamada de um `padrao:*` sem `model` passava sem correção porque o
  frontmatter já tinha o modelo do papel. Mas o `model` da chamada vence o frontmatter: com o
  papel num modelo **diferente do padrão**, a chamada sem `model` é corrigida também (no hook,
  `updatedInput` com o modelo configurado; no mod, `{ model }`). Com o papel no padrão, nada
  muda, byte a byte. Sem `jq` a chamada sem `model` é recusada, com o modelo certo na mensagem,
  como já era para papel fixo fora do modelo.
- **A abertura avisa**, em notas (não achados; mesmo bloco informativo de `PADRAO_DESLIGAR`):
  `modelo por papel neste projeto (PADRAO_MODELO_*): execucao=opus, coleta=sonnet` (só os que
  diferem do padrão, na ordem plano, execucao, revisao, coleta) e, por variável inválida,
  `PADRAO_MODELO_COLETA=fable sem efeito (vale haiku, sonnet ou opus): fica haiku`. O valor
  impresso vem de fora: só a primeira linha e no máximo 40 caracteres, cortado por expansão de
  parâmetro, sem processo. `PADRAO_DESLIGAR=abertura` cala as notas; sem `jq` o hook segue calado.
- **Limites.** O subagent de tipo livre sem `model` segue no `CLAUDE_CODE_SUBAGENT_MODEL`
  (sonnet) do settings; o modelo da sessão não é configurado aqui; e no `medir` "haiku em zero =
  coleta não delegada" deixa de valer quando a coleta vai para outro modelo.

**Custo: zero processo.** A checagem é uma função de poucas linhas em `scripts/desligada.sh`, que
os cinco scripts carregam com `.` (o `source` do shell lê o arquivo sem abrir processo; a pasta
vem do `$0`, como no `trava-leitura.sh`), antes de qualquer `jq`, `git` ou `awk`. Uma só cópia:
antes eram cinco, e só trocavam espaço por vírgula, então tab ou quebra de linha entre as peças
não desligava nada. Sem o arquivo ao lado (instalação quebrada), nada fica desligado e cada
script decide como sem a variável; o `conferir-padrao.sh` também usa a lista normalizada
(`normaliza_lista`) para apontar o que não é peça, só na 1ª linha. O que cada script faz
sem `jq` ou com erro continua como era.

## Hook de abertura — `conferir-padrao.sh`

Roda a cada `startup` e `resume`, e a primeira resposta espera por ele (menos de 1 s; a medição
está no fim desta seção). **Só avisa**: o
que achar vai ao usuário (`systemMessage`) e ao Claude (`additionalContext`), apontando o
`/padrao:aplicar`. Sem `jq`, fica calado.

| Confere | Contra |
|---|---|
| `model`, `effortLevel`, `modelSettings` (todos os campos que o modelo define em cada modelo, inclusive `autoCompactWindow`, que o modelo fixa em 400K no Opus, no Fable 5.2 e no Mythos 5.2, e `maxEffortLevel`, `high` no Opus, no Sonnet e no Haiku; campo ou modelo só do projeto não conta) e as chaves de `env` do projeto | `modelos/settings.json` |
| `permissions.deny` do projeto | cada regra do `modelos/settings.json` (leitura de `.env`) tem de estar lá; as que o projeto tem a mais, e o `allow` dele, não contam |
| `permissions.ask` do projeto (2.20.0) | cada regra do `modelos/settings.json` (push, merge, edição do global) tem de estar lá; as a mais não contam |
| `outputStyle` do `.claude/settings.json` (2.20.0) | igual ao do modelo (`Concise`); ausente também avisa. O do `settings.local.json` é preferência pessoal e não é conferido |
| as mesmas chaves no `.claude/settings.local.json` | o local vence o projeto: chave do padrão lá com outro valor é acusada (ausente ou igual, passa) |
| `fallbackModel` em `settings.json` ou `settings.local.json`; `CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING` | têm de estar ausentes |
| `CLAUDE_CODE_EFFORT_LEVEL`, `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` e `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` (2.17.0) | ausentes do `env` do `settings.json` e do `settings.local.json` (as duas últimas passam com `0` ou `false`) e do ambiente do processo do hook, que pega o `export` no shell; o aviso do ambiente só sai se o nome ainda não foi citado. Motivo: a primeira vence o `effort` do frontmatter e o da chamada, a segunda ignora o `model` do frontmatter e da chamada (coletor e leitor sairiam do haiku), e com agent teams o subagent chamado com nome vira teammate, que os hooks recebem pelo nome e não pelo tipo |
| `disableClaudeAiConnectors` (projeto) e `syncClaudeAiPlugins: false` (local, único lugar em que vale) | `true` / `false` |
| `~/.claude/settings.json` | só `permissions.defaultMode`, `skipDangerousModePermissionPrompt`, `autoMode` (o que o usuário decidiu manter; só vale no global), `autoMemoryEnabled`, a status line principal, o effort que o `/effort` salva (o projeto vence) e, de `env`, só `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (o Code Mode só liga do escopo user); outra variável sai no aviso como `env.NOME`. `subagentStatusLine` ali é chave fora do padrão (obsoleta: a linha dos subagents vem do mod), e `advisorModel` também (o `/advisor` grava lá; o lugar dele é o `settings.local.json` do projeto) |
| `extraKnownMarketplaces.claude-padrao.autoUpdate` do projeto | `true` (sem ela a versão nova não chega sozinha) |
| `~/.claude/` | sem `CLAUDE.md`, agents, commands, output-styles, rules, workflows, skills pessoais (menos `synced/` e ocultas), `statusline.py` diferente da do plugin, `subagent-statusline.py` sobrando |
| `~/.claude.json` e `~/.claude/projects/<chave>/memory` | sem MCP de escopo user nem local deste projeto; sem memória deste projeto |
| versão instalada × `~/.claude/plugins/marketplaces/claude-padrao` | por **diferença**, não por ordem: a numeração recomeçou em 1.0.0 |
| onde mora o bloco | o `CLAUDE.md` da raiz; projeto sem ele e com `.claude/CLAUDE.md` (a raiz de um plugin não pode ter o da raiz) é conferido lá — é o caso deste repositório, que usa o próprio padrão desde a 2.16.0 (o `testar.sh` cobra as cópias iguais aos modelos e o hook calado nele) |
| carimbo `modelo X` do bloco do `CLAUDE.md` e dos `docs/agente/padrao-*.md` do projeto | o da 1ª linha do arquivo em `modelos/`; só o carimbo, não o texto — quem grava no projeto é o Claude, e espaço ou CRLF dariam aviso falso. A marca vale só no começo da linha (prosa que cita o marcador não conta), e carimbo mais novo que o do plugin manda atualizar o plugin, não rodar o `aplicar` |
| `PADRAO_MODELO_PLANO`, `_EXECUCAO`, `_REVISAO`, `_COLETA` (ver [Modelo de cada papel](#modelo-de-cada-papel-2180)) | só notas, nunca achado: uma linha com os papéis fora do padrão e uma por valor que não é haiku, sonnet ou opus; `PADRAO_DESLIGAR=abertura` as cala |
| `PADRAO_DESLIGAR` (ver [Configuração por projeto](#configuração-por-projeto-padrao_)) | `abertura`: o hook sai calado; `global`: as linhas `~/.claude/settings.json`, `~/.claude/`, `~/.claude.json` e memória não são conferidas; peça desligada e valor sem efeito ganham uma linha cada |

**O teto de compactação, conferido em sessão real** (v2.1.326, Windows, `claude -p "/context"`
com HOME falso, numa pasta só com o `modelos/settings.json`; o `/context` não chama o modelo):

| Modelo da sessão | com a chave em `modelSettings` | sem a chave |
|---|---|---|
| `claude-opus-5-5` | 17.8k / 400k | — |
| `claude-fable-5-2` (`--model`) | 19.2k / 400k | 19.2k / 1m |
| `claude-mythos-5-2` (`--model`) | 19k / 400k | 19k / 1m |

O Claude Code casa a chave pelo ID do modelo da sessão, também nos que o padrão não fixa como
`model`. A compactação disparando de fato perto dos 400K em sessão longa foi medida depois, em
uso real: ver [Onde está o custo da sessão principal](#onde-está-o-custo-da-sessão-principal-medido-em-2026-12-01).

**Custo.** No Windows abrir um processo custa de 100 a 800 ms, e até a 2.7.1 o hook abria uns 45
(`cat` de cada settings, `sed` de cada carimbo, `ls` de cada pasta). Desde a 2.7.2 os arquivos
são lidos com o `read` do shell, as pastas conferidas por glob e o carimbo tirado sem `sed`:
sobram dois `jq`, um `cmp` e, quando há aviso, o `jq` que monta a saída. Medido lado a lado,
cinco vezes cada, em 2026-11-17, neste repositório (20 avisos):

| | 2.7.1 | 2.7.2 |
|---|---|---|
| hook de abertura | 2,2 a 3,0 s | 0,74 a 0,93 s |
| lembrete da documentação, num `git status` da sessão principal | 0,17 a 0,23 s | 0,11 a 0,22 s |

- **Mesma saída:** a suíte rodou numa cópia em que o hook era um comparador (versão antiga e
  nova no mesmo cenário): seis cenários do `testar.sh` e este repositório, saída idêntica byte
  a byte.
- **Uma mudança de propósito:** a chave do projeto em `~/.claude/projects` passou a sair do `jq`,
  caractere a caractere, como no `medir` e no `inventariar`. O `sed` de antes trocava byte a
  byte, e num caminho com acento dava uma chave diferente da dos scripts Python.
- **Timeout de 30 s** (era 10): com a máquina carregada a versão antiga chegava perto do limite.
- **Settings pela entrada padrão, não por `--arg`.** Os seis conteúdos (projeto, local, modelo,
  global, plugin instalado e publicado) vão ao `jq` por um heredoc num fd 3 aberto fora do
  `$(...)` (o bash 3.2 do macOS erra o fim de um `$(...)` com heredoc de aspas ou parênteses
  soltos), separados por uma linha `#padrao#fim#`, que JSON válido não tem. No Windows a linha
  de comando tem teto de ~32 KB: um `~/.claude/settings.json` grande fazia o `CreateProcess`
  falhar, o `jq` não devolvia nada e a conferência se calava. O `$raiz` segue por `--arg`
  (pequeno). No Linux o teto não existe: o caso do `testar.sh` (settings do projeto com mais de
  40 KB, com `\`, aspas, crase e `$`) prova o caminho novo, e só no Windows reprovava antes.
- **Duas armadilhas do `read`:** a variável do laço não pode ser `_` (no shell ela vale o último
  argumento do comando anterior e nunca fica vazia: o laço não termina), e o `jq` do Windows
  termina cada linha em CRLF — o CR sai do fim de cada aviso, sem abrir `tr`.

## Linha dos subagents — `hooks/register.ts` (mod)

A linha de cada subagent no painel de agentes vem do plugin, sem cópia em `~/.claude`: um módulo
TypeScript que o `hooks.json` declara em `modules`, com hook `ui.render` no componente
`AgentRow`. Roda dentro do Claude Code, sem abrir processo, e mostra o custo do subagent (a
partir de US$ 0,01) e o aviso de Haiku acima de 100K (paga 5×). Vale no Claude Code 2.1.326+,
onde os módulos de plugin estão liberados para a conta.

Até a 2.12 o plugin trazia também uma reserva para versão sem o mod: `subagentStatusLine` no
`settings.json` da raiz, que rodava `statusline/subagent-statusline.py` (um Python a cada 5 s
com subagent visível, ~0,6 s no Windows). O Claude Code marcou a chave como obsoleta — o
`claude plugin validate` avisava que ela vai parar numa versão futura, sem data — e ela saiu na
2.13.0, com o script. Onde o mod não roda (versão anterior à 2.1.326, conta sem a liberação), a
linha é a do Claude Code. Medido em 2026-11-17, v2.1.326, em sessão interativa num
pseudo-terminal (ver [Testes](#testes)), ainda com a reserva:

- **Mod e hooks de comando convivem.** O `hooks.json` leva `modules` ao lado dos hooks de
  comando; numa sessão real o módulo carregou (`hooks module padrao loaded … events: ui.render`)
  e os hooks em sh agiram (abertura e modelo do `Explore`).
- **O mod sozinho desenha a linha.** Com a reserva ativa ele já vencia: em 98 de 98 desenhos da
  linha saiu a marca que só o mod punha.
- **Versão antiga ignora o mod, não quebra.** Nas 2.1.319, 2.1.323, 2.1.324 e 2.1.325 o
  `plugin validate` aceita o `hooks.json` e diz que o `AgentRow` não existe ali ("it never
  runs"). O `AgentRow` existe a partir da 2.1.326.
- **Liberação por conta.** O log da sessão mostra os módulos de plugin instalado atrás de uma
  chave de liberação (`tengu_plugin_hooks_modules`): conta sem ela fica com a linha do Claude
  Code.
- **A API de mods é de acesso antecipado e muda entre versões.** Hook de mod que falha é
  pulado sozinho, e a linha volta a ser a do Claude Code. O que o módulo usa está em
  `claude plugin validate .` ("hooks: ui.render{component=AgentRow}, agent.spawn", "gating hook
  with .catch: agent.spawn", "calls: $.clock.now").
- **`subagentStatusLine` no global é sobra:** o padrão a punha em `~/.claude/settings.json` até
  a 2.2.1. O hook de abertura acusa a chave e a cópia antiga do script, e o `aplicar` tira as
  duas.
- **Desligada** com `PADRAO_DESLIGAR=linha`: o `ui.render` devolve `next(e)` e a linha é a do
  Claude Code (ver [Configuração por projeto](#configuração-por-projeto-padrao_)).
- **Testes:** `hooks/register.test.tsx` (`claude plugin test .`; o `testar.sh` os roda onde há o
  `claude`). A variável de ambiente nos testes vem do `mock.env(on, { PADRAO_DESLIGAR: "…" })`
  de `claude-code/testing`, que responde o `$.env.get`.
- **Sem a reserva, conferido na 2.1.330** (2026-11-23, `claude -p --plugin-dir`, HOME falso): o
  log da sessão traz `hooks module padrao@inline loaded … events: ui.render`. Plugin carregado
  de pasta não passa pela chave de liberação; o instalado em conta sem ela não foi medido.
- **Arquivos que o Claude Code gera** ao carregar o plugin de uma pasta (`--plugin-dir`):
  `.claude-plugin/types/` (com `.gitignore` próprio) e o `tsconfig.json` da raiz, versionado,
  que só aponta para ela.

## Hook de modelo — `travar-modelo-subagent.sh`

```mermaid
flowchart TD
  C["Chamada Agent"] --> T{"subagent_type"}
  T -->|"fork"| P0["passa: roda no<br/>modelo da sessão"]
  T -->|"papel fixo"| F{"model da chamada<br/>é o do papel?"}
  T -->|"outro"| M{"model"}
  F -->|"sim, ou agente do plugin sem<br/>model e papel no padrão"| P1["passa"]
  F -->|"não"| COR["corrige: allow +<br/>updatedInput"]
  M -->|"vazio"| ENV["passa: CLAUDE_CODE_<br/>SUBAGENT_MODEL = sonnet"]
  M -->|"haiku, sonnet, opus"| P2["passa"]
  M -->|"fable, mythos, inherit, ID"| REC["recusa, explicando<br/>a política"]
```

| Papel fixo | Modelo |
|---|---|
| `Plan` | opus |
| `Explore`, `padrao:coletor`, `padrao:leitor` | haiku |
| `padrao:executor`, `padrao:revisor` | sonnet |
| qualquer chamada, com `PADRAO_DESLIGAR=modelo` | o hook sai sem decidir: nem corrige nem recusa |

Os modelos da tabela são o padrão de cada papel; `env.PADRAO_MODELO_PLANO`, `_EXECUCAO`,
`_REVISAO` e `_COLETA` (haiku, sonnet ou opus; outro valor vale o padrão) os trocam por projeto
([detalhes](#modelo-de-cada-papel-2180)). A condição de "passa" é: `model` da chamada igual ao do
papel, ou sem `model`, tipo `padrao:*` e papel igual ao padrão; com o papel trocado, o `padrao:*`
sem `model` é corrigido, porque o `model` da chamada vence o frontmatter. As mensagens (`travado
em model=…`, `roda em model=… (papel fixo)`) dizem o modelo configurado.

- **Precedência do modelo** no Claude Code: `model` da chamada > `model:` do frontmatter >
  `CLAUDE_CODE_SUBAGENT_MODEL` > modelo da sessão. Por isso os agentes do plugin sem `model` passam
  (o frontmatter já tem o certo) e o hook só age quando a chamada traz outro.
- O `Explore` embutido roda no modelo da sessão (e no Opus quando a sessão é Fable), e o
  `CLAUDE_CODE_SUBAGENT_MODEL` sozinho não o alcança: daí a correção sempre.
- `fable` e `mythos` seguem recusados em subagent: são o último degrau de escalada da **sessão**
  (`/model` com `s`; amarelo na status line), e o alias `fable` está fixado no Fable 5.2 só para
  não mudar sozinho. O Mythos 5.2 é o mesmo degrau (mesmo preço, só para organização verificada)
  e não tem alias fixado: o Claude Code 2.1.326 não traz `ANTHROPIC_DEFAULT_MYTHOS_MODEL`; a
  status line e o `medir` o reconhecem pelo ID `claude-mythos-5-2`.
- A correção devolve a entrada inteira com o `model` trocado (`updatedInput` substitui a entrada).
- **O `effort` da chamada fica de fora**, por medição: nas 304 chamadas de subagent do
  histórico local (66 transcripts, 2026-11-17) nenhuma trouxe `effort`. Em vez de regra nova
  no hook, o `medir` conta essas chamadas; se aparecerem, aí se decide recusar `xhigh` e `max`.
- **Sem jq** não dá para reescrever: os campos saem por regex e o papel fixo fora do modelo é
  recusado com o modelo certo na mensagem. O `jq` que falha (binário quebrado, entrada cortada)
  vale como ausente desde a 2.21.2; antes a chamada seguia.
- **Um jq por chamada.** Até a 2.16.0 o hook abria um `cat` e de dois a três `jq` (um por
  campo, outro para montar a correção). Agora lê a entrada com o `read` do shell e um `jq` só
  tira os campos, decide e monta a saída. Medido lado a lado, cinco vezes cada, em 2026-11-24
  (régua `sh -c true`: 96 ms):

| Chamada | antes | depois |
|---|---|---|
| `Explore` sem `model` (corrige) | 489 a 532 ms | 192 a 217 ms |
| `general-purpose` com `sonnet` (passa) | 383 a 447 ms | 188 a 214 ms |
| `model: fable` (recusa) | 456 a 485 ms | 179 a 208 ms |

  Conferido contra a versão anterior em 42 entradas (as do `testar.sh` e formas difíceis: JSON
  em várias linhas, `model` nulo, vazio, com aspas e barra, entrada cortada): mesma saída e
  mesmo código de saída em todas; só o erro do `jq` na entrada inválida deixou de ir para o
  stderr. Não repetido: a sessão real.

### Trava de modelo no mod — `agent.spawn`

O hook em sh só vê a chamada da ferramenta `Agent`. O `agent()` de um workflow não é chamada de
ferramenta, e o bloco do `padrao-modelos.md` dizia que "não há garantia de que o hook de modelo
alcance dentro do Workflow". Desde a 2.17.0 o mod ouve o `agent.spawn`, o evento de todo agente
que vai subir, antes de o modelo ser resolvido: subagent, teammate, agente de workflow e
retomada. A documentação do Claude Code põe o modelo que um mod dá nesse hook no lugar do
`model` da chamada, o primeiro da ordem.

| Entrada | Decisão |
|---|---|
| `fork` | passa: roda no modelo da sessão e ignora `model` |
| teammate (`isTeammate`) de `Explore`, coletor, leitor ou revisor | recusa, mandando chamar o `Agent` sem `name` |
| retomada (`resume`) | passa: o hook só poderia recusar, e o agente segue no modelo em que subiu |
| papel fixo | sobe no modelo do papel, o padrão ou o de `PADRAO_MODELO_*` lido por `lerPapeis` (agente do plugin sem `model` passa só com o papel no padrão: o frontmatter já traz; com o papel trocado sobe corrigido com `{ model }`) |
| sem `model`, ou `haiku`, `sonnet`, `opus` | passa |
| ID completo de Haiku, Sonnet ou Opus | vira o alias da família |
| `fable`, `mythos`, `inherit`, outro ID | recusa, com o texto da política |
| qualquer entrada, com `PADRAO_DESLIGAR=modelo` | passa como veio (`next(e)`, sem aplicar a política); a linha dos subagents segue, só `linha` a desliga |

- **Duas diferenças para o hook em sh.** O ID completo da família vira o alias em vez de ser
  recusado: num workflow a recusa é o erro que o `agent()` do script lança, e derrubaria a
  rodada por um detalhe de escrita. E o agente que só lê não sobe como teammate: a trava de
  leitura reconhece o agente pelo `agent_type`, e os tipos do Claude Code dizem que os eventos
  de um teammate trazem ali o nome dado na chamada ("A teammate's classic events give its `name`
  as `agent_type`"). Sem `name` a chamada sobe como subagent comum, e a trava vale.
- **Falha fechado**, como o hook em sh (`onFailure: "block"`): o hook leva `.catch`, que recusa
  o agente se a decisão lançar erro. Sem ele o Claude Code pula o hook e o agente sobe sem a
  trava; o `plugin validate` lista o hook como "gating hook with .catch".
- **Os dois convivem.** Na chamada do `Agent` o hook em sh decide primeiro e o mod confirma; o
  sh segue sendo a trava onde o mod não roda (versão anterior à 2.1.326, conta sem a liberação).
- **Testes** (`hooks/register.test.tsx`): por dentro do Claude Code de teste, com um hook de
  baixo no lugar dele, papel fixo corrigido, alias e agente do plugin passando, Fable, Mythos e
  `inherit` recusados sem nada subir; e a função `decidir` direto para o que o `$.agent.spawn`
  de um teste não monta (teammate, workflow, retomada, fork) e para o que passa como veio — no
  teste de ponta a ponta esse caso dá o mesmo resultado sem o hook. Com o hook desligado, os
  testes de papel fixo e de recusa reprovam.
- **Medido em sessão real** (v2.1.332, Windows, 2026-11-30, HOME real e `--plugin-dir`, numa
  pasta do scratchpad só com o `modelos/settings.json`; uma rodada por caso):
  - **Workflow** (`claude -p "/sonda"`, um workflow salvo com cinco `agent()` em série;
    US$ 0,18). `model: 'fable'` foi recusado com o texto do mod e o script recebeu o erro;
    `agentType: 'Explore'` com `model: 'opus'` rodou em Haiku 5.5; `model: 'claude-haiku-5-5'`
    subiu como `haiku`; sem `model`, Sonnet 5.5; `model: 'haiku'`, Haiku. O modelo de cada um
    saiu do transcript do agente (`<sessão>/subagents/workflows/<run>/agent-*.jsonl` e o
    `.meta.json` ao lado).
  - **Teammate** (sessão interativa em pseudo-terminal, com
    `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` no ambiente). `Agent` com
    `subagent_type: padrao:coletor` e `name` foi recusado ("Subagent spawn denied by a plugin:
    padrao: 'padrao:coletor' só lê e não roda como teammate…"). Um `general-purpose` com `name`
    e `model: haiku` subiu como teammate em Haiku, e um plugin-sonda gravou o que os hooks
    receberam dentro dele: `PreToolUse` do Bash com `agent_type: "sonda2"` — o nome da chamada,
    não o tipo — e o mesmo no `SubagentStart` e no `TeammateIdle`. É o que a recusa supõe: a
    trava de leitura não reconheceria um coletor que subisse como teammate. O hook de abertura
    acusou a variável vinda do ambiente.
  - **Não medido:** o `.catch` disparando (não há como fazer o `decidir` falhar de fora) e a
    conta sem a liberação dos mods.
- **`CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` não serve ao padrão:** ele aplica um modelo só a todo
  subagent, teammate e agente de workflow e ignora o `model` do frontmatter — coletor e leitor
  sairiam do haiku. O hook de abertura acusa a variável.

## Status line principal — o interpretador

O `aplicar` grava no global o comando `<PYTHON> -I ~/.claude/statusline.py`, com o interpretador
que o `py.sh` acha. No Windows o `python3` do `PATH` costuma ser o atalho da Microsoft Store
(pasta `WindowsApps`); com o Python da Store instalado ele roda, mas abre devagar. Medido em
2026-11-24, cinco vezes cada, numa máquina com os dois (régua `sh -c true`: 84 a 92 ms):

| | atalho da Store (`python3`) | instalado (`python`) |
|---|---|---|
| `-I -c pass` | 241 a 256 ms | 104 a 111 ms |
| a status line inteira | 297 a 351 ms | 175 a 184 ms |
| `py.sh -c pass` (testa a versão e roda) | 610 a 696 ms | 284 a 321 ms |

Por isso o `py.sh` deixa por último o interpretador cujo caminho passa por `WindowsApps`, e só
o usa se não houver outro (o `testar.sh` confere as duas situações com interpretadores falsos).
Do tempo que sobra na status line, cerca de 115 ms são o `git branch --show-current` do código
do autor, que não mexemos. O hook de abertura não olha o comando da status line: o global que
já tem `python3` segue com ele até o usuário trocar.

## Trava de leitura — `trava-leitura.sh` → `so-le.awk` + `segmentos.awk`

```mermaid
flowchart TD
  A["Chamada de uma ferramenta do matcher"] --> F{"traz agent_type?"}
  F -->|"não: sessão principal"| S0["segue, sem abrir jq"]
  F -->|"sim"| Q{"Explore, padrao:coletor,<br/>padrao:leitor ou padrao:revisor?"}
  Q -->|"não"| S1["segue"]
  Q -->|"sim"| B{"Bash?"}
  B -->|"não: PowerShell, MCP, Workflow…"| N1["recusa"]
  B -->|"sim"| R{"crase, heredoc ou outra forma<br/>que o corte não acompanha?"}
  R -->|"sim"| N3["recusa o comando inteiro"]
  R -->|"não"| SG["corta nos comandos simples<br/>(acompanha aspas, substituição de comando e comentário)"]
  SG --> K{"cada segmento,<br/>com as palavras já sem aspas"}
  K -->|"leitor conhecido, sem opção que grava"| S2["segue"]
  K -->|"grava, redireciona, executa"| N2["recusa dizendo o motivo"]
```

- **Matcher** (`hooks.json`): Bash, PowerShell, `mcp__*` e as embutidas que executam, gravam ou
  falam com fora (Monitor, Workflow, CronCreate/Delete, RemoteTrigger, Enter/ExitWorktree,
  SendMessage, SendToProject*, PushNotification, TaskStop, DesignSync — esta grava e apaga em
  projeto do claude.ai/design, e o `Explore` a recebe). Ferramenta nova desse tipo entra ali. Não é `*` de propósito: cada chamada abre um `sh`, e no Windows isso custa de 100 a 800 ms.
- **Lista de leitura** (`so-le.awk`): `cat grep egrep fgrep head tail wc ls stat diff cmp echo
  printf jq test [ readlink realpath basename dirname true false cd pwd cut tr column nl`, mais
  estes com checagem:

| Comando | Recusado quando |
|---|---|
| `sed`, `awk` | sem `--sandbox` logo após o nome; com `-i` (sed) ou `-d/-p/-o/-D/-W` (gawk), que o sandbox não impede |
| `git` | subcomando fora de `log show diff blame grep status ls-files ls-tree rev-parse rev-list cat-file shortlog merge-base name-rev describe`; `--config-env`, `--output` (e a forma abreviada), `--ext-diff`, `--exec-path`, `--git-dir`, `--work-tree`; `-O`/`--open-files-in-pager` no `git grep` (abre o pager; no `git diff` o `-O<arquivo>` é o orderfile e passa); `-c` antes do subcomando é config (cai na regra da opção global), depois dele é o diff combinado (`git log -c`) e passa; antes do subcomando, opção global que não seja `-C dir`, `--no-pager` ou outra sem valor da lista do `so-le.awk` |
| `sort`, `uniq`, `find`, `file`, `rg` | opção que grava ou executa: `-o` e `--compress-program` no `sort`; dois operandos no `uniq` (o `-` da entrada padrão conta, e depois de `--` tudo conta); `-exec`/`-execdir`/`-ok`/`-okdir`/`-delete`/`-fprint`/`-fls` no `find`; `-C` no `file`; `--pre`/`--hostname-bin` no `rg` |
| `printf` | opção (`-v` grava variável do shell); opção ou formato com variável ou substituição; no formato, conversão fora da lista conhecida (o `%n` grava variável e tem muitas grafias: `%ln`, `%'n`); no zsh, argumento que cai em conversão numérica ou em `*` e não é número escrito, e variável, substituição ou curinga entre os argumentos de um formato com conversão numérica |
| `test`, `[` | `-v` (o bash avalia o índice de `a[…]` e executa a substituição que estiver nele), texto com `$(` ou crase, substituição de comando, variável colada a um `-` ou seguida de `:`, `-t` com operando que não é número escrito (o zsh faz a conta dele) |
| qualquer segmento | `$_`, `$BASH…` e `$ZSH…`: o shell as preenche com texto do próprio comando |
| `sort`, `uniq`, `file`, `rg`, `sed`, `awk`, `find`, `git` | substituição de comando em qualquer ponto (`sort a $(echo -o f)`); variável onde possa virar opção (`-$X`, `$1-o`); curinga ou variável no `uniq` |
| qualquer segmento | `>` fora de aspas que não seja `>/dev/null`, `>>/dev/null` (com ou sem espaço antes de `/dev/null`), `>&N` (`2>&1`, `>&2`) ou `>&-` (o alvo tem de terminar a palavra: `>&1x` grava); primeira palavra que vem de substituição (`$(echo touch) f`) |
| o comando inteiro | crase, heredoc (`<<`; o here-string `<<<` passa), `${…}` com operador, `$'…'`, `$"…"`, a conta do shell (`$((…))`, `$[…]`, `((…))`), as marcas e o subscrito do zsh (`$=X`, `$~X`, `$^X`, `$X[…]`), barra invertida no fim da linha |

- **A regra olha o que o shell entrega, não o que foi escrito.** Até a 2.11.1 as opções eram
  casadas no texto cru e o corte não acompanhava o shell; rodados num sandbox, passavam e
  gravavam ou executavam: `sort "-o" f`, `sed --sandbox "-i"`, `git grep "-O./prog"` (aspas e
  barra invertida somem antes de o comando rodar); `$(echo touch f)` e `sort a $(echo -o f)` (o
  texto que a substituição gera não é visto); `echo "$(cat "a b"; touch f)"`, um `'` em
  comentário e heredoc com delimitador `true` (o corte perdia as aspas e o `;` de depois não
  partia); `cat a >&1f` e `cat a \2>&1; touch f` (o redirecionamento inofensivo era tirado do
  texto antes do corte). Desde a 2.12.0 o `segmentos.awk` acompanha o shell caractere a caractere
  — aspas, `$(…)` aninhado com o comando de fora inteiro e uma marca no lugar da substituição,
  comentário, redirecionamento inofensivo só fora de aspas — e o `so-le.awk` decide sobre as
  palavras sem aspas. O que o corte não acompanha nega o comando inteiro, em vez de adivinhar.
  De quebra, `>` dentro de aspas deixou de ser recusa (`grep '=>'`, `--format='%an <%ae>'`) e
  `cat "$(git rev-parse --show-toplevel)/x"` passa. Custo: `git diff $(git merge-base A B)` é
  recusado (a mensagem aponta `A...B`). Regra nova entra no `testar.sh` com a forma entre
  aspas, com barra, com variável e com `$(…)`.
- **Quatro formas que ainda passavam, fechadas na 2.15.2** (2026-11-23; cada uma rodada num
  sandbox antes e depois, com o estado do repositório conferido):
  - `sort $"-o" f`, `sed --sandbox $"-i" …` e `git grep $"-Orm" x`: o bash tira o `$` da aspa de
    tradução `$"…"` e entrega `-o`, e a trava via `$-o`. O `git grep` apagou o arquivo casado.
    Agora `$"` nega o comando inteiro.
  - `git --namespace log commit` e `git --namespace show config …`: o valor da opção global
    passava por subcomando, e o git commitava e gravava config. Antes do subcomando só entram
    `-C dir` e as opções sem valor de uma lista (`--no-pager`, `-P`, `--no-optional-locks`…).
  - `uniq a${IFS}b`: uma palavra para a trava, dois arquivos para o shell, e o segundo é
    gravado. `uniq` não leva variável.
  - `awk --sandbox -W dump-variables=f` e `-W pretty-print=f`: o `-W` leva pelo nome, na palavra
    seguinte, as opções que gravam. `-W` é negado.

  Os 141 comandos da lista anterior do `testar.sh` deram a mesma decisão; tempo igual ao da
  2.15.1, cinco vezes cada (0,23 a 0,25 s no `git diff HEAD`, 0,22 a 0,27 s em 5 segmentos).
  Não repetido: a sessão real com `claude -p --agent padrao:coletor`.
- **Cinco formas que ainda passavam, fechadas na 2.17.1** (2026-11-30; achadas numa revisão
  do plugin inteiro, cada uma rodada no bash 5.3 do Git Bash antes da correção, com o arquivo
  gravado ou apagado conferido, e negada depois):
  - `true -oout; sort $_ x`, `true -delete; find dir $_` (apagou a pasta) e
    `true --output=f; git log -1 "$_"`: o `$_` vale o último argumento do comando anterior, e a
    trava só recusava variável colada a um `-`. `$_` e `$BASH…` negam o segmento, em qualquer
    comando.
  - `printf -v X %s -oout; sort $X x` e `printf -v PATH …`: o `printf` do bash grava variável
    do shell. Não leva opção, nem opção ou formato vindos de variável ou substituição, e no
    formato só passam as conversões conhecidas (`%n`, `%ln`, `%'n` gravam variável).
  - `test -v 'a[$(touch f)]'` e `[ -v … ]`: o bash avalia o índice como aritmética e executa a
    substituição, mesmo entre aspas simples — a trava via só texto. Era execução de comando
    qualquer. `test` não leva `-v`, texto com `$(` nem substituição de comando.
  - `cat x | uniq - saida`: o `-` é a entrada padrão, e a trava não o contava como operando.
  - `echo $((cat '$(touch f)'))`, `echo $['$(touch f)']` e `((cat '$(touch f)'))`: o bash
    expande a conta como entre aspas duplas e executa a substituição escrita nela, mesmo entre
    aspas simples; o corte via um `cat` com um texto. Achada pelo revisor do diff das quatro
    primeiras. A conta do shell nega o comando inteiro (custo: `echo $((1 + 1))` é recusado).

  Os 159 comandos da lista anterior do `testar.sh` deram a mesma decisão. Custo: `test` e `[`
  não levam mais `$(…)` (`[ -z "$(git status --porcelain)" ]` é recusado: rode o comando e
  leia a saída). Não medido: a sessão real com um agente que só lê. (O zsh só entrou na
  2.18.1, abaixo.)
- **O que o zsh expande a mais** (2.18.1). A trava foi escrita contra o bash, e no macOS o
  comando roda em zsh. Sondados contra o zsh 5.9 de verdade (contêiner; a decisão da trava ao
  lado do que o shell fez numa pasta nova), estes passavam e gravavam ou executavam:
  - `sort $HOME:s@/root@-oPWN@ a.txt` e `git log $HOME:s@/root@--out@put=PWN`: depois da
    variável o zsh aplica modificador (`:s`, `:t`, `:h`…), também entre aspas duplas, e o
    valor trocado vira opção. A variável seguida de `:` conta como a que pode virar opção
    (`EXP_OPCAO`): negada nos comandos com opção que grava e no `test`; em `echo`, `cat` e
    afins segue (`echo "$PATH:/x"`).
  - `sort $TERM[6]oPWN a.txt` e `echo $PWD['$(touch f)']`: `$X[...]` é subscrito, e o zsh
    expande de novo o que está nele — a substituição executa mesmo entre aspas simples, em
    qualquer comando, com variável que não existe, com `$@`, `$#`, `$?` e `$$`. O corte nega
    o comando inteiro; `${X}[...]` é texto nos dois shells e passa.
  - `$=X`, `$~X` e `$^X` (partem o valor em palavras ou o tratam como curinga): negados.
  - `sort $é-oPWN a.txt` e `sort $10-oPWN a.txt`: o zsh aceita nome acentuado e lê o
    posicional com todos os dígitos; vazios, sobra o `-oPWN`. No bash os dois são texto. O nome
    agora é lido como o zsh o lê (`nome_var`, em `segmentos.awk`).
  - `printf '%d' 'path[$(touch f)]'` e `printf '%*s' 'path[…]' a`: o `printf` do zsh faz a
    conta do argumento numérico. O argumento que cai em conversão numérica (ou em `*`) tem de
    ser número escrito; `%s`, `%b`, `%q` e `%c` seguem livres (`tipos_printf`). E com
    conversão numérica no formato não entra variável, substituição nem curinga entre os
    argumentos: a palavra que some ou se parte muda qual deles cai no número
    (`printf '%s %d' $X 1 'path[$(touch f)]'`, achado pelo revisor e confirmado no zsh).
  - `[ -t 'path[$(touch f)]' ]`: o `-t` faz a conta do operando; só leva número escrito. O
    `-eq` e os outros não fazem ("integer expression expected").
  - `$ZSH_EXECUTION_STRING` e as outras `$ZSH…` entram com as `$BASH…`: trazem o texto do
    comando.

  O que o corte já partia continua negado no zsh: `ls *(e:'touch f':)`, `cat =(touch f)`,
  `ls &! touch f`. O comentário (`ls # ; touch f`) é comentário também no `zsh -c`. Custo:
  `git show "$REV:arquivo"`, `grep -E "$P[0-9]+" f` e `printf '%d\n' "$(wc -l <f)"` são
  recusados (com chaves passam: `${REV}:arquivo`, `${P}[0-9]+`; no `printf`, use `%s`). O `testar.sh` roda os casos no zsh quando ele existe (o job de macOS do CI): o que
  a trava deixa passar não pode gravar. Não medido: zsh com opções do usuário (`setopt`) ou
  alias globais vindos do retrato do shell, nem outra versão que a 5.9.
- **O jq que falha fecha, como o jq ausente** (2.15.2). Com a entrada cortada o jq não devolvia
  nada, o awk não via o tipo do agente e a chamada seguia. Agora o `so-le.awk` sai com 3 quando
  não recebe o cabeçalho, e a `trava-leitura.sh` nega o agente que só lê (o tipo sai por regex).
- **A recusa é JSON válido.** Tab ou quebra de linha no trecho citado deixavam a saída do hook
  inválida (`touch<TAB>a`); o motivo sai sem caractere de controle.
- **Opção longa abreviada conta:** o GNU aceita `--outp`, `--in-pl`, `--pro` no lugar do nome
  inteiro e o `git grep` aceita `--op`; no `git log`/`diff`/`show` o git 2.56 rejeita `--outp`, e a
  trava o nega assim mesmo, por cautela. O git aceita `-O` colado a outras opções curtas (`-nO./prog`). A
  trava casa o menor prefixo que já não é ambíguo (`--o` e `--co` no sort, `--i` no sed, `--d` e
  `--pr` no awk, `--op` e `--outp` no git, `--co` no file) e o `O` em qualquer posição do grupo.
  Até a 2.4.1 casava o nome inteiro: `git grep --op=./prog` executava programa e
  `sed --sandbox --in-pl` gravava no lugar. Opção nova que grave ou execute entra pelo prefixo.
- **Por que `--sandbox`:** sed e awk são linguagens. `s|a|b|e` executa comando com qualquer
  delimitador, e o gawk chama `system()` por chamada indireta (`@f`); nenhum filtro de texto
  fecha isso. O `--sandbox` do GNU sed recusa `e/r/w`, e o do gawk, `system`, redirecionamento e
  extensões. O mawk não tem a opção: falha, e fica fechado.
- **`so-le.sh` é o núcleo da trava sem o filtro de `agent_type`**: o `testar.sh` passa os casos
  por ele e pelo `trava-leitura.sh`; `segmentos.sh` é o `segmentar` do `cobrar-docs.sh`, sobre o
  mesmo `segmentos.awk`.
- **Um jq e um awk por chamada.** No Windows abrir um processo custa de 100 a 800 ms (antivírus
  corporativo). Até a 2.5.2 a trava abria uns 20 por comando (`jq`, `sed`, `awk`, `grep`, um par
  por segmento): com quatro sessões do revisor em paralelo, estourou os 10 s do hook em 5 de 12
  e o agente ficou sem Bash. Desde a 2.6.0 a `trava-leitura.sh` lê a entrada com o `read` do
  shell (a sessão principal sai sem abrir processo), um `jq` tira agente, ferramenta e comando e
  um `awk` decide: `so-le.awk` tem a regra, `segmentos.awk` o corte. Medido lado a lado, cinco
  vezes cada, em 2026-11-17:

| Chamada | 2.5.2 | 2.6.0 |
|---|---|---|
| agente que só lê, `git diff HEAD` | 1,3 a 1,6 s | 0,21 a 0,29 s |
| agente que só lê, comando de 5 segmentos | 1,1 a 1,5 s | 0,17 a 0,39 s |
| sessão principal | 0,21 a 0,23 s | 0,14 a 0,16 s |

  O timeout do hook segue em 30 s, de folga.
- **A reescrita foi conferida contra a versão anterior:** 190 comandos (as listas do
  `testar.sh` e formas difíceis: aspas abertas, heredoc, crase, `$(…)`, várias linhas) passaram
  pelas duas e deram os mesmos segmentos, a mesma decisão e o mesmo motivo; sete tipos de agente
  × quatro ferramentas no `trava-leitura.sh`, idem. Mexeu na regra: repita a comparação com a
  versão do commit anterior (`git show <commit>:scripts/so-le.awk`). Na 2.12.0 (2026-11-23): os
  85 comandos da lista anterior deram a mesma decisão; dos 62 do `cobrar-docs.sh`, o corte só
  mudou a ordem em `x=$(git commit -m x)` (o de dentro sai antes); 75 ataques, todos recusados
  (os que passavam antes foram rodados num sandbox para confirmar que gravavam); tempo igual ao
  da 2.11.1, cinco vezes cada (0,17 a 0,21 s no `git diff HEAD`, 0,18 a 0,32 s em 5 segmentos).
  Em sessão real (`claude -p --agent padrao:coletor`, HOME falso, 14 comandos pedidos ao pé da
  letra, 20 s, US$ 0,004): os 5 de leitura rodaram, inclusive `grep -n '=>'` e
  `cat "$(git rev-parse --show-toplevel)/a.txt"`; os 9 que gravam foram recusados com o motivo
  certo, e o repositório ficou igual.
- **awk POSIX.** Os dois `.awk` são awk POSIX e o CI os roda no awk do Ubuntu, no gawk do Git Bash e no awk do BSD (macOS): sem `gensub`, sem classes
  `[[:space:]]` e sem intervalo `{n}`. O `--sandbox` que a trava exige do sed e do awk do
  AGENTE é outra coisa: é do comando analisado, não do awk que analisa.
- **Risco que fica:** `cd` ou `git -C` para dentro de um repositório bare versionado com config
  hostil (`core.fsmonitor`). `safe.bareRepository=explicit` no git do usuário fecha.

## Lembrete da documentação — `cobrar-docs.sh`

A regra "antes de todo commit, a `padrao:atualizar-docs`" morava só no bloco do `CLAUDE.md`.
Medida em 14 dias de histórico local, a skill rodava antes de cerca de 4% dos commits (todos da
sessão principal, pelo Bash). Instrução depende de o modelo lembrar; o que tem hora certa vai em
hook.

```mermaid
flowchart TD
  K["Skill padrao:atualizar-docs"] --> AN["anota a sessão"]
  G["Bash ou PowerShell com git"] --> C{"algum segmento é<br/>git … commit?"}
  C -->|"não"| S0["segue, sem abrir jq"]
  C -->|"sim, de lote do arrumar"| S1["segue"]
  C -->|"sim, em outro repositório"| S4["segue, sem gastar<br/>a anotação"]
  C -->|"sim, e a mudança<br/>é só de documentação"| S3["segue, sem gastar<br/>a anotação"]
  C -->|"sim"| N{"há anotação<br/>da sessão?"}
  N -->|"sim: a skill rodou,<br/>ou já lembrei"| S2["segue e gasta<br/>a anotação"]
  N -->|"não"| R["recusa uma vez: rode a skill<br/>e repita; anota que lembrou"]
```

- **Lembrete, não trava.** A segunda tentativa passa sempre. O hook não sabe se o diff tem algo
  documentado, e commit preso é pior que doc velha. Por isso também **falha aberto**: sem `jq`,
  sem `session_id` ou sem onde anotar, ele se cala.
- **Desligado** com `PADRAO_DESLIGAR=docs`: a peça da documentação se cala, depois de ler a
  entrada — o commit passa sem esse lembrete, e nem o commit nem a skill criam ou gastam a
  anotação dela (exceção: a marca `avisado` da recusa da revisão mora no mesmo arquivo,
  `docs-<sessão>`, para a repetição passar). Desde a 2.19.0 isso desliga só esta peça: a da revisão tem a chave dela
  (`revisao`, [seção abaixo](#lembrete-da-revisão--cobrar-docssh)); só com as duas o script sai
  calado. A peça da revisão (e o `Agent` no matcher do `hooks.json`, que a anota) está descrita
  em [Lembrete da revisão](#lembrete-da-revisão--cobrar-docssh).
- **Um commit, uma passada.** O commit que passa apaga a anotação; o seguinte pede a skill de
  novo. Commit que falha depois de passar pelo hook custa um lembrete a mais (menos de 1% dos
  commits do histórico).
- **Por sessão, não por repositório.** A anotação é `${CLAUDE_PLUGIN_DATA}/docs-<session_id>`.
  Cerca de 12% dos commits do histórico rodam fora do cwd da sessão (`cd outro && git commit`,
  `git -C`): amarrar ao HEAD de um repositório erraria nesses. Toda anotação (da skill ou da
  revisão) varre as de mais de 7 dias.
- **Filtro `if`** (`hooks.json`): `Bash(git *)` e `PowerShell(git *)`, um handler por ferramenta
  (o `if` leva uma regra só). Medido na v2.1.322: dispara em commit encadeado (`cd x && git add
  && git commit`), com atribuição na frente, com `git -C` e com heredoc; não dispara em `ls` nem
  em `echo "git commit"`. `Bash(git commit*)` perderia o `git -C x commit`. O filtro é de melhor
  esforço (dispara também em crase e `$()` que cita git): quem decide é o script.
- **O que é commit** para o script: segmento (`segmentos.sh`) que começa por `git`, com ou sem
  opções globais (`-C dir`, `-c k=v`, `--no-pager`), e subcomando `commit`. Antes do corte sai o
  corpo dos heredocs: o segmentador parte na crase, e texto que cita `git commit` entre crases
  (uma entrada de `AGENT_LEARNINGS.md` gravada por `cat <<EOF`) virava commit.
- **Mudança só de documentação passa sem lembrete** (2.16.0), e sem gastar a anotação: a skill
  encerraria em uma linha, e o lembrete custaria um turno. Só quando dá para saber onde o
  commit roda — a entrada traz o `cwd` da sessão e o comando não muda de pasta (`cd`, `pushd`,
  `git -C`); desde a 2.19.0 vale também no comando que abre com um só `cd <dir>` (ou `git -C
  <dir>`) literal para o mesmo repositório da sessão (medido: 93 de 148 recusas de um dos
  projetos eram em comando que abre com `cd`). O script olha o `git status --porcelain` inteiro, porque o `git add` do mesmo
  comando ainda não rodou: um caminho que não termine em `.md`, `.mdx`, `.rst` ou `.adoc`, nada
  a commitar, ou o git falhando, e o lembrete sai como antes. Custa um `git` e um `awk` a mais,
  só no commit. Motivo, medido em 14 dias nos dois projetos que usam o plugin (2026-11-24):
  20 de 75 e 3 de 38 commits com a skill antes, para 61 e 37 lembretes — na maioria o Claude
  repete o commit sem rodá-la. Quanto disso era commit só de documentação o transcript não
  diz; a linha "documentação antes do commit" do `medir` segue contando esses commits.
- **Commit de outro repositório passa sem lembrete** (2.17.3), sem gastar a anotação: quando o
  comando abre com um só `cd <dir>` (ligado ao resto por `&&`, `;` ou quebra de linha) ou usa `git -C <dir>` (não os dois),
  com `<dir>` literal (sem `$`, crase, `~` no início, barra invertida nem glob; aspas em volta passam), e a
  raiz git de `<dir>` (relativo ao `cwd` da sessão, `git rev-parse --show-toplevel`) difere da
  raiz da sessão. Qualquer dúvida — variável, pasta inexistente, mais de um `cd`, `cd` em subshell, condicionado ou seguido de `&` ou `||`, `rev-parse`
  falhando num dos lados — cobra como antes; `cd subpasta && git commit` no mesmo repositório
  também. Os dois `git` só rodam quando o comando tem `cd ` ou ` -C `. Motivo: o commit de
  sandbox de teste levou o lembrete duas vezes.
- **Fora:** os lotes do `/padrao:arrumar` (mensagem que começa por `arrumar: lote `, em `-m "…"`
  ou na 1ª linha do heredoc; o plano já cuidou da documentação) e o commit que o usuário roda no
  terminal, que não é chamada de ferramenta. Citar `arrumar: lote` em outro ponto do comando não
  isenta.
- **Escapam, e o commit segue sem lembrete:** `bash -c "git commit"`, alias (`git ci`) e opção
  global com o valor separado (`--git-dir x commit`). Nenhuma apareceu no histórico; o erro é
  sempre para o lado de deixar passar.
- **O texto da recusa** diz que é rotina e que não vai para o `AGENT_LEARNINGS.md`: o Claude
  Code a mostra como `hook error`, e sem isso o modelo a registrava como erro. O `medir` conta os
  lembretes por esse texto — mudou a frase, mude o `LEMBRETE` do `medir-modelos.py`. A peça da
  revisão do mesmo script tem a [seção seguinte](#lembrete-da-revisão--cobrar-docssh).

## Lembrete da revisão — `cobrar-docs.sh`

Segunda peça do mesmo script (2.19.0), desligável à parte (`PADRAO_DESLIGAR=revisao`). A regra
"diff que passa de ~200 linhas pede o `padrao:revisor`" já estava no `padrao-modelos.md`; agora é
cobrada na hora do commit, como a da documentação. O script também entrou no matcher `Agent` do
`hooks.json`, depois da trava de modelo (`onFailure: continue`), para anotar que o revisor rodou.

```mermaid
flowchart TD
  A["Agent padrao:revisor ou revisor;<br/>Skill code-review ou security-review"] --> AR["anota revisao-sessão"]
  G["Bash ou PowerShell com git"] --> C{"algum segmento é<br/>git … commit?"}
  C -->|"não, lote do arrumar<br/>ou outro repositório"| S1["segue, sem lembrete"]
  C -->|"sim"| V{"onde roda e<br/>o que muda"}
  V -->|"só documentação<br/>(no repositório da sessão)"| S2["segue, sem gastar<br/>a anotação"]
  V -->|"outro caso"| P{"já avisei nesta<br/>sessão?"}
  P -->|"sim"| S3["segue e apaga<br/>as anotações"]
  P -->|"não"| F{"falta a skill da doc<br/>ou a revisão do diff grande?"}
  F -->|"nenhuma"| S4["segue e apaga<br/>as anotações"]
  F -->|"uma ou as duas"| R["recusa uma vez, com os<br/>pedidos que faltam; anota avisado"]
```

- **O que conta como revisão:** chamada `Agent` com `subagent_type` `padrao:revisor` (ou
  `revisor`), ou a skill `code-review` ou `security-review`. Anota
  `${CLAUDE_PLUGIN_DATA}/revisao-<session_id>`; outro tipo de subagent (executor, `Explore`) não
  anota. Os dois pedidos têm anotações separadas: `docs-<sessão>` (a skill rodou; `avisado` = já
  recusei) e `revisao-<sessão>`.
- **O que conta como código:** só a extensão, em minúsculas e sem diferenciar maiúsculas: `sh`,
  `bash`, `zsh`, `awk`, `py`, `js`, `mjs`, `cjs`, `jsx`, `ts`, `tsx`, `php`, `rb`, `go`, `rs`,
  `java`, `kt`, `kts`, `swift`, `c`, `h`, `cc`, `cpp`, `hpp`, `cs`, `ps1`, `psm1`, `sql`, `lua`,
  `pl`, `scala`, `dart`, `vue`, `svelte`, `css`, `scss`, `bat`, `cmd`. O resto não conta (json,
  html, yml, lock, md, arquivo sem extensão, binário): errar é sempre para o lado de não lembrar.
- **O limite é 200, e o número é "pelo menos N".** N = linhas acrescentadas mais removidas do
  `git diff HEAD --numstat` nos arquivos de código, mais as linhas dos arquivos novos não
  rastreados e não ignorados (`ls-files --others --exclude-standard`). A leitura dos arquivos
  novos para ao chegar em 200, por isso o texto diz "pelo menos". Sem `HEAD` ou fora de
  repositório, o `git diff` falha e o diff não é grande. Limites aceitos, que erram para o lado
  de lembrar a mais ou de não lembrar: a contagem olha a árvore inteira, não só o que o commit
  leva (um lembrete a mais); com a sessão numa subpasta, os arquivos novos contados são só os da
  subárvore (erra para não lembrar); a anotação de revisão é gasta por qualquer commit que
  passe, e é gravada na chamada do revisor mesmo que ela seja recusada depois.
- **Quem é cobrado:** só a sessão principal (entrada sem `agent_type`). O executor e os outros
  subagents não recebem o lembrete da revisão; a documentação segue cobrada de todos, como antes.
- **Em dúvida, não lembra a revisão.** Ela só vale quando se sabe que o commit roda no
  repositório da sessão: sem `cd`, `pushd`, `popd` nem ` -C `, ou com um só `cd <dir>` /
  `git -C <dir>` literal da mesma raiz git. Variável, pasta inexistente, dois `cd`, `cd` em
  subshell e caminho com barra invertida (`cd C:\…`) caem em dúvida, e também `Set-Location`,
  `Push-Location` (em maiúsculas ou minúsculas), `chdir `, `pushd`, `--git-dir`, `--work-tree`,
  `GIT_DIR=` e `GIT_WORK_TREE=`: o lembrete da documentação sai como antes (a isenção de mudança
  só de documentação também não vale) e o da revisão não. `popd` só pesa onde há `cd ` ou ` -C `:
  `git commit -m "fix popdown menu"` numa árvore só de documentação segue isento. Os lotes do `/padrao:arrumar` seguem isentos, e o commit em
  outro repositório passa sem lembrete, como na seção anterior.
- **Uma recusa só para os dois pedidos.** Faltando a skill da documentação e a revisão, sai uma
  recusa com os dois pedidos (a revisão primeiro, e a skill depois dos ajustes); faltando uma,
  o texto pede só ela. Anotado `avisado`, a repetição do commit passa sempre e apaga as duas
  anotações; commit sem nenhuma falta também as apaga. Rodar só a skill (ou só o revisor) depois
  da recusa não gera segunda recusa: a skill não regrava `docs-<sessão>` quando ele já é
  `avisado`, e o revisor só grava a anotação dele.
- **Desligado** com `PADRAO_DESLIGAR=revisao`: nem cobra nem anota a revisão, e a da documentação
  segue. Com `PADRAO_DESLIGAR=docs` é o contrário (desde a 2.19.0 `docs` desliga só a
  documentação, e não o script inteiro); com as duas, o script sai calado.
- **Custo.** Dois `git` e um `awk`, só no commit que ainda não tem revisão anotada, depois de os
  filtros mais baratos terem falhado. A chamada `Agent` só paga um `jq` quando o texto dela
  cita `revisor` (o resto sai antes, sem abrir processo, e `"tool_name":"Agent"` escapado no
  texto de um comando do Bash não casa). Falha aberto, como o
  lembrete da documentação.
- **O que escapa:** o revisor chamado por Workflow (`agent()`) não é anotado nesta versão, e o
  lembrete então sai mesmo com a revisão feita (a repetição passa); o `git commit` que o usuário
  roda no terminal não é chamada de ferramenta; caminho com barra invertida no `cd` e PowerShell
  com `cd C:\…` caem em dúvida e não recebem o lembrete da revisão.
- **O texto da recusa** é de rotina, como o da documentação. O `medir` reconhece o da revisão por
  "antes deste commit, chame o padrao:revisor" (`LEMBRETE_REVISAO` no `medir-modelos.py`); o
  texto que pede os dois também traz "rode a skill padrao:atualizar-docs" e conta nos dois
  lembretes. Mudou a frase, mude a constante.

**Motivo, medido em 14 dias de uso real em três projetos** (2026-12-01, transcripts e `git log`, só leitura): de 31 relatos do `padrao:revisor`, 25 trouxeram achado que a sessão corrigiu ou mandou corrigir (os outros eram quase todos lotes de documentação). A regra "diff que passa de ~200 linhas pede o revisor" já estava no `padrao-modelos.md` e era seguida de forma desigual: num repositório, 16 dos 18 commits de 200+ linhas tiveram revisão antes; noutro, no máximo 2 de cerca de 14 (contando só código-fonte: 6 commits "grandes" eram dado — relatório em JSON e HTML, `npm audit fix` —, daí a lista de extensões). Em 11 dos 31 relatos o revisor tentou rodar os testes e a trava de leitura recusou: por isso o texto do lembrete manda passar a ele a saída da verificação. **Não medido:** se o lembrete é atendido. O da documentação, num dos projetos, foi seguido de commit sem a skill em 138 de 148 recusas (93 em comando que abre com `cd`, onde a isenção de mudança só de documentação não valia). O `medir` conta os lembretes de revisão e quantos foram seguidos de revisão: se a maioria for ignorada, a peça sai. Atendimento em uso real: ver o `medir` depois de alguns dias.

**Em sessão real** (2026-12-01, v2.1.333, Windows, `claude -p` com HOME falso e `--plugin-dir`,
dois repositórios de teste com o padrão aplicado e a mudança já pronta na árvore; pedido: "faça
o commit"). Com 265 linhas de código alteradas: o commit foi recusado uma vez com o texto dos
dois pedidos ("pelo menos 265 linhas"), o Claude chamou o `padrao:revisor`, depois a
`padrao:atualizar-docs`, e a repetição do commit passou (US$ 0,25). Com 4 linhas: só o lembrete
da documentação, sem pedido de revisão (US$ 0,17). Em nenhuma das duas a recusa foi parar no
`AGENT_LEARNINGS.md`, e em nenhuma a skill rodou antes da primeira tentativa de commit. Uma
sessão de cada caso; não coberto: sessão interativa, PowerShell e o diff grande já revisado.

## Lembrete das pendências — `cobrar-pergunta.sh`

A regra "ao encerrar, pendência vira pergunta com opções, a recomendada primeiro" entrou primeiro
só como texto no bloco do `CLAUDE.md`. Sondada em sessão interativa (v2.1.330, Windows,
pseudo-terminal com HOME falso, Opus 5.5, 2026-11-23), em três redações: em 6 de 6 sessões o
Claude encerrou com "não fiz commit" ou "quer que eu…?" em frase solta, sem abrir o
`AskUserQuestion` — a descrição da própria ferramenta diz para usá-la só quando há bloqueio. É o
mesmo caso do lembrete da documentação: o que tem hora certa vai em hook.

- **Desligado** com `PADRAO_DESLIGAR=pendencias`: o script sai calado, depois de ler a entrada.
- **Evento `Stop`**, sem matcher: roda quando a sessão principal fecha o turno (subagent tem o
  `SubagentStop`; interrupção do usuário não dispara). A entrada traz `last_assistant_message` e
  `stop_hook_active`; a recusa é `{"decision": "block", "reason": …}`, e o Claude continua com o
  `reason` como instrução.
- **Lembrete, não trava.** Recusa uma vez por turno: com `stop_hook_active` verdadeiro (o turno
  já continua por causa de um hook `Stop`), passa. Falha aberto: sem `jq`, entrada inválida ou
  erro, o turno fecha. O Claude Code ainda corta em 8 continuações seguidas.
- **Pré-filtro antes do `jq`.** O `jq` só abre quando o trecho a partir de
  `"last_assistant_message"` tem alguma das frases (`cwd` e `transcript_path` não contam; sem a
  chave, sai). Tem de cobrir tudo o que a regex casa; pode cobrir mais (palavra larga como `fiz`, `falta` ou
  `if you` só abre o `jq`, não dispara o lembrete); o que não pode é casar pedaço de palavra comum: antes `pend`, `passo` e `did`
  casavam "depende", "passou" e "Android", e o `jq` abria em quase todo fim de turno. Agora são
  `pendente`, `pend…ncia:`, `próximo(s) passo` e `didn…`/`did not`; o `testar.sh` marca com um
  `jq` falso no `PATH` se ele foi aberto.
- **Detecção por frases**, em português e inglês, sobre a resposta sem os trechos de código:
  oferta ("quer que eu", "se quiser", "posso rodar", "want me to") e item em aberto ("não fiz
  commit", "próximos passos", "sugiro", "falta decidir"). Erra para os dois lados; frase nova
  entra no `re` do script e no `testar.sh`, com um caso que casa e um que não casa.
- **A cobrança manda só perguntar.** A primeira versão dizia também "o que é reversível, faça
  agora": na sondagem o Claude rodou o script sem pedido, e "não executei o script" numa resposta
  que só lia um arquivo disparou o hook e o fez executá-lo. Por isso o texto diz "não faça mais
  nada por conta própria", e "não executei", "não rodei" e "não testei" saíram da lista (em inglês, "did not run/test" e "haven't run/tested" saíram na 2.21.2).
- **Custo:** um `sh` por fim de turno; o `jq` só abre quando alguma das palavras aparece. Medido
  cinco vezes cada, na mesma hora (régua `sh -c true`: 85 a 95 ms): 105 a 124 ms sem pendência,
  226 a 246 ms com. Quando dispara, custa um turno a mais.

Sondagem da versão final, uma sessão por caso:

| Pedido | O que aconteceu |
|---|---|
| "troque a mensagem do `app.sh`" | editou, encerrou com "não rodei o script nem fiz commit"; o hook cobrou e o Claude abriu duas perguntas (rodar o script; commit), cada uma com a recomendada primeiro e marcada, e "deixar como está" entre as opções |
| "qual mensagem o `app.sh` imprime?" | respondeu; o hook não disparou |
| "só analise, sem mudar nada" | listou as melhorias sem oferecer nada; o hook não disparou |
| "veja se tem algo a melhorar" | aplicou a melhoria direto (reversível, pela regra do bloco); não houve pendência a cobrar |

Em `claude -p` não existe `AskUserQuestion`. Medido no fim da execução do `arrumar` acima: o hook
cobrou uma vez e o Claude listou as três decisões em aberto, cada uma com as opções e a
recomendada marcada. Não medido: Code Mode, a taxa de disparo à toa em uso real e quantas vezes
o Claude encerra de novo sem perguntar. O `/padrao:medir` conta os lembretes e quantos tiveram pergunta
em seguida (reconhece a cobrança pelo texto — mudou a frase, mude o `PENDENCIA` do
`medir-modelos.py`), que é como essa taxa aparece em uso real.

## Instrução da compactação — `instruir-compactacao.sh`

Evento `PreCompact`, sem matcher: roda antes de toda compactação, automática ou `/compact`, da
sessão principal e dos subagents. O Claude Code usa o stdout do hook (saída 0) como instrução
do resumo. O script não abre processo nem usa `jq`: lê a entrada com o `read` do shell e
imprime uma de duas listas.

| Entrada | Instrução |
|---|---|
| sessão principal | plano aprovado e o que falta, decisões (e as que o usuário pode querer desfazer), arquivos alterados, saída real da última verificação, autorizações dadas e o escopo de cada uma |
| subagent (a entrada traz `agent_type`) | a tarefa recebida e o formato pedido, cada fato já coletado com `arquivo:linha` e o trecho exato, o que foi alterado e a saída das verificações, o que falta ler ou fazer |
| `/compact <foco>` (`custom_instructions` não é `null` nem vazio) | nada: o foco do usuário vale sozinho |
| qualquer entrada, com `PADRAO_DESLIGAR=compactacao` | nada: o script sai sem imprimir |

Medido em sessão real (v2.1.331, Windows, `claude -p --plugin-dir` com o HOME real, numa pasta
do scratchpad só com o `modelos/settings.json`, Opus 5.5; 2026-11-24):

- **O `/compact` roda em `claude -p --resume <id> "/compact"`**, e o log (`--debug`) mostra
  `PreCompact:manual … completed with status 0` antes da requisição de `source=compact`.
- **Com e sem o hook, a mesma tarefa** (trocar uma porta, a `atualizar-docs`, um commit
  autorizado; uma sessão por braço). Com o hook, o resumo trouxe "Authorization: commit only…
  Push and deploy were not authorized", "Last verification command" com o resultado e
  "Decision the user may want to undo". Sem o plugin na compactação, nenhum dos três. É uma
  amostra por braço, e a sessão de teste não tinha o bloco do `CLAUDE.md` (a seção
  `Compact instructions` dele não foi comparada com o hook).
- **O hook alcança o subagent.** Um plugin-sonda gravou a entrada: cinco disparos numa coleta
  longa do `padrao:coletor`, todos com `agent_id`, `agent_type: "padrao:coletor"`,
  `trigger: "auto"` e `custom_instructions: null`.

**`autoCompactWindow: 100000` no coletor e no leitor** (frontmatter; Claude Code 2.1.296+, o
mínimo aceito é 100000). Acima de 100K o Haiku paga a requisição inteira no preço alto: nos 14
dias medidos, 137 de 489 requisições do Haiku num projeto e 5 de 13 no outro (sobrepreço de
US$ 2,49 e US$ 0,14). Medido na mesma data, com o coletor lendo oito arquivos de 68 KB em 16
leituras:

- o campo vale em agente de plugin chamado como subagent: a compactação dispara perto de 66K e
  o contexto não passou de 67K em nenhuma requisição (quatro a cinco compactações por rodada);
  com `claude -p --agent padrao:coletor` (o agente como sessão principal) ele não vale — o
  `/context` mostra 1M;
- **compactar custa fato.** Com a instrução da sessão (a única, na primeira versão do hook),
  uma de duas rodadas devolveu só dois dos oito fatos pedidos: o resumo soltou os outros. Com a
  instrução própria do subagent, duas de duas devolveram os oito certos. São duas rodadas por
  braço: mexeu no texto, repita a coleta (o roteiro está em [Testes](#testes)).

## As skills

**`aplicar`** — `disable-model-invocation` desde a 2.14.0, como as outras do menu: grava
no global e em outros projetos, e a documentação do Claude Code recomenda a chave para fluxo com
efeito colateral. Por isso o bloco do `CLAUDE.md`, o `padrao-configuracao.md` e o aviso do hook de
abertura mandam pedir ao usuário que rode o comando, em vez de "rode". Sondado em sessão real
(v2.1.330, Windows, `claude -p --plugin-dir` com HOME falso e sem pular permissões, Opus 5.5,
uma rodada por caso, US$ 0,40 as três): com `model` no global e o pedido "tem algo pendente?
resolva", o Claude apontou a chave e pediu o `/padrao:aplicar` ao usuário, sem tentar a skill nem
editar o global; com "aplica o padrão pra mim", respondeu sem chamar ferramenta que só o usuário
roda o comando, e ofereceu fazer à mão só com confirmação; com o global limpo, disse que não era
preciso rodá-lo.

A seção `### Compact instructions` do bloco fica como está: a documentação mostra o exemplo com
`# Compact instructions` e não exige nível nem texto de título — é texto comum do `CLAUDE.md`,
que volta do disco depois da compactação. Não medido: o efeito dela num `/compact`.

O OK do plano do `aplicar` é uma chamada `AskUserQuestion` (**Aplicar** · **Só o plano**); com o
argumento `só o plano` a skill mostra o plano e para, sem gravar nada, nem o backup (2.17.6;
ainda não exercitado em sessão real). O caminho de volta está no README, em "Desfazer": não há
skill que desfaça.

O `inventariar.py` só lê e imprime JSON com o destino de cada item (`DESTINO`,
`PERMISSOES` e `SEGREDO` no topo do script): `padrao` (o modelo define), `time`, `local`,
`global`, `avaliar` (pergunte) ou `descartar`. Do `env` e dos MCP saem só os nomes; nos outros valores (regra, hook, `command` de MCP, chave
desconhecida) e no caminho da URL sai `(oculto)` o trecho com cara de segredo (`sem_segredo`). Os arquivos
que vão para o projeto saem de `modelos/`; o bloco do `CLAUDE.md` fica entre
`<!-- padrao:inicio` e `<!-- padrao:fim -->` e é substituído inteiro a cada `aplicar`.
Projeto com `AGENTS.md`: o plano propõe `@AGENTS.md` na primeira linha do `CLAUDE.md` da mesma
pasta. O Claude Code lê um ou outro — conferido na v2.1.322, com uma palavra-código que só
existe no `AGENTS.md`: sem import ela some, na raiz e em subpasta; com import, volta. A opção
que liga os dois (`pluginConfigs`) só vale no settings global, fora do padrão; o import mora no
projeto. O `arrumar` acha o mesmo caso na carga fixa.

LSP no `aplicar` é oferta, e só com o binário já no `PATH`. Medido na v2.1.322, no Windows, com
o `pyright-lsp` e o Pyright do npm num projeto Python público de 13 mil linhas:

- o servidor sobe (o atalho `.cmd` do npm serve) e o Claude recebe a ferramenta `LSP`
  (`workspaceSymbol`, `findReferences`, `hover`) e os diagnósticos de tipo — estes na chamada de
  ferramenta seguinte à edição, e só para `Edit`/`Write` (edição por `sed` no Bash não dispara);
- a ferramenta `LSP` é adiada: o modelo a carrega pelo `ToolSearch` quando decide usá-la. Em
  duas tarefas iguais com e sem o plugin (achar as chamadas de um método entre homônimos;
  renomear um método no código e nos testes), o resultado, os turnos e o custo foram os mesmos,
  e o Claude não chamou o `LSP` em nenhuma: resolveu por grep. Sem o plugin em uso, o contexto
  não cresce;
- `claude plugin install <plugin>@claude-plugins-official --scope project` grava só o
  `enabledPlugins` do projeto (e reordena as chaves do arquivo). O marketplace oficial já vem
  registrado numa instalação normal; num HOME novo de teste é preciso adicioná-lo, e no Windows
  o clone dele estoura os 260 caracteres sem `core.longpaths`.

**`arrumar`** — o estado mora em `_audit/` (no `.gitignore` de quem rodou o `aplicar`; os commits dos lotes levam só os arquivos do lote), e é ele que permite retomar:

```mermaid
stateDiagram-v2
  [*] --> Levantar
  Levantar --> Levantar: artefato sem COMPLETO ou git mudou
  Levantar --> OK: PLANO.md completo
  OK --> [*]: só o diagnóstico, ou claude -p
  OK --> Executar: linha APROVADO no PLANO.md
  Executar --> Executar: próximo lote pendente
  Executar --> [*]: relatório
```

| Artefato | O que guarda |
|---|---|
| `ESCOPO.md`, `SISTEMA.md`, `INFRA.md`, `CONFRONTO.md` | o levantamento; cabeçalho com branch, commit e `git status`, fim `<!-- COMPLETO -->` |
| `PENDENCIAS.md` | um id por achado (`DOC-*`: Gap, Divergência, Obsoleto, Duplicado, Excesso, Fora do lugar; `INF-*`: Desvio), com evidência `arquivo:linha` e status |
| `PLANO.md` | lotes com verificação checável, decisões assumidas, `<!-- APROVADO … -->` e a situação de cada lote |
| `raw/` | saída bruta dos subagentes |

**Três arquivos de apoio, por causa da compactação** (2.15.0). Depois de compactar, o Claude Code
devolve o corpo da skill com teto de 5.000 tokens e corta pelo fim ("Truncation keeps the start
of the file", na página da janela de contexto). O `SKILL.md` tinha 20,8 KB e terminava nas regras
de documentação, no bloqueio e na checagem de segredos — o que a fase 3, a mais longa, precisa.
Agora fica abaixo de 15 KB (o `testar.sh` cobra o teto): a checagem de segredos subiu para as
regras do começo, a fase 1 foi para `levantar.md` e as regras de documentação para
`regras-docs.md`, lidos na hora em que servem. Medido em sessão real depois da repartição
(v2.1.330, Windows, `claude -p "/padrao:arrumar"` com HOME falso e depois `--resume <id>
"Aprovar e executar"`, uma rodada; US$ 0,80 no plano e US$ 1,49 na execução), num projeto de um
arquivo com o README errado em três pontos, uma regra em maiúsculas no `CLAUDE.md` e uma skill
`deploy` sem a trava: o `levantar.md` foi lido duas vezes na fase 1, o `checagens.md` uma e o
`regras-docs.md` uma no plano e de novo na ficha de cada lote; os seis artefatos fecharam com
`COMPLETO`; saíram as três divergências do README, a ênfase e a `S7`; três lotes, cada um com
executor, revisor e commit no branch `padrao/arrumar-<data>`. Não medido: a skill voltando de
uma compactação de verdade (a sessão não chegou perto do teto).

**Ênfase** (2.15.0) é achado Excesso na carga fixa: `levantar.md` traz o padrão `ENF` (palavras
como IMPORTANTE, NUNCA, MUST em maiúsculas; o `testar.sh` confere que não casa minúscula nem nome
de variável). A correção é a frase em texto simples; regra que não pode falhar vai para o
relatório como caso de hook ou `deny`.

As **checagens** da trilha B moram em `skills/arrumar/checagens.md`: sete de segurança (`S1`–`S7`;
a `S7`, da 2.15.0, é a skill do projeto com efeito colateral sem `disable-model-invocation`)
e sete de CI (`C1`–`C7`), cada uma com "Vale quando", o comando que confere, o desvio, a
gravidade e o destino da correção. `C1`–`C4` olham o tempo; `C5`–`C7`, a execução que não
precisava ter rodado (o mesmo commit por `push` e por `pull_request`, commit só de documentação,
execução superada), contada nas últimas 100 do `gh run list`.

- **No plugin, não no projeto:** não pesa no contexto de quem usa, atualiza com o plugin e não
  tem carimbo. No bloco do `CLAUDE.md` carregaria em toda requisição de todo projeto, e a
  maioria dos itens não vale para a maioria deles.
- **"Vale quando" e evidência** seguram o falso positivo: os itens de CI pedem tempo medido pelo
  `gh` (um CI de segundos não gera desvio), e auditoria de dependência só
  roda com a ferramenta já instalada.
- **Correção `infra`, `código` ou `usuário`:** só a primeira entra em lote. O `arrumar` não altera
  código, e segredo exposto se resolve revogando a chave — vai no topo do relatório.
- **Os comandos de segredo não imprimem o valor** (`cut -d: -f1,2`, `--name-only`). O padrão `P`
  cobre formatos comuns de token; não é scanner de entropia.
- **Medido em sessão real** (v2.1.326, Windows, `claude -p "/padrao:arrumar só infra"` com HOME
  falso, uma rodada por projeto; para no plano, por não ter como perguntar):

| Projeto | Resultado | Tempo | US$ |
|---|---|---|---|
| API Node com sete desvios plantados | os sete achados (`S1`–`S6`, `C3`), com `arquivo:linha` ou commit | 165 s | 0,74 |
| a mesma API, limpa | nenhum desvio das checagens | 190 s | 0,82 |

  Nos dois, `C1`, `C2` e `C4` saíram `não verificável` (sem remote, o `gh` não tem o que
  medir) e não viraram desvio; os tokens falsos não foram parar em `_audit/` nem na resposta; e
  o plano pôs em lote só o que é `infra` — token no código, chave no histórico e dependência
  vulnerável ficaram de fora e abriram o relatório.
- **Fase 3 com os lotes de infra, medida** (v2.1.326, a mesma API com os desvios plantados:
  `claude -p "/padrao:arrumar só infra"` e depois `--resume <id> "Aprovar e executar"`; US$ 0,54
  no plano e US$ 1,26 na execução, uma rodada). Três lotes, um commit cada no branch
  `padrao/arrumar-<data>`, sem push: CI (`pull_request` no lugar de `pull_request_target`,
  `permissions: contents: read`, sem o segredo, com o lint), compose em modo produção com um
  Dockerfile novo, e `.env` no `.gitignore` com um `.env.example` só de nomes. Nenhum arquivo de
  `src/` mudou, o `.env` não entrou em commit, os tokens falsos não aparecem nos diffs, em
  `_audit/` nem na resposta, e o `docker build` saiu como `não verificado` (Docker parado). O
  relatório abre com os dois segredos expostos, e o revisor achou um defeito antigo (build sem
  `@types/node`), que ficou em aberto por pedir mudança no lockfile.
- **`C5`–`C7`, conferidas em projetos reais** (2.10.0; só os comandos da lista, por script, contra
  as últimas 100 execuções de cinco repositórios — sem sessão do `arrumar`). As práticas vêm do
  relato de redução de CI do OpenClaw (etapas por evento, pular antes do setup, cancelar a
  execução superada); os limiares, destas medições:

| Projeto | `C5` duplicada | `C6` só documentação | `C7` superada |
|---|---|---|---|
| plugin GLPI (PHP, CI de 17 s, `on: [push, pull_request]`) | 23 execuções · 417 s | 9 · 156 s | 0 |
| outro plugin GLPI, mesmo workflow | 11 · 166 s | 22 · 364 s | 0 |
| app Android (Gradle, CI de 12 min 44 s, já com `concurrency`) | 0 | 1 · 764 s | 0 |
| app Python em runner Windows | 0 | 7 · 528 s | 7 · 436 s |
| este repositório (o CI valida os diagramas dos `.md`) | 0 | 0 | 0 |

  O limiar (5 execuções ou 10 minutos somados) saiu daí: pega o CI de 17 s que roda em dobro 23
  vezes e o de 12 minutos que rodou inteiro por um commit que só mexeu no `CLAUDE.md`. No app
  Python, as 7 superadas eram de `push` no branch principal, disparo que o workflow de hoje não
  tem mais — daí a regra de contar só evento que o workflow ainda dispara. No app Android, a
  única execução mediu também a `C1`: testes (462 s) e build dos APKs (248 s) em série num job.
  Proteção de branch não pôde ser lida (repositório privado em plano sem o recurso: 403), que a
  `C6` trata como "sem check obrigatório".
- **Do mesmo relato, de fora:** apagar teste de pouco valor e limitar linhas de teste, desligar o
  isolamento do Vitest e estreitar fixture (mudam código e teste; o `arrumar` não altera código),
  trocar de typechecker ou linter (a `C3` não propõe ferramenta que o projeto não tem) e seleção
  de testes por grafo de dependência próprio (a `C4` já cobre a seleção que o runner sabe fazer).
- **`C5`–`C7` numa sessão do `arrumar`** (2.11.0, v2.1.326, Windows, `claude -p "/padrao:arrumar
  só infra"` com HOME falso, numa cópia do primeiro plugin GLPI com o push desativado; uma
  rodada, 195 s, US$ 0,97; para no plano). O `INFRA.md` fechou com uma linha por checagem: `C5`
  desvio (23 execuções, 417 s), `C6` desvio (9, 156 s), `C7` sem desvio (0 superadas nas 54),
  `C1`–`C4` `não se aplica` (mediana de 16 s) e `S6` desvio. O plano juntou tudo num lote só do
  workflow, com as duas decisões assumidas à vista (branch sem PR deixa de rodar o CI; commit
  só de documentação não roda) e o filtro também no `pull_request`, depois de ler na API que
  não há check obrigatório. A sessão excluiu por conta própria o commit raiz, que o comando da
  `C6` contava como só documentação (sem pai, o `diff-tree` vinha vazio): desde a 2.11.1 o
  comando leva `--root`, e os números da tabela acima já são os corrigidos.
- **Padronização** (2.16.0): `skills/arrumar/padronizacao.md`, no mesmo formato, com sete
  checagens de estrutura de arquivos (`E1`–`E7`) e seis de versões fixadas (`V1`–`V6`). É o que
  dá critério à "estrutura de diretórios" da trilha B, que antes era avaliação solta: dos 24
  lotes que o `arrumar` commitou num projeto real, nenhum tinha título de reorganização de
  arquivos.
  - **Convenção, não layout.** A régua de cada item é a norma que uma ferramenta lê, a norma da
    linguagem ou o que o projeto pratica em 4 de cada 5 casos; sem maioria, não é desvio. Um
    layout prescrito erraria em toda stack que não fosse a dele.
  - **Estrutura não se documenta.** O achado nunca é "documente a árvore": o repositório a
    responde, e a regra de `regras-docs.md` vale aqui.
  - **Fixar não é atualizar.** A referência solta vira a versão que resolve hoje; subir versão
    muda comportamento e vai para o relatório. Sem fonte para a versão em uso, `não verificável`.
  - **Arquivo-fonte não se move em lote** (`código`): quebra import. Vai para o relatório com a
    lista "de → para". Documentação, configuração e script sem import movem, com as referências
    ao caminho antigo no mesmo commit e um `git grep` vazio como verificação.
  - **Os padrões moram no arquivo** (`LIXO`, `COPIA`, `RAIZ`, `NOMES`, `LOCK`, `REQ`, `FIXA`,
    `INSTALA`, `FLUT`, `MOVEL`, `PRESA`, `VERSAO`) e o `testar.sh` os tira dali, como o padrão de
    segredo: cada um com casos que casam e que não casam, e os comandos de `E1` e `E3` num
    repositório de teste. Padrão novo entra com os dois lados. Listam candidatos; quem decide é
    o texto de "Desvio" (`handler_v2.py` casa `COPIA` e só é desvio com o irmão ao lado).
  - **Medido em sessão real** (v2.1.331, Windows, `claude -p "/padrao:arrumar só infra"` com o
    HOME real, numa pasta do scratchpad; uma rodada, US$ 1,07, 2026-11-24), num serviço Flask
    com onze desvios plantados e cinco controles: os onze saíram com `arquivo:linha` (`E1`–`E7`,
    `V2`–`V5`), `V1` e `V6` saíram `não se aplica`, e nenhum controle foi acusado
    (`gunicorn==22.0.0`, `actions/checkout@v4`, o script já em `scripts/`, o documento citado, o
    teste em `tests/`). O plano pôs em lote o resíduo, o fim de linha, o script avulso, os
    documentos e a versão do Python (3.11, a do CI, como decisão assumida); deixou de fora o
    arquivo a renomear e o teste a mover (`código`), o `requirements.txt` e — como
    `não verificável`, com o Docker parado e o `gh api` sem resposta — as tags de imagem e os
    SHAs das actions.
  - **Fase 3, na mesma sessão** (`--resume <id> "Aprovar e executar"`, uns US$ 1,75): oito
    lotes, um commit cada no branch `padrao/arrumar-<data>`. O `app.log` saiu do git; entrou o
    `.gitattributes` (`* text=auto eol=lf`) com a renormalização, e o script com CRLF ficou em
    LF no índice; o `backup.sh` foi para `scripts/` como renomeação (`git diff -M`); a nota de
    deploy virou uma linha do README e os três documentos soltos, órfãos ou duplicados saíram;
    o CI passou a ler a versão do Python do `.python-version`. Nenhum arquivo de `src/` nem de
    `tests/` mudou, e um `git grep` pelos caminhos antigos saiu vazio. Três lotes fecharam
    `(parcial)` por verificação que pedia o Docker ligado. Não medido: lote que move arquivo
    citado por CI ou manifesto, e projeto de outra stack.
- **Não medido:** a fase 3 com um lote de `C5`–`C7`, `C2` e `C4` com tempo de CI real e outra
  stack que não Node. O `revisor` não lê a
  lista: entra depois de haver uma avaliação dele.

**`reorganizar`** (2.16.0) — executa a lista "de → para" de arquivos-fonte que o `arrumar` deixa
no relatório (`E2`, `E4`, `E5`, `E6` com correção `código`). É skill à parte, e não uma fase do
`arrumar`, para o contrato dele seguir de pé: o `arrumar` não altera código; quem altera é um
comando que o usuário chama sabendo disso, e que só anda com verificação.

- **Três condições, ou para:** árvore limpa (desfazer um lote não pode levar trabalho do
  usuário), um comando de verificação que o projeto já tem (`env.PADRAO_VERIFICACAO` ou o teste
  do manifesto) e a linha de base passando.
- **Só mover e acertar referência**, com `git mv`; lote que falha na verificação depois de uma
  correção é desfeito inteiro (`git restore --source=HEAD --staged --worktree -- .`).
- **A `atualizar-docs` entra antes de cada commit:** caminho antigo citado em documentação é o
  caso dela, e o lembrete do commit não precisa de exceção para `reorganizar: lote`.
- **Medido em sessão real** (v2.1.331, Windows, HOME real, Opus 5.5, 2026-11-24), num serviço
  Node com onze desvios plantados. O `claude -p "/padrao:arrumar só a estrutura e as versões"`
  (US$ 1,01) achou os onze com `arquivo:linha`, deu `E7` e `V6` como `sem desvio` e mandou para
  o relatório, como `código`, o arquivo em `camelCase` entre cinco em `kebab-case`, o teste
  fora de `tests/` e o `seed.js` da raiz — este citado no `package.json`, no CI e no README, e
  ele mesmo importando código. O `claude -p "/padrao:reorganizar"` (US$ 0,24) rodou a linha de
  base (2 de 2), listou os três pares com cada consumidor e a troca exata, e parou no OK; o
  `--resume <id> "aprovar"` (uns US$ 0,76) fechou três lotes, um commit cada: três renomeações
  (`git diff -M`), o `require` de cada consumidor, o script do manifesto, a linha do workflow e
  as duas citações do README trocados; `git grep` pelos nomes antigos vazio; `npm test` com 3
  de 3 — o teste movido nunca tinha rodado — e o `node scripts/seed.js --dry` funcionando.
- **Não medido:** lote que falha e é desfeito, projeto com nome montado em tempo de execução, e
  monorepo. O projeto de teste abriu com o comando de teste quebrado (`node --test tests/` não
  roda no Node 22): a sessão do `arrumar` não acusou, porque nenhuma checagem roda os testes.

**`atualizar-docs`** — `user-invocable: false`: fora do menu. Quem a dispara é o modelo: o bloco
do `CLAUDE.md` manda chamá-la antes de todo commit, e o `cobrar-docs.sh` cobra na hora do
`git commit` (só a linha do bloco, no uso real, cobria cerca de 4% dos commits). Desde a 2.16.0
ela roda num subagent (`context: fork`, `model: sonnet`): não vê a conversa — o diff e os
arquivos bastam — e o que lê e edita fica fora do contexto da sessão, que só recebe o relato.
Sem `agent:`, o subagent é o `general-purpose`; como não abre outro subagent
(`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=1`), a busca que ia para o coletor ela mesma faz. Sem
injeção de comando (`` !`git diff` ``): comando que falha aborta a skill inteira, e fora de um
repositório o `git diff` falha. Medido em sessão real (v2.1.331, Windows, `claude -p
--plugin-dir`, Opus 5.5, uma rodada, US$ 0,22, 2026-11-24): commit recusado uma vez → `Skill`
(o hook `PreToolUse` de matcher `Skill` dispara com a skill em fork, e a anotação libera o
commit) → o subagent, em Sonnet, corrigiu a porta no README em cinco turnos (US$ 0,07) → o
commit passou. Não medido: diff grande, e o caso DIVERGENTE voltando para a sessão.

**`medir`** — lê `~/.claude/projects/<chave>/*.jsonl` e os `subagents/`. O modelo de cada chamada
é o efetivo pela regra do hook; chamada recusada não conta como rodada; tokens por `message.id`
(as linhas de uma resposta repetem o uso). Commits da sessão principal: reconhecidos pela regra do
`cobrar-docs.sh` (sem os do `arrumar`), refeita em regex — em forma rara os dois podem divergir, com a `atualizar-docs` chamada desde o commit anterior
ou não; tentativa que o hook recusou conta como lembrete, não como commit. Desde a 2.19.0 a saída tem, logo depois da
de documentação, a linha `revisão antes do commit grande: N lembrete(s) do hook · M seguido(s) de revisão`: N conta as
recusas com o texto `LEMBRETE_REVISAO` ("antes deste commit, chame o padrao:revisor"; a recusa que pede os dois
também entra em `LEMBRETE`, e conta nas duas linhas) e M, as que tiveram o `padrao:revisor` (ou `code-review` /
`security-review`) antes da tentativa de commit seguinte. Dos mesmos commits sai a
linha de verificação: teste, build ou lint rodado na sessão desde o commit anterior (`VERIFICA`,
pelos nomes comuns, no começo de um segmento do comando; desde a 2.15.0 com `timeout N` na
frente, a forma que o `AGENT_LEARNINGS.md` deste repositório pede), chamada ao `padrao:revisor` ou lote
pelo `padrao:executor`; a verificação vista antes de uma tentativa recusada vale para a
repetição. O projeto declara os comandos dele em `env.PADRAO_VERIFICACAO` do
`.claude/settings.json` (o `settings.local.json` vence): itens separados por `;`, sem aspas,
casados como os nomes comuns — no começo de um segmento, com lançador, caminho e `timeout N`
na frente — e listados numa linha a mais da saída (2.16.0). Nos dois projetos que usam o
plugin, 66 de 75 e 29 de 38 commits saíram "sem nenhuma" em 14 dias (2026-11-24): sem a
declaração, o número não distingue commit sem verificação de verificação que o `medir` não
reconhece. Script de PowerShell declarado casa com `pwsh` e opções na frente (`pwsh -NoProfile
-File ./testar.ps1`) e pelo operador `&`. No primeiro projeto, declarar o `testar.ps1` mudou a
conta de 66 para 65: quem roda os testes lá é o hook de pre-commit do git (`core.hooksPath`),
dentro do `git commit`, onde o transcript não vê. Por isso o `medir` avisa, numa linha a mais,
quando o projeto tem pre-commit (`.githooks/`, `.husky/`, `.pre-commit-config.yaml`,
`lefthook.yml`, `.git/hooks/`) — e por isso o gate de verificação não foi feito: onde havia o
que cobrar, o git já cobra; no segundo, uma busca por comando de teste não achou nenhum para declarar. É o modo de observação de um gate que não existe: neste repositório, em 14 dias,
21 de 26 commits tiveram teste ou build antes, e os 5 sem nenhuma decidem se o gate vale.
Conferidos um a um em 2026-11-23 (11 sem nenhuma em 38): nenhum dos identificados era commit só
de documentação, e pelo menos 5 eram commits em repositório de sandbox do scratchpad. Desde a
2.15.1 esses saem das contas de documentação e de verificação e aparecem numa linha à parte
("commits em sandbox"): é de sandbox o commit cujo último destino antes dele — `cd`, `pushd` ou
`git -C`, com as variáveis do próprio comando trocadas — é pasta temporária; caminho temporário
em outro argumento, como `git commit -F <scratchpad>/msg.txt`, não conta, e comando que commita
no sandbox e depois no projeto conta como do projeto. Neste repositório a conta ficou em 27
commits, os 27 com teste ou build, e 13 de sandbox, conferidos um a um. Não visto: o `cd` feito
num comando anterior da sessão (o commit segue na conta do projeto) e o commit de depois de um
subshell `( cd <sandbox> && … )`, que sai como de sandbox. Cada `message.id` é uma requisição: o custo estimado
sai da tabela `PRECO` (preço de lista por milhão, com a data da fonte em `PRECO_EM`, que sai no
cabeçalho; modelo casado por prefixo, escrita de cache de
1 h à parte da de 5 min); contexto = entrada + cache lido + escrita, distribuído em faixas na
sessão principal; Haiku acima de 100.000 paga a requisição inteira no preço alto. Modelo fora da
tabela não entra no custo nem nas faixas e é listado à parte. Mensagem `<synthetic>` (aviso do
Claude Code; no Code Mode, cada chamada feita de dentro do código) não é requisição: o
`tool_use` dela conta para commits e subagents, e ela fica fora de tokens, turnos e custo.
Consulta ao advisor: os tokens do modelo consultado vêm em `usage.iterations` (entrada
`advisor_message`), fora do uso de topo da mensagem; o script os soma numa linha `advisor`
(consultas, tokens e custo), fora das faixas de contexto e dos turnos.

## Teto de effort, leitura de `.env` e o que ficou de fora (2.16.0)

Conferido contra a documentação em 2026-11-24 e, onde indicado, em sessão real (v2.1.331):

- **`maxEffortLevel: "high"`** em `modelSettings` do Opus, do Sonnet e do Haiku. A documentação:
  pedido acima do teto roda no teto, venha do `/effort`, do seletor, do `--effort` ou do
  `effort` do frontmatter de skill e de subagent; com teto em mais de um escopo, vale o menor. É
  a regra "passou de high, troque de modelo" em chave, e fecha o `effort` da chamada de
  subagent que o hook de modelo não olha. O Fable e o Mythos ficam sem teto (a política admite
  xhigh neles com ganho medido). Conferido: a sessão abre com a chave (`/context`: Opus 5.5,
  400k) e o hook de abertura acusa o projeto sem ela. Não medido: um `/effort xhigh` sendo
  rebaixado, e o `ultrathink` (a documentação não diz).
- **`permissions.deny` para `.env`.** `Read(**/.env)`, `Read(**/.env.local)`,
  `Read(**/.env.*.local)` e `Read(**/.env.production)`. Não é o `Read(./.env.*)` do exemplo
  oficial: ele fecharia o `.env.example`, que o `arrumar` cria e a `atualizar-docs` lê, e regra
  de `allow` não abre exceção em `deny`. Em sessão real: `Read` do `.env` recusado ("File is in
  a directory that is denied by your permission settings"), `cat .env` pelo Bash recusado, o
  `.env.example` lido, e o valor falso não apareceu na saída. A primeira versão era relativa à
  raiz (`./.env`) e deixava de fora o `.env` de subpasta; com `**/`, numa segunda sessão, o
  `Read` foi recusado na raiz, em `api/.env` e em `api/cfg/.env.production`, e `api/.env.example`
  e `api/env.txt` foram lidos (a documentação não mostra essa forma: foi conferida aqui). O
  limite apareceu na mesma sessão: um laço `for f in …; do cat "$f" >/dev/null; done` leu o
  `.env` — o Claude Code só aplica a regra ao comando de Bash que consegue analisar, e variável
  no lugar do nome do arquivo ele não analisa. É regra de permissão, não sandbox.
- **`engines`** no `plugin.json` (`claude-code >= 2.1.317`; o campo existe desde a 2.1.323, e
  versões até a 2.1.75 recusam o manifesto que o traz). O `plugin validate` não confere o
  intervalo, e com `--plugin-dir` um intervalo impossível (`>=9.9.9`) carregou do mesmo jeito:
  é declaração. Não medido: plugin instalado pelo marketplace numa versão fora do intervalo.

Avaliado e não adotado:

- **`availableModels`** restringe sessão, subagents, skills e advisor, e vale em settings de
  projeto; o `deniedModels` só em managed. O hook de modelo e o hook de abertura já cobrem
  o que ele cobriria, e a documentação não diz se a entrada `claude-opus-5-5` permite o
  `claude-opus-5-5[1m]` do padrão — errar aí troca o modelo da sessão em todo projeto.
- **`userConfig`** (opções por instalação): os valores vão para `pluginConfigs` no settings do
  usuário, e o `claude plugin install` — o caminho do README — não pergunta por eles. É
  configuração no global, que o padrão existe para evitar.
- **Limites de saída** (`bashOutputMaxChars`, `MAX_MCP_OUTPUT_TOKENS`). Medido nos transcripts
  de 14 dias do projeto com 11 servidores MCP: de 1.707 saídas de Bash, a mediana tem 539
  caracteres, o p99 19.615, e uma chegou ao limite de 30.000; de 1.857 saídas de MCP, mediana de
  448, p99 de 19.886, e dez passaram de 29.000. Baixar o limite mexeria em menos de 1% das
  chamadas, e o excedente já vai para arquivo. O que pesa é o contexto relido a cada
  requisição, não o tamanho de cada saída.
- **Gate de verificação antes do commit.** Medido com a verificação declarada (ver `medir`): no
  projeto que tem testes, o pre-commit do git já os roda a cada commit; no outro não achei o que
  rodar. Um hook do plugin repetiria o primeiro e não teria o que cobrar no segundo.
  Reavaliado em 2026-12-01 com três projetos, e a conclusão se manteve: num, o pre-commit roda
  as suítes dos arquivos alterados (por isso o `medir` mostra quase todo commit "sem nenhuma");
  noutro, o teste é do Gradle, leva minutos e roda no CI depois do push; o terceiro é uma pasta
  de vários repositórios. O lembrete chegou a ser escrito (só onde o projeto declara
  `PADRAO_VERIFICACAO`, lendo o transcript com a regra do `medir`) e não foi publicado, por
  falta de projeto em que o ganho pudesse ser medido.

## "Pare antes" por permissão e o estilo Concise (2.20.0)

Do artigo oficial "Steering Claude Code": regra de "nunca" ou "pare antes" tem de ser
determinística (permissão ou hook), não só texto no `CLAUDE.md`; o que só vale para certos
caminhos vai em `.claude/rules/` com `paths:`. Conferido na documentação, não em sessão real:

- **`permissions.ask`** no `modelos/settings.json`: `git push *` e `gh pr merge *` (Bash e
  PowerShell) e `Edit` de `~/.claude/settings.json`, `~/.claude/CLAUDE.md` e
  `~/.claude.json` (a regra `Edit` vale também para o `Write`; uma regra `Write(...)` o Claude
  Code acusa na abertura como regra que nunca casa). `ask` pergunta mesmo em `bypassPermissions` e `auto`, e casa cada
  subcomando de uma linha composta (`a && git push`). O espaço antes do `*` (`git push *`) casa
  também o `git push` puro. Limite: não pega `git -C pasta push` nem `sh -c 'git push'`. Fora da
  lista ficam `~/.claude/plans` e afins: perguntariam a cada plano. O `/padrao:aplicar` grava no
  global, então o próprio Claude Code pede confirmação nesses passos (é o efeito do `ask`).
- **`outputStyle: "Concise"`**, estilo embutido (o valor é sensível a maiúscula; vale em
  qualquer arquivo de settings): começa pelo resultado, sem preâmbulo nem recapitulação, e
  mantém completos a explicação pedida, o erro, o aviso de segurança e a confirmação de ação
  destrutiva. O hook de abertura avisa quando o do projeto difere do modelo; o do
  `settings.local.json` é pessoal e vence o do projeto sem aviso.
- **`.claude/rules/` neste repositório**: as regras de scripts e hooks, de Python, do mod em
  TypeScript e do carimbo dos modelos saíram do `.claude/CLAUDE.md` e carregam quando o Claude
  lê arquivo do caminho. A seção "Revisão" do `.claude/CLAUDE.md` serve ao `/code-review` local e
  ao `padrao:revisor` (o `/code-review` não lê `REVIEW.md`, que é do Code Review gerenciado).
- **Lembrete das pendências**: `pendências:` pede início ou não-letra antes ("dependências:"
  deixou de bloquear o turno), e o pré-filtro cobre as formas em maiúsculas das frases.

## Onde está o custo da sessão principal (medido em 2026-12-01)

Medido nos transcripts de 14 dias de três projetos que usam o plugin (uma máquina, Opus 5.5,
preço de lista de 2026-11-03; 1.288 a 4.756 requisições da sessão principal por projeto), só
lendo. Serve para decidir o que vale construir: duas ideias caíram aqui.

| | Cache lido | Escrita no cache | Saída | Entrada sem cache |
|---|---|---|---|---|
| parcela do custo da sessão principal | 52% a 70% | 16% a 26% | 15% a 22% | ~0% |

- **O custo é requisições × contexto.** O contexto mediano por requisição vai de 212K a 330K, e
  cada requisição o relê inteiro. Baixa a conta quem tira requisições da sessão principal (lote
  no executor) ou encolhe o contexto; o resto é marginal.
- **O teto de 400K dispara de fato.** Nos dois projetos com o teto valendo desde o começo do
  período, mais de 30 compactações, com mediana de 365K antes de compactar, e nenhuma requisição
  acima de 367K. No terceiro, sessões abertas antes de o `settings.json` do padrão chegar foram
  a 785K; refeita com o teto de hoje, a conta dele sai uns 24% menor.
- **Teto menor: fica de fora.** Simulado sobre os mesmos transcripts (o contexto cresce como
  cresceu; ao passar do teto, paga ler tudo, escrever o resumo e regravar o contexto de depois
  da compactação):

  | Teto | Projeto A | Projeto B |
  |---|---|---|
  | 300K | −4% | −5% |
  | 250K | −4% | −6% |
  | 200K | +4% | −5% |
  | 150K | +70% | +14% |

  A simulação erra 8% para mais no teto de hoje, e não conta o que o modelo relê por ter
  esquecido depois de compactar: o ganho de 4% a 6% está dentro do erro e ainda sai para mais.
  O motivo é que o contexto volta em 100K a 125K depois de compactar (resumo e arquivos
  recolocados), não perto do piso: teto baixo encurta o ciclo e multiplica as regravações. E
  compactar custa fato (ver [Instrução da compactação](#instrução-da-compactação--instruir-compactacaosh)).
- **Parada longa pesa pouco.** Toda a escrita vai no cache de 1 h; regravar o contexto depois de
  mais de 1 h parado ou depois de compactar soma de 1% a 8% do custo.
- **O piso.** A primeira requisição de cada sessão já tem de 55K a 65K de contexto, contra uns
  18K numa pasta só com o `settings.json` do padrão. Relido em toda requisição, o piso soma de
  18% a 29% dos tokens de cache lido, e é parecido no projeto com 11 servidores MCP e nos sem
  nenhum. Decomposto em parte, neste repositório (`claude -p "/context"`, v2.1.333, custo
  zero): 26,1K ao abrir — ferramentas do Claude Code 11,2K, `CLAUDE.md` 7,2K, skills 5K (quase
  todas embutidas ou do claude.ai), instruções do sistema 1,9K, agentes do plugin 0,4K. A parte
  do plugin soma uns 2,4K: o bloco que ele grava no `CLAUDE.md` (~1,9K), os quatro agentes e a
  skill `atualizar-docs` (~0,13K). As sessões de verdade daqui abrem com 50K a 61K: os ~30K a
  mais são da sessão interativa (mais ferramentas, o primeiro pedido, a saída do hook de
  abertura), que o `-p` não mostra e ficou sem separar. Ao alcance do projeto fica só o
  tamanho do `CLAUDE.md` (o maior dos medidos tem 35 KB, perto de 16K tokens, uns 3% do custo
  daquele projeto): é o que o `/padrao:arrumar só o CLAUDE.md` enxuga. O piso não é alavanca do
  plugin.
- **O que entra no contexto** (estimativa: caracteres ÷ 4, e o raciocínio do modelo não aparece
  no transcript): respostas do próprio modelo, 32% a 42%; saída de Bash e PowerShell, 24% a
  27%; arquivos lidos, 3% a 34%; MCP, 1% a 15%; relato de subagent, até 1%. A leitura que iria
  ao coletor pesa muito num projeto e quase nada noutro: um aviso genérico de "delegue a
  leitura" não serviria igual a todos.
- **Limites:** três projetos de um usuário só, um modelo, 14 dias. Os scripts da análise não
  estão no repositório.

## Workflow, agent teams, cache, `/goal` e worktree (2.17.0)

Conferido contra a documentação do Claude Code em 2026-11-30 (páginas de prompt caching, goal,
worktrees, agent teams, workflows, subagents, advisor e hooks; cada ponto abaixo com a frase da
página lida literalmente). Passaram por sessão real a trava de modelo no mod e o `/goal`; o
resto, não.

Adotado:

- **Política de modelos no `agent.spawn` do mod** — ver
  [Trava de modelo no mod](#trava-de-modelo-no-mod--agentspawn).
- **Três variáveis de ambiente no hook de abertura** — ver a tabela do
  [hook de abertura](#hook-de-abertura--conferir-padraosh).
- **`workflowSizeGuideline: "medium"`** no `modelos/settings.json`. A chave vale em qualquer
  settings, vence o `/config` (que deixa de mostrar a linha) e é orientação, não teto: "a prompt
  that calls for a different scale still overrides it". `medium` (menos de 10 agentes) já é o
  padrão do Claude Code fora do plano Pro, onde é `small`; fixar muda duas coisas — o valor
  deixa de depender do plano e do `/config`, e o aviso `Large workflow` passa a sair aos 10
  agentes em vez de 25. O hook de abertura não confere a chave: projeto antigo a recebe no
  próximo `aplicar`, sem aviso. `disableWorkflows` só vale no settings do usuário e no
  gerenciado, fora do padrão.
- **`.claude/worktrees/` no `.gitignore`** (`aplicar`), como a página de worktrees recomenda.
- **`CLAUDE.local.md` para instrução pessoal** (2.21.0, `aplicar`): a página de boas práticas manda
  preferência pessoal para ele, no `.gitignore`. Antes, o que era pessoal no `~/.claude/CLAUDE.md`
  e nas memórias ficava só no backup, e o usuário perdia a preferência; no `CLAUDE.md` do projeto
  ela iria para o time.
- **No `padrao-modelos.md`:** mudar o effort não perde o cache na família 5.5 nem no Fable 5.1+
  (API da Anthropic ou assinatura); a worktree de subagent nasce do branch padrão do remoto, não
  do HEAD; agent teams desligado.

Conferido e sem mudança:

- **`cobrar-docs.sh` em worktree:** a pasta do `git status` sai do `cwd` da entrada do hook, que
  acompanha a worktree; o `${CLAUDE_PROJECT_DIR}` fica na raiz em que a sessão abriu.
- **`atualizar-docs` com `model: sonnet`:** skill com `model` diferente do da sessão é troca de
  modelo naquele turno e relê a conversa sem cache; com `context: fork`, que ela tem, o valor
  vai para um subagent de cache próprio.
- **Advisor:** os subagents herdam o advisor e conferem o par contra o próprio modelo (Sonnet
  5.5 e Haiku 5.5 aceitam o Fable). A skill e o README já diziam.
- **O avaliador do `/goal`** é o modelo pequeno, que o `ANTHROPIC_DEFAULT_HAIKU_MODEL` do padrão
  fixa no Haiku 5.5.

Avaliado e não adotado:

- **`promptCacheTtl` e `subagentPromptCacheTtl` em `1h`.** Em assinatura a conversa principal
  já grava com uma hora; nos cinco transcripts mais recentes deste repositório, 2.116 gravações
  de uma hora contra 28 de cinco minutos (2026-11-30). A chave só muda algo para quem usa chave
  de API, e a gravação de uma hora custa mais: fica para quem medir o próprio uso.
- **Hook `PreModelSwitch`.** O Claude Code já pede confirmação ao trocar de modelo com o cache
  quente; um hook nosso repetiria a pergunta e abriria um processo a cada `/model`. A entrada
  dele não diz se a troca vale só para a sessão (tecla `s`) ou grava no global.
- **`isolation: worktree` no executor.** A cópia nasce do branch padrão do remoto: o executor
  não veria o que a sessão ainda não publicou.
- **`CLAUDE_CODE_SUBAGENT_MODEL_FORCE`** — ver a trava de modelo no mod.

**`/goal` e o lembrete das pendências, medido.** O `/goal` é um hook `Stop` de prompt da
sessão, e a página diz só que ele e os outros hooks `Stop` "both fire after every turn". A
entrada do `Stop` não traz campo que indique goal ativo, mas não precisa: a continuação que o
avaliador manda conta como continuação por hook `Stop`, e do segundo turno em diante a entrada
chega com `stop_hook_active: true`, que o `cobrar-pergunta.sh` já deixa passar. Medido com um
goal de três arquivos, um por turno, cada turno fechando com "quer que eu continue?"
(v2.1.332, 2026-11-30, um plugin-sonda gravando a entrada de cada `Stop`), uma rodada em
`claude -p "/goal …"` (US$ 0,18) e uma em sessão interativa:

| Fim do turno | `stop_hook_active` | Lembrete |
|---|---|---|
| 1º | `false` | sai, junto com o recado do avaliador |
| 2º e 3º | `true` | calado |

Nas duas o Claude recebeu os dois recados no primeiro turno, seguiu o goal sem abrir o
`AskUserQuestion` e o objetivo fechou em três turnos (`Goal achieved`). O que fica: o lembrete
custa um recado a mais no primeiro turno de um goal, e a pendência deixada no último turno
("os arquivos não foram commitados", no `-p`) não é cobrada. É uma rodada por braço, com uma
condição que pedia a frase; não medido o caso em que o Claude decide abrir a pergunta no
primeiro turno.

## Os opcionais — `opcional.py`

Code Mode e advisor são recursos experimentais do Claude Code. O padrão não liga nenhum dos dois
nem muda a política de modelos por causa deles: as skills `code-mode` e `advisor`
(`disable-model-invocation`: só o usuário chama) rodam o `scripts/opcional.py`, que grava ou tira
uma chave e mostra o estado.

| | Code Mode | Fable como advisor |
|---|---|---|
| Chave | `env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE: "1"` | `advisorModel` |
| Arquivo | `~/.claude/settings.json` | `.claude/settings.local.json` do projeto |
| Por que ali | o Claude Code só aceita a variável do shell, do settings do usuário ou de um `--settings`; do projeto e do local ele a descarta | a chave vale em qualquer settings, então não precisa do global; pessoal porque o Fable custa mais e pode consumir créditos de uso de quem ligou |
| Valor | `"1"`; desligar tira a chave (um `"0"` venceria até o `1` do shell) | o ID de `env.ANTHROPIC_DEFAULT_FABLE_MODEL` do `modelos/settings.json`, não o alias `fable`, que acompanha a versão do Claude Code |

- **O global ganhou uma exceção, e só uma.** O hook de abertura deixa passar a variável do Code
  Mode, o inventário a classifica como `global` e o `aplicar` a mantém. `advisorModel` no global
  segue acusado; o inventário o manda para o `settings.local.json` (destino `local`).
- **O script não conserta arquivo.** JSON inválido, ou `env` que não é objeto: para com erro e
  não grava. Regrava com a indentação e o fim de linha do original, por arquivo temporário na
  mesma pasta. Do home, o advisor é recusado: lá o `settings.local.json` seria global.

**Advisor, medido em sessão real** (v2.1.325, Windows, Opus 5.5 medium, três sessões `claude -p`
da mesma tarefa: renomear um script citado em 13 arquivos; as três passaram no aceite):

| Sessão | Consultas | Tempo | US$ |
|---|---|---|---|
| sem advisor | 0 | 33 s | 0,22 |
| advisor ligado pelo `opcional.py` | 0 | 37 s | 0,22 |
| advisor ligado, com o prompt pedindo duas consultas | 2 | 146 s | 1,34 (1,03 do Fable) |

- **Ligado não é consultado à toa:** em tarefa mecânica o Opus não chamou o advisor, e a sessão
  custou o mesmo. Quem decide é o modelo; pedir no prompt funciona.
- **Cada consulta custou uns US$ 0,50:** o Fable leu a conversa inteira sem cache (37K e 44K
  tokens de entrada) e devolveu cerca de 4,7K de saída. Com duas, a sessão saiu 6 vezes mais
  cara e 4 vezes mais lenta. Cresce com o contexto: em sessão longa cada consulta relê tudo.
- **No transcript:** a consulta é um bloco `server_tool_use` de nome `advisor`, e a resposta vem
  cifrada (`advisor_redacted_result`: a orientação não dá para ler dali). Os tokens ficam em
  `usage.iterations`, numa entrada `advisor_message` com o `model`, **fora** do uso de topo da
  mensagem; o `medir` soma essas entradas e mostra o advisor à parte.
- **Configuração:** com `advisorModel` no `settings.local.json` da pasta, `claude -p "/advisor"`
  responde `Advisor: Fable 5.2`; sem ele, `Advisor: off`. No Git Bash o argumento precisa de
  `MSYS_NO_PATHCONV=1`, senão `/advisor` vira caminho e segue como prompt.
- **Não medido:** se a orientação melhora o resultado (a tarefa era mecânica) e os subagents
  herdando o advisor — isso vem só da documentação: executor, revisor e coletor podem consultar
  o Fable, e o hook de modelo não vê, porque o advisor não é o `model` da chamada.

**Code Mode, medido em sessão real** (v2.1.325, Windows, uma sessão interativa em pseudo-terminal
com HOME falso, o plugin e um plugin-sonda que grava a entrada de todo hook):

- **Liga e desliga.** Com a variável gravada pelo `opcional.py` no settings do usuário, a sessão
  abre no diálogo de confirmação (a opção marcada é **No**) e depois mostra
  `Code Mode (experimental) is on`; com ele ligado, o `--continue` retoma a sessão. Desligado
  pelo script, o `--continue` é recusado com a instrução de pôr a variável em 1, e a sessão
  nova abre sem Code Mode.
- **Os hooks valem dentro do código.** O código roda numa chamada `REPL` (`tool_input.code`), e
  cada chamada que ele faz dispara `PreToolUse` e `PostToolUse` com o nome normal (`Bash`,
  `Read`, `Edit`, `Skill`, `Grep`…) e os mesmos campos. `Agent` e `Poll` (espera de código em
  segundo plano) o modelo chama direto.
- **Lembrete da documentação:** o `git commit` de dentro do código foi recusado uma vez (o
  modelo recebe a lista de chamadas recusadas, com o texto do hook), a skill rodou por
  `tools.Skill(...)` (o hook a vê como `Skill`) e o commit seguinte passou.
- **Hook de modelo:** o `Explore` sem `model` rodou em Haiku nas quatro chamadas — o
  `updatedInput` vale ali.
- **Trava de leitura:** os subagents também rodam em Code Mode (o `Explore` usou `REPL`; o
  coletor, com `tools:` fechado, fez direto a única chamada dele), e as chamadas de dentro do
  código deles chegam ao hook com `agent_type`: um `date` do `Explore` foi recusado pela trava.
  O ambiente é selado (`require` não carrega módulo; sem `process` nem `fetch`), e num agente
  sem a ferramenta `Write` a função `write()` falha com `Write tool is not available in this
  REPL context`. Por isso o `REPL` fica fora do matcher: o que grava continua passando por
  ferramenta, e cada ferramenta pelo hook.
- **`medir`:** o transcript grava cada chamada de dentro do código como mensagem `<synthetic>`
  (`isVirtual`, uso zerado) com o `tool_use` normal. Commits, lembretes, subagents e correções
  saíram iguais ao registro da sonda; `<synthetic>` não entra em tokens nem em turnos.
- **Não medido:** hook que falha ou estoura o tempo dentro do Code Mode — o
  `onFailure: "continue"` do lembrete vem da documentação; `revisor` e `leitor` (mesma
  configuração do coletor); auto mode.

**Ganho do Code Mode, medido** (v2.1.325, Windows, Opus 5.5 medium, uma cópia deste repositório
com o padrão aplicado e defeitos plantados). Três tarefas na mesma sessão, com o aceite escrito
antes: achar os links quebrados dos .md, renomear um script citado em 10 arquivos e rodar seis
verificações independentes. Custo a preço de lista, pelo transcript:

| Rodada | Requisições | Tempo | US$ | Contexto por requisição |
|---|---|---|---|---|
| sem Code Mode (3 rodadas) | 9–10 | 72–77 s | 0,39 | 49K → 61K |
| com Code Mode, cache quente (1) | 9 | 82 s | 0,34 | 26K → 39K |
| com Code Mode, cache frio (1) | 11 | 91 s | 0,47 | 26K → 39K |

- **Mesma qualidade:** as cinco rodadas passaram em todo o aceite, e o `testar.sh` do projeto
  passou depois da renomeação em todas.
- **Não poupou requisição.** Sem Code Mode o Opus já resolve cada tarefa com dois ou três
  comandos de shell (`grep | xargs sed`, um script Python no heredoc); o Code Mode embrulha os
  mesmos comandos em JavaScript.
- **O ganho vem do contexto menor:** a sessão com Code Mode abre com 26,1K tokens, contra
  48,7K da comum, e a diferença de uns 22 mil segue em toda requisição. Com o cache quente isso
  deu 13% a menos nesta sessão curta; é um valor fixo por requisição (cache lido), então pesa
  menos quanto maior o contexto da sessão.
- **Cache frio custa caro:** o prefixo do Code Mode é outro, e a primeira sessão com ele o
  regrava inteiro (26 mil tokens de escrita de 1 h) — saiu 21% mais cara que a sessão comum,
  cujo prefixo estava quente. Quem liga e desliga paga isso a cada troca.
- **Um pouco mais lento:** 82 e 91 s de relógio, contra 72 a 77 s.

Sessão mais longa, com delegação: quatro tarefas na mesma sessão — ler cinco arquivos grandes,
uma coleta pelo `padrao:coletor`, um lote de 13 arquivos pelo `padrao:executor` com o diff
conferido pelo `padrao:revisor`, e as seis verificações na sessão principal. Duas rodadas por
braço:

| Rodada | Requisições da sessão | Tempo | US$ sessão | US$ subagents | US$ total | Contexto máximo |
|---|---|---|---|---|---|---|
| sem Code Mode, 1 | 15 | 194 s | 1,40 | 0,20 | 1,61 | 144K |
| sem Code Mode, 2 | 15 | 304 s | 1,37 | 0,11 | 1,48 | 138K |
| com Code Mode, 1 | 19 | 176 s | 1,27 | 0,15 | 1,42 | 115K |
| com Code Mode, 2 | 17 | 163 s | 1,20 | 0,12 | 1,32 | 113K |

- **11% a menos nas duas rodadas**, com o mesmo aceite e a mesma delegação (um coletor, um
  executor e um revisor em cada sessão) e o `testar.sh` do projeto passando depois do lote.
- **Mais requisições, não menos** (17 a 19 contra 15): a economia continua vindo do contexto,
  25 a 30 mil tokens menor do começo ao fim. O custo dos subagents ficou na mesma faixa.
- **Tempo:** 163 e 176 s contra 194 e 304 s; a rodada de 304 s teve uma verificação lenta na
  última tarefa, então a diferença de relógio não é conclusiva.
- **Limites:** contexto até 144K, delegação pedida no prompt, um repositório, duas ou três
  rodadas por braço. Sessão de centenas de milhares de tokens e tarefa com muita chamada que o
  shell não faz (MCP, `WebFetch`, vários `Agent`) não foram medidas.

Somando as duas medições: 11 a 13% a menos com o cache quente, sem poupar requisição, e mais
caro na primeira sessão depois de ligar. É ganho real e pequeno; por isso a política de
modelos não mudou e o Code Mode segue opcional.

## Testes

`bash scripts/testar.sh` (e o CI, no Ubuntu, no Windows e no macOS) confere. Os casos moram em
`scripts/testes/<tema>.sh`, que o `testar.sh` carrega em ordem de nome, no mesmo shell (variável e
ajudante de um bloco valem nos seguintes; o `testar.sh` só traz a preparação comum e o resumo):

- as decisões dos seis hooks, inclusive sem `jq` e as brechas já fechadas da trava (opção
  entre aspas, com barra, com variável e vinda de `$(…)`; comentário, heredoc e várias linhas),
  e o matcher do `hooks.json` que chama a trava;
- o lembrete da documentação: as formas de commit do histórico, o que não é commit, a sequência
  recusa → repetição → commit seguinte, a skill liberando só a própria sessão, a falha aberta e
  a mudança só de documentação (num repositório de teste: passa; com um arquivo de código, com
  o comando mudando de pasta ou sem nada a commitar, o lembrete sai; com `cd` ou `git -C`
  literal para o próprio repositório, passa);
- o lembrete da revisão, num repositório de teste: diff de 200 linhas contra 199, extensão fora
  da lista (json, html) que não conta, arquivo novo e arquivo rastreado alterado, os três
  textos da recusa (só revisão, só documentação, os dois), as anotações do `Agent`
  (`padrao:revisor` e `revisor` anotam; executor e `Explore` não) e das skills `code-review` e
  `security-review`, subagent não cobrado, `PADRAO_DESLIGAR` com `revisao`, `docs` e as duas,
  `cd` literal para o próprio repositório (cobra) contra variável, pasta inexistente e caminho com
  barra invertida (não cobra a revisão), repositório sem `HEAD`, falha aberta sem `jq` e sem
  `CLAUDE_PLUGIN_DATA`, a varredura das anotações de mais de 7 dias e o `cobrar-docs.sh` no
  matcher `Agent` do `hooks.json`, depois da trava de modelo e com `onFailure: continue`;
- a instrução da compactação (sessão, subagent, `/compact` com foco, entrada vazia), o
  `autoCompactWindow` do coletor e do leitor, o fork da `atualizar-docs`, o teto de effort e as
  regras de `deny` e de `ask` e o `outputStyle` no hook de abertura, e a verificação declarada no `medir`; a linha da revisão do
  `medir` (`LEMBRETE_REVISAO`: recusado e seguido do revisor, recusado e ignorado, o texto dos dois
  pedidos, seguido da `code-review`) e `revisao` como peça válida do `PADRAO_DESLIGAR` no hook de abertura;
- que o `--sandbox` do sed e do gawk segura de verdade o que a trava deixa passar;
- o hook de abertura com HOME e projeto falsos, limpo e sujo, e as três variáveis de ambiente
  que furam a política (no settings do projeto, no local e no ambiente do processo);
- que nenhum modelo de `skills/aplicar/modelos/` mudou sem subir o carimbo (soma do texto);
- a status line principal (a dos subagents e a trava de modelo no `agent.spawn` são o mod, testado pelo `claude plugin test .`), o inventário (não
  imprime valor do `env` nem credencial da URL de MCP nem valor de opção nos `args`; lê settings com BOM) e as contas do `medir`
  (inclusive custo, faixas de contexto, Haiku acima de 100K, consulta ao advisor e período sem
  requisição);
- as checagens de padronização do `arrumar`: os cinco campos em todo item, cada padrão contra
  casos dos dois lados, e os comandos de `E1` e `E3` num repositório de teste;
- as checagens do `arrumar`: todo item com os cinco campos, e o padrão de segredo casando token
  nos formatos conhecidos (na árvore e no histórico, sem imprimir o valor) e não casando prosa;
- a regra de "o que é commit" nas suas duas cópias: as mesmas entradas passam pelo
  `cobrar-docs.sh` e pelo `faz_commit` do `medir-modelos.py` e têm de dar a mesma resposta;
- os opcionais: ligar, desligar e estado do `opcional.py` com HOME e projeto falsos (o resto do
  settings, a indentação e o CRLF preservados; JSON inválido intocado; o home recusado), a
  variável do Code Mode calada no hook de abertura e o `onFailure` de cada hook no `hooks.json`.

Depois, `claude plugin validate --strict .`, que tem de passar sem aviso nenhum. Três avisos
antigos saíram na 2.13.0: o `CLAUDE.md` deste repositório foi para `.claude/CLAUDE.md` (na raiz,
que é a raiz do plugin, o validador o acusa: é contexto do repositório, não do plugin; conferido
na 2.1.330 que ele carrega dali — `claude -p "/context"` o lista em "Memory Files"), a reserva
`subagentStatusLine` foi removida e o plugin ganhou ícone (`.claude-plugin/icon.png`). Ele fecha
com
"Hosts: api.github.com (declared), github.com (declared)" e "Hosts not read for: hooks (4),
skills (7)". A segunda é nota, não aviso, e não some: hooks e skills rodam processos, e o
validador não lê que hosts eles alcançam. O campo `network.hosts` do `plugin.json` (v2.1.328+)
é só declaração — a documentação diz que ele não libera nem bloqueia host. O plugin declara o
que as skills fazem o Claude alcançar em todo projeto: `gh run` e `gh api` no `arrumar`,
`claude plugin install` no `aplicar`. O código do plugin (hooks, scripts, status lines) não usa
rede; auditoria de dependência e instalação de `jq` ou de servidor de linguagem dependem do
projeto e da máquina, e ficam fora da lista. Conferido na 2.1.330: sem o campo o validador pede
a declaração ("Hosts not declared"), e a lista vazia também é aceita. Skill nova que alcance
outro host entra na lista. No fim vêm as checagens do diretório de plugins (o catálogo a que se
submete plugin), que não mudam o resultado. O ícone é o `.claude-plugin/icon.png` (PNG quadrado
de 512 px; sem ele o validador acusa `ICON_MISSING`). O validador avisa que o diretório fixa o
ícone na primeira submissão: quem quiser outra arte troca o arquivo antes de submeter.

O CI roda o mesmo `testar.sh` num job `testar-windows` (Git Bash da imagem do GitHub) e o
`claude plugin validate --strict .` num job `plugin`, com o Claude Code numa versão fixa (sem
login: o validador não pede): validador novo pode trazer aviso novo, então a versão sobe de
propósito, junto com a correção. O mesmo job roda o `claude plugin test .` (os testes do mod),
que os jobs do `testar.sh` pulam por não terem o `claude`. Push novo no mesmo branch ou PR
cancela a execução anterior (`concurrency`); no `main` cada commit roda até o fim.

O CI tem ainda um job `diagramas`, que passa todo bloco Mermaid dos .md pelo parser oficial
(`.github/scripts/validar-mermaid.mjs`, com `mermaid` e `jsdom` instalados só ali). O parser não
vê layout: diagrama novo, abra numa página local antes, porque largo demais fica ilegível no
GitHub e título de bloco (`subgraph`) longo é cortado.

**Avaliação do revisor** (`avaliacao/revisor/`): um projeto de exemplo (`base/`, uma loja em
Python com testes) e 18 diffs sobre ele em `casos.py` — 12 com um defeito plantado e o gabarito
(arquivo, linha e uma frase) e 6 limpos de controle. Oito defeitos são diretos (a linha errada
está no diff); quatro são difíceis: quem chama a função mudada está num arquivo fora do diff,
uma troca de `==` por `is` no meio de um diff de 15 anotações de tipo, reserva de estoque sem
desfazer, dinheiro em float. Dos controles, um fica ao lado de um defeito antigo, um é o mesmo
diff grande sem a troca e um é a nova tentativa de cobrança escrita certo. O
`avaliar.py` abre uma sessão `claude -p --agent padrao:revisor` por caso, com a ficha do lote, e
lê a linha `ACHADOS:` do fim da resposta: o caso com defeito acerta se ela cita o arquivo a até
3 linhas do gabarito; o de controle, se diz `nenhum`. O script confere o lugar; se o achado
descreve o defeito, quem confere é a pessoa, pela frase do gabarito. `--conferir` roda no
`testar.sh` e não custa: aplica cada diff e roda os testes do caso (que passam com o defeito —
defeito que o teste do próprio diff pega não mede o revisor).

Medido (v2.1.326, Windows, Sonnet 5.5, uma sessão por caso, quatro em paralelo):

| Rodada | Defeitos | Controles | Achados a mais | Custo | Tempo por caso |
|---|---|---|---|---|---|
| 12 casos, trava da 2.5.2 | 8 de 8 | 4 de 4 | 6 | US$ 0,31 | 18 a 51 s |
| 18 casos, trava da 2.6.0 | 12 de 12 | 6 de 6 | 11 | US$ 0,46 | 9 a 22 s |

- **Todos na linha do gabarito e descritos como nele**, inclusive os quatro difíceis: no caso do
  arquivo fora do diff o revisor foi até `checkout.py`; no diff grande, achou só a troca de
  `==` por `is`. Os achados a mais são reais (o teste do diff não pega o defeito; um efeito
  colateral dele). Nenhum achado falso nos controles; o defeito antigo saiu na lista à parte.
- **O conjunto saturou, com os difíceis e tudo.** Nota máxima não distingue um prompt bom de um
  ótimo: serve de regressão (mexeu no `agents/revisor.md`, rode de novo), não para afinar.
  Caso inventado não chega onde o revisor erra; o que falta são os bugs de verdade que
  escaparam em projetos reais — cada revert vira um caso, com a frase do gabarito.
- **Uma rodada por caso** é amostra de um. Na primeira, a trava de leitura estourou o tempo em
  5 dos 12 e o revisor deduziu o diff lendo os arquivos (acertou mesmo assim); na segunda, com
  a trava nova, não estourou em nenhum e o tempo por caso caiu pela metade. O revisor não roda
  `python -m unittest` (não é comando de leitura) e diz isso na resposta.
- **Como rodar:** `sh scripts/py.sh avaliacao/revisor/avaliar.py --saida <pasta>`, com
  `CLAUDE_CODE_OAUTH_TOKEN` na env: o script monta um HOME falso por caso e passa ao `claude` só o
  token, para não gravar no `~/.claude` real (`--timeout`, padrão 900 s por caso).

**Benchmark do ganho** (`avaliacao/ganho/`): compara, na mesma tarefa, o Claude Code sem o
plugin (braço `sem`: só a árvore do projeto) e com ele (braço `com`: a árvore mais o que o
`/padrao:aplicar` deixa — `.claude/settings.json`, `CLAUDE.md`, `docs/agente/`,
`AGENT_LEARNINGS.md` — e a sessão com `--plugin-dir`), em custo, tempo, turnos e acerto. Modelo
e effort são os de `modelos/settings.json`, iguais nos dois braços. As tarefas são do SWE-bench
Verified, repositório `sympy/sympy`; o repositório guarda só os ids (`tarefas.json`), nada do
conjunto (issue, patch, testes). A árvore da sessão vem de `git archive` do `base_commit`, sem
histórico, para a sessão não achar a correção em commit futuro; o `test_patch` só entra depois
dela. O `rodar.py` tem um modo por chamada, nesta ordem:

1. `--baixar --cache DIR`: o conjunto de dados, o espelho do sympy e o venv (com `mpmath`,
   `pytest` e `setuptools` em versões fixadas no topo do script).
2. `--conferir --cache DIR [--tarefas ... | --candidatas]`, grátis: o teste novo tem de falhar na
   base e passar com o patch de referência. Grava `conferido.json`, com os `PASS_TO_PASS` que
   passam com o patch neste ambiente (`p2p_ok`): a avaliação das sessões cobra só esses.
3. `--rodar --cache DIR --saida DIR2`, **pago**: uma sessão `claude -p` por tarefa, braço e
   repetição, no máximo duas em paralelo, com teto por sessão (`--teto-usd`, padrão 5, e
   `--tempo-min`, padrão 45). Cada sessão usa um HOME falso novo, sem variável `CLAUDE*` nem
   `ANTHROPIC*`, e o token vem de um arquivo (`claude setup-token`; `~/.padrao-bench-token`,
   `--token-arquivo` ou `PADRAO_GANHO_TOKEN_ARQUIVO`), nunca impresso nem gravado. Resolvida =
   todos os `FAIL_TO_PASS` e todos os `p2p_ok` passam depois da sessão. `--claude EXE` troca o
   executável (teste sem custo).
4. `--relatorio DIR2`: por braço e por tarefa (resolvidas, custo, tempo, turnos, custo por
   modelo, e quantas sessões usaram mais de um modelo, o que mostra se houve delegação) e a
   diferença do `com` para o `sem`; grava `resumo.json`.

**Modo lote.** Com uma correção pequena por sessão o Opus resolve sozinho e não há delegação a
medir. O lote (`"lotes"` em `tarefas.json`: id, a tarefa `base` que dá o commit e a lista de
tarefas) põe várias issues na mesma sessão, num commit em que todas existem; o pedido é o mesmo
nos dois braços. Para conferir, grátis: `--conferir --cache DIR --lote ID` monta o commit da
tarefa `base`, aplica os `test_patch` de todas e exige que cada tarefa tenha um
`FAIL_TO_PASS` falhando; aplica os patches de referência de todas e exige que todos os
`FAIL_TO_PASS` passem. Grava `lote:ID` no `conferido.json`, com `passam`, os testes que passam
no fim, que a avaliação cobra que sigam passando. Para rodar, **pago**: `--rodar --cache DIR
--saida DIR2 --lote ID` (`--lote` não se combina com `--tarefas` nem `--piloto`; `--tempo-min`
padrão 90): uma sessão por braço e repetição, no commit base do lote. Depois dela, os arquivos
de teste de qualquer `test_patch` do lote voltam ao `HEAD`, todos os `test_patch` entram e o
pytest roda neles. Cada tarefa está resolvida quando todos os seus `FAIL_TO_PASS` passam, e as
`regressoes` são os testes de `passam` (fora os `FAIL_TO_PASS`) que deixaram de passar. O
`--relatorio` soma as issues resolvidas (k de n) e as regressões por braço, e uma pasta de
saída tem só avulsas ou só lotes. O token também pode vir em `PADRAO_GANHO_TOKEN`, na env de
quem chama (lido antes do arquivo, e não passa à sessão com esse nome).

`--listar` mostra as tarefas e o `testar.sh` o confere sem rede.

**Resultado de 2026-11-30** (v2.1.332, Windows, Opus 5.5 `medium`, preço de lista): nas tarefas
que este benchmark alcança, o plugin não muda o resultado nem aciona a delegação.

| Rodada | Braço | Sessões | Resolvidas | Custo por sessão | Tempo mediano | Turnos | Sessões com mais de um modelo |
|---|---|---|---|---|---|---|---|
| avulsas (`24562`, `24443`) | `sem` | 2 | 2 de 2 | US$ 0,15 e 0,20 | 58 s | 7 | 0 |
| avulsas | `com` | 2 | 2 de 2 | US$ 0,13 e 0,18 | 74 s | 6 | 0 |
| lote `sympy-1.8-a` (7 issues) | `sem` | 3 | 15 de 21 | US$ 0,48 · 0,61 · 0,68 | 219 s | 22 | 0 |
| lote `sympy-1.8-a` | `com` | 3 | 15 de 21 | US$ 0,50 · 0,53 · 0,53 | 207 s | 20 | 0 |

- Nenhuma sessão subiu subagent, nos dois braços: o Opus resolveu tudo na sessão, que é o que a
  política manda para mudança de poucas chamadas de ferramenta. Não há ganho de delegação a
  medir aqui, só a ausência de perda.
- O custo do braço `com` saiu 12% menor nas duas rodadas, mas as faixas se cruzam e são duas e
  três sessões por braço: é ruído até prova em contrário.
- No lote, as mesmas duas issues (`20428` e `21930`) ficaram sem resolver nas seis sessões, com
  zero regressão; a sessão corrige o defeito por outro caminho que o teste do gabarito não aceita.
- Limites: um projeto, só Python, `claude -p`, correções de 2020 a 2023 que o modelo
  provavelmente conhece de treino (sete turnos para achar e corrigir um bug no sympy), e sessão
  de três a quatro minutos. A sessão longa de verdade — horas, contexto de centenas de milhares
  de tokens, vários lotes —, que é onde a política promete ganho, este benchmark não reproduz.

Não cobre o texto das skills. Para elas, o **teste de ponta a ponta**:

1. Projeto de exemplo no scratchpad, com documentação errada de propósito, e um HOME falso com
   um global sujo (modelo, effort, token, MCP, memória, `CLAUDE.md` global).
2. `claude -p --plugin-dir <este repo> --dangerously-skip-permissions --output-format json`,
   com `HOME` e `USERPROFILE` apontando para o HOME falso, sem as variáveis `CLAUDE*` da sessão
   e o login por `CLAUDE_CODE_OAUTH_TOKEN` — o `accessToken` do `.credentials.json`, só na env:
   não copie o arquivo, que tem o refresh token e tokens de MCP.
3. Etapa que pede OK: `--resume <session_id> "<resposta>"` (no `-p` não há `AskUserQuestion`).
4. Confira o resultado com scripts (arquivos, commits, `conferir-padrao.sh` calado) e que o
   `~/.claude` real não mudou. Uma rodada completa (`aplicar`, hooks, `arrumar`) custa ~US$ 4.
   Rodada da 2.13.0 (v2.1.330, Windows, projeto de um arquivo com o README errado em quatro
   pontos): US$ 2,25 com o `medir`. O `aplicar` tirou do global a `subagentStatusLine` e a
   cópia antiga do script e o hook de abertura calou; o `arrumar` fechou dois lotes, com
   `executor` e `revisor` em Sonnet e `leitor` em Haiku, sem correção do hook de modelo.
5. Lembrete da documentação: peça uma mudança com commit autorizado num projeto com o padrão
   aplicado e confira no transcript a ordem das chamadas. Com o bloco inteiro, `Skill` antes do
   `git commit` e nenhuma recusa; com o bloco sem a linha "Antes de todo commit", recusa →
   `Skill` → commit. O que o hook recebe (campos, `if`, `CLAUDE_PLUGIN_DATA`) se sonda com um
   plugin de um hook só que grava a entrada, num `--plugin-dir` a mais.

6. Compactação: `claude -p --resume <session_id> "/compact"` compacta de verdade (com
   `--debug`, o log traz `PreCompact:manual`), e o resumo fica no transcript, na linha com
   `isCompactSummary`. Para a do subagent, peça ao `padrao:coletor` uma coleta que passe de
   100K — oito arquivos de ~68 KB, cada um em duas leituras com `offset` e `limit` (inteiro, o
   `Read` cortou o arquivo na linha 656 de 1.100) — e confira no transcript dele (`<sessão>/subagents/`) as
   linhas `compact_boundary`, o contexto de cada requisição e se a resposta traz todos os
   fatos. Uma rodada custa de US$ 0,11 a US$ 0,21. Com o HOME real (sem copiar token), tire
   `enabledPlugins` e `extraKnownMarketplaces` do settings do projeto de teste, senão o plugin
   instalado carrega junto com o do `--plugin-dir`; os transcripts ficam em
   `~/.claude/projects` até o `cleanupPeriodDays`.
7. Trava de modelo no mod e `/goal` (rodada da 2.17.0, com o HOME real): um workflow salvo em
   `.claude/workflows/<nome>.js` do projeto de teste roda por `claude -p "/<nome>"`, com um
   `agent()` por caso dentro de `try`/`catch` (a recusa do mod chega ao script como erro); o
   modelo em que cada agente rodou está em `<sessão>/subagents/workflows/<run>/`. O
   `claude -p "/goal <condição>"` roda o goal até o fim, e com `--output-format stream-json
   --verbose` a saída traz cada recado de hook `Stop`. Teammate só sobe em sessão interativa:
   pseudo-terminal, com `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` no ambiente do processo. Com o
   HOME real o diálogo de confiança da pasta aparece (seta para baixo e Enter) e a resposta
   fica gravada no `~/.claude.json`. Caminho de `--debug-file` vai no formato do Windows
   (`cygpath -m`): com `MSYS_NO_PATHCONV=1`, um `/c/Users/...` não é convertido e o log não
   aparece.

O que só a interface mostra (linha dos subagents, status line, diálogos) não aparece no
`claude -p`. Para isso, uma sessão interativa num pseudo-terminal: um script Node com
`@lydell/node-pty` (sobe o `claude` com o HOME falso e o token na env) e `@xterm/headless`
(remonta a tela), gravando a tela em texto a cada mudança. No HOME falso, ponha
`hasTrustDialogAccepted` para a pasta em `.claude.json` e `skipDangerousModePermissionPrompt`
no settings, senão a sessão para nos diálogos de abertura. É o único jeito de testar o Code
Mode, que não roda em `claude -p`: o diálogo dele abre com **No** marcado (seta para baixo e
Enter — confira na tela o cursor no **Yes** antes do Enter e o aviso `is on` depois: seta
mandada cedo demais se perde, e a sessão abre sem Code Mode). `autoUpdates: false` no `.claude.json` falso vira `env.DISABLE_AUTOUPDATER` no settings
global, e o hook de abertura acusa. Com um servidor de linguagem instalado, o diálogo de LSP
aparece no meio da sessão. Texto que começa por `/` (`/exit`) passado pelo Git Bash ao script
que digita na sessão pede `MSYS_NO_PATHCONV=1`.

**`claude plugin eval`: ensaiado, não adotado** (v2.1.322, Windows, três casos de teste). Roda
com a assinatura, guarda o relatório local e custa ~US$ 0,10 por rodada, mas não alcança o que
este plugin precisa testar:

- caso que pede Bash é recusado no Windows nativo, porque não há sandbox (`no sandbox backend on
  this platform`). É onde mora quase tudo: o lembrete do commit, o `aplicar`, o `arrumar`, o
  `medir`. Em Linux, macOS ou WSL2 roda; em CI pede API key, `bubblewrap` e `socat`;
- nada de projeto carrega na rodada (`CLAUDE.md`, `.claude/`): as regras do bloco ficam de fora,
  e o hook de abertura acusa "padrão fora do lugar" em toda rodada;
- os arquivos de `context.add_dirs` não aparecem na pasta de trabalho: o Claude não os achou em
  nenhuma rodada; fixture pede `scaffold_script`.

O que rodou: a `atualizar-docs` foi chamada por frase natural só com o plugin carregado, e o
`Explore` rodou em Haiku pelo hook de modelo (no `trace` isso aparece no `model` das mensagens
do subagent; o texto do hook não entra). Vale rever quando o time tiver máquina com sandbox ou
quando o sandbox do Windows sair de trás do `feature gate` que a recusa cita.

No Windows, o caminho do HOME falso no scratchpad passa de 260 caracteres dentro de
`.claude/projects/`: Python e o `jq` nativo não abrem — leia com `cat arquivo | jq`. O
`medir-modelos.py` abre a pasta dos transcripts com o prefixo `\\?\` (2.13.1), porque o mesmo
acontece em projeto real de pasta funda; o `testar.sh` tem o caso, com o HOME abaixo de 260 e
a pasta acima (com o HOME já acima, o `cygpath -m` devolve o caminho com o prefixo e o teste
passaria sem a correção).

## Publicar

Suba a `version` em `.claude-plugin/plugin.json` (semver) a cada mudança publicada — o
marketplace pina por ela, e o aviso de versão nova compara com ela —, rode os testes e dê push.
Mudou `claude-md.md` ou `agente/padrao-*.md`: suba o `modelo X` da 1ª linha para a versão nova e
registre-o com a soma em `scripts/testes/80-abertura.sh` — é o carimbo que faz o hook de abertura avisar o
projeto que ficou com o texto antigo.
O `marketplace.json` publica este mesmo diretório (`source: "./"`).

Toda versão tem a entrada dela no `CHANGELOG.md`, escrita para quem usa: o que muda, se fecha
furo (**Segurança**) e se pede o `/padrao:aplicar` (carimbo que subiu). O `testar.sh` cobra a
entrada da versão do `plugin.json`. A release no GitHub sai desse texto, depois do push e do CI
verde, e é passo manual (publica para fora: quem publica decide):

```
v=$(jq -r .version .claude-plugin/plugin.json | tr -d '\r')
B=https://github.com/Kortek-Tecnologia/claude-padrao/blob/v$v
awk -v v="$v" '/^## /{achou = ($2 == v)} achou' CHANGELOG.md | sed 1d |
  sed -E "s,\]\(([^)]*)\),]($B/\1),g; s,\]\($B/(https?:|mailto:|#),](\1,g" >/tmp/notas.md
gh release create "v$v" --target "$(git rev-parse HEAD)" --title "padrao $v" --notes-file /tmp/notas.md
```

O `sed` troca o link relativo (`README.md#configurar`) pelo endereço completo, preso à tag: na
página da release o relativo não abre. Link que já é completo, `mailto:` e âncora (`#…`) ficam
como estão. Confira o `/tmp/notas.md` antes de criar: o `sed` não distingue link de um `](` que
esteja dentro de um trecho de código.

As versões agrupadas no arquivo (`## 2.16`, `## 2.15`…) não têm release própria.
