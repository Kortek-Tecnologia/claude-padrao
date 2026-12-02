---
name: aplicar
description: Aplica o padrão de Claude Code no projeto — leva o que mora no global (~/.claude, ~/.claude.json) para o projeto, deixa o global limpo e fixa modelos e subagents (Opus decide, Sonnet executa lote com ficha, Haiku coleta). Rode ao adotar o padrão num projeto ou quando o hook de abertura avisar algo fora do lugar.
argument-hint: "[só o plano — mostra o que mudaria e não grava nada]"
disable-model-invocation: true
---

# Aplicar o padrão

Regra: **tudo no projeto, global limpo.** No `~/.claude/settings.json` ficam só
`autoMemoryEnabled: false`, para pasta sem o padrão não criar memória no global (nos projetos o
auto memory também fica desligado: contexto vai no `CLAUDE.md` da pasta), e `statusLine`: é
interface do terminal e tem de aparecer em qualquer pasta, inclusive no home — script em
`~/.claude/statusline.py`. A linha dos subagents vem de um mod do próprio plugin
(`hooks/register.ts`), onde ele está ligado: `subagentStatusLine` no global é obsoleta e sai. As chaves
que o Claude Code recusa de projeto — `permissions.defaultMode` (bypass/auto só valem do escopo
user), `skipDangerousModePermissionPrompt`, `autoMode` (só vale no global) e
`env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (o Code
Mode, que o `/padrao:code-mode` liga e desliga) — ficam se o usuário já as tem; o padrão não as
cria.

Os modelos estão em `modelos/` e o inventário em `inventariar.py`, ao lado deste arquivo
(o diretório base desta skill). Plugin não carrega settings — por isso esta skill os grava.
Nunca sobrescreva sem ler: mescle, e mostre o diff ao final.

**Rodando do home** (`~`): o home não é projeto — o `~/.claude/settings.json` dele é o global.
Não aplique os passos 4 e 7 nele: só distribua o global para os projetos (passos 1–3, 5, 6, 8)
e grave o backup em `~/Documents/backup-claude-global-<AAAA-MM-DD>/`.

## 0. Pré-requisitos (Windows e Linux)

- **Git Bash** no Windows: os hooks do plugin rodam em `bash`.
- **jq**: sem ele os hooks negam o coletor e não conferem o global. Ausente → ofereça
  instalar (`winget install jqlang.jq` | `sudo apt install jq` | `brew install jq`).
- **Python 3.9+**: rode sempre por `sh <plugin>/scripts/py.sh` (`<plugin>` = dois níveis acima
  desta skill), que acha `python3`/`python`/`py` — no Windows o `python3` costuma ser o atalho
  quebrado da Microsoft Store.

## 1. Levante o estado (só leitura)

    sh <plugin>/scripts/py.sh <esta skill>/inventariar.py

Devolve JSON com: chaves do settings global e o destino de cada uma; sobras (`settings.local.json`,
backups); `CLAUDE.md`, agents, commands, skills, output-styles, rules, workflows e status line
globais; plugins instalados no escopo user; MCP de escopo user e local (só nomes, a URL sem credencial e nomes de
variáveis); memórias em `~/.claude/projects/*/memory` com o projeto de cada uma; projetos
conhecidos e se já têm o padrão. Do `env` global vêm só os nomes (`valor: "(oculto)"`): nunca
imprima um valor de variável — mova-o de arquivo para arquivo com `jq`, sem exibir. No Windows o
Python não enxerga caminho com mais de 260 caracteres (projeto em pasta funda): se o hook de
abertura acusar memória ou MCP que o inventário não traz, liste pelo Bash e inclua no plano.

Leia também do projeto: `.claude/settings.json`, `.claude/settings.local.json`, `.mcp.json`,
`CLAUDE.md`, `.gitignore`, `.claude/agents|skills|commands` e todo `AGENTS.md` versionado
(`git ls-files AGENTS.md '*/AGENTS.md'`). Veja também as linguagens do projeto, para a oferta de
LSP do passo 2: `git ls-files | grep -o '\.[A-Za-z0-9]*$' | sort | uniq -c | sort -rn | head -5`.

## 2. Monte o plano e peça OK uma vez

Mostre uma tabela item → destino → ação, cobrindo todo o inventário. Mexe fora do projeto atual
(global e outros projetos): só com OK. Destinos:

