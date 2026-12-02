# carregado pelo scripts/testar.sh (mesmo shell): checagens da skill arrumar (e do medir sobre verificacao e CI)
# Checagens do arrumar: todo item traz os cinco campos, e o padrão de segredo casa token nos
# formatos conhecidos, na árvore e no histórico, sem imprimir o valor; prosa não casa.
CH=skills/arrumar/checagens.md
itens=$(grep -c '^### [SC][0-9]' "$CH")
[ "$itens" -ge 14 ] || { echo "divergiu: checagens com $itens itens"; FALHAS=$((FALHAS + 1)); }
for campo in 'Vale quando' 'Conferir' 'Desvio' 'Gravidade' 'Correção'; do
  n=$(grep -c "^- $campo: " "$CH")
  [ "$n" = "$itens" ] || { echo "divergiu: checagens: campo '$campo' em $n de $itens itens"; FALHAS=$((FALHAS + 1)); }
done
P=$(sed -n "s/^    P='\(.*\)'\$/\1/p" "$CH")
[ -n "$P" ] || { echo "divergiu: checagens sem o padrao de segredo"; FALHAS=$((FALHAS + 1)); }
# os tokens são montados aqui, para este arquivo não casar com o próprio padrão
z=$(printf '%040d' 0)
for tok in "sk-ant-$z" "ghp_$z" "github_pat_$z" "AKIA$(printf '%016d' 0)" "xoxb-$z" "-----BEGIN RSA PRIVATE"" KEY-----"; do
  printf '%s\n' "x = $tok" | grep -Eq "$P" || { echo "divergiu: padrao de segredo nao casou ${tok%%0*}"; FALHAS=$((FALHAS + 1)); }
done
printf '%s\n' 'GITHUB_TOKEN vem do ambiente; ghp_curto; a chave privada fica fora do git' | grep -Eq "$P" \
  && { echo "divergiu: padrao de segredo casou prosa"; FALHAS=$((FALHAS + 1)); }
