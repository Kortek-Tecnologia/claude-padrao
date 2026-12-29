#!/bin/sh
# Verificação do projeto no fim do turno. O `env.PADRAO_VERIFICACAO` declara o comando que diz
# se o projeto está inteiro, mas declarar não bastava: no projeto que o declarava, 14 de 16
# commits em 14 dias saíram sem teste nem build antes (`/padrao:medir`). O que tem hora certa
# vai em hook; este roda a verificação quando o turno da sessão principal fecha (evento Stop)
# e devolve o turno ao Claude se ela falhar.
#
# - `sh verificar.sh inicio` (SessionStart): grava a impressão da árvore e o commit da abertura
#   como linha de base e sai calado (a saída do SessionStart iria para o contexto).
# - Sem argumento (Stop):
#   - sem PADRAO_VERIFICACAO, ou PADRAO_DESLIGAR=verificacao → sai sem abrir processo;
#   - fora de repositório git → sai (sem como saber se o turno mudou algo);
#   - já desistiu nesta sessão (3 falhas seguidas) → sai;
#   - impressão da árvore igual à da abertura da sessão ou à da última verificação verde → sai:
#     o turno não mudou nada que ela não tenha visto. Turno só de conversa, só de documentação
#     ou só de commit do que já foi verificado não paga a verificação;
#   - impressão igual à da última tentativa que falhou → sai: a mesma árvore não roda duas
#     vezes. A tentativa que não terminou (limite de 10 min do hook, ou interrompida) conta como
#     falha e sai com `systemMessage`, sem rodar neste turno nem na árvore em que ele fechou;
#   - roda cada comando do PADRAO_VERIFICACAO (separados por `;`, como o /padrao:medir os lê)
#     com `sh -c`, da raiz do projeto, e para no primeiro que falha;
#   - passou → grava a impressão como verde, zera as tentativas e sai 0; levou mais de 60 s,
#     avisa com `systemMessage` (ela roda a cada turno que muda código: o lento vai para o CI);
#   - falhou → exit 2 com o fim da saída no stderr: o Claude Code devolve o turno ao Claude
#     (exit 1 só mostraria um aviso e encerraria). Na 3ª falha seguida da sessão, sai 0 com
#     `systemMessage` e não confere mais nesta sessão: checagem que nunca passa não prende a
#     sessão, e a falha que já existia antes dela não é trabalho do turno.
# A impressão: os nomes dos arquivos que diferem do commit da abertura da sessão, mais os novos
# (fora o .gitignore), com o conteúdo de cada um. Documentação (.md, .mdx, .rst, .adoc) não
# entra. Contra o commit da abertura, e não contra o HEAD, porque o commit do que já foi
# verificado não muda o que está na árvore: medido num projeto com suíte de 6 a 10 min, a
# verificação rodou 27 vezes em 14 dias (200 min), boa parte em turno de commit ou de doc.
# `stop_hook_active` não cala este hook: a volta ao trabalho é o que ele quer; o teto é o das 3.
# Falha ABERTA no resto (git ausente, estado sem escrita): o turno fecha. No hooks.json leva
# `onFailure: "continue"` e o timeout de 600 s; verificação mais longa que isso vai para o CI.
# O estado mora no diretório do git (`padrao-verificacao/`), fora da árvore e do commit: a base,
# as tentativas e a última tentativa por sessão (duas sessões no mesmo checkout não se
# atropelam), o verde por árvore.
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
# Diretório do git e raiz da árvore, num processo só (repositório bare não tem árvore: sai).
onde=$(git rev-parse --absolute-git-dir --show-toplevel 2>/dev/null) || exit 0
gd=${onde%%"$nl"*}
topo=${onde#*"$nl"}
est="$gd/padrao-verificacao"
mkdir -p "$est" 2>/dev/null || exit 0

# impressao COMMIT: da raiz da árvore, para o nome que o git dá ser o caminho que o cksum abre.
# O commit entra na impressão: a de uma sessão não vale para outra de base diferente. Se o
# objeto sumiu, compara com o HEAD. Arquivo apagado entra pelo nome; sem detecção de renome
# (`--no-renames`), que esconderia o nome antigo quando o renome vai para o índice. Submódulo
# entra pelo nome (ponteiro trocado), sem o que há dentro dele. `node_modules` fora do
# .gitignore entraria no cksum a cada turno.
impressao() {
  (
    cd "$topo" 2>/dev/null || exit 0
    b=$1
    set -- ':(top)' ':(top,exclude,icase)*.md' ':(top,exclude,icase)*.mdx' \
      ':(top,exclude,icase)*.rst' ':(top,exclude,icase)*.adoc'
    nomes="$est/nomes.$sid"
    {
      git diff "$b" --name-only --no-renames --no-ext-diff --ignore-submodules=dirty -z -- "$@" 2>/dev/null ||
        git diff HEAD --name-only --no-renames --no-ext-diff --ignore-submodules=dirty -z -- "$@" 2>/dev/null ||
        printf 'sem-base\0'
      git ls-files -o --exclude-standard -z -- "$@" 2>/dev/null
    } | tr '\0' '\n' | LC_ALL=C sort -u >"$nomes" 2>/dev/null
    {
      printf '%s\n' "$b"
      while IFS= read -r nome; do printf '%s\n' "$nome"; done <"$nomes"
      tr '\n' '\0' <"$nomes" | xargs -0 cksum 2>/dev/null
    } 2>/dev/null | cksum
  )
}

# O commit contra o qual a sessão compara: o HEAD de agora; repositório ainda sem commit, a
# árvore vazia (todo arquivo versionado conta como mudado).
commit_base() {
  git rev-parse -q --verify HEAD 2>/dev/null || git hash-object -t tree /dev/null 2>/dev/null
}

if [ "${1:-}" = inicio ]; then
  base=$(commit_base)
  fp=$(impressao "$base")
  printf '%s\n%s\n' "$fp" "$base" >"$est/base.$sid" 2>/dev/null || exit 0
  # Estado de sessões com mais de 14 dias sai (o que o /resume ainda alcança).
  find "$est" -type f \( -name 'base.*' -o -name 'tentativas.*' -o -name 'tentada.*' -o -name 'nomes.*' \) -mtime +14 -exec rm -f {} + 2>/dev/null
  exit 0
fi

# avisa TEXTO: `systemMessage` ao usuário. Sem aspas, barra invertida nem controle: o JSON sai
# válido com qualquer comando.
avisa() {
  printf '{"systemMessage":"padrao: %s"}\n' "$(printf '%s' "$1" | tr -d '"\\\001-\037')"
}

n=0
if [ -r "$est/tentativas.$sid" ]; then
  read -r n <"$est/tentativas.$sid"
  case "$n" in '' | *[!0-9]*) n=0 ;; esac