| Item global | Vai para |
|---|---|
| `model`, `effortLevel`, `modelSettings`, `fallbackModel`, `cleanupPeriodDays`, `workflowSizeGuideline`, `disableClaudeAiConnectors` (destino `padrao`) | descartados: o `modelos/settings.json` fixa Opus 5.5 1M, effort medium, subagents Sonnet/Haiku 5.5 effort medium, transcripts por 14 dias, workflow orientado a menos de 10 agentes (`medium`), conectores do claude.ai desligados, e sem `fallbackModel` (sem a chave, indisponibilidade não troca de modelo) |
| `autoMemoryDirectory`, `autoDreamEnabled` (destino `descartar`) | descartados: auto memory desligado |
| `env.*` que o modelo já define (destino `padrao`) | descartados: o `modelos/settings.json` fixa |
| chaves `time` (`env.*` comuns, `hooks`, `permissions.deny/ask`, `enabledPlugins`, `extraKnownMarketplaces`) | `.claude/settings.json` dos projetos que usam; hook que vier com `(oculto)` no comando tem cara de segredo: não o copie do inventário, peça ao usuário para movê-lo à mão |
| chaves `local` (`env.*` com nome de segredo — TOKEN, KEY, SECRET, PASS, AUTH, URL…; `permissions.additionalDirectories`; `language`, `tui`, `theme`, `switchModelsOnFlag`…) | `.claude/settings.local.json` (fora do git) |
| `outputStyle` (destino `local`) | o projeto leva o `outputStyle` do modelo (`Concise`); o que o usuário tinha no global só vai para o `.claude/settings.local.json` se ele quiser manter outro estilo: pergunte, com "Concise do padrão" como recomendada |
| `advisorModel` (destino `local`; o `/advisor` o grava no global) | `.claude/settings.local.json` só dos projetos em que o usuário quer o advisor — pergunte quais; é onde o `/padrao:advisor` o grava |
| `env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (destino `global`) | fica no global: o Claude Code a descarta dos settings de projeto; liga e desliga pelo `/padrao:code-mode` |
| `permissions.allow` (destino `avaliar`) | pergunte regra a regra: do time → `.claude/settings.json`; liberação pessoal → `.claude/settings.local.json`; regra que vier com `(oculto)` tem cara de segredo: não a copie do inventário, peça ao usuário para movê-la à mão |
| `permissions.defaultMode`, `skipDangerousModePermissionPrompt` | ficam no global (únicas), se já existem; o padrão não as cria |
| `autoMode` (só vale em user/managed) | descartar se desatualizado (repo confiável que não existe mais etc.); senão pergunte — mantido, fica no global |
| destino `avaliar` | pergunte |
| `settings.local.json` global, `settings.json.*` (backups) | apagar (o Claude Code não lê) |
| `~/.claude/CLAUDE.md` | `CLAUDE.md` de cada projeto, só o que se aplica a ele |
| `agents/`, `commands/`, `skills/` (menos `synced/`), `output-styles/`, `rules/`, `workflows/` | `.claude/<mesmo>` dos projetos que usam; de terceiro ou pessoal → também no `.gitignore` |
| status line (`statusline*`) | substituída pela do padrão (passo 8); a antiga só no backup |
| `subagentStatusLine` e `~/.claude/subagent-statusline.py` | saem: a linha dos subagents vem do plugin (passo 8) |
| plugin no escopo user | `claude plugin install <p> --scope project` nos projetos que usam (rode de dentro de cada um); depois `claude plugin uninstall <p> --scope user` |
| MCP escopo user | `.mcp.json` na raiz dos projetos que usam — pergunte quais; depois `claude mcp remove <nome> --scope user` |
| MCP escopo local de um projeto | `.mcp.json` daquele projeto; depois, de dentro dele, `claude mcp remove <nome> --scope local` |
| memória `~/.claude/projects/<x>/memory` ou `<projeto>/.claude/memoria/` | texto no `CLAUDE.md` do projeto, se for fato durável dele; o resto só no backup (ver 5) |

**`AGENTS.md` do projeto entra no plano.** O Claude Code só lê `AGENTS.md` enquanto não há
`CLAUDE.md` na pasta nem acima dela — e o passo 7 cria o `CLAUDE.md`. Sem import, as instruções
do time saem do contexto sem aviso. Para cada `AGENTS.md` versionado que o `CLAUDE.md` da mesma
pasta não importa (`@AGENTS.md` fora de crase), uma linha no plano, com o tamanho (`wc -l`): na
raiz, `@AGENTS.md` na primeira linha do `CLAUDE.md`; em subpasta, um `<pasta>/CLAUDE.md` só com
`@AGENTS.md` (ou a linha no que já existir), que carrega quando o Claude lê arquivo de lá. O
import soma à carga fixa: o que o usuário não quiser importar fica de fora e vai para o resumo.

**Code intelligence (LSP) é oferta, não padrão.** O plugin oficial da linguagem dá ao Claude o
erro de tipo logo depois de cada `Edit`/`Write` e a navegação por símbolo (ferramenta `LSP`). Só
funciona com o servidor de linguagem instalado na máquina. Medido num projeto de 13 mil linhas,
busca e renomeação saíram com o mesmo custo e acerto com e sem ele (o Claude resolveu por grep):
o ganho esperado é o erro de tipo pego na edição e a navegação em base grande. Para cada
linguagem com peso no projeto:

| Extensões | Plugin | Binário |
|---|---|---|
| `.py` | `pyright-lsp` | `pyright-langserver` — `npm install -g pyright` |
| `.ts` `.tsx` `.js` `.jsx` | `typescript-lsp` | `typescript-language-server` — `npm install -g typescript-language-server typescript` |
| `.go` · `.rs` · `.cs` · `.java` | `gopls-lsp` · `rust-analyzer-lsp` · `csharp-lsp` · `jdtls-lsp` | `gopls` · `rust-analyzer` · `csharp-ls` · `jdtls` |
| `.c` `.cpp` `.h` · `.php` · `.rb` | `clangd-lsp` · `php-lsp` · `ruby-lsp` | `clangd` · `intelephense` · `ruby-lsp` |
| `.kt` · `.lua` · `.swift` | `kotlin-lsp` · `lua-lsp` · `swift-lsp` | `kotlin-lsp` · `lua-language-server` · `sourcekit-lsp` |

- Binário no `PATH` (`command -v <binário>`) e plugin fora do `enabledPlugins` do projeto → uma
  linha no plano: instalar `<plugin>@claude-plugins-official` no escopo do projeto. Vale fazer por
  aqui: com o binário presente, o próprio Claude Code oferece o plugin num diálogo que o instala
  no escopo do usuário, fora do padrão. O time recebe pelo git; quem não tiver o binário fica sem
  o servidor, e a sessão segue normal.
- Binário ausente → não instale. No resumo final, uma linha com o comando que instala o binário
  (os que a tabela não traz estão no README do plugin, em
  `github.com/anthropics/claude-plugins-official/tree/main/plugins/<plugin>`).

`keybindings.json` e `themes/` são só globais por natureza: ficam. Nunca toque em estado do app:
`.credentials.json`, `projects/*.jsonl` e `projects/*/subagents` (transcripts, o `/resume`
depende), `plugins/` (só via `claude plugin`), `skills/synced/`, `skills/.trash/` (lixeira do sync do claude.ai), `history.jsonl`,
`file-history/`, `sessions/`, `session-env/`, `shell-snapshots/`, `cache/`, `ide/`, `chrome/`,
`state/`, `backups/`, `~/.claude.json` (só via `claude mcp`).

**MCP com segredo** (variável com TOKEN/KEY/SECRET/PASSWORD, cabeçalho `Authorization`, URL que
o inventário mostra com `?(oculto)` — a query ou o usuário dela levam credencial): o
`.mcp.json` não pode ir ao git com o valor. Ou use `${VAR}` no `.mcp.json` e a variável no
ambiente do usuário, ou ponha `.mcp.json` no `.gitignore`. Pergunte qual; copie o valor do
`~/.claude.json` sem mostrá-lo.

**O OK.** Argumento da chamada: **$ARGUMENTS**. Com `só o plano`, mostre o plano e pare: nada
é gravado, nem o backup; diga que `/padrao:aplicar`, sem argumento, o executa. Sem argumento,
peça o OK numa chamada `AskUserQuestion` — "Aplicar o plano?": **Aplicar (Recomendado)** ·
**Só o plano** (para aqui, nada gravado). Mudança num destino vem nas notas ou no "Other":
acerte o plano e siga. Sem a ferramenta (`claude -p`), mostre o plano e pergunte em texto: o OK
vem na mensagem seguinte.

## 3. Backup

Antes de escrever, copie para `<projeto atual>/.claude/backup-global-<AAAA-MM-DD>/` (e garanta
`.claude/backup-global-*/` no `.gitignore`): `~/.claude/settings.json`, as sobras, os arquivos
globais que vão mudar e as pastas de memória. Não copie `~/.claude.json` (tem tokens). O
`settings.json` copiado leva os valores do `env` global, que podem ser segredo: o backup fica
fora do git, e o resumo final (passo 8) diz ao usuário para apagá-lo depois de conferir a
migração.

## 4. Projeto — time e pessoal

- `.claude/settings.json` (time, git): mescle `modelos/settings.json`. As chaves do modelo
  vencem — `model` é sempre `claude-opus-5-5[1m]`, `effortLevel` `medium`, `modelSettings` com
  effort `medium` e teto de effort `high` (`maxEffortLevel`: acima disso, `/effort`, seletor e
  frontmatter rodam em high — passou de high, o degrau é trocar de modelo na sessão) para Opus,
  Sonnet e Haiku 5.5 e o teto de compactação automática em 400K no
  Opus, no Fable 5.2 e no Mythos 5.2 (`modelSettings["<modelo>"].autoCompactWindow: 400000`; nos
  dois últimos só o teto, sem effort: não são do padrão, mas a sessão pode escolhê-los), os aliases
  (`env.ANTHROPIC_DEFAULT_{OPUS,SONNET,HAIKU}_MODEL` na família 5.5 e
  `env.ANTHROPIC_DEFAULT_FABLE_MODEL` no Fable 5.2), sem "atualizar", e a memória
  desligada (`env.CLAUDE_CODE_DISABLE_AUTO_MEMORY: "1"`, que vence `autoMemoryEnabled` nos dois
  sentidos — tire `autoMemoryEnabled` e `autoDreamEnabled` do projeto, se houver), subagent sem
  `model` em sonnet (`env.CLAUDE_CODE_SUBAGENT_MODEL`) e subagent sem abrir subagent
  (`env.CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH: "1"`) e o tamanho de workflow orientado a menos de
  10 agentes (`workflowSizeGuideline: "medium"`, que vence o `/config`) —, sem
  `env.CLAUDE_CODE_EFFORT_LEVEL`, `env.CLAUDE_CODE_SUBAGENT_MODEL_FORCE` e
  `env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` (tire do `settings.json` e do `settings.local.json`,
  se houver: o hook de abertura acusa as três), sem
  `env.CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING` (versões antigas do padrão o punham: tire, para o
  `/rewind` voltar), sem
  `fallbackModel` (tire se houver: sem a chave, indisponibilidade não troca de modelo; o `[]`
  não é documentado),
  e `extraKnownMarketplaces.claude-padrao` com `autoUpdate: true` (marketplace de terceiro vem sem
  atualização automática),
  exceto `permissions`, `hooks`, `env` (una) e chaves que o projeto tenha e o modelo não cite
  (preserve). `outputStyle` é do modelo (`Concise`, com maiúscula: o valor é sensível a ela); o
  que o usuário quer de outro vai no `settings.local.json`, que vence. Em `permissions.ask`, una
  as regras do modelo às do projeto, como no `deny`: `git push`, `gh pr merge` e a edição dos
  arquivos do global (`~/.claude/settings.json`, `~/.claude/CLAUDE.md`, `~/.claude.json`)
  passam a perguntar, mesmo em bypass ou auto; a regra não pega `git -C pasta push` nem
  `sh -c 'git push'`. Por isso o próprio Claude Code pede confirmação nos passos deste
  `/padrao:aplicar` que gravam no global. Em `permissions.deny`, una as regras do modelo às do projeto: `Read(**/.env)`,
  `Read(**/.env.local)`, `Read(**/.env.*.local)` e `Read(**/.env.production)` — a ferramenta Read
  e o `cat`/`head`/`tail`/`sed` do Bash não abrem esses arquivos (`grep -r` na pasta e script
  passam por fora); `.env.example` segue legível, e o hook de abertura acusa a regra que
  faltar. Some as chaves `time` vindas do global.
- Verificação do projeto: se o projeto tem um comando de teste, build ou validação que os
  nomes comuns não cobrem (`scripts/validar.sh`, `make smoke`; `pytest`, `npm test`,
  `cargo test` e afins já são reconhecidos), ponha uma linha no plano propondo
  `env.PADRAO_VERIFICACAO` no `.claude/settings.json` com ele — um ou mais, separados por `;`,
  sem aspas. É o que o `/padrao:medir` conta como verificação antes do commit; sem a chave,
  nada muda. Não invente comando: só o que o projeto já tem (README, CI, `package.json`,
  `Makefile`). Projeto de marketplace antigo: tire
  `enabledPlugins["padrao@padrao"]`, `enabledPlugins["padrao@kortek-tools"]`,
  `extraKnownMarketplaces.padrao` e `extraKnownMarketplaces.kortek-tools` (este só se nenhum
  outro plugin `@kortek-tools` estiver ligado) e reinstale como no README do plugin.
- `.claude/settings.local.json` (pessoal, fora do git): mescle `modelos/settings.local.json`
  (só `syncClaudeAiPlugins`). Tire `autoMemoryEnabled` e `autoMemoryDirectory`, se houver:
  memória é desligada no `settings.json`. Some as chaves `local`.
  Sem `statusLine` aqui: ela vem do global (passo 8). O `syncClaudeAiPlugins: false` do modelo
  corta os plugins `@synced` da conta claude.ai (os do app); ele só vale daqui ou do global — o
  `.claude/settings.json` do projeto ignora. Plugin do app que o projeto use: instale-o pelo
  marketplace com `--scope project`.
- `.gitignore`: `.claude/settings.local.json`, `.claude/backup-global-*/`, `.claude/worktrees/`
  (as worktrees do Claude Code; sem a linha, o conteúdo delas aparece como arquivo não
  versionado) e `_audit/` (rascunho
  do `/padrao:arrumar`; os commits dele não podem levá-lo). `.claude/memoria/` não é mais acrescentado (não remova de
  projeto que já o tenha).
- Plugin de LSP aprovado no plano: de dentro do projeto,
  `claude plugin install <plugin>@claude-plugins-official --scope project` (grava só o
  `enabledPlugins` do `.claude/settings.json`). Se o marketplace oficial não estiver registrado
  nesta máquina (`not found in marketplace "claude-plugins-official"`), não o adicione no
  global: ponha o erro no resumo.

## 5. Memórias (auto memory desligado)

Memória não é mais recurso: o contexto do projeto mora só no `CLAUDE.md` da pasta. Cada memória
existente — global (`~/.claude/projects/<x>/memory/`) ou do projeto (`<projeto>/.claude/memoria/`)
— vira texto conciso no `CLAUDE.md` do projeto se for fato durável dele (decisão, convenção,
armadilha, endereço) e não for pessoal nem sigilosa (credencial, dado de pessoa, preferência
do usuário): pergunte item a item na dúvida. O que não entrar no `CLAUDE.md` fica só no backup.

- `projeto_existe: false` (pasta movida ou apagada): procure o projeto pelo nome (ex.:
  `Desktop/ANCC` → `Desktop/Projetos/ANCC`) e confirme com o usuário; sem destino, só no backup.
- `projeto: null`: deduza pelo conteúdo e confirme.
- `eh_home: true` (sessões abertas no home): o home não é projeto. Distribua cada fato para o
  projeto de que fala; o genérico (perfil do usuário, feedback de trabalho) é pessoal: só no backup.
- Links `[[nome]]` e caminhos dentro das memórias: ajuste ao que mudou de lugar.

Depois de passar ao `CLAUDE.md` e conferir, apague a pasta de memória (`memory/` do global — só
ela, os `.jsonl` ficam — e `<projeto>/.claude/memoria/`), com OK do usuário.

## 6. Outros projetos

Todo projeto que receber item nesta rodada recebe também o padrão completo (passos 4 e 7 nele).
Os projetos que só aparecem no inventário (sem item) ficam como estão: liste-os no fim, para o
usuário rodar `/padrao:aplicar` lá quando abrir.

## 7. Regras no `CLAUDE.md`

Insira `modelos/claude-md.md` no fim do `CLAUDE.md` da raiz (o texto do projeto vem antes);
projeto que não tem `CLAUDE.md` na raiz e tem `.claude/CLAUDE.md` (a raiz de um plugin não pode
ter o da raiz) leva o bloco lá — o Claude Code lê os dois, e o hook de abertura confere o que
existir. Se
já houver o bloco entre `<!-- padrao:inicio` e `<!-- padrao:fim -->`, substitua só ele, onde
estiver. Se o projeto já tiver seção
própria de modelos/subagents, mostre a sobreposição e pergunte qual fica. A primeira linha do
bloco e a dos `padrao-*.md` trazem o carimbo `modelo X`: copie-a como está — o hook de abertura
compara só o carimbo e avisa quando o projeto ficou com um modelo anterior.

O bloco é curto de propósito: o que não vale em toda sessão fica em arquivos lidos sob demanda,
listados no índice dele (sem `@`: import carrega sempre e não economiza contexto).
- Copie `modelos/agente/padrao-*.md` para `docs/agente/` do projeto, sobrescrevendo (são do
  plugin, como o bloco).
- `AGENT_LEARNINGS.md` na raiz (erros do agente e a abordagem certa, no git, para o time): sem
  ele, crie de `modelos/agent-learnings.md`; existindo, não toque.
- `AGENTS.md` aprovado no plano: `@AGENTS.md` sozinho na primeira linha do `CLAUDE.md` da mesma
  pasta, antes de tudo e fora de crase (entre crases é só texto — é assim que este arquivo o
  cita). Já importado, não repita.
- Projeto com `CLAUDE.md` longo (perto de 200 linhas ou mais): sugira no resumo final rodar
  `/padrao:arrumar`, que move o que não vale em toda sessão para `docs/agente/`.

## 8. Limpe o global e feche

1. Grave `~/.claude/settings.json` como `modelos/global.json`, mais `permissions.defaultMode`,
   `skipDangerousModePermissionPrompt`, `env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` e `autoMode`
   (este quando o usuário decidiu mantê-lo) só se o
   usuário já os tinha (com o mesmo valor; não os crie), `<PYTHON>` = o interpretador que o `py.sh` acha nesta máquina (`python3`,
   `python` ou `py`; no Windows, o que `command -v` mostra na pasta `WindowsApps` só se não
   houver outro: é o atalho da Store, que abre devagar) e `<HOME>` = o home com `/` (no Git Bash, `cygpath -m "$HOME"`; trocar as
   barras do caminho do Windows à mão come as barras). Copie `<plugin>/statusline/statusline.py`
   para `~/.claude/` (rodar a skill de novo o atualiza; o hook de abertura avisa se ficar
   velho). Apague `~/.claude/subagent-statusline.py`, se houver: a linha dos subagents roda
   direto do plugin. Apague as sobras e o que foi migrado.
2. Valide todo JSON tocado (`jq empty <arquivo>`).
3. Confira: `printf '{}' | CLAUDE_PROJECT_DIR=<raiz> sh <plugin>/scripts/conferir-padrao.sh` não
   imprime nada, e rodar o inventário de novo mostra o global vazio.
4. Resuma o que mudou em cada arquivo/projeto, o que ficou no global e por quê. Diga onde está o
   backup e que ele guarda o `settings.json` global como era (com os valores do `env`): apagar
   depois de conferir.
5. Diga que vale a partir da próxima sessão (confira com `/status` → "Setting sources"), que na
   primeira sessão o Claude Code pede confiança na pasta para instalar o plugin, que o `/model`
   grava no global — o projeto reaplica o Opus 5.5 1M ao abrir, e o hook do padrão avisa — e que
   toda sessão abre em effort medium: o `/effort` muda a sessão (com `s` no seletor, sem gravar no
   global) e a próxima volta a medium. A compactação automática fica em 400K no Opus, e
   também no Fable 5.2 e no Mythos 5.2 se a sessão trocar para eles (cada
   requisição relê o contexto inteiro); a sessão que precisar de mais abre com
   `claude --autocompact 1M`. Subir ao Fable 5.2 (ou ao Mythos 5.2, na organização
   que tem acesso) é o último degrau e vale só na sessão:
   `/model`, escolher o modelo e teclar `s`, de preferência depois de `/compact` (o cache é por
   modelo).
