# Aplicar — o plano (passo 2)

Lido pelo `SKILL.md` desta skill antes de montar o plano. Destinos:

| Item global | Vai para |
|---|---|
| `model`, `effortLevel`, `modelSettings`, `fallbackModel`, `cleanupPeriodDays`, `workflowSizeGuideline`, `disableClaudeAiConnectors` (destino `padrao`) | descartados: o `modelos/settings.json` fixa Opus 5.6 1M, effort medium, subagents Sonnet 5.6 e Haiku 5.5 effort medium, transcripts por 14 dias, workflow orientado a menos de 10 agentes (`medium`), conectores do claude.ai desligados, e sem `fallbackModel` (sem a chave, indisponibilidade não troca de modelo) |
| `autoMemoryDirectory`, `autoDreamEnabled` (destino `descartar`) | descartados: auto memory desligado |
| `maxEffortLevel`, `alwaysThinkingEnabled`, `env.MAX_THINKING_TOKENS`, `env.CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING`, `env.CLAUDE_CODE_MAX_OUTPUT_TOKENS` (destino `descartar`) | descartados: sobras de modelo antigo; o teto global prenderia todo modelo abaixo de `max` em todo projeto (vale o menor) |
| `env.*` que o modelo já define (destino `padrao`) | descartados: o `modelos/settings.json` fixa |
| chaves `time` (`env.*` comuns, `hooks`, `permissions.ask`, `enabledPlugins`, `extraKnownMarketplaces`) | `.claude/settings.json` dos projetos que usam; hook que vier com `(oculto)` no comando tem cara de segredo: não o copie do inventário, peça ao usuário para movê-lo à mão |
| chaves `local` (`env.*` com nome de segredo — TOKEN, KEY, SECRET, PASS, AUTH, URL…; `permissions.additionalDirectories`; `language`, `tui`, `theme`, `switchModelsOnFlag`…) | `.claude/settings.local.json` (fora do git) |
| `outputStyle` (destino `local`) | o projeto leva o `outputStyle` do modelo (`Concise`); o que o usuário tinha no global só vai para o `.claude/settings.local.json` se ele quiser manter outro estilo: pergunte, com "Concise do padrão" como recomendada |
| `advisorModel` (destino `local`; o `/advisor` o grava no global) | `.claude/settings.local.json` só dos projetos em que o usuário quer o advisor — pergunte quais |
| `env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE` (destino `global`) | fica no global: o Claude Code a descarta dos settings de projeto |
| `permissions.allow` (destino `avaliar`) | pergunte regra a regra: do time → `.claude/settings.json`; liberação pessoal → `.claude/settings.local.json`; regra ampla (`Bash`, `Bash(*)`, `PowerShell(*)`, interpretador com curinga como `Bash(python*)` ou `Bash(sh *)`) tem "descartar" como recomendada: libera qualquer comando, inclusive o que passa por fora do `deny`; regra que vier com `(oculto)` tem cara de segredo: não a copie do inventário, peça ao usuário para movê-la à mão |
| `permissions.defaultMode`, `skipDangerousModePermissionPrompt` | ficam no global (únicas), se já existem; o padrão não as cria |
| `permissions.deny`, `sandbox` (destino `global`) | ficam no global, se já existem: valem para toda pasta e são escolha de quem usa a máquina; o padrão não os cria |
| `autoMode` (só vale em user/managed) | descartar se desatualizado (repo confiável que não existe mais etc.); senão pergunte — mantido, fica no global. Lista de `environment`, `allow`, `soft_deny` ou `hard_deny` sem o item `"$defaults"` substitui as regras embutidas do Claude Code em vez de somar a elas: proponha acrescentá-lo (recomendada) |
| destino `avaliar` | pergunte |
| `settings.local.json` global, `settings.json.*` (backups) | apagar (o Claude Code não lê) |
| `~/.claude/CLAUDE.md` | o que vale para o projeto e o time: `CLAUDE.md` dele; preferência pessoal (idioma, jeito de responder, atalho do usuário): `CLAUDE.local.md` na raiz dos projetos em que o usuário a quer (pergunte quais), fora do git |
| `agents/`, `commands/`, `skills/` (menos `synced/`), `output-styles/`, `rules/`, `workflows/` | `.claude/<mesmo>` dos projetos que usam; de terceiro ou pessoal → também no `.gitignore` |
| status line (`statusline*`) | substituída pela do padrão (passo 8); a antiga só no backup |
| `subagentStatusLine` e `~/.claude/subagent-statusline.py` | saem: obsoletas, o padrão não traz linha dos subagents |
| plugin no escopo user | `claude plugin install <p> --scope project` nos projetos que usam (rode de dentro de cada um); depois `claude plugin uninstall <p> --scope user` |
| MCP escopo user | `.mcp.json` na raiz dos projetos que usam — pergunte quais; depois `claude mcp remove <nome> --scope user` |
| MCP escopo local de um projeto | `.mcp.json` daquele projeto; depois, de dentro dele, `claude mcp remove <nome> --scope local` |
| memória `~/.claude/projects/<x>/memory` ou `<projeto>/.claude/memoria/` | texto no `CLAUDE.md` do projeto, se for fato durável dele; preferência pessoal no `CLAUDE.local.md`; o resto só no backup (ver 5) |

