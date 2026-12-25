# AGENT_LEARNINGS

Erros que o agente já cometeu neste projeto e o jeito certo de fazer. Não carrega sozinho: o
índice do `.claude/CLAUDE.md` manda ler antes de tarefa que altera arquivos — curto se lê inteiro.

Registre quando um erro custou retrabalho: o usuário corrigiu, um comando ou teste falhou por
suposição errada, um hook recusou, algo foi refeito. Deslize que não mudou nada não entra.

- Uma entrada por padrão, no formato abaixo. "Faça assim" vale mais que "não faça".
- Antes de acrescentar, procure entrada parecida: atualize-a em vez de duplicar.
- Entrada que o código ou o `CLAUDE.md` já cobrem, que ficou falsa ou cujo motivo deixou de
  valer, sai: cautela velha continua sendo seguida e trava trabalho que hoje é rotina.
- Teto de ~40 entradas: passou disso, junte as parecidas e corte as velhas sem recorrência.
- Nada pessoal nem sigiloso (token, senha, dado de pessoa).

<!-- Formato:
### <assunto curto> (AAAA-MM-DD)
- Erro: o que aconteceu, em uma linha.
- Evitar: o padrão que levou a ele, com o escopo (em que situação vale); sem escopo, vira proibição geral.
- Fazer: a abordagem certa, concreta (comando, arquivo, passo).
-->

## Entradas

### Renomear seção citada por script (2026-10-21)
- Erro: renomeei a seção de modelos do bloco do CLAUDE.md e a mensagem de recusa do hook de modelo continuou apontando para o nome antigo.
- Evitar: mudar título ou caminho de documento sem procurar quem o cita fora dos .md.
- Fazer: antes de renomear, `grep -rn '<nome antigo>' scripts skills agents hooks` e corrija junto.

### jq no Windows grava CRLF (2026-10-21)
- Erro: `jq ... > arquivo && mv` no Git Bash deixou hooks.json e settings.json com CRLF; o repositório exige LF.
- Evitar: reescrever arquivo do repositório com saída de programa Windows sem conferir o fim de linha.
- Fazer: depois de gerar, `sed -i 's/\r$//' <arquivo>`; temporários no scratchpad da sessão, não em /tmp.

### Caminho de base vazio em script (2026-11-03)
- Erro: `cygpath -u -l` falhou (o `-l` só vale com `-w`/`-m`), a variável saiu vazia e o sandbox de teste foi criado em `/sandbox` (C:\Program Files\Git\sandbox).
- Evitar: montar caminho de trabalho com a saída de um comando sem conferir.
- Fazer: `S="${B:?}/sandbox"` e conferir o prefixo (`case "$S" in */scratchpad/*)`) antes de criar ou apagar; caminho longo com `cygpath -m -l`.

### Caminho acima de 260 caracteres no Windows (2026-11-03)
- Erro: no sandbox (HOME falso no scratchpad), `inventariar.py`, `medir-modelos.py` e o `jq` não acharam `~/.claude/projects/<chave>/...`; o Bash achava.
- Evitar: concluir "não existe" pela saída de Python ou jq nativos em caminho fundo.
- Fazer: ler arquivo fundo, `cat arquivo | jq`; o `medir` já abre a pasta com o prefixo `\\?\` (2.13.1), o `inventariar` não. Teste de caminho longo: rode-o sem a correção para ver reprovar — o primeiro passou à toa, porque o `cygpath -m` de um HOME acima de 260 já devolve `//?/C:/...`; o HOME tem de ficar abaixo do limite e só a pasta final acima.

