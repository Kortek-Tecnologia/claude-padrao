# padrao — padrão de Claude Code (desenvolvimento)

Plugin **sem MCP**: hooks, agents, skills e status line que aplicam a política de
modelos (Opus decide, Sonnet executa lote com ficha, Haiku coleta) e a regra "tudo no projeto,
global limpo". Uso, instalação e migrações: `README.md`. Como as peças se ligam, a árvore de
decisão de cada hook e o teste de ponta a ponta das skills: `docs/como-funciona.md` — leia antes
de mexer em hook, skill ou teste. Mudou comportamento: atualize o README e esse doc no mesmo
commit (o CI valida os diagramas Mermaid; `.github/scripts/validar-mermaid.mjs`).

## Mapa

| Caminho | Conteúdo |
|---|---|
| `hooks/register.ts` | o mod (TypeScript): linha dos subagents e política de modelos no `agent.spawn`; testes em `hooks/register.test.tsx` |
| `hooks/hooks.json` | liga os seis hooks aos eventos e ferramentas; o mod entra em `modules` |
| `scripts/conferir-padrao.sh` | hook de abertura: só avisa o que saiu do padrão, nunca corrige |
| `scripts/travar-modelo-subagent.sh` | corrige o `model` de cada papel (`env.PADRAO_MODELO_*`) e recusa o que não é haiku, sonnet ou opus |
| `scripts/trava-leitura.sh`, `so-le.sh`, `so-le.awk`, `segmentos.awk`, `segmentos.sh` | trava dos agentes que só leem; a regra mora em `so-le.awk`, o corte em `segmentos.awk`; `so-le.sh` é o núcleo sem o filtro de `agent_type` (o `testar.sh` exercita ele e o hook); POSIX awk (sem `[[:classe:]]` nem `{n}`) |
| `scripts/cobrar-docs.sh` | lembretes de documentação e de revisão no commit; falha aberta |
| `scripts/instruir-compactacao.sh` | instrução do resumo da compactação (`PreCompact`); nunca bloqueia |
| `scripts/cobrar-pergunta.sh` | lembrete das pendências no fim do turno (`Stop`); falha aberta |
| `scripts/desligada.sh` | `desligada` e `normaliza_lista` do `PADRAO_DESLIGAR`, carregadas com `.` pelos cinco scripts que a usam (não é hook) |
| `scripts/py.sh` | acha o Python 3.9+ e roda com `-I` |
| `scripts/opcional.py` | liga e desliga Code Mode e Fable como advisor, fora da política de modelos |
| `agents/` | `coletor`, `leitor`, `revisor` e `executor`; teto de turnos em `maxTurns` |
| `skills/` | os comandos; o `SKILL.md` do `arrumar` fica abaixo de 15 KB (volta inteiro depois da compactação); `atualizar-docs` fica fora do menu (o `cobrar-docs.sh` a cobra) |
| `statusline/` | `statusline.py`, código de terceiro: mantenha o crédito |
| `avaliacao/revisor/` | avaliação do `padrao:revisor` com defeitos plantados (`--conferir` não custa; a rodada de verdade é paga) |
| `avaliacao/ganho/` | benchmark do ganho do plugin no SWE-bench Verified (`--rodar` é pago) |
| `docs/como-funciona.md` | para quem mantém: peças, decisões dos hooks, skills, testes e publicação |
| `README.en.md` | versão curta do README em inglês; mudou no `README.md` o que ela repete (tabelas, requisitos, números, peças do `PADRAO_DESLIGAR`), mude nela |
| `CHANGELOG.md` | uma entrada por versão publicada, para quem usa; as releases do GitHub saem dele |
| `AGENT_LEARNINGS.md` | erros do agente neste repositório e a abordagem certa; lido sob demanda |
| `.claude/rules/` | regras presas a caminhos (`paths:`): scripts e hooks, Python, mod TypeScript, modelos do `aplicar` |

## Regras

