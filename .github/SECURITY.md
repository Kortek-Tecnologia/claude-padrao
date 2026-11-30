# Segurança

## O que o plugin promete

- **Trava de leitura.** Nos agentes que só leem (`padrao:coletor`, `padrao:leitor`,
  `padrao:revisor` e `Explore`), cada comando do Bash passa por uma lista de comandos de
  leitura e as ferramentas que gravam ficam fechadas. É uma grade sobre o texto do comando, não
  um sandbox: os limites conhecidos estão em
  [Segurança e limites](../README.md#segurança-e-limites).
- **Segredos fora da conversa.** O inventário do `/padrao:aplicar` e o `/padrao:arrumar` não
  imprimem valor de variável de ambiente nem de credencial.
- **Nada gravado sem o plano.** O `/padrao:aplicar` só escreve depois do OK, e o que escreve é
  o que o plano mostrou.

## O que conta como vulnerabilidade

- Comando que passa pela trava de leitura e grava, apaga, executa outro programa ou sai para a
  rede num agente que só lê.
- Hook, skill ou script do plugin que imprime valor de segredo (variável de ambiente, token de
  MCP, credencial) na conversa, no transcript ou em arquivo versionado.
- O `/padrao:aplicar` gravar fora do que o plano mostrou, ou levar segredo para arquivo que
  vai ao git.
- Conteúdo do projeto (nome de arquivo, texto de documentação, saída de comando) que faz um
  hook do plugin executar código.

Não conta: o que o README já lista como limite, e comportamento do Claude Code em si (relate à
Anthropic).

## Como relatar

Em privado, pela aba **Security → Report a vulnerability** deste repositório. Não abra issue
pública com o comando que passa pela trava.

Inclua a versão do plugin e do Claude Code, o sistema e o shell, o comando ou a entrada exata,
o que aconteceu e o que devia ter acontecido.

## Versões

Só a última versão publicada recebe correção. O hook de abertura avisa quando a instalada
ficou atrás.