### Política de modelos mudada só por artigo (2026-11-10)
- Erro: troquei a regra de delegação e o lema com base num post ("o Opus edita por padrão") e tive de voltar atrás em ~10 arquivos quando o histórico das sessões mostrou o contrário.
- Evitar: mudar regra de modelo, delegação ou custo apoiado só em documentação ou artigo.
- Fazer: antes de mexer, medir no histórico local (`/padrao:medir` mostra custo e contexto por requisição) e, se a dúvida for de qualidade, rodar o mesmo lote nos dois modelos com o teste de aceite escrito antes. Texto novo de regra no bloco do `CLAUDE.md`: sondar em sessão real (`claude -p` no sandbox) com um caso de cada lado da regra — "pequena" sem critério foi lida de um jeito que só a sondagem mostrou. Reincidiu em 2026-12-09: recomendei afrouxar a coleta por um post (+55% com delegação obrigatória) antes de medir; o `medir` mostrou 7 chamadas do coletor em 14 dias e US$ 0,65 de haiku em US$ 200. Vale também para recomendar, não só para editar: meça antes de pôr a opção na pergunta. Reincidiu em 2026-12-22: ofereci ao usuário duas regras do guia do Opus 5.6 antes de sondar; 27 sessões (US$ 4,67) mostraram que o modelo já fazia as duas, e elas saíram do PR.

### Comportamento novo só como texto no bloco (2026-11-23)
- Erro: pus a regra "pendência vira pergunta com opções" no bloco do `CLAUDE.md` e sondei três redações: em 6 de 6 sessões o Claude não abriu o `AskUserQuestion`. No hook, a primeira cobrança mandava também "fazer o reversível", e o Claude rodou script e aplicou sugestão sem pedido.
- Evitar: esperar que texto no bloco mude o que o modelo faz num momento fixo (fim de turno, antes do commit), ou pôr duas ordens na mesma cobrança de hook.
- Fazer: o que tem hora certa vai em hook que lembra uma vez e falha aberto; a cobrança pede uma ação só; sondar em sessão interativa (pseudo-terminal: no `claude -p` não há `AskUserQuestion`) um caso que deve disparar e um que não deve.

### Marcador de bloco casado sem âncora (2026-11-10)
- Erro: o hook de abertura achava o carimbo pela primeira linha que continha `padrao:inicio`; prosa do projeto citando o marcador dava aviso falso em toda sessão, e o teste não pegava.
- Evitar: casar por substring um marcador em arquivo que o usuário edita (`CLAUDE.md`, docs).
- Fazer: ancorar no começo da linha (`^<!-- padrao:inicio`) e pôr no teste um caso com o marcador citado em prosa antes do bloco.

### Segmentador da trava reusado para reconhecer comando (2026-11-10)
- Erro: o `cobrar-docs.sh` achava o `git commit` com o `segmentar` do `segmentos.sh`, que parte na crase; um `cat <<'EOF'` cujo texto citava `git commit` entre crases foi recusado como commit, e só o teste de ponta a ponta mostrou.
- Evitar: tratar o corte da trava como parser de shell em hook que precisa acertar (ele corta a mais de propósito: na trava, errar para o lado de negar é seguro).
- Fazer: tirar o corpo dos heredocs antes do corte (`sem_heredoc` no script) e pôr no `testar.sh` um caso com o comando citado em texto; hook novo passa por sessão real no sandbox antes de fechar.

### Argumento que começa por barra no Git Bash (2026-11-16)
- Erro: rodei `claude -p "/advisor"` pelo Git Bash; o MSYS trocou o argumento por `C:/Program Files/Git/advisor`, o comando virou prompt comum e a sondagem (paga) teve de ser repetida. Repeti logo depois, com `/exit` passado a um script Node que digitava na sessão.
- Evitar: passar a programa nativo do Windows (`claude`, `node`, `python`, `jq`), pelo Git Bash, argumento que começa por `/` e não é caminho (slash command, opção no estilo `/x`, texto de usuário num `jq --arg`: `/usr/bin/pytest` chegou trocado ao `jq` de um hook, e só um teste que compara com o Python mostrou).
- Fazer: `MSYS_NO_PATHCONV=1` no comando (ou rodar pelo PowerShell) e conferir a saída antes de concluir.

### Saída de comando pago passada por filtro (2026-11-10)
- Erro: rodei o `claude plugin eval` com a saída num `| sed …` de expressão errada; o `sed` morreu, a saída sumiu e a rodada (paga) teve de ser repetida.
- Evitar: encadear filtro novo direto na saída de comando que custa dinheiro ou demora (sessão aninhada, eval, suíte).
- Fazer: gravar a saída num arquivo do scratchpad (`> saida.log 2>&1`) e filtrar depois, do arquivo.

