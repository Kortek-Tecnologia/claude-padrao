# padrao

[![testes](https://github.com/Kortek-Tecnologia/claude-padrao/actions/workflows/testes.yml/badge.svg)](https://github.com/Kortek-Tecnologia/claude-padrao/actions/workflows/testes.yml)

A [Claude Code](https://code.claude.com) plugin that puts every project on the same standard
and keeps it there with hooks instead of discipline: configuration lives **in the project** and
the global `~/.claude` stays clean, read-only agents are **locked to reading**, documentation
stays **short and true**, and each role runs on a fixed model of the **5.5 family** (Opus
decides, Sonnet executes a specified batch, Haiku collects; these are defaults, see
[Configure](#configure)).

Works on Windows (Git Bash) and Linux. On macOS the hooks pass in CI (bash 3.2, BSD awk and
zsh); the skills have not been exercised there yet.

> **The plugin speaks Portuguese.** "Padrão" means "standard". The commands, the hook messages
> Claude reads, the skills and the text the plugin writes into your project's `CLAUDE.md` are in
> Brazilian Portuguese, and so is what lands in your repository. How well it works in a session
> held in another language was not measured. This page is a shorter English version of the
> [README in Portuguese](README.md), which is the reference: where the two disagree, that one
> is right.

- [What it solves](#what-it-solves) · [Get started in five minutes](#get-started-in-five-minutes)
- [What was measured](#what-was-measured)
- [Commands](#commands) · [What runs by itself](#what-runs-by-itself)
- [Models and delegation](#models-and-delegation) · [Configure](#configure)
- [Install](#install) · [Update](#update) · [Undo](#undo)
- [Security and limits](#security-and-limits) · [Contributing](#contributing) · [License](#license)

## What it solves

| Problem | What the plugin does |
|---|---|
| Loose configuration in `~/.claude` changes behavior from one project to the next and nobody sees it | Moves everything into the project, versioned; the global keeps only the terminal interface |
| Documentation that lies (wrong port, stale command) and a bloated `CLAUDE.md`, paid for in every session | `/padrao:arrumar` surveys and fixes it with one OK; before each commit, the docs the diff made false are corrected. What the code already answers is not documented |
| Misplaced files, `_final` copies, versioned leftovers and floating versions (`latest`, a branch, no lockfile) that change the build with no one touching it | `/padrao:arrumar` checks the structure against the project's own conventions and pins versions to the ones in use |
| A collection or review subagent, which should only read, writing files or running a command that changes the project | Read-only lock: in those agents every Bash command goes through a list of read commands, and every tool that writes is closed |
| A subagent inheriting the session's model, or starting on a model outside the agreement, with no one noticing | A fixed model per role, enforced by a hook; `/padrao:medir` shows, from the transcripts, whether delegation happened |

## Get started in five minutes

1. **Install it in the project.** From the project directory, without touching the global
   (requirements in [Install](#install)):

   ```
   claude plugin marketplace add Kortek-Tecnologia/claude-padrao --scope project
   claude plugin install padrao@claude-padrao --scope project
   ```

   Installing writes only the marketplace and the plugin to the project's
   `.claude/settings.json`. Once installed, the hooks already apply to sessions in that project
   (see [What runs by itself](#what-runs-by-itself)).
2. **Look before you change anything.** In a session, `/padrao:aplicar só o plano` ("plan
   only") reads your `~/.claude` and the project, shows item by item what would go where, and
   stops: it writes nothing. `/padrao:medir` is also read-only: it shows, from this machine's
   transcripts, which model ran each part of the work and what it cost at list price.
3. **Apply with one OK.** `/padrao:aplicar` shows the same plan, waits for your OK, and saves
   the global as it was before writing.
4. **Not for you?** The way back is in [Undo](#undo).

## What was measured

What has a number is here, and so is what does not. Details and the limits of each measurement
are in [`docs/como-funciona.md`](docs/como-funciona.md) (Portuguese).

- **Reviewer** (`padrao:revisor`, Sonnet 5.5): on 18 test diffs it found the 12 planted defects,
  at the expected location, and reported no false defect on the 6 control diffs. The set is
  saturated: it works as a regression test, not as proof that it finds any bug.
- **Read-only lock**: in a real session, of 14 commands requested verbatim from a read-only
  agent, the 5 read commands ran and the 9 that write were denied, with the repository unchanged
  at the end. Each hook's decisions are checked on every push and pull request, on Ubuntu,
  Windows and macOS.
- **Reviewer**: over 14 days of real use, 25 of 31 reviews brought a finding the session fixed;
  in one project it came in on at most 2 of about 14 commits of 200+ lines of code, so the plugin
  now reminds about it on a large commit. Not yet measured: how many reminders are followed.
- **Compaction ceiling at 400K**: over 14 days of real use in two projects, compaction fired
  more than 30 times, at a median of 365K, and no request went above 367K. Simulated on the
  same transcripts, a lower ceiling does not cut cost in a way that holds (4% to 6%, within
  the simulation's error): after compacting, the context is already back at 100K to 125K.
- **Cost savings: not demonstrated.** In the gain benchmark (SWE-bench Verified issues in
  sympy, Claude Code without and with the plugin, Opus 5.5 in both), accuracy was the same (15 of
  21 attempts in each arm — the batch's 7 issues, 3 sessions per arm — no regression), no
  session delegated, and the cost difference stayed within noise. On short tasks the plugin
  neither hurts nor helps; gain on long sessions, where per-role models would matter, was not
  measured.

## Commands

| Command | When | Asks |
|---|---|---|
| `/padrao:aplicar [só o plano]` (apply) | when adopting the standard, or when the session-start hook warns | one OK on the plan |
| `/padrao:arrumar [focus]` (tidy up) | when the documentation or `CLAUDE.md` has aged | one OK on the plan |
| `/padrao:reorganizar [from → to]` (reorganize) | to move the source files `arrumar` left in its report | one OK on the list |
| `/padrao:medir` (measure) | to see whether the model policy took hold | nothing |
| `/padrao:code-mode ligar` (or `desligar`) | optional: Claude Code's Code Mode, on this machine | nothing |
| `/padrao:advisor ligar` (or `desligar`) | optional: Fable 5.2 as advisor, in this project | nothing |

All six run only when you call them: Claude never triggers one by itself. `ligar` and
`desligar` mean "turn on" and "turn off".

- **`/padrao:aplicar`** inventories the global (read-only; for `env` and MCP, names only),
  proposes a destination for each item, and after your OK backs the global up to
  `.claude/backup-global-<date>/` (outside git), writes the project's `.claude/settings.json`,
  `.claude/settings.local.json`, `.mcp.json` and a short block in `CLAUDE.md`, then cleans the
  global.
- **`/padrao:arrumar`** surveys the project in three tracks (the system according to the code,
  infrastructure and file structure, and what the documentation says), brings one plan to one
  OK, and executes it in batches: executor, reviewer, a verification that really runs, one
  commit per batch on a `padrao/arrumar-<date>` branch, no push. It changes documentation, file
  structure, pinned versions, `CLAUDE.md` and infrastructure; in code, only comments and
  docstrings.
- **`/padrao:reorganizar`** executes the "from → to" list of source files, only with a
  verification that runs and passes before any move, with a clean git tree and, with no
  argument, a still-valid `_audit/` survey (otherwise it asks for `/padrao:arrumar só a estrutura`). It moves with `git mv` and fixes every
  reference; it does not refactor.
- **`/padrao:medir`** reads the project's local transcripts (last 14 days) and reports subagent
  calls per model, tokens, estimated cost at list price, context size per request, and how many
  commits had a verification and the docs check before them.

The full description of each command, with diagrams, is in the
[README in Portuguese](README.md#os-comandos).

## What runs by itself

| Piece | When | What it does |
|---|---|---|
| Session-start hook | when a session opens or resumes | warns (never fixes) if something went back to the global, if the project left the standard, if an environment variable bypasses the policy, or if there is a new plugin version |
| Model hook | every subagent call | corrects the model of the fixed roles and refuses a model outside the policy |
| Model lock in the mod | every agent about to start, where plugin mods run (2.1.326+) | the same policy for a workflow's `agent()` and for teammates; refuses read-only agents as teammates |
| Read-only lock | Bash, MCP and writing tools, in read-only agents | lets `Explore`, `coletor`, `leitor` and `revisor` only read: anything that writes, redirects or executes is denied, with the reason |
| `atualizar-docs` | before each commit | fixes only the documentation the diff made false (port, command, variable, path); runs in a Sonnet subagent |
| Docs reminder | every `git commit` Claude runs | if `atualizar-docs` has not run since the previous commit, refuses once and asks for it; the retry passes; a docs-only change passes without a reminder |
| Review reminder | a main-session `git commit` with 200+ changed lines of code | if no `padrao:revisor` (or `code-review` / `security-review`) ran in the session, refuses once and asks for the reviewer, passing it the project's verification output; the retry passes; only source code counts, and when it cannot tell where the commit runs it stays quiet |
| Compaction instruction | every compaction | tells the summary what to keep: plan, decisions, changed files, last verification, authorizations |
| Open-items reminder | every end of turn in the main session | if the answer ends with an offer or an open item ("want me to…?", "I did not commit"), refuses once and asks Claude to turn it into a question with options |
| Status lines | always | model, effort, context, limits and cache; one line per subagent |

## Models and delegation

- The session runs on **Opus 5.5 with 1M context**, effort **medium**. It decides, plans and
  takes the hard parts. On Opus, Sonnet and Haiku the effort ceiling is **high**
  (`maxEffortLevel`): a request above it runs at high.
- A batch with a closed spec (files, change, acceptance criteria, a verification that runs)
  goes to `padrao:executor` (**Sonnet**) when it has many steps or the session is already long.
- A large or risky diff goes through `padrao:revisor` (**Sonnet**, read-only) before the commit.
- Search, reading and logs go to `padrao:coletor` or `Explore` (**Haiku**, read-only).
- Collector and reader compact at 100K (`autoCompactWindow`). Each agent has a turn cap
  (`maxTurns`: collector and reader 30, reviewer 40, executor 100); at the cap it stops and
  returns what it has.
- A subagent with no `model` runs on Sonnet, not on the session's Opus. Fable 5.2 and
  Mythos 5.2 are a step up for the session only: in a subagent they are refused.
- Automatic compaction fires at 400K tokens in the session, because every request re-reads the
  whole context.

## Configure

Some pieces can be turned off per project with the `PADRAO_DESLIGAR` variable in the `env` of
`.claude/settings.json` (for the team) or `.claude/settings.local.json` (for you only; the
local file wins). It lists the pieces, separated by commas, spaces, tabs or line breaks:

```json
{
  "env": { "PADRAO_DESLIGAR": "pendencias" }
}
```

| Piece | What it turns off |
|---|---|
| `abertura` | the session-start warning, entirely |
| `global` | only the checks on what lives in `~/.claude`; the project checks and the new-version notice stay |
| `modelo` | the model policy: a subagent starts on the requested model (read-only agents are still refused as teammates) |
| `docs` | the reminder to run `atualizar-docs` before `git commit` |
| `revisao` | the reminder to call `padrao:revisor` before a `git commit` of 200+ lines of code |
| `pendencias` | the open-items reminder at the end of the turn |
| `compactacao` | the instruction on what to keep when compacting |
| `linha` | the plugin's subagent status line: Claude Code's own stays |

The read-only lock has no switch. When a piece is off, the session-start hook says which.

The model of each role can be changed in the same `env`:

| Variable | Role | Who runs on it | Default |
|---|---|---|---|
| `PADRAO_MODELO_PLANO` | plan | `Plan` | `opus` |
| `PADRAO_MODELO_EXECUCAO` | execute a specified batch | `padrao:executor` | `sonnet` |
| `PADRAO_MODELO_REVISAO` | review a diff | `padrao:revisor` | `sonnet` |
| `PADRAO_MODELO_COLETA` | collect | `Explore`, `padrao:coletor`, `padrao:leitor` | `haiku` |

Only `haiku`, `sonnet` and `opus` are accepted, written exactly like that. Any other value
falls back to the role's default, and the session-start hook says so.
`PADRAO_DESLIGAR=modelo` wins over these variables.

## Install

Requirements:

- Claude Code **v2.1.326+** for the subagent status line and the model lock on workflows and
  teammates (both come from a plugin mod, on accounts with plugin mods enabled). Without it the
  rest works. The minimum the manifest declares is v2.1.317. Fable 5.2 as advisor needs v2.1.321
  and Code Mode v2.1.323.
- Windows: **Git Bash** (the hooks run in `bash`).
- **jq**: `winget install jqlang.jq` | `sudo apt install jq`. Without it the read-only agents
  lose Bash (the lock fails closed), the model hook decides by the fields it reads with a regex,
  and the session-start hook goes silent, with no warning. The docs and review reminders also
  go silent, and the commit goes ahead.
- **Python 3.9+** for the skills.
- **GNU sed 4.3+ and gawk** for read-only agents to use sed and awk (only with `--sandbox`).
  With mawk, the Debian/Ubuntu default, their awk stays denied.

From the project directory, project scope (nothing in the global):

```
claude plugin marketplace add Kortek-Tecnologia/claude-padrao --scope project
claude plugin install padrao@claude-padrao --scope project
```

Then, in a session: `/padrao:aplicar`. Whoever clones a project that already has the standard
gets the plugin when opening it, after accepting the folder trust dialog.

## Update

The standard's `.claude/settings.json` turns on `autoUpdate` for the `claude-padrao`
marketplace. Claude Code fetches the new version up to 10 minutes after the first message; an open
session stays on the old one until `/reload-plugins`. If the installed version falls behind, the
session-start hook warns with the command:

```
claude plugin update padrao@claude-padrao --scope project
```

A project without `autoUpdate` (installed before the standard wrote it) does not get updates on
its own; the hook warns: run the command above once, then `/padrao:aplicar`.

**A project from an old marketplace** (`padrao@kortek-tools` or `padrao@padrao`), from inside it:

```
claude plugin uninstall padrao@kortek-tools --scope project
claude plugin marketplace add Kortek-Tecnologia/claude-padrao --scope project
claude plugin install padrao@claude-padrao --scope project
```

Then `/padrao:aplicar` replaces `extraKnownMarketplaces` and `enabledPlugins`.

What changed in each version, which ones close a security hole and which ones ask you to run
`/padrao:aplicar` again: [CHANGELOG.md](CHANGELOG.md) (Portuguese) and the
[releases](https://github.com/Kortek-Tecnologia/claude-padrao/releases).

## Undo

`/padrao:aplicar` only writes after your OK and, before that, copies the global as it was to
the project's `.claude/backup-global-<date>/` (outside git; run from the home, `~`, which is
not a project, it goes to `~/Documents/backup-claude-global-<date>/`). While that backup exists you can
go back:

1. **Project.** What it wrote shows up in `git status`: `.claude/settings.json`, the block
   between `<!-- padrao:inicio` and `<!-- padrao:fim -->` in `CLAUDE.md`,
   `docs/agente/padrao-*.md`, `AGENT_LEARNINGS.md` (if it did not exist), lines in `.gitignore`
   and, if the global had an MCP server, `.mcp.json`. `CLAUDE.local.md` and `.claude/settings.local.json`
   (outside git, and not in the backup) do not show in `git status`: undo them by hand. Before the commit, `git restore` the
   changed files and delete the new ones; after it, `git revert`.
2. **Global.** Copy `settings.json` and whatever else is in the backup back to `~/.claude/`.
   The standard's status line is `~/.claude/statusline.py`: delete it if the restored
   `settings.json` does not point to it.
3. **User MCP.** The backup does not include `~/.claude.json`, which holds tokens. A server
   that moved from user scope to the project's `.mcp.json` goes back by hand, with
   `claude mcp add --scope user`.
4. **Plugin.**

   ```
   claude plugin uninstall padrao@claude-padrao --scope project
   claude plugin marketplace remove claude-padrao --scope project
   ```

If you only installed and never ran `/padrao:aplicar`, step 4 is enough.

## Security and limits

- **Read-only lock, closed by default.** Each segment of a command must start with a known
  reader and must not write; sed and awk only with `--sandbox`. Backticks, heredocs, `$"…"` and
  shell arithmetic are refused, and so is what only zsh (the macOS shell) expands, such as
  `$X[…]` and `$=X`. If the hook itself fails, the call is blocked. One case remains: entering
  a versioned bare repository with a hostile config (`git config --global
  safe.bareRepository explicit` closes it). Not measured: zsh with user options (`setopt`) or
  global aliases, and zsh versions other than 5.9.
- **Push, merge and edits to the global config ask first.** The standard's
  `.claude/settings.json` has `permissions.ask` for `git push`, `gh pr merge` (Bash and
  PowerShell) and for editing `~/.claude/settings.json`, `~/.claude/CLAUDE.md` and
  `~/.claude.json`: Claude Code asks even in bypass or auto mode, and matches each command of a
  compound line (`a && git push`). It does not catch `git -C dir push` or `sh -c 'git push'`.
  Since `/padrao:aplicar` writes to the global config, Claude Code also asks to confirm those
  steps.
- **`Concise` output style.** The standard sets `outputStyle: "Concise"` (built-in): the answer
  starts with the result, with no preamble or recap, and keeps explanations you asked for,
  errors, security warnings and destructive-action confirmations complete. To use another
  style, set `outputStyle` in `.claude/settings.local.json`: the project's value is checked,
  yours is not.
- **Docs, review and open-items reminders, open by default.** They are reminders, not locks:
  each refuses once and the retry passes, and if the hook fails the commit or the turn goes
  through. The open-items reminder recognizes phrases in Portuguese and English and errs both
  ways.
- **Reading `.env` is denied** by a permission rule in the standard's settings (`.env`,
  `.env.local`, `.env.*.local`, `.env.production`). It is a Claude Code permission rule, not a
  sandbox: `grep -r` on the folder, a script that reads the file, or another name
  (`.env.staging`) are not covered.
- **Secrets.** The inventory never prints a variable's value, nor an option's value in MCP `args`. The backup keeps the global
  `settings.json` as it was, with its `env` values: it stays outside git, and it is worth
  deleting after you check the migration.
- **Third-party repositories.** The `PADRAO_*` variables come from the project's
  `.claude/settings.json`. Whoever writes that file can turn pieces off, including the
  session-start warning. When you clone a project that is not yours, read the `env` in its
  settings before opening a session. The read-only lock cannot be turned off that way.
- **Found a hole?** Report it privately, as [SECURITY.md](.github/SECURITY.md) says; do not
  open a public issue with the command that gets through the lock.

The complete list is in the [README in Portuguese](README.md#segurança-e-limites).

## Contributing

```
bash scripts/testar.sh
claude plugin validate --strict .
```

CI runs `testar.sh` on Ubuntu, Windows and macOS and
`claude plugin validate --strict` on every push, and checks the Mermaid diagrams too. How the pieces fit, each hook's
decision tree and the end-to-end test of the skills are in
[docs/como-funciona.md](docs/como-funciona.md), and the rules for proposing a change in
[CONTRIBUTING.md](.github/CONTRIBUTING.md) (both in Portuguese).

## License

MIT ([LICENSE](LICENSE)). The main status line (`statusline/statusline.py`) is by
[Jhonatan de Souza](https://github.com/Jhonatan-de-Souza/claude-code-statusline) (commit
44e9e48), included with the author's credit and permission, and is outside this repository's
MIT license.
