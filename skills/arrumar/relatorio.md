# Relatório do /padrao:arrumar: a resposta final

Lido no fim da fase 3, a partir do `SKILL.md` ao lado, que traz as regras de toda a
execução: valem aqui.

- Uma linha de resultado: lotes feitos, parciais, pulados e desfeitos; ids resolvidos e abertos.
- Por lote: commit, ids e cada verificação (comando → passou / falhou / não verificado).
- Carga fixa antes → depois.
- Decisões tomadas sozinho (respostas recomendadas, perguntas do executor): o usuário pode
  querer desfazer.
- Segredo exposto (checagens S1 e S2), se houver, antes de tudo: arquivo ou commit, nunca o
  valor, e o que só o usuário faz — revogar e trocar a chave.
- O que ficou: o "Fica de fora", os ids abertos e o que os destrava; código que diverge de
  regra documentada; arquivo-fonte a mover que não virou lote (a lista "de → para" e o que
  destrava cada par) e versão a fixar que muda o que se instala (o comando); regra com ênfase que pede hook ou `deny`; entradas de `AGENT_LEARNINGS.md`
  que ficaram falsas. Depois do relatório, o que ficou e só o usuário decide vira uma pergunta
  com opções, a recomendada primeiro (a regra do bloco do `CLAUDE.md`); merge e push seguem dele.
- Como revisar e desfazer: `git log --oneline <origem>..padrao/arrumar-<data>`,
  `git revert <hash>` para um lote. Merge e push são do usuário. Sugira `/doctor prompt-audit`
  para achar instrução conflitante ou velha.