### Validador lido só pela última linha (2026-11-17)
- Erro: em quatro rodadas li só o fim do `claude plugin validate .` ("passed with warnings") e não vi o aviso de que o `subagentStatusLine` está obsoleto; só apareceu quando o usuário perguntou por pendências.
- Evitar: dar um validador ou linter por conferido pela linha de resultado, sem ler quais são os avisos.
- Fazer: ler os avisos (`claude plugin validate . 2>&1 | grep -n '❯\|⚠'`) e dizer quais são; a cada versão nova do Claude Code, a saída inteira.

### Trava de leitura que tenta acompanhar o shell (2026-12-08)
- Erro: da 2.5 à 2.21 a trava interpretava o comando (aspas, `$(…)`, variável, opção abreviada, zsh) e quatro versões seguidas fecharam forma que passava e gravava: `sort "-o" f`, `$"-o"`, `a${IFS}b`, `test -v 'a[$(touch f)]'`, `$X:s@a@-o@` no zsh.
- Evitar: regra de bloqueio que precisa prever o que o shell faz com o texto, ou comando na lista cujo argumento grava, executa ou é avaliado mesmo entre aspas simples (`printf`, `test`, `sort`, `sed`).
- Fazer: negar o que teria de ser interpretado (a 3.0.0 só aceita uma linha, sem `$`, crase, barra invertida nem redirecionamento para arquivo, e leitor de lista curta); comando novo na lista só depois de rodar de verdade, no bash e no zsh, as formas com aspas e com opção colada (`scripts/testes/30-trava-shell.sh`).

### Edição por script inline no Bash (2026-11-17)
- Erro: três vezes um `python - <<'EOF'` com texto em português e aspas não aplicou a edição: erro de sintaxe do shell, stdin fora de UTF-8 e um caractere ESC cru gravado no arquivo.
- Evitar: editar vários arquivos por script passado em heredoc ou em `-c` pelo Git Bash.
- Fazer: gravar o script num arquivo do scratchpad e rodar `python -I arquivo.py`; substituição exata que confere a contagem (`s.count(antigo) == 1`) antes de gravar, para falhar sem deixar arquivo pela metade.

### Script de shell conferido só com `sh -n` (2026-11-17)
- Erro: reescrevi o hook de abertura, conferi a sintaxe com `sh -n` e pus a suíte para rodar em segundo plano; um laço `while read -r _ || [ -n "$_" ]` não terminava (`$_` nunca fica vazia) e a rodada ficou travada até o usuário perguntar.
- Evitar: mandar para segundo plano, sem limite de tempo, um script de shell que só passou pela checagem de sintaxe.
- Fazer: rodar o script uma vez à mão com `timeout 60` e comparar a saída com a da versão anterior antes da rodada longa; todo comando de segundo plano que chama código novo leva `timeout`.

### "Não existe" concluído de busca cortada (2026-11-30)
- Erro: disse ao usuário que a skill `advisor` não avisava que os subagents herdam o advisor; o `grep … | head -20` tinha cortado a linha 40, que avisa. O item entrou na lista de melhorias e teve de sair.
- Evitar: afirmar que um texto falta num arquivo a partir de busca com `head`, ou de resumo de página feito por subagent sem citação literal.
- Fazer: para dizer "não fala", busca sem corte no arquivo certo (`grep -n -i 'termo' arquivo`) ou leitura do arquivo; de página externa, pedir a frase literal e "NOT ON PAGE" quando não houver.

### Tempo medido por um caminho que não é o de uso (2026-11-24)
- Erro: medi a status line por `sh scripts/py.sh statusline.py` (636 a 824 ms) e a dei como a peça mais lenta; a instalada roda por `<PYTHON> -I` direto (175 a 351 ms), e o tempo a mais era do `py.sh`. O usuário escolheu o que fazer com o número errado.
- Evitar: medir uma peça por um invólucro de teste ou de conveniência e atribuir o tempo a ela.
- Fazer: medir pelo comando que o Claude Code roda de verdade (o `command` do `hooks.json` ou do `statusLine` no settings) e, se der alto, medir cada parte em separado (interpretador vazio, cada subprocesso) antes de dizer onde está o custo.