- Regra que só vale para certos caminhos mora em `.claude/rules/` (com `paths:`) e carrega quando o Claude lê arquivo de lá: scripts e hooks (sh, awk, jq, custo de processo, `env.PADRAO_*` lidas pelo hook), Python, o mod em TypeScript e os modelos do `aplicar` (carimbo).
- Configuração por projeto vem só por `env.PADRAO_*`.
- `version` no `.claude-plugin/plugin.json`: o aviso de versão nova compara com ela.
  Toda mudança publicada sobe a `version` (semver) e ganha a entrada dela no `CHANGELOG.md`
  (para quem usa; o `testar.sh` cobra; a release no GitHub sai desse texto). O `marketplace.json` da raiz
  publica este mesmo diretório (`source: "./"`).
- Repositório público, licença MIT (`LICENSE`). `statusline/statusline.py` é código de
  terceiro (Jhonatan de Souza), usado com permissão e fora da MIT: mantenha o crédito.
- Settings de plugin descartam `model` e `effortLevel`; por isso a skill `aplicar`
  grava no `.claude/settings.json` do projeto. O plugin não traz `settings.json` na raiz
  (dele só valeriam `agent` e o `subagentStatusLine`, obsoleto); `subagentStatusLine` no global
  é chave fora do padrão.
- Este arquivo mora em `.claude/` porque a raiz do repositório é a raiz do plugin: `CLAUDE.md`
  ali o `claude plugin validate` acusa (não é contexto do plugin). O validador tem de passar
  sem aviso nenhum (`claude plugin validate --strict .`).
- Arquivos em LF (`.gitattributes`).
- Este repositório usa o próprio padrão: `.claude/settings.json`, o bloco no fim deste arquivo e
  `docs/agente/padrao-*.md` são cópias de `skills/aplicar/modelos/` (o `testar.sh` cobra que
  sigam iguais — mudou o modelo, copie de novo). O plugin que roda nas sessões daqui é o
  publicado no marketplace, não a árvore de trabalho; para exercitar a árvore, `--plugin-dir .`.
- Não documente o que o código responde (assinatura, lista de opções, árvore de pastas). O que muda para quem usa vai no `CHANGELOG.md`, o resto do histórico na mensagem do commit; regra nova só com o porquê; o detalhe de uma peça vai na seção dela em `docs/como-funciona.md`, não aqui.

## Revisão

Vale para o `/code-review` local e o `padrao:revisor` (o `/code-review` não lê `REVIEW.md`; esse
arquivo só serve ao Code Review gerenciado do GitHub).

- Não reporte nada em `avaliacao/revisor/base/` nem nos diffs de `avaliacao/revisor/casos.py`:
  são defeitos plantados para avaliar o revisor. `docs/agente/padrao-*.md` são cópias que o
  `testar.sh` confere.
- Grave: a trava de leitura deixar gravar ou executar; hook que falha aberto onde fecha (ou o
  contrário); sh ou awk fora do POSIX; processo novo no caminho de toda chamada; mudança
  publicada sem `version` nova e entrada no `CHANGELOG.md`; modelo de `skills/aplicar/modelos/`
  sem carimbo novo; crédito da `statusline.py` removido.
- Redação e estilo de documentação: no máximo três achados por revisão.

## Testes

`bash scripts/testar.sh`: decisões dos seis hooks, scripts Python, carimbos e cópias do padrão; não
cobre o texto das skills. Depois, `claude plugin validate --strict .` (e `claude plugin test .` se o
mod mudou). O CI roda no Ubuntu (dash, mawk), no Windows (Git Bash) e no macOS (bash 3.2, BSD, zsh).
Roteiro das skills, de ponta a ponta: `docs/como-funciona.md#testes`.

<!-- padrao:inicio — gerado pelo plugin padrao (/padrao:aplicar), modelo 2.20.0; edite no plugin, não aqui -->
## Claude Code: padrão do projeto

Configuração só no projeto (`.claude/settings.json` time, `.claude/settings.local.json`
pessoal); global limpo. Se o hook do plugin `padrao` avisar que algo saiu do lugar (o `/model`
grava no global), peça ao usuário para rodar `/padrao:aplicar`: só ele chama esse comando.