**`AGENTS.md` do projeto entra no plano.** O Claude Code só lê `AGENTS.md` enquanto não há
`CLAUDE.md` na pasta nem acima dela — e o passo 7 cria o `CLAUDE.md`. Sem import, as instruções
do time saem do contexto sem aviso. Para cada `AGENTS.md` versionado que o `CLAUDE.md` da mesma
pasta não importa (`@AGENTS.md` fora de crase), uma linha no plano, com o tamanho (`wc -l`): na
raiz, `@AGENTS.md` na primeira linha do `CLAUDE.md`; em subpasta, um `<pasta>/CLAUDE.md` só com
`@AGENTS.md` (ou a linha no que já existir), que carrega quando o Claude lê arquivo de lá. O
import soma à carga fixa: o que o usuário não quiser importar fica de fora e vai para o resumo.

**Instrução escrita para modelo antigo entra no plano.** Procure, fora do bloco do padrão, no que o
projeto dá ao Claude (o que não existir, o `grep` ignora):

    grep -rnEi 'sacrifi.{0,20}(gram|concis)|(ignore|dispense|abra m.{1,2}o d|sem se preocupar com).{0,12}gram.{1,2}tica|telegr.{1,2}fic|think (step|hard)|pense (passo a passo|bem)|passo a passo antes de responder|(show|write|mostre|escreva|explique).{0,15}(your|seu) (reasoning|thinking|racioc.{1,2}nio)|(opus|sonnet|haiku)[ -](4|5[.-]?[0-5])([^0-9]|$)|claude-3|budget_tokens' CLAUDE.md CLAUDE.local.md AGENTS.md .claude/CLAUDE.md .claude/rules .claude/skills .claude/agents .claude/commands 2>/dev/null

Leia cada linha achada: o `Haiku 5.5` é o do padrão, e citação de histórico fica. Uma linha no plano
por achado de verdade, com o texto novo:

| Achado | O que fazer | Por quê |
|---|---|---|
| sacrificar gramática, texto telegráfico | tirar | o Opus 5.6 já é conciso; com a regra, escreve pior |
| "pense passo a passo", "pense bem" | tirar | quem controla é o effort |
| mandar escrever o raciocínio na resposta | tirar, ou pedir só a conclusão com o motivo | o Opus 5.6 pode recusar a mensagem |
| modelo antigo pelo nome ou ID | trocar pelo alias (`opus`, `sonnet`, `haiku`) | o ID preso não acompanha a troca de modelo |

Sem achado, uma frase no resumo. `IMPORTANTE`, `NUNCA` e afins e o que mais envelheceu no texto são
do `/padrao:arrumar`. O `/doctor prompt-audit` do Claude Code faz auditoria mais larga e só relata:
cite-o no resumo final quando houver achado.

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
o inventário mostra com `?(oculto)` — a query ou o usuário dela levam credencial; argumento
que o inventário mostra com `(oculto)`): o
`.mcp.json` não pode ir ao git com o valor. Ou use `${VAR}` no `.mcp.json` e a variável no
ambiente do usuário, ou ponha `.mcp.json` no `.gitignore`. Pergunte qual; copie o valor do
`~/.claude.json` sem mostrá-lo. Argumento posicional com cara de credencial que o inventário
não marcou: pergunte ao usuário antes de copiar.