### Tempo de hook medido uma vez só (2026-11-17)
- Erro: medi a trava de leitura em 4 a 6 s por comando com a máquina carregada e, horas depois, a mesma versão levava 1,3 a 1,6 s; quatro sessões pagas em paralelo estouraram os 10 s do hook em 5 de 12.
- Evitar: concluir sobre o tempo de um hook por uma medição, ou comparar medições de horas diferentes (no Windows abrir um processo varia de 100 a 800 ms).
- Fazer: medir a versão antiga e a nova lado a lado, na mesma hora, cinco vezes cada, com `sh -c true` como régua do custo de abrir processo; sessão paga em paralelo, no máximo duas enquanto o hook não tiver folga.

### Caminho do Git Bash passado ao `claude` com `MSYS_NO_PATHCONV=1` (2026-11-30)
- Erro: rodei `claude -p ... --debug-file /c/Users/.../x.debug.log` com `MSYS_NO_PATHCONV=1` (posto por causa do `/sonda` do prompt); o caminho não foi convertido, o log não apareceu e a sessão paga ficou sem ele.
- Evitar: montar com `pwd` do Git Bash um caminho que vai como argumento a um programa do Windows, quando a conversão de caminho está desligada.
- Fazer: converter antes com `cygpath -m` (`aqui=$(cygpath -m "$(pwd)")`) e conferir que o arquivo existe depois da primeira rodada, antes de rodar as seguintes.

### Patch por script Python em heredoc, com barra invertida no texto (2026-11-30)
- Erro: mandei trocas de texto num `py.sh - <<'PY'` com `\n`, `\ ` e `\uXXXX` dentro das strings; o script quebrou com `SyntaxError` numa vez e, na outra, juntou cinco casos de teste numa linha só do `testar.sh` (refiz à mão).
- Evitar: escrever barra invertida dentro de string Python não crua num heredoc — o que chega ao interpretador não é o que foi digitado, e o erro só aparece no arquivo alterado.
- Fazer: troca que tem barra invertida vai pelo Edit; se for script, grave-o com o Write, use `chr(92)` ou string crua, e confira a linha alterada (`sed -n 'Np' arquivo | cat -A`) antes de seguir. Reincidiu em 2026-12-01 num script gravado pelo Write com literal não cru: um `\r` virou retorno de carro cru no `testar.sh` e um `\n` partiu uma string em duas linhas; a suíte passava. Antes de fechar o lote, `git ls-files --eol -m` (arquivo com byte de controle aparece como `w/-text`). Reincidiu em 2026-12-02 (`\\t`, `\\n` colapsados no `testar.sh`); no mesmo lote, um `re.sub` largo para consertar casou trechos alheios e mexeu em 6 hunks de outros casos: conserto por regex no `testar.sh` só com padrão ancorado na linha exata, e `git diff --stat` conferido antes de seguir. Reincidiu no lote seguinte do mesmo dia (`\\\n` virou `\n` literal no `cobrar-pergunta.sh`): na ficha do executor, mande trocas com barra invertida pelo Edit, não por script.

### Heredoc dentro de `$(...)` e delimitador repetido (2026-12-02)
- Erro: no `conferir-padrao.sh`, heredoc dentro de `$(...)` com JSON (parênteses, aspas soltas) quebra bash antigo; e um heredoc `'EOF'` cujo corpo tinha uma linha `EOF` cortou o script no meio.
- Evitar: heredoc com conteúdo arbitrário dentro de substituição de comando; delimitador que pode aparecer no corpo.
- Fazer: abrir o heredoc fora (`exec 3<<FIM_X ... FIM_X`) e ler com `<&3` dentro do `$(...)`; delimitador próprio do trecho (`FIM_SETTINGS`), nunca `EOF` em script que gera script.

### `case` com dois trechos da mesma saída, no `testar.sh` (2026-11-30)
- Erro: um caso novo conferia dois trechos com um padrão só (`*'trecho A'*'trecho B'*`) e reprovou, porque na saída o B vinha antes do A.
- Evitar: juntar num padrão de `case` dois trechos cuja ordem na saída não é garantida (JSON, lista de achados).
- Fazer: um `case` por trecho, como os casos vizinhos do `conferir-padrao.sh` fazem.