REPO=$(mktemp -d)
(
  cd "$REPO" && git init -q . && git config user.email t@t && git config user.name t &&
  printf 'limpo\n\nTOKEN=%s\n' "ghp_$z" >conf.txt && git add conf.txt && git commit -qm um &&
  printf 'limpo\n' >conf.txt && git commit -qam dois
) >/dev/null 2>&1
arv=$(cd "$REPO" && git grep -nIE "$P" | cut -d: -f1,2)
his=$(cd "$REPO" && git log --all -G "$P" --format='%h' --name-only | tr -d '\r')
[ -z "$arv" ] || { echo "divergiu: checagem S1 achou segredo ja removido: $arv"; FALHAS=$((FALHAS + 1)); }
[ "$(printf '%s\n' "$his" | grep -c '^conf.txt$')" = 2 ] || { echo "divergiu: checagem S2 nao achou os dois commits: $his"; FALHAS=$((FALHAS + 1)); }
case "$his" in *ghp_*) echo "divergiu: checagem S2 imprimiu o valor"; FALHAS=$((FALHAS + 1)) ;; esac
(cd "$REPO" && git checkout -q HEAD~1) >/dev/null 2>&1
arv=$(cd "$REPO" && git grep -nIE "$P" | cut -d: -f1,2)
[ "$arv" = "conf.txt:3" ] || { echo "divergiu: checagem S1 devolveu '$arv'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"
# S7: a skill com efeito colateral sem disable-model-invocation é a que o comando devolve
REPO=$(mktemp -d); mkdir -p "$REPO/.claude/skills/deploy" "$REPO/.claude/skills/release"
printf -- '---\nname: deploy\n---\nRode o deploy.\n' >"$REPO/.claude/skills/deploy/SKILL.md"
printf -- '---\nname: release\ndisable-model-invocation: true\n---\nCorte a release.\n' >"$REPO/.claude/skills/release/SKILL.md"
s7=$(cd "$REPO" && grep -L '^disable-model-invocation: *true' .claude/skills/*/SKILL.md .claude/commands/*.md 2>/dev/null | tr -d '\r')
[ "$s7" = ".claude/skills/deploy/SKILL.md" ] || { echo "divergiu: checagem S7 devolveu '$s7'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"
# Checagens de padronizacao do arrumar (estrutura de arquivos e versoes fixadas): todo item
# traz os cinco campos, e cada padrao casa os casos que devem virar candidato e nao casa os
# que nao devem; os comandos de E1 e E3 rodam num repositorio de teste.
PD=skills/arrumar/padronizacao.md
itens=$(grep -c '^### [EV][0-9]' "$PD")
[ "$itens" -ge 13 ] || { echo "divergiu: padronizacao com $itens itens"; FALHAS=$((FALHAS + 1)); }
for campo in 'Vale quando' 'Conferir' 'Desvio' 'Gravidade' 'Correção'; do
  n=$(grep -c "^- $campo: " "$PD")
  [ "$n" = "$itens" ] || { echo "divergiu: padronizacao: campo '$campo' em $n de $itens itens"; FALHAS=$((FALHAS + 1)); }
done
pad() { sed -n "s/^    $1='\(.*\)'\$/\1/p" "$PD"; }
# casa NOME OPCOES SIM... -- NAO...: cada linha de SIM tem de casar o padrao, e as de NAO, nao
casa() {
  local nome="$1" op="$2" p lado=sim; shift 2
  p=$(pad "$nome")
  [ -n "$p" ] || { echo "divergiu: padronizacao sem o padrao $nome"; FALHAS=$((FALHAS + 1)); return; }
  for t in "$@"; do
    if [ "$t" = -- ]; then lado=nao; continue; fi
    if printf '%s\n' "$t" | grep -E $op -q -- "$p"; then
      [ "$lado" = sim ] || { echo "divergiu: padrao $nome casou '$t'"; FALHAS=$((FALHAS + 1)); }
    else
      [ "$lado" = nao ] || { echo "divergiu: padrao $nome nao casou '$t'"; FALHAS=$((FALHAS + 1)); }
    fi
  done
}
casa LIXO '' 'a/node_modules/x.js' 'src/__pycache__/m.pyc' 'app.log' '.DS_Store' 'sub/Thumbs.db' 'notas.md~' 'x.orig' \
  -- 'src/app.py' 'docs/catalog.md' 'dist/index.js' 'logs.md' 'src/venvs.py'
casa COPIA -i 'relatorio_final.md' 'app-old.js' 'Documento (2).md' 'handler_v2.py' 'conf.new.json' 'x_BKP.sql' 'notas copia.txt' \
  -- 'api/v2/users.py' 'news.md' 'renew.py' 'final.md' 'README.pt-br.md' 'src/novo/app.py'
casa RAIZ -i 'README.md' 'readme.md' 'README.pt-br.md' 'LICENSE.md' 'CONTRIBUTING.md' 'AGENT_LEARNINGS.md' 'SECURITY.rst' \
  -- 'notas.md' 'README-antigo-de-verdade.txt' 'arquitetura.md' 'TODO.md'
casa LOCK '' 'package-lock.json' 'web/pnpm-lock.yaml' 'uv.lock' 'api/poetry.lock' 'go.sum' 'bun.lockb' \
  -- 'package.json' 'lock.md' 'docs/yarn.lock.md' 'my-package-lock.json'
casa REQ -i 'requirements.txt' 'api/requirements-dev.txt' 'constraints.txt' -- 'docs/requirements.md' 'requirements/base.in'
# FIXA casa a linha que NAO e desvio (comentario, opcao, versao exata, url presa)
casa FIXA '' 'flask==3.0.3' '# comentario' '-r base.txt' '' 'pkg @ git+https://x/y@abc' '--index-url x' \
  -- 'flask' 'flask>=3' 'requests~=2.31' 'uvicorn[standard]'
casa INSTALA '' 'RUN pip install flask' 'run: npm install -g pnpm' '  npx prettier .' 'go install x/y@latest' 'pipx run ruff' \
  -- 'RUN npm ci' 'pnpm install --frozen-lockfile' 'echo instalar' 'uv sync'
casa FLUT '' 'FROM node' 'FROM node:latest' 'FROM node:alpine' '    image: postgres' 'image: "redis:latest"' \
  'FROM --platform=linux/amd64 python AS build' '      - image: nginx:stable' \
  -- 'FROM node:22.11.0-alpine' 'FROM node@sha256:abc' 'image: ghcr.io/x/y:1.2.3' 'FROM python:3.12 AS build' \
  '# FROM node' 'COPY --from=build /a /b' 'image: postgres:16.4'
casa MOVEL '' '      - uses: x/y@main' 'uses: actions/checkout' 'runs-on: ubuntu-latest' '        os: [windows-latest, macos-14]' \
  'uses: docker://alpine' \
  -- 'uses: actions/checkout@v4' 'uses: ./.github/actions/local' 'runs-on: ubuntu-24.04' 'uses: x/y@0123456789abcdef0123456789abcdef01234567 # v1' \
  'uses: x/y@maintenance-1'
# PRESA casa a action que NAO e desvio (SHA inteiro, ou do GitHub por tag)
casa PRESA '' 'uses: x/y@0123456789abcdef0123456789abcdef01234567 # v1' 'uses: actions/checkout@v4' 'uses: github/codeql-action/init@v3' \
  -- 'uses: x/y@v4' 'uses: docker/build-push-action@v6' 'uses: x/y@0123456'
casa VERSAO '' '  "version": "1.2.3",' 'version = "0.4.0"' '__version__ = "2.0.1"' 'appVersion: 1.16.0' 'VERSION = "3.1"' \
  -- '"versions": ["1.2"]' 'python_version = 3' '# version history' '"lockfileVersion": 3'

# NOMES: so saem as pastas com mais de um estilo e 5 ou mais nomes compostos da mesma extensao
N=$(pad NOMES)
n=$(printf '%s\n' src/user_repo.py src/order_repo.py src/stock_item.py src/pay_gateway.py src/checkoutFlow.py src/main.py \
  web/UserCard.tsx web/OrderList.tsx lib/a_b.py lib/c_d.py lib/e_f.py lib/g_h.py lib/i_j.py README.md |
  awk -F/ "$N" | sort | tr '\n' '|')
[ "$n" = 'src/*.py camel=1|src/*.py snake=4|' ] || { echo "divergiu: padrao NOMES devolveu '$n'"; FALHAS=$((FALHAS + 1)); }

# E1 e E3 num repositorio de teste: versionado apesar do .gitignore; documento solto e orfao
REPO=$(mktemp -d)
(
  cd "$REPO" && git init -q . && git config user.email t@t && git config user.name t && mkdir docs &&
  printf 'x\n' >debug.log && printf '# p\nVeja docs/uso.md.\n' >README.md && printf 'u\n' >docs/uso.md &&
  printf 'o\n' >docs/orfao.md && printf 'n\n' >notas.md && git add -A && git commit -qm um &&
  printf '*.log\n' >.gitignore && git add .gitignore && git commit -qm dois
) >/dev/null 2>&1
R=$(pad RAIZ)
e1=$(cd "$REPO" && git ls-files -ci --exclude-standard | tr -d '\r' | tr '\n' ' ')
solto=$(cd "$REPO" && git ls-files | grep -v / | grep -Ei '\.(md|mdx|rst|adoc)$' | grep -Eiv "$R" | tr '\n' ' ')
orfao=$(cd "$REPO" && git ls-files 'docs/*.md' | while IFS= read -r f; do git grep -qIF -- "${f##*/}" -- . ":(exclude)$f" || echo "$f"; done | tr '\n' ' ')
[ "$e1" = 'debug.log ' ] || { echo "divergiu: checagem E1 devolveu '$e1'"; FALHAS=$((FALHAS + 1)); }
[ "$solto" = 'notas.md ' ] || { echo "divergiu: checagem E3 (solto) devolveu '$solto'"; FALHAS=$((FALHAS + 1)); }
[ "$orfao" = 'docs/orfao.md ' ] || { echo "divergiu: checagem E3 (orfao) devolveu '$orfao'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"
# Ênfase na carga fixa (trilha C): o padrão casa a instrução em maiúsculas e não casa a mesma
# palavra em minúsculas, nome de variável nem palavra maior que a contém.
ENF=$(sed -n "s/^    ENF='\(.*\)'\$/\1/p" skills/arrumar/levantar.md)
[ -n "$ENF" ] || { echo "divergiu: levantar.md sem o padrao de enfase"; FALHAS=$((FALHAS + 1)); }
for t in 'IMPORTANTE: rode os testes' 'NUNCA faça push' 'YOU MUST run lint' 'Rode SEMPRE o lint.'; do
  printf '%s\n' "$t" | grep -Eq "$ENF" || { echo "divergiu: padrao de enfase nao casou '$t'"; FALHAS=$((FALHAS + 1)); }
done
for t in 'importante: rode os testes' 'export ALWAYS_ON=1' 'nunca faça push' 'templates MUSTACHE' 'MUST_RUN=1'; do
  printf '%s\n' "$t" | grep -Eq "$ENF" && { echo "divergiu: padrao de enfase casou '$t'"; FALHAS=$((FALHAS + 1)); }
done
# O SKILL.md do arrumar cabe no que volta depois da compactação (5.000 tokens por skill, o
# corte é pelo fim): o teto em bytes é folgado (3 bytes por token); o que passar vai para
# arquivo de apoio (levantar.md, regras-docs.md), que o SKILL.md tem de citar.
tam=$(wc -c <skills/arrumar/SKILL.md)
[ "$tam" -le 15000 ] || { echo "divergiu: skills/arrumar/SKILL.md com $tam bytes (teto 15000): mova texto para arquivo de apoio"; FALHAS=$((FALHAS + 1)); }
for apoio in levantar.md regras-docs.md checagens.md padronizacao.md; do
  [ -s "skills/arrumar/$apoio" ] && grep -q "$apoio" skills/arrumar/SKILL.md skills/arrumar/levantar.md ||
    { echo "divergiu: arrumar: $apoio ausente ou sem citacao"; FALHAS=$((FALHAS + 1)); }
done
# medir: `timeout N` na frente do teste conta como verificação; citado ou na frente de outro comando, não
v=$(sh scripts/py.sh -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(*(int(m.verifica(c)) for c in sys.argv[2:]))' skills/medir/medir-modelos.py \
  'cd x && timeout 540 bash scripts/testar.sh >f 2>&1' 'timeout 60 pytest -q' 'echo timeout 5 pytest' 'timeout 5 cat testar.sh' | tr -d '\r')
[ "$v" = "1 1 0 0" ] || { echo "divergiu: medir: verifica com timeout devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
# medir: o comando de verificação que o projeto declara (env.PADRAO_VERIFICACAO, itens separados
# por `;`) conta como os nomes comuns: no começo do segmento, com lançador e `timeout` na frente;
# citado, lido por outro comando ou como prefixo de outro nome, não. O settings.local.json vence.
PV=$(mktemp -d); mkdir -p "$PV/.claude"
printf '{"env":{"PADRAO_VERIFICACAO":"scripts/validar.sh; make  smoke"}}' >"$PV/.claude/settings.json"
decl() { sh scripts/py.sh -c 'import importlib.util, pathlib, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
itens, extra = m.declarada(pathlib.Path(sys.argv[2]))
print("|".join(itens), *(int(m.verifica(c, extra)) for c in sys.argv[3:]))' skills/medir/medir-modelos.py "$@" | tr -d '\r'; }
v=$(decl "$PV" 'bash scripts/validar.sh --tudo' 'cd x && timeout 60 make smoke' 'cat scripts/validar.sh' 'make smoketest' 'echo "make smoke"' 'pytest -q')
[ "$v" = "scripts/validar.sh|make smoke 1 1 0 0 0 1" ] || { echo "divergiu: medir: verificacao declarada devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
printf '{"env":{"PADRAO_VERIFICACAO":"tools/check"}}' >"$PV/.claude/settings.local.json"
v=$(decl "$PV" 'tools/check' 'scripts/validar.sh')
[ "$v" = "tools/check 1 0" ] || { echo "divergiu: medir: o settings.local.json nao venceu na verificacao declarada: '$v'"; FALHAS=$((FALHAS + 1)); }
# script de PowerShell declarado: com `pwsh` (e opções) na frente, pelo caminho e pelo operador `&`
printf '{"env":{"PADRAO_VERIFICACAO":"testar.ps1"}}' >"$PV/.claude/settings.local.json"
v=$(decl "$PV" 'pwsh ./testar.ps1 glpi' 'pwsh -NoProfile -File ./testar.ps1' '& ./testar.ps1' 'cd x; .\testar.ps1 ad' 'Get-Content testar.ps1' 'pwsh ./outro.ps1')
[ "$v" = "testar.ps1 1 1 1 1 0 0" ] || { echo "divergiu: medir: verificacao declarada em PowerShell devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
# pre-commit do projeto: o medir avisa que a verificação de dentro do commit fica fora da conta
gancho() { sh scripts/py.sh -c 'import importlib.util, pathlib, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.pre_commit(pathlib.Path(sys.argv[2])) or "nenhum")' skills/medir/medir-modelos.py "$1" | tr -d '\r'; }
[ "$(gancho "$PV")" = nenhum ] || { echo "divergiu: medir: pre-commit onde nao ha: $(gancho "$PV")"; FALHAS=$((FALHAS + 1)); }
mkdir -p "$PV/.githooks" && : >"$PV/.githooks/pre-commit"
[ "$(gancho "$PV")" = .githooks/pre-commit ] || { echo "divergiu: medir: pre-commit nao reconhecido: $(gancho "$PV")"; FALHAS=$((FALHAS + 1)); }
printf 'nao e json' >"$PV/.claude/settings.json"; rm "$PV/.claude/settings.local.json"
v=$(decl "$PV" 'scripts/validar.sh' 'npm test')
[ "$v" = " 0 1" ] || { echo "divergiu: medir: settings invalido na verificacao declarada: '$v'"; FALHAS=$((FALHAS + 1)); }
rm -rf "$PV"
# medir: commit de sandbox é o que entra numa pasta temporária (cd, git -C, variável do próprio
# comando) antes de commitar; caminho temporário em outro argumento e a palavra na mensagem, não;
# comando que commita no sandbox e depois no projeto conta como do projeto
v=$(sh scripts/py.sh -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(*(int(m.em_sandbox(c)) for c in sys.argv[2:]))' skills/medir/medir-modelos.py \
  'S="$(cygpath -m -l "$TEMP")/claude/a/scratchpad/s"; cd "$S/proj" && git commit -qm a' \
  'cd "$(mktemp -d)" && git init -q && git commit -qm a' 'git -C /tmp/repo commit -m a' \
  'cd "C:/proj" && git commit -q -F "C:/Users/u/AppData/Local/Temp/claude/scratchpad/msg.txt"' \
  'git commit -m "arruma o sandbox"' 'cd /x && git commit -m a' \
  'cd "$(mktemp -d)" && git init -q && git commit -qm a; cd "C:/proj" && git commit -m real' | tr -d '\r')
[ "$v" = "1 1 1 0 0 0 0" ] || { echo "divergiu: medir: em_sandbox devolveu '$v'"; FALHAS=$((FALHAS + 1)); }
# C5 e C7: os filtros de execução desperdiçada, tirados do arquivo como o padrão de segredo.
# s1 rodou por push e por pull_request (C5 conta a de push); a 1ª de main terminou com a 2ª já
# aberta (C7); a cancelada não conta; outro workflow no mesmo commit não é duplicata.
DUP=$(sed -n "s/^    DUP='\(.*\)'\$/\1/p" "$CH"); SUP=$(sed -n "s/^    SUP='\(.*\)'\$/\1/p" "$CH")
TEMPO=$(sed -n "s/^    TEMPO='\(.*\)'\$/\1/p" "$CH")
[ -n "$DUP" ] && [ -n "$SUP" ] && [ -n "$TEMPO" ] || { echo "divergiu: checagens sem os filtros DUP, SUP ou TEMPO"; FALHAS=$((FALHAS + 1)); }
EXE=$(mktemp)
ex() { printf '{"workflowName":"%s","event":"%s","headSha":"%s","headBranch":"%s","conclusion":"%s","createdAt":"2026-01-01T%s:00Z","updatedAt":"2026-01-01T%s:00Z"}\n' "$@"; }
{ ex ci push s1 f success 10:00 10:01; ex ci pull_request s1 f success 10:00 10:02
  ex ci push s2 main success 11:00 11:05; ex ci push s3 main success 11:02 11:04
  ex ci push s4 main cancelled 12:00 12:03; ex ci push s5 main success 12:01 12:02
  ex rel push s2 main success 11:00 11:10; } | jq -s . >"$EXE"
for par in "C5|$DUP|{\"execucoes\":1,\"segundos\":60}" "C7|$SUP|{\"execucoes\":1,\"segundos\":300}"; do
  id=${par%%|*}; quer=${par##*|}; filtro=${par#*|}; filtro=${filtro%|*}
  tem=$(jq -c "$filtro | $TEMPO" "$EXE" 2>&1 | tr -d '\r')
  [ "$tem" = "$quer" ] || { echo "divergiu: checagem $id devolveu '$tem', esperado '$quer'"; FALHAS=$((FALHAS + 1)); }
done
rm -f "$EXE"
# C6: commit raiz não tem pai — sem `--root` o diff-tree vem vazio e ele contaria como "só
# documentação" (achado na sessão real do arrumar). O comando do arquivo, num repositório de um
# commit com código, não pode devolver o commit.
C6=$(sed -n 's/^  `\(git diff-tree .*\) || echo <sha>`$/\1/p' "$CH")
case "$C6" in *"--root <sha>"*) ;; *) echo "divergiu: checagem C6 sem --root no diff-tree: '$C6'"; FALHAS=$((FALHAS + 1)) ;; esac
REPO=$(mktemp -d)
(cd "$REPO" && git init -q . && git config user.email t@t && git config user.name t &&
  echo x >app.php && echo y >README.md && git add . && git commit -qm um) >/dev/null 2>&1
sha=$(cd "$REPO" && git rev-parse HEAD)
dev=$(cd "$REPO" && eval "$(printf '%s' "$C6" | sed "s/<sha>/$sha/")" || echo so-doc)
[ -z "$dev" ] || { echo "divergiu: checagem C6 tratou o commit raiz como so documentacao"; FALHAS=$((FALHAS + 1)); }
rm -rf "$REPO"

