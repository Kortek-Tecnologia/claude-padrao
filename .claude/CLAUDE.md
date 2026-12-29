# padrao — padrão de Claude Code (desenvolvimento)

Plugin **sem MCP**: hooks, agents, skills e status line que aplicam a política de
modelos (Opus decide, Sonnet executa lote com ficha, Haiku coleta) e a regra "tudo no projeto,
global limpo". Uso e instalação: `README.md`; o que muda entre versões: `CHANGELOG.md`. Como as
peças se ligam, a árvore de decisão de cada hook e o teste de ponta a ponta das skills:
`docs/como-funciona.md` — leia antes de mexer em hook, skill ou teste. Mudou comportamento:
atualize o README e esse doc no mesmo commit (o CI valida o plugin e os diagramas Mermaid;
`.github/scripts/validar-mermaid.mjs`).

## Regras

- Configuração por projeto vem só por `env.PADRAO_*` (`PADRAO_DESLIGAR`, `PADRAO_VERIFICACAO`). Peça nova entra só se mantém um padrão de trabalho ou de organização; o que é opcional, experimento ou medição pontual fica fora do plugin (a 3.0.0 tirou o que tinha entrado assim).
- `version` no `.claude-plugin/plugin.json`: o aviso de versão nova compara com ela.
  Toda mudança publicada sobe a `version` (semver) e ganha a entrada dela no `CHANGELOG.md`
  (para quem usa; o `testar.sh` cobra; a release no GitHub sai desse texto). O `marketplace.json` da raiz
  publica este mesmo diretório (`source: "./"`).
- Repositório público, licença MIT (`LICENSE`). `statusline/statusline.py` é código de
  terceiro (Jhonatan de Souza), usado com permissão e fora da MIT: mantenha o crédito.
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

Vale para o `/code-review` local e o `padrao:revisor`. Mora aqui, e não num `REVIEW.md`, porque
os dois leem o `CLAUDE.md`; o `REVIEW.md` (da branch padrão) só o `/code-review` e o Code Review
gerenciado leem, o `padrao:revisor` não.

- `docs/agente/padrao-*.md` são cópias que o `testar.sh` confere: não reporte nelas.
- Grave: a trava de leitura deixar gravar ou executar, ou passar a interpretar o shell (ela nega
  o que teria de interpretar: variável, substituição, várias linhas); hook que falha aberto onde fecha (ou o
  contrário); sh ou awk fora do POSIX; processo novo no caminho de toda chamada; mudança
  publicada sem `version` nova e entrada no `CHANGELOG.md`; modelo de `skills/aplicar/modelos/`
  sem carimbo novo; crédito da `statusline.py` removido.
- Redação e estilo de documentação: no máximo três achados por revisão.

## Testes

`bash scripts/testar.sh`: decisões dos sete hooks, scripts Python, carimbos e cópias do padrão; não
cobre o texto das skills. Os casos moram em `scripts/testes/<tema>.sh`, carregados em ordem pelo
`testar.sh` no mesmo shell. No meio do trabalho, só o tema da mudança (`bash scripts/testar.sh 65`):
a rodada inteira leva de 4 a 8 min no Windows e roda uma vez, antes de publicar. Depois, `claude plugin validate --strict .`. O CI roda no Ubuntu (dash, mawk, zsh) e no Windows (Git Bash).
Roteiro das skills, de ponta a ponta: `docs/como-funciona.md#testes`.

<!-- padrao:inicio — gerado pelo plugin padrao (/padrao:aplicar), modelo 4.11.0; edite no plugin, não aqui -->
## Claude Code: padrão do projeto

Configuração só no projeto (`.claude/settings.json` time, `.claude/settings.local.json`
pessoal); global limpo. Se o hook do plugin `padrao` avisar que algo saiu do lugar (o `/model`
grava no global), peça ao usuário para rodar `/padrao:aplicar`: só ele chama esse comando.

**Opus decide, Sonnet executa lote com ficha, Haiku coleta** — subagent sem `model` roda em sonnet; coleta pede `haiku` (detalhe em `docs/agente/padrao-modelos.md`).

| Papel | Agente |
|---|---|
| decidir e o difícil — plano, arquitetura, bug sem pista; a mudança de poucas chamadas de ferramenta, em sessão ainda curta | a sessão (opus); `Plan` |
| executar lote com ficha fechada (arquivos, mudança, aceite, verificação que roda): o de muitos passos, e todo lote quando a sessão já está longa | `padrao:executor` (sonnet) |
| revisar diff grande ou arriscado, antes do commit | `padrao:revisor` (sonnet, só lê) |
| olhar de fora sobre o que alguém vai ver, antes de entregar | `padrao:critico` (opus, só lê) |
| coletar o que é amplo — busca em muitos arquivos, log longo, saída de CI; a coleta de poucas chamadas, a sessão faz | `padrao:coletor` (haiku, só lê); `Explore` |