### Til no meio do caminho não é expansão do shell (2026-11-30)
- Erro: a ficha do `cobrar-docs.sh` mandou tratar como não literal toda pasta com `~`; o caminho do scratchpad no Windows tem `CHRIST~1.NAS` (nome curto), e a regra nova não valia para o caso que a motivou. Os testes do executor passavam, porque `mktemp -d` no Git Bash devolve `/tmp/...`.
- Evitar: recusar `~` em qualquer posição; testar regra de caminho só com pasta do `mktemp`.
- Fazer: o shell só expande `~` no início da palavra; e sondar a regra com um caminho real do Windows (nome curto, espaço, letra de unidade) antes de aceitar.

### Id de sessão repetido nos casos do `cobrar-docs.sh`, no `testar.sh` (2026-11-30)
- Erro: acrescentei três casos com `cmd_de x5`, `x6` e `x7` sem ver que os casos seguintes já usavam esses ids; o lembrete recusa uma vez por sessão, então o caso vizinho passou a divergir e o `testar.sh` (4 minutos) teve de rodar de novo.
- Evitar: escolher id de sessão olhando só as linhas de cima do ponto de inserção.
- Fazer: antes de inserir caso do `cobrar-docs.sh` ou do `cobrar-pergunta.sh`, `grep -rn 'cmd_de <id>' scripts/testes/` e usar um id que não existe no arquivo.

### Arquivo de casos com comando de remoção, escrito por heredoc (2026-11-30)
- Erro: gravei por heredoc um arquivo de casos de teste que tinha uma linha com `find … -delete`; a checagem de segurança do Claude Code recusou o comando inteiro (ela não distingue texto de teste de remoção), e nada rodou.
- Evitar: pôr texto de comando que apaga (`rm`, `find -delete`) dentro de heredoc ou de `python -c` num comando do Bash.
- Fazer: gravar o arquivo de casos pelo Write e chamar só o script; e preferir caso que cria um arquivo-sentinela (`touch PWN`, `sort -oPWN`) a caso que apaga.

### Recomendar peça nova pelo número do `medir`, sem ler o que já foi descartado (2026-12-01)
- Erro: li "196 de 211 commits sem verificação" no `/padrao:medir` como falta de teste e recomendei um lembrete por hook; o lote foi feito e testado antes de eu achar, no `docs/como-funciona.md`, a decisão da 2.16.0 que já descartava esse gate: o pre-commit do projeto roda as suítes dentro do `git commit`, e o `medir` não vê o que roda ali. O trabalho ficou guardado num branch, sem publicar.
- Evitar: propor hook ou skill a partir de uma contagem do `medir` sem conferir o que a contagem deixa de fora (a própria saída avisa: pre-commit, teste não declarado, commit só de documentação).
- Fazer: antes de recomendar peça nova, `grep -n -i '<tema>' docs/como-funciona.md` (a seção "o que ficou de fora" guarda o que já foi medido e recusado) e conferir no projeto medido o que já faz o papel (`git config core.hooksPath`, `.githooks/`, CI).

### Ajudante do `testar.sh` usado antes de ser definido (2026-12-01)
- Erro: um bloco novo de casos do `cobrar-docs.sh` chamou `nativo()`, que só é definida mais abaixo no arquivo; a variável ficou vazia, o comando virou `cd  && git commit` e três casos divergiram (uma rodada de 10 minutos refeita).
- Evitar: usar função do `testar.sh` sem conferir em que linha ela nasce; o script roda de cima para baixo.
- Fazer: `grep -n '^nome()' scripts/testar.sh scripts/testes/*.sh` (os blocos rodam em ordem de nome, no mesmo shell) antes de usar um ajudante; se ele vem depois do ponto de inserção, escreva a conversão direto (`cygpath -m "$X" 2>/dev/null || printf '%s' "$X"`).

### `git commit` de teste rodado direto no Bash da sessão (2026-12-01)
- Erro: para exercitar o `cobrar-docs.sh` da árvore de trabalho, o executor rodou um `git commit` de repositório de teste direto no Bash; o hook do plugin publicado, ativo nas sessões deste repositório, recusou o comando antes de ele rodar.
- Evitar: comando de teste com `git commit` no texto, mandado pelo Bash da sessão: quem responde é o hook publicado, não o da árvore.
- Fazer: gravar o roteiro de teste num arquivo com o Write e rodar `bash arquivo`; o commit de dentro do script não passa pelo hook da sessão.

