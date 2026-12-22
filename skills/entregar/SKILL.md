---
name: entregar
description: Leva um pedido curto até o resultado pronto — monta o problema inteiro (resultado, critérios, prova), executa sem parar entre etapas, olha a tela de verdade e passa por um crítico de contexto limpo. Use para tela, slide, relatório ou qualquer coisa que alguém vai ver, e para a segunda rodada ("ainda não gostei").
argument-hint: "<pedido, do jeito que vier> | rodada 2: <o que incomodou>"
disable-model-invocation: true
---

# Entregar

Pedido: **$ARGUMENTS**

Vazio: use o último pedido da conversa. Começa por `rodada 2`, ou reclama do que você acabou de
entregar ("ainda não gostei", "ficou feio"): vá direto à seção "Rodada 2".

## 1. Feche o problema, você mesmo

O pedido costuma vir em uma linha. Não devolva perguntas: leia o projeto e complete. Mostre a
ficha em até 8 linhas e siga sem esperar OK:

- **Resultado:** o que vai existir no fim, e para quem.
- **Critérios:** de 3 a 5, que outra pessoa conseguiria conferir. "Bonito", "profissional" e "com a
  nossa cara" não são critérios: traduza para o que se vê ("a cor e a logo são as do sistema",
  "os três números que importam aparecem sem rolar em 1366x768").
- **Prova:** o comando, a captura ou a contagem que mostra cada critério.
- **Não muda:** o que fica como está. O que não foi citado não muda.

Pergunte só o que nem o projeto nem um comando respondem e que mudaria o resultado inteiro. Ação
irreversível (commit, push, deploy, dado de produção) segue a regra do projeto.

## 2. Veja antes de mexer

Pedido sobre algo que se vê: abra e capture o estado atual antes de editar, e leia a imagem. Vale o
que o projeto já usa; sem nada, o Chrome ou o Edge sem janela:

    <chrome ou msedge> --headless --window-size=1366,768 --screenshot=<scratchpad>/antes.png <url ou file:///...>

A imagem, o desenho ou o print que o usuário citou ("salvei na pasta") se lê, não se deduz pelo
nome. Diga o que nela não bate com o pedido. Não conseguiu capturar (login, app de desktop):
peça um print, uma vez, dizendo de qual tela, e adiante o que não depende dele.

## 3. Execute até o fim

Todas as etapas, sem "posso seguir?" entre elas. Teste o que mudou uma vez; a suíte inteira, uma vez
no fim. Melhoria que ninguém pediu vai para a lista do fechamento, não para o diff.

## 4. Crítico de contexto limpo

Só quando alguém vai ver o resultado (tela, slide, documento, relatório, README). Capture o depois
nos tamanhos em que será visto e chame o `padrao:critico` com: para quem é, os critérios, e os
caminhos das capturas ou dos arquivos. Não conte o que você fez nem o que acha: isso contamina.

Você decide o que entra. Corrija o que fere critério ou atrapalha quem usa, capture de novo e
confira na imagem. **No máximo duas passagens do crítico**; gosto dele sem critério por trás fica
de fora.

## 5. Feche

Curto, nesta ordem, para o usuário não precisar perguntar "faltou algo?":

1. O que ficou pronto, e onde abrir (caminho ou URL; antes e depois, se houver captura).
2. Cada critério: atendido ou não, com a prova. O que não deu para verificar, diga.
3. Estado: commit, push, documentação.
4. O que o crítico apontou e você deixou de fora; melhorias vistas e não feitas.

## Rodada 2

O usuário viu e não gostou. "Melhore" de novo dá o mesmo resultado com outra cor:

1. Capture o que está lá agora e leia a imagem. Diga em uma linha o que, na sua leitura, incomoda.
2. Mude a causa (hierarquia, densidade, organização, proporção), não o acabamento. Já houve duas
   tentativas na mesma direção: a direção está errada. Monte duas alternativas diferentes entre
   si, capture as duas e deixe o usuário escolher pela imagem.
3. O que ele não citou fica como estava.
4. Passe pelas seções 4 e 5, com um crítico novo (não o da rodada anterior).