fi
[ "$n" -ge 3 ] && exit 0
base=
visto=
if [ -r "$est/base.$sid" ]; then
  { read -r visto; read -r base; } <"$est/base.$sid"
fi
# Sessão sem base (a chave entrou com ela aberta, ou a base é de versão antiga do plugin): o
# commit de agora passa a ser a base. Sem ela a comparação seria com o HEAD, e o turno que edita
# e commita sairia igual ao verde anterior, sem rodar.
if [ -z "$base" ]; then
  base=$(commit_base)
  visto=
  printf -- '-\n%s\n' "$base" >"$est/base.$sid" 2>/dev/null || exit 0
fi
fp=$(impressao "$base")
[ "$visto" = "$fp" ] && exit 0
if [ -r "$est/verde" ]; then
  read -r visto <"$est/verde"
  [ "$visto" = "$fp" ] && exit 0
fi
# A última tentativa desta sessão: a mesma árvore não roda de novo. `rodando` que sobrou é
# verificação que não terminou (o Claude Code abandona o hook aos 10 min; o usuário interrompe):
# não roda neste turno, mesmo que a árvore tenha mudado (ela costuma deixar arquivo para trás,
# e rodar de novo seria esperar outros 10 min); só com código novo depois dele.
if [ -r "$est/tentada.$sid" ]; then
  tfp=
  tst=
  { read -r tfp; read -r tst; } <"$est/tentada.$sid"
  if [ "$tst" = rodando ]; then
    n=$((n + 1))
    printf '%s\n' "$n" >"$est/tentativas.$sid" 2>/dev/null || exit 0
    printf '%s\nparou\n' "$fp" >"$est/tentada.$sid" 2>/dev/null || exit 0
    if [ "$n" -ge 3 ]; then
      avisa "a verificacao do projeto nao terminou ou falhou 3 vezes seguidas; o hook para de conferir nesta sessao. Rode-a antes do commit."
      exit 0
    fi
    avisa "a verificacao do projeto nao terminou (limite de 10 min do hook, ou foi interrompida) e nao roda de novo ate o codigo mudar. Deixe no PADRAO_VERIFICACAO o que fecha em menos de 1 min; a suite inteira vai para o CI."
    exit 0
  elif [ "$tfp" = "$fp" ]; then
    exit 0
  fi
fi

log="$est/saida.log"
printf '' >"$log" 2>/dev/null || exit 0
printf '%s\nrodando\n' "$fp" >"$est/tentada.$sid" 2>/dev/null || exit 0
t0=$(date +%s 2>/dev/null)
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
# A impressão de depois: o que a própria verificação gerou fora do .gitignore não faz o
# próximo turno rodá-la de novo.
fp=$(impressao "$base")

if [ -z "$falhou" ]; then
  printf '%s\n' "$fp" >"$est/verde" 2>/dev/null
  rm -f "$est/tentativas.$sid" "$est/tentada.$sid"
  t1=$(date +%s 2>/dev/null)
  case "$t0$t1" in '' | *[!0-9]*) exit 0 ;; esac
  [ $((t1 - t0)) -gt 60 ] &&
    avisa "a verificacao do projeto levou $((t1 - t0)) s, e ela roda no fim de cada turno que muda codigo. Deixe no PADRAO_VERIFICACAO o que fecha em menos de 1 min (lint, tipos, o teste rapido); a suite inteira vai para o CI."
  exit 0
fi

n=$((n + 1))
# Sem gravar a contagem não há teto: solta o turno.
printf '%s\n' "$n" >"$est/tentativas.$sid" 2>/dev/null || exit 0
printf '%s\nfalhou\n' "$fp" >"$est/tentada.$sid" 2>/dev/null || exit 0
if [ "$n" -ge 3 ]; then
  avisa "a verificacao do projeto falhou 3 vezes seguidas ($falhou); o hook para de conferir nesta sessao. Rode-a antes do commit."
  exit 0
fi
{
  printf 'padrao: a verificacao do projeto falhou em `%s` (tentativa %s de 3; na terceira o hook desiste). Corrija e encerre de novo; nao afrouxe, pule nem apague teste para passar. Se a falha ja existia antes deste turno e nao e do seu trabalho, diga isso ao usuario em vez de corrigir: sem mudanca no codigo ela nao roda de novo. Fim da saida:\n' "$falhou" "$n"
  tail -n 80 "$log" | tail -c 8000
} >&2
# Uma linha no stdout: com o stdout vazio e "no such file" no stderr (saída de teste), o Claude
# Code pode tomar o hook por script ausente.
echo "padrao: verificacao falhou"
exit 2
