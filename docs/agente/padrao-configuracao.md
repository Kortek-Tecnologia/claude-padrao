<!-- gerado pelo plugin padrao (/padrao:aplicar), modelo 4.3.0; edite no plugin, não aqui -->
# Configuração: no projeto, nada no global

`.claude/settings.json` (time, no git) e `.claude/settings.local.json` (pessoal: idioma, tela —
fora do git). Instrução pessoal (idioma, jeito de responder) vai no `CLAUDE.local.md` da raiz,
fora do git; o `CLAUDE.md` é do time. Skills, agents e MCP (`.mcp.json`) moram no projeto.
Auto memory desligado: o contexto do projeto é o `CLAUDE.md` da pasta, mais os arquivos sob
demanda do índice dele. O
`~/.claude/settings.json` guarda só `autoMemoryEnabled: false` e a status line principal
(interface do terminal, vale em qualquer pasta), mais o que o Claude Code recusa de projeto
(`permissions.defaultMode`, `skipDangerousModePermissionPrompt`, `autoMode`) se o usuário já o usava: o
padrão não liga bypass. Também ficam lá o `permissions.deny` e o `sandbox` que o usuário já tinha:
valem para toda pasta (negar `~/.ssh`, `~/.aws`, isolar o shell) e são escolha de quem
usa a máquina. Abra o Claude da raiz do repositório: de uma subpasta, o `.claude/settings.json` (modelo,
`deny`, `ask`) não é lido. Ao abrir, o hook do plugin `padrao` avisa se algo
voltou para o global (o `/model` grava lá), se o projeto saiu do padrão ou se o bloco do
`CLAUDE.md` e estes arquivos são de um modelo anterior (o carimbo `modelo X` da primeira linha):
peça ao usuário para rodar `/padrao:aplicar` (só ele chama esse comando). O effort que o
`/effort` salva no global não conta: o projeto vence e a sessão abre em medium. Transcripts
ficam 14 dias, só para o `/resume`; checkpoints (`/rewind`) ligados.

Três variáveis de ambiente o hook acusa onde estiverem (settings ou `export` no shell), porque
furam o padrão sem mexer em chave dele: `CLAUDE_CODE_EFFORT_LEVEL` (vence o effort do projeto e
o dos agentes), `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` (põe todo subagent num modelo só) e
`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` (ver `padrao-modelos.md`).

Worktree (`claude --worktree`, `isolation: "worktree"`): fica em `.claude/worktrees/`, que vai
no `.gitignore`. O `.claude/settings.json` vai junto, por estar no git; o `settings.local.json`
não é copiado — para levá-lo, um `.worktreeinclude` na raiz com `.claude/settings.local.json`
(copia o que casa com o padrão e está no `.gitignore`).

O `.claude/settings.json` nega a leitura de `.env`, `.env.local`, `.env.*.local` e
`.env.production`, em qualquer pasta (`permissions.deny`). A regra vale para a ferramenta Read e para os comandos de arquivo que o
Claude Code reconhece no Bash (`cat`, `head`, `tail`, `sed`); não alcança comando que lê sem
nomear o arquivo (`grep -r` na pasta), script que o abre nem outro nome (`.env.staging`): não
rode esses sobre arquivo de segredo. Para saber que variáveis existem, leia o `.env.example`.
Nega ainda `~/.ssh/**` e `~/.aws/**`: chave e credencial do home não são do projeto (o `ssh` e a
CLI da nuvem seguem lendo, a regra só barra o Claude de abri-las).
Nega também o git que descarta trabalho sem volta, no Bash e no PowerShell: `git * --hard*`,
`git checkout -- `, `git clean`, `git stash drop`, `git stash clear` e `git restore`. Código errado se desfaz;
trabalho não commitado apagado, não. Para tirar arquivo do stage, `git reset -- <arquivo>`; para
desfazer sem perder, `git stash push --include-untracked`. A regra casa o texto do comando:
`git checkout .` e `sh -c '…'` passam. O comando de verificação
do projeto que os nomes comuns não cobrem fica em `env.PADRAO_VERIFICACAO` (um ou mais,
separados por `;`): o hook do plugin o roda no fim do turno que mudou a árvore e, se falhar,
devolve o turno com a saída (corrija; não afrouxe teste; na 3ª falha seguida ele desiste na
sessão); o `/padrao:medir` o conta como verificação antes do commit.

`permissions.ask` pergunta antes de `git push` (Bash e PowerShell; regra do
`.claude/settings.local.json`, para a sessão na nuvem, que não o leva, não parar esperando a
resposta) e antes de editar
`~/.claude/settings.json`, `~/.claude/CLAUDE.md` e `~/.claude.json` (do `.claude/settings.json`),
mesmo em bypass ou auto. O merge de PR (`gh pr merge`, `gh api *merge*`, Bash e PowerShell) não
pergunta: é negado no `.claude/settings.json`. Sem branch protegida (repositório privado em plano
gratuito), um `ask` aprovado no automático deixou passar merge com o CI vermelho; o `deny` só
recusa, não faz a sessão na nuvem parar esperando, e o merge fica com o usuário. Pergunta também antes de editar `.claude/settings.json`,
`.claude/settings.local.json` e `.claude/hooks/`, onde moram o `deny`, os hooks e o
`PADRAO_VERIFICACAO`: afrouxar a verificação para o turno fechar verde passa pelo usuário. A
regra de push casa cada comando de uma linha composta (`a && git push`), mas não `git -C pasta push` nem
`sh -c 'git push'`. É a trava que vale: a regra "pare antes" no texto do `CLAUDE.md` sozinha
não segura. O `/padrao:aplicar` grava no global e nos settings do projeto, então o Claude Code pede confirmação nesses
passos. `outputStyle: "Concise"` (estilo embutido) abre pelo resultado, sem preâmbulo nem
recapitulação, e mantém completos a explicação pedida, o erro, o aviso de segurança e a
confirmação de ação destrutiva; quem prefere outro estilo o põe no `.claude/settings.local.json`.

De `env`, o global só pode levar `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (o Code Mode): o Claude
Code a descarta dos settings de projeto, e ela vale para a máquina inteira. `advisorModel` vai
no `.claude/settings.local.json` deste projeto; o `/advisor` do Claude Code grava no global, e
o hook acusa.
