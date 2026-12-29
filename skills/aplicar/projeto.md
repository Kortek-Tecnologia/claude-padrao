# Aplicar — projeto, time e pessoal (passo 4)

Lido pelo `SKILL.md` desta skill antes de gravar no projeto.

- `.claude/settings.json` (time, git): mescle `modelos/settings.json`. As chaves do modelo
  vencem — `model` é sempre `claude-opus-5-6[1m]`, `effortLevel` `medium`, `modelSettings` com
  effort `medium` para Opus 5.6, Sonnet 5.6, Haiku 5.5, Fable 5.2 e Mythos 5.2 (os dois últimos não
  são do padrão, mas a sessão pode escolhê-los), `maxEffortLevel` `max` no Opus, no Sonnet e no Haiku
  (sem teto: a sessão sobe até `max` pelo `/effort` e a próxima volta a medium; grave o `max`, não
  apague a chave: vale o menor teto entre os escopos, e o hook acusa o `high` das versões até a
  4.6.0) e o teto de compactação automática em 400K no Opus, no Fable 5.2 e no Mythos 5.2
  (`modelSettings["<modelo>"].autoCompactWindow: 400000`), os aliases
  (`env.ANTHROPIC_DEFAULT_{OPUS,SONNET,HAIKU}_MODEL` nesses três e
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
  as regras do modelo às do projeto, como no `deny`: a edição dos arquivos do global
  (`~/.claude/settings.json`, `~/.claude/CLAUDE.md`, `~/.claude.json`) passa a perguntar, mesmo
  em bypass ou auto. Por isso o próprio Claude Code pede confirmação nos passos deste
  `/padrao:aplicar` que gravam no global. As de `git push`, `gh pr merge` e `gh api *merge*` moram no
  `settings.local.json` (abaixo): tire-as do `ask` do projeto, se ele as tiver (o modelo as punha
  lá até a 3.0.2), porque a sessão na nuvem, que lê o do projeto, pararia esperando a resposta. Tire do `ask` do projeto as regras `Write(~/.claude/...)` e
  `Write(~/.claude.json)` que a 2.20.0 gravava: o Claude Code avisa na abertura que nunca casam (a
  `Edit` do mesmo caminho já cobre). Em `permissions.deny`, una as regras do modelo às do projeto: `Read(**/.env)`,
  `Read(**/.env.local)`, `Read(**/.env.*.local)` e `Read(**/.env.production)` — a ferramenta Read
  e o `cat`/`head`/`tail`/`sed` do Bash não abrem esses arquivos (`grep -r` na pasta e script
  passam por fora); `.env.example` segue legível —, `Read(~/.ssh/**)` e `Read(~/.aws/**)` (chave
  de SSH e credencial de nuvem do home: nenhuma tarefa do projeto precisa abri-las, e o `ssh` e a
  CLI da nuvem as leem sem passar pela regra) e as do git que descarta trabalho sem volta
  (`git * --hard*`, `git checkout -- *`, `git clean *`, `git stash drop*`, `git stash clear*`,
  `git restore *`, no Bash e no PowerShell). O hook de abertura acusa a regra que faltar.
  Arquivo de segredo próprio do projeto: rode
  `git ls-files --others --ignored --exclude-standard --directory` e, para cada nome com cara de
  segredo que o modelo não cobre (`.env.staging`, `*.pem`, `*.key`, `*.p12`, `credentials*.json`,
  `service-account*.json`, `secrets.*`), uma linha no plano propondo `Read(**/<nome>)` no `deny`
  do projeto (só o nome; nunca abra o arquivo). O `ask` do modelo também pergunta antes de
  editar `.claude/settings.json`, `.claude/settings.local.json` e `.claude/hooks/`: é ali que
  moram o `deny`, os hooks e o `PADRAO_VERIFICACAO`, e afrouxar a verificação para fechar o
  turno não pode passar calado. Em
  `permissions.allow` (do `settings.json` e do `settings.local.json`), regra ampla — `Bash`,
  `Bash(*)`, `PowerShell(*)` ou interpretador com curinga (`Bash(python*)`, `Bash(node *)`,
  `Bash(sh *)`, `Bash(bash *)`, `Bash(npx *)` e afins) — entra no plano com a recomendação de
  tirar: libera qualquer comando sem pergunta, inclusive o `sh -c '…'` que passa por fora do
  `deny`. Some as chaves `time` vindas do global.
- **Sobras de modelo antigo** (uma linha no plano, com a lista; tire do `settings.json` e do
  `settings.local.json`): entradas de `modelSettings` de Opus, Sonnet ou Haiku de versão menor que a
  do modelo (`claude-opus-5-5`…); `maxEffortLevel` fora de `modelSettings` (o menor teto vence e
  prenderia todos os modelos); `alwaysThinkingEnabled`, `env.MAX_THINKING_TOKENS` e
  `env.CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING` (o Opus 5.6 as ignora);
  `env.CLAUDE_CODE_MAX_OUTPUT_TOKENS` (o raciocínio conta nesse limite, e valor baixo corta o turno
  longo; valor alto posto de propósito: pergunte antes de tirar). O hook de abertura acusa cada uma.
- Verificação do projeto: se o projeto tem comando de lint, tipos, teste ou validação que termina
  em menos de 1 minuto (`tsc --noEmit`, `ruff check`, `pytest tests/unit`, `make smoke`), ponha uma linha no
  plano propondo `env.PADRAO_VERIFICACAO` no `.claude/settings.json` com ele — um ou mais,
  separados por `;`, sem aspas. O hook do plugin o roda em segundo plano no fim do turno que mudou
  código e acorda o Claude se falhar; o `/padrao:medir` o conta como verificação antes do
  commit. Ele roda a cada turno que muda código, e o resultado chega depois de o turno fechar: a
  suíte inteira, ou o que leva mais de 1 minuto, fica fora (vai para o CI; ela disputa a máquina
  com o turno seguinte). Sem a chave, nada muda. Não invente comando: só o que o projeto já tem (README, CI, `package.json`,
  `Makefile`). Projeto de marketplace antigo: tire
  `enabledPlugins["padrao@padrao"]`, `enabledPlugins["padrao@kortek-tools"]`,
  `extraKnownMarketplaces.padrao` e `extraKnownMarketplaces.kortek-tools` (este só se nenhum
  outro plugin `@kortek-tools` estiver ligado) e reinstale como no README do plugin.
- `.claude/settings.local.json` (pessoal, fora do git): mescle `modelos/settings.local.json`
  (`syncClaudeAiPlugins` e o `permissions.ask` de `git push`, `gh pr merge` e `gh api *merge*`, unido ao que o
  arquivo já tiver: pergunta antes, mesmo em bypass ou auto; não pega `git -C pasta push` nem
  `sh -c 'git push'`). Projeto com um hook `PreToolUse` `confirmar-push` ligado: não acrescente as
  de `git push` da ferramenta que o `matcher` dele pega, porque a regra perguntaria em todo push, e
  o hook existe para olhar o destino. Tire `autoMemoryEnabled` e `autoMemoryDirectory`, se houver:
  memória é desligada no `settings.json`. Some as chaves `local`.
  Sem `statusLine` aqui: ela vem do global (passo 8). O `syncClaudeAiPlugins: false` do modelo
  corta os plugins `@synced` da conta claude.ai (os do app); ele só vale daqui ou do global — o
  `.claude/settings.json` do projeto ignora. Plugin do app que o projeto use: instale-o pelo
  marketplace com `--scope project`.
- `.gitignore`: `.claude/settings.local.json`, `CLAUDE.local.md` (instrução pessoal, fora do git), `.claude/backup-global-*/`, `.claude/worktrees/`
  (as worktrees do Claude Code; sem a linha, o conteúdo delas aparece como arquivo não
  versionado) e `_audit/` (rascunho
  do `/padrao:arrumar`; os commits dele não podem levá-lo). `.claude/memoria/` não é mais acrescentado (não remova de
  projeto que já o tenha).
- Plugin de LSP aprovado no plano: de dentro do projeto,
  `claude plugin install <plugin>@claude-plugins-official --scope project` (grava só o
  `enabledPlugins` do `.claude/settings.json`). Se o marketplace oficial não estiver registrado
  nesta máquina (`not found in marketplace "claude-plugins-official"`), não o adicione no
  global: ponha o erro no resumo.