**Opus decide, Sonnet executa lote com ficha, Haiku coleta** — subagent sem `model` roda em sonnet; coleta pede `haiku`. São os modelos padrão dos papéis; o projeto os troca por `env.PADRAO_MODELO_*` (detalhe em `docs/agente/padrao-modelos.md`).

| Papel | Agente |
|---|---|
| decidir e o difícil — plano, arquitetura, bug sem pista; a mudança de poucas chamadas de ferramenta, em sessão ainda curta | a sessão (opus); `Plan` |
| executar lote com ficha fechada (arquivos, mudança, aceite, verificação que roda): o de muitos passos, e todo lote quando a sessão já está longa | `padrao:executor` (sonnet) |
| revisar diff grande ou arriscado, antes do commit | `padrao:revisor` (sonnet, só lê) |
| coletar — busca, leitura, log, saída de CI | `padrao:coletor` (haiku, só lê); `Explore` |

### Decida e siga; pare só no irreversível

- **Reversível → siga com a recomendada.** Editar código e arquivos do projeto, criar branch,
  rodar teste, build e comando local, instalar dependência no projeto, repetir o comando seguro
  que falhou por erro passageiro: escolha a opção que você recomendaria, faça e conte depois.
- **Irreversível → pare e pergunte:** commit, push, merge, deploy, publicar, apagar o que você
  não criou, dado de produção, mexer no global (`~/.claude`), mensagem para uma pessoa fora da
  sessão (e-mail, chat, comentário em PR ou issue), compra, serviço pago ou recurso de nuvem que
  gera cobrança. Push e merge também pedem confirmação pela permissão `ask` do projeto.
  Antes de todo commit, a skill `padrao:atualizar-docs` acerta a doc que o diff deixou falsa.
  Autorizado uma vez, vale até o fim daquele trabalho (subagent incluso: cite a autorização);
  volte só se o risco for maior do que o usuário aprovou.
- **Dúvida que um comando responde, rode o comando.** Pergunta cuja resposta só pode ser "sim",
  siga sem perguntar.
- **No meio do trabalho, pergunte só gosto ou produto que só o usuário decide:** uma pergunta
  por vez, no `AskUserQuestion`, com a recomendada primeiro. Enquanto espera, adiante o que não
  depende dela.
- **No relatório final, liste as decisões tomadas sozinho** que o usuário pode querer desfazer.

### Ao encerrar: pergunta com opções, não pendência em aberto

A resposta que terminaria com "não fiz commit", "quer que eu…?", "posso…", "falta…" ou
"sugiro…" termina com uma chamada `AskUserQuestion` no lugar da frase: uma pergunta por
pendência, a opção recomendada primeiro, com "(Recomendado)" no rótulo, e "deixar como está"
entre elas. O que é reversível e
do pedido, faça antes, sem perguntar. Sem a ferramenta (`claude -p`), liste as opções com a
recomendada marcada. Um hook do plugin lembra disso uma vez por turno.

### Contexto sob demanda

Estes arquivos não carregam sozinhos: leia o que a tarefa pedir, quando pedir.

| Arquivo | Leia quando |
|---|---|
| `AGENT_LEARNINGS.md` | antes de tarefa que altera arquivos; e ao errar, para registrar (formato no arquivo) |
| `docs/agente/padrao-modelos.md` | antes de delegar a subagent, montar Workflow ou propor subir effort ou modelo |
| `docs/agente/padrao-configuracao.md` | ao mexer em settings, plugins, MCP, memória ou status line |

Registre em `AGENT_LEARNINGS.md` todo erro que custou retrabalho (o usuário corrigiu, comando ou
teste falhou por suposição errada, hook recusou, algo refeito); subagent devolve o erro e a
sessão registra. Contexto do projeto que não vale em toda sessão não engorda este arquivo: vai
para `docs/agente/<tema>.md`, com uma linha "Leia quando" na seção do projeto
`## Contexto sob demanda` (fora deste bloco); regra presa a caminhos vai para `.claude/rules/`
com `paths:`.

### Compact instructions

Ao compactar, preserve: o plano aprovado e o que falta dele, as decisões tomadas (e as que o
usuário pode querer desfazer), os arquivos alterados e a saída real da última verificação.
<!-- padrao:fim -->
