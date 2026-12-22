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
`~/.claude/statusline.py`. `subagentStatusLine` no global é chave obsoleta e sai: o padrão não traz linha dos subagents. As chaves
que o Claude Code recusa de projeto — `permissions.defaultMode` (bypass/auto só valem do escopo
user), `skipDangerousModePermissionPrompt`, `autoMode` (só vale no global) e
`env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (o Code Mode) — ficam se o usuário já as tem; o padrão não as
cria. Ficam também `permissions.deny` e `sandbox` que o usuário já tenha: valem para toda pasta
(negar `~/.ssh`, `~/.aws`, isolar o shell) e são escolha de quem usa a máquina.

Os modelos estão em `modelos/` e o inventário em `inventariar.py`, ao lado deste arquivo
(o diretório base desta skill). Plugin não carrega settings — por isso esta skill os grava.
Nunca sobrescreva sem ler: mescle, e mostre o diff ao final.

**Rodando do home** (`~`): o home não é projeto — o `~/.claude/settings.json` dele é o global.
Não aplique os passos 4 e 7 nele: só distribua o global para os projetos (passos 1–3, 5, 6, 8)
e grave o backup em `~/Documents/backup-claude-global-<AAAA-MM-DD>/`.

## 0. Pré-requisitos (Windows e Linux)

- **Git Bash** no Windows: os hooks do plugin rodam em `bash`.
- **jq**: sem ele o hook de modelo nega toda chamada de subagent, a trava fecha o Bash dos
  agentes que só leem e a abertura não confere nada. Ausente → ofereça instalar
  (`winget install jqlang.jq` | `sudo apt install jq`).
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
(global e outros projetos): só com OK.

Os destinos de cada item, o `AGENTS.md`, a oferta de LSP, o que nunca se toca e o MCP com segredo
estão em `plano.md`, ao lado deste arquivo: leia-o inteiro antes de montar o plano, e de novo
ao retomar depois de uma compactação (que não o preserva).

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

O que mesclar no `.claude/settings.json` e no `.claude/settings.local.json`, o `.gitignore` e o
plugin de LSP estão em `projeto.md`, ao lado deste arquivo: leia-o inteiro antes de gravar.

## 5. Memórias (auto memory desligado)

Memória não é mais recurso: o contexto do projeto mora só no `CLAUDE.md` da pasta. Cada memória
existente — global (`~/.claude/projects/<x>/memory/`) ou do projeto (`<projeto>/.claude/memoria/`)
— vira texto conciso no `CLAUDE.md` do projeto se for fato durável dele (decisão, convenção,
armadilha, endereço) e não for pessoal nem sigilosa (credencial, dado de pessoa): pergunte item a
item na dúvida. Preferência do usuário (idioma, jeito de responder, como ele trabalha) vai no
`CLAUDE.local.md` da raiz do projeto, fora do git. O sigiloso e o resto ficam só no backup.

- `projeto_existe: false` (pasta movida ou apagada): procure o projeto pelo nome (ex.:
  `Desktop/ANCC` → `Desktop/Projetos/ANCC`) e confirme com o usuário; sem destino, só no backup.
- `projeto: null`: deduza pelo conteúdo e confirme.
- `eh_home: true` (sessões abertas no home): o home não é projeto. Distribua cada fato para o
  projeto de que fala; o genérico (perfil do usuário, feedback de trabalho) é pessoal: no `CLAUDE.local.md` dos projetos
  em que o usuário o quer (pergunte quais), ou só no backup.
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
   `skipDangerousModePermissionPrompt`, `env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE`,
   `permissions.deny`, `sandbox` e `autoMode` (este quando o usuário decidiu mantê-lo) só se o
   usuário já os tinha (com o mesmo valor; não os crie), `<PYTHON>` = o interpretador que o `py.sh` acha nesta máquina (`python3`,
   `python` ou `py`; no Windows, o que `command -v` mostra na pasta `WindowsApps` só se não
   houver outro: é o atalho da Store, que abre devagar) e `<HOME>` = o home com `/` (no Git Bash, `cygpath -m "$HOME"`; trocar as
   barras do caminho do Windows à mão come as barras). Copie `<plugin>/statusline/statusline.py`
   para `~/.claude/` (rodar a skill de novo o atualiza; o hook de abertura avisa se ficar
   velho). Apague `~/.claude/subagent-statusline.py`, se houver: é obsoleto, o padrão
   não traz linha dos subagents. Apague as sobras e o que foi migrado.
2. Valide todo JSON tocado (`jq empty <arquivo>`).
3. Confira: `printf '{}' | CLAUDE_PROJECT_DIR=<raiz> sh <plugin>/scripts/conferir-padrao.sh` não
   imprime nada, e rodar o inventário de novo mostra o global vazio.
4. Resuma o que mudou em cada arquivo/projeto, o que ficou no global e por quê. Diga onde está o
   backup e que ele guarda o `settings.json` global como era (com os valores do `env`): apagar
   depois de conferir.
5. Diga que vale a partir da próxima sessão (confira com `/status` → "Setting sources"), que na
   primeira sessão o Claude Code pede confiança na pasta para instalar o plugin, que o `/model`
   grava no global — o projeto reaplica o Opus 5.6 1M ao abrir, e o hook do padrão avisa — e que
   toda sessão abre em effort medium: o `/effort` muda a sessão (com `s` no seletor, sem gravar no
   global), até `max`, ou liga o `ultracode`, e a próxima volta a medium. A compactação automática fica em 400K no Opus, e
   também no Fable 5.2 e no Mythos 5.2 se a sessão trocar para eles (cada
   requisição relê o contexto inteiro); a sessão que precisar de mais abre com
   `claude --autocompact 1M`. Subir ao Fable 5.2 (ou ao Mythos 5.2, na organização
   que tem acesso) é o último degrau e vale só na sessão:
   `/model`, escolher o modelo e teclar `s`, de preferência depois de `/compact` (o cache é por
   modelo).
