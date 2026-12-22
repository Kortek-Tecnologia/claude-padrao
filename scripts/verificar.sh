#!/bin/sh
# Verificação do projeto no fim do turno. O `env.PADRAO_VERIFICACAO` declara o comando que diz
# se o projeto está inteiro, mas declarar não bastava: no projeto que o declarava, 14 de 16
# commits em 14 dias saíram sem teste nem build antes (`/padrao:medir`). O que tem hora certa
# vai em hook; este roda a verificação quando o turno da sessão principal fecha (evento Stop)
# e devolve o turno ao Claude se ela falhar.
#
# - `sh verificar.sh inicio` (SessionStart): grava a impressão da árvore como linha de base e
#   sai calado (a saída do SessionStart iria para o contexto).
# - Sem argumento (Stop):
#   - sem PADRAO_VERIFICACAO, ou PADRAO_DESLIGAR=verificacao → sai sem abrir processo;
#   - fora de repositório git → sai (sem como saber se o turno mudou algo);
#   - já desistiu nesta sessão (3 falhas seguidas) → sai;
#   - impressão da árvore (HEAD, diff contra o HEAD e os arquivos novos, com o conteúdo) igual à
#     da abertura da sessão ou à da última verificação verde → sai: o turno não mudou nada que
#     ela não tenha visto. Turno só de conversa não paga a verificação;
#   - roda cada comando do PADRAO_VERIFICACAO (separados por `;`, como o /padrao:medir os lê)
#     com `sh -c`, da raiz do projeto, e para no primeiro que falha;
#   - passou → grava a impressão como verde, zera as tentativas e sai 0;
#   - falhou → exit 2 com o fim da saída no stderr: o Claude Code devolve o turno ao Claude
#     (exit 1 só mostraria um aviso e encerraria). Na 3ª falha seguida da sessão, sai 0 com
#     `systemMessage` e não confere mais nesta sessão: checagem que nunca passa não prende a
#     sessão, e a falha que já existia antes dela não é trabalho do turno.
# `stop_hook_active` não cala este hook: a volta ao trabalho é o que ele quer; o teto é o das 3.
# Falha ABERTA no resto (git ausente, estado sem escrita): o turno fecha. No hooks.json leva
# `onFailure: "continue"` e o timeout de 600 s; verificação mais longa que isso vai para o CI.
# O estado mora no diretório do git (`padrao-verificacao/`), fora da árvore e do commit: a base e
# as tentativas por sessão (duas sessões no mesmo checkout não se atropelam), o verde por árvore.
# Toda escrita de estado é `printf`, com `|| exit 0` onde o script não sairia 0 em seguida:
# redirecionamento que falha em builtin especial (`:`) ou em função encerra o sh com 2, e no
# Stop 2 bloquearia o turno.
case "$0" in */*) aqui=${0%/*} ;; *) aqui=. ;; esac
if [ -r "$aqui/desligada.sh" ]; then . "$aqui/desligada.sh"; else desligada() { return 1; }; fi
nl='
'
entrada=
while IFS= read -r linha || [ -n "$linha" ]; do entrada="$entrada$linha$nl"; done
[ -n "${PADRAO_VERIFICACAO:-}" ] || exit 0
desligada verificacao && exit 0
sid=
case "$entrada" in
  *'"session_id"'*) sid=${entrada#*'"session_id"'}; sid=${sid#*'"'}; sid=${sid%%'"'*} ;;
esac
# Sem a chave (ou com caractere que não cabe em nome de arquivo), uma sessão só: o teto vale.
case "$sid" in '' | *[!A-Za-z0-9_-]*) sid=sem-sessao ;; esac
cd "${CLAUDE_PROJECT_DIR:-.}" 2>/dev/null || exit 0
gd=$(git rev-parse --absolute-git-dir 2>/dev/null) || exit 0
est="$gd/padrao-verificacao"
mkdir -p "$est" 2>/dev/null || exit 0

# Impressão da árvore: muda com commit, com edição de arquivo versionado e com arquivo novo
# (nome e conteúdo). Arquivo ignorado pelo .gitignore não conta — e é ele que poupa o custo:
# `node_modules` fora do .gitignore entraria no cksum a cada turno.
impressao() {
  {
    git rev-parse HEAD 2>/dev/null
    git diff HEAD --no-ext-diff --no-textconv --binary 2>/dev/null
    git ls-files -o --exclude-standard -z 2>/dev/null | xargs -0 cksum 2>/dev/null
  } | cksum
}

if [ "${1:-}" = inicio ]; then
  fp=$(impressao)
  printf '%s\n' "$fp" >"$est/base.$sid" 2>/dev/null || exit 0
  # Base e tentativas de sessões com mais de 14 dias saem (o que o /resume ainda alcança).
  find "$est" -type f \( -name 'base.*' -o -name 'tentativas.*' \) -mtime +14 -exec rm -f {} + 2>/dev/null
  exit 0
fi

n=0
if [ -r "$est/tentativas.$sid" ]; then
  read -r n <"$est/tentativas.$sid"
  case "$n" in '' | *[!0-9]*) n=0 ;; esac
fi
[ "$n" -ge 3 ] && exit 0
fp=$(impressao)
for f in "$est/base.$sid" "$est/verde"; do
  if [ -r "$f" ]; then
    read -r visto <"$f"
    [ "$visto" = "$fp" ] && exit 0
  fi
done

log="$est/saida.log"
printf '' >"$log" 2>/dev/null || exit 0
resto=$PADRAO_VERIFICACAO
falhou=
while [ -n "$resto" ]; do
  case "$resto" in
    *';'*) cmd=${resto%%;*}; resto=${resto#*;} ;;
    *) cmd=$resto; resto= ;;
  esac
  cmd=${cmd#"${cmd%%[! ]*}"}
  cmd=${cmd%"${cmd##*[! ]}"}
  [ -n "$cmd" ] || continue
  printf '$ %s\n' "$cmd" >>"$log" 2>/dev/null
  if ! sh -c "$cmd" >>"$log" 2>&1 </dev/null; then
    falhou=$cmd
    break
  fi
done

if [ -z "$falhou" ]; then
  # A impressão de depois: o que a própria verificação gerou fora do .gitignore não faz o
  # próximo turno rodá-la de novo.
  fp=$(impressao)
  printf '%s\n' "$fp" >"$est/verde" 2>/dev/null
  rm -f "$est/tentativas.$sid"
  exit 0
fi

n=$((n + 1))
# Sem gravar a contagem não há teto: solta o turno.
printf '%s\n' "$n" >"$est/tentativas.$sid" 2>/dev/null || exit 0
if [ "$n" -ge 3 ]; then
  # Sem aspas, barra invertida nem controle: o JSON sai válido com qualquer comando.
  printf '{"systemMessage":"padrao: a verificacao do projeto falhou 3 vezes seguidas (%s); o hook para de conferir nesta sessao. Rode-a antes do commit."}\n' \
    "$(printf '%s' "$falhou" | tr -d '"\\\001-\037')"
  exit 0
fi
{
  printf 'padrao: a verificacao do projeto falhou em `%s` (tentativa %s de 3; na terceira o hook desiste). Corrija e encerre de novo; nao afrouxe, pule nem apague teste para passar. Se a falha ja existia antes deste turno e nao e do seu trabalho, diga isso ao usuario em vez de corrigir. Fim da saida:\n' "$falhou" "$n"
  tail -n 80 "$log" | tail -c 8000
} >&2
# Uma linha no stdout: com o stdout vazio e "no such file" no stderr (saída de teste), o Claude
# Code pode tomar o hook por script ausente.
echo "padrao: verificacao falhou"
exit 2