### Merge de PRs empilhados (2026-12-02)
- Erro: `gh pr merge 4 --delete-branch` apagou o branch base do PR #5, e o GitHub fechou o #5 em vez de reapontá-lo para o `main`.
- Evitar: apagar o branch de um PR mergeado enquanto outro PR aponta para ele (`gh pr list --base <branch>`).
- Fazer: `gh pr merge <n> --merge` sem `--delete-branch`; `gh pr edit <próximo> --base main`; só então `git push origin --delete <branch>`. Fechou por engano: `git push origin <sha>:refs/heads/<branch>`, `gh pr reopen`, reaponte e apague.

### Suíte rodada por executor com outros lotes na mesma árvore (2026-12-08)
- Erro: três executores em paralelo (arquivos disjuntos) rodaram o `testar.sh` cada um; a árvore estava no meio do caminho, uma rodada deu 175 divergências de arquivo alheio e um executor gastou o teto de turnos esperando a dele.
- Evitar: pedir a suíte inteira na ficha de lote que roda em paralelo com outro na mesma árvore.
- Fazer: na ficha, verificação só do que é do lote (`sh -n`, `grep` de aceite, o hook à mão com um caso); a sessão roda o `testar.sh` uma vez, em segundo plano e com `timeout`, depois que todos os lotes voltarem.

### Suíte verde aqui por arquivo fora do git (2026-12-17)
- Erro: mudei o modelo de `settings.local.json` e o `testar.sh` passou só porque o meu `.claude/settings.local.json` (fora do git) já tinha a regra; no CI, sem o arquivo, o caso "o hook acusa este repositório" reprovou.
- Evitar: dar a suíte por verde quando a mudança mexe no que é lido de arquivo pessoal ou ignorado (`settings.local.json`, `.env`, global).
- Fazer: rodar o `testar.sh` também sem o arquivo (`mv .claude/settings.local.json` para o scratchpad, rodar, devolver), como o CI o vê.

### Comando git de desfazer escrito em skill sem testar o estado sujo (2026-12-17)
- Erro: pus no `arrumar` o desfazer do lote de mover por `git stash push -- <caminhos>` (não desfaz o `git mv`) e depois por `git revert` (recusa com algo no índice); o revisor achou o segundo.
- Evitar: escrever em skill um comando git de desfazer ou mover sem rodá-lo no estado em que a skill o usa.
- Fazer: repositório de brinquedo no scratchpad com `git mv`, arquivo novo, alteração não staged e outra staged do "usuário"; rodar o comando e conferir `git status --short` antes de pô-lo no texto.

### Peça nova feita sobre um `main` local atrasado (2026-12-22)
- Erro: criei um agente `padrao:critico` e abri o PR da 4.5.0 sem ver que outra sessão já tinha posto no `main` remoto um agente de mesmo nome, na mesma versão e mais testado; o PR foi fechado, e as sondagens pagas se perderam.
- Evitar: tomar o `git status` da abertura, o `main` local ou o `CHANGELOG.md` da árvore como o estado do projeto antes de criar branch ou propor peça nova.
- Fazer: antes de começar, `git fetch` e `git log --oneline HEAD..origin/main`, mais `gh pr list --state all --limit 5`; criar o branch a partir de `origin/main`.

### Relatório de agente sondado com `--agent` sai trocado (2026-12-25)
- Erro: comparei relatórios do executor com `claude -p --agent padrao:executor`; ali ele é a sessão principal, o hook das pendências recusou o fim do turno e o `result` trouxe só a lista de perguntas, não o relatório. A rodada paga se perdeu.
- Evitar: tomar `--agent` por igual ao subagent quando o que se mede é a mensagem final (o hook de `Stop` não roda no subagent).
- Fazer: rodar com `PADRAO_DESLIGAR=pendencias,docs,revisao,abertura` no ambiente, e uma rodada piloto antes da série.