### Decida e siga; pare só no irreversível

- **Reversível → siga com a recomendada** e conte depois: editar, criar branch, rodar teste,
  build e comando local, instalar dependência no projeto.
- **Irreversível → pare e pergunte:** commit, push, merge, deploy, publicar, apagar o que você
  não criou, dado de produção, mexer no global (`~/.claude`), mensagem para uma pessoa fora da
  sessão, compra, serviço pago ou recurso de nuvem que gera cobrança: o erro ali não se desfaz.
  O push e o merge pedem confirmação (`ask` do `settings.local.json`); o que as permissões negam
  (o git que descarta trabalho), peça ao usuário que rode. Autorizado uma vez, vale até o fim daquele trabalho (subagent incluso: cite
  a autorização); volte só se o risco for maior do que o usuário aprovou.
- **No meio do trabalho, pergunte só gosto ou produto que só o usuário decide**, uma pergunta
  por vez no `AskUserQuestion`; enquanto espera, adiante o que não depende dela.
- **No relatório final, liste as decisões tomadas sozinho** que o usuário pode querer desfazer.

### O que alguém vai ver: um olhar de fora antes de entregar

Tela, arte, página, gráfico ou vídeo só se entrega depois de renderizado e aberto no tamanho e no
estado em que será visto, e passado pelo `padrao:critico`: dê a ele as imagens, para quem é e onde
será visto, sem a sua opinião. Corrija tudo de uma vez, no máximo duas rodadas, e diga o que ficou
fraco. Trocar uma cor ou um texto dispensa o crítico, não o olhar. Pedido vago ("capricha", "tá
feio") é essa mesma rodada: ache os defeitos você, em vez de perguntar quais são. O que o usuário
recusar vira regra em `docs/agente/criterio-visual.md`, que o crítico lê.

### Trabalho longo não espera em silêncio

Mais de 10 minutos: previsão ao começar, uma linha a cada parte nova e `PushNotification` ao
terminar, travar ou parar numa confirmação (push, merge): sem o aviso, a sessão já ficou mais de duas
horas parada num push.

### Comando lento roda uma vez

Teste, build e suíte custam minutos por rodada: repetir o que já passou é o que mais alonga a sessão.

- **No meio do trabalho, só o teste que a mudança afeta** (script sem filtro: crie o filtro antes).
  A suíte inteira roda uma vez, no fim; depois, só o que falhou. Sem rodada de base antes de mexer:
  ela só serve se algo falhar. Para provar a correção de um bug, só o teste novo no código antigo,
  uma vez.
- **Checagens que não dependem uma da outra rodam juntas**, na mesma chamada; a que falhar sob
  carga, rode de novo sozinha.
- **Script novo:** um caso, com `timeout` curto, antes da rodada inteira.
- **Mais de 1 minuto (suíte, build, CI, deploy) vai em segundo plano**, e o trabalho segue; sem
  `&` + `wait` em primeiro plano. Espere por condição, não por `sleep` fixo, e não edite arquivo
  que um teste em andamento usa.
- **Edição, teste lento e commit não vão no mesmo comando:** commit só depois de ler o resultado.
- **Lote em paralelo:** cada subagent verifica só o que é do lote; a suíte inteira é da sessão.

### Ao encerrar: pergunta com opções, não pendência em aberto

Pendência que ficaria numa frase solta ("não fiz commit", "quer que eu…?") vira `AskUserQuestion`:
uma pergunta por pendência, a recomendada primeiro com "(Recomendado)" e "deixar como está" entre
as opções (sem a ferramenta, em `claude -p`, a lista com a recomendada marcada). Um hook lembra.

### Contexto sob demanda

Estes arquivos não carregam sozinhos: leia o que a tarefa pedir, quando pedir.

| Arquivo | Leia quando |
|---|---|
| `AGENT_LEARNINGS.md` | antes de tarefa que altera arquivos; e ao errar, para registrar (formato no arquivo) |
| `docs/agente/padrao-modelos.md` | antes de delegar a subagent, montar Workflow ou propor subir effort ou modelo |
| `docs/agente/padrao-configuracao.md` | ao mexer em settings, plugins, MCP, memória ou status line |

Registre em `AGENT_LEARNINGS.md` o erro que custou retrabalho e se repetiria em outra sessão
(subagent devolve o erro, a sessão registra). Contexto que não vale em toda sessão vai para
`docs/agente/<tema>.md`, com uma linha "Leia quando" na seção `## Contexto sob demanda` do
projeto (fora deste bloco); regra presa a caminhos vai para `.claude/rules/` com `paths:`.

### Compact instructions

Ao compactar, preserve: o plano aprovado e o que falta dele, as decisões tomadas (e as que o
usuário pode querer desfazer), os arquivos alterados e a saída real da última verificação.
<!-- padrao:fim -->
