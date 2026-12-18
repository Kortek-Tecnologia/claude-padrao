<!-- padrao:inicio — gerado pelo plugin padrao (/padrao:aplicar), modelo 4.3.0; edite no plugin, não aqui -->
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
| coletar — busca, leitura, log, saída de CI | `padrao:coletor` (haiku, só lê); `Explore` |

### Decida e siga; pare só no irreversível

- **Reversível → siga com a recomendada.** Editar código e arquivos do projeto, criar branch,
  rodar teste, build e comando local, instalar dependência no projeto, repetir o comando seguro
  que falhou por erro passageiro: escolha a opção que você recomendaria, faça e conte depois.
- **Irreversível → pare e pergunte:** commit, push, merge, deploy, publicar, apagar o que você
  não criou, dado de produção, mexer no global (`~/.claude`), mensagem para uma pessoa fora da
  sessão (e-mail, chat, comentário em PR ou issue), compra, serviço pago ou recurso de nuvem que
  gera cobrança. O push também pede confirmação pela permissão `ask` do
  `settings.local.json`, e o merge de PR é negado no `settings.json`: fica com o usuário; o git que descarta trabalho sem volta (`reset --hard`, `clean`,
  `checkout --`, `restore`, `stash drop`) é negado: se for preciso, peça ao usuário que rode.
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

Registre em `AGENT_LEARNINGS.md` o erro que custou retrabalho (o usuário corrigiu, comando ou
teste falhou por suposição errada, hook recusou, algo refeito) e que se repetiria em outra sessão;
tropeço de uma vez só não vira regra. Subagent devolve o erro e a sessão registra. Contexto do projeto que não vale em toda sessão não engorda este arquivo: vai
para `docs/agente/<tema>.md`, com uma linha "Leia quando" na seção do projeto
`## Contexto sob demanda` (fora deste bloco); regra presa a caminhos vai para `.claude/rules/`
com `paths:`.

### Compact instructions

Ao compactar, preserve: o plano aprovado e o que falta dele, as decisões tomadas (e as que o
usuário pode querer desfazer), os arquivos alterados e a saída real da última verificação.
<!-- padrao:fim -->
