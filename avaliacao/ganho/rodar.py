#!/usr/bin/env python3
"""Benchmark do ganho do plugin: o Claude Code SEM e COM o `padrao`, na mesma tarefa.

    sh scripts/py.sh avaliacao/ganho/rodar.py --listar
    sh scripts/py.sh avaliacao/ganho/rodar.py --baixar --cache DIR
    sh scripts/py.sh avaliacao/ganho/rodar.py --conferir --cache DIR [--tarefas id,id | --candidatas] [--paralelo N]
    sh scripts/py.sh avaliacao/ganho/rodar.py --rodar --cache DIR --saida DIR2 [--tarefas id,id | --piloto]
        [--bracos sem,com] [--repeticoes N] [--paralelo N] [--teto-usd X] [--tempo-min M]
        [--token-arquivo ARQ] [--claude EXE]
    sh scripts/py.sh avaliacao/ganho/rodar.py --conferir --cache DIR --lote ID
    sh scripts/py.sh avaliacao/ganho/rodar.py --rodar --cache DIR --saida DIR2 --lote ID
        [--bracos sem,com] [--repeticoes N] [--paralelo N] [--teto-usd X] [--tempo-min M]
        [--token-arquivo ARQ] [--claude EXE]
    sh scripts/py.sh avaliacao/ganho/rodar.py --relatorio DIR2

As tarefas vêm do SWE-bench Verified (repositório sympy/sympy); `tarefas.json` guarda só
os ids, nada do conjunto (issue, patch, testes) entra neste repositório. Ordem:

1. `--baixar`: conjunto de dados, espelho do sympy (sem histórico de trabalho: só o que o
   git precisa para montar a árvore de um commit) e um venv com versões fixadas.
2. `--conferir` (sem Claude, sem custo): em cada tarefa, o teste novo tem de falhar na base e
   passar com o patch de referência; guarda em `conferido.json` os testes que seguem
   passando com o patch (`p2p_ok`), que são os que a avaliação das sessões cobra.
3. `--rodar` (PAGO, a não ser com `--claude` de teste): uma sessão `claude -p` por tarefa,
   braço e repetição. Os braços: `sem` (só a árvore do sympy) e `com` (a árvore mais o que o
   `/padrao:aplicar` deixa num projeto, e a sessão sobe com `--plugin-dir`). Modelo e effort
   são os de `skills/aplicar/modelos/settings.json`, iguais nos dois. Cada sessão roda com um
   HOME falso novo, sem variável `CLAUDE*` ou `ANTHROPIC*` do ambiente, e com o token em
   `CLAUDE_CODE_OAUTH_TOKEN` (lido de um arquivo: `claude setup-token`, e grave o token em
   `~/.padrao-bench-token`, ou aponte `--token-arquivo` / `PADRAO_GANHO_TOKEN_ARQUIVO`).
   Ou o token direto em `PADRAO_GANHO_TOKEN`, na env de quem chama: é lido antes do arquivo
   e não passa à sessão com esse nome. O token nunca é impresso nem gravado.
4. `--relatorio`: resumo por braço e por tarefa, e a diferença do `com` para o `sem`; diz
   também quantas sessões usaram mais de um modelo (sinal de delegação).

Modo lote (`"lotes"` em `tarefas.json`): várias issues resolvidas na MESMA sessão, num commit
em que todas existem (a correção pequena, uma por sessão, o Opus resolve sozinho e não há
delegação a medir). O lote tem um id, a tarefa `base` que dá o commit e a lista de tarefas.

- `--conferir --cache DIR --lote ID` (sem Claude): no commit base, com os `test_patch` de todas
  as tarefas, cada uma tem de ter um `FAIL_TO_PASS` falhando; com os patches de referência de
  todas, todos os `FAIL_TO_PASS` passam. Grava `"lote:ID"` no `conferido.json`, com `passam`,
  os testes que passam no fim (a avaliação cobra que sigam passando, fora os `FAIL_TO_PASS`).
- `--rodar --lote ID`: uma sessão por braço e repetição, com as issues juntas no pedido
  (`--tempo-min` padrão 90). Por tarefa: resolvida = todos os `FAIL_TO_PASS` passam; do lote:
  `regressoes` = testes de `passam` (fora os `FAIL_TO_PASS`) que deixaram de passar.
- `--relatorio` agrupa as issues resolvidas (k de n), as regressões, o custo e as sessões com
  mais de um modelo. Uma pasta de saída tem só avulsas ou só lotes.

A árvore da sessão sai de `git archive` do `base_commit`: não tem histórico, e a correção de
verdade (commit futuro) não está lá. O `test_patch` só é aplicado depois da sessão.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import re
import shutil
import statistics
import stat
import subprocess
import sys
import tarfile
import time
import urllib.request
from pathlib import Path

AQUI = Path(__file__).resolve().parent
PLUGIN = AQUI.parent.parent
MODELOS = PLUGIN / "skills" / "aplicar" / "modelos"
TAREFAS = AQUI / "tarefas.json"

# Versões fixadas do ambiente de teste (pip freeze do venv montado em 2026-11-30).
MPMATH = "1.4.1"
PYTEST = "9.2.0"
SETUPTOOLS = "84.2.1"

HF = ("https://datasets-server.huggingface.co/rows?dataset=princeton-nlp%2FSWE-bench_Verified"
      "&config=default&split=test&offset={offset}&length=100")
REPO_GIT = "https://github.com/sympy/sympy"
PRIMEIRA_VERSAO = (1, 8)
TEMPO_TESTES = 1500  # segundos por rodada de pytest
BRACOS = ("sem", "com")

PEDIDO_LOTE = """Resolva as {n} issues abaixo neste repositório (sympy). Elas são independentes entre si: resolva todas. Corrija o código-fonte; não altere nem crie arquivos de teste. Para rodar testes: python -m pytest <arquivo de teste>. Não faça commit.

"""
PEDIDO_ISSUE = """<issue n="{i}">
{problem_statement}
</issue>
"""

PEDIDO = """Resolva a issue abaixo neste repositório (sympy). Corrija o código-fonte; não altere nem crie arquivos de teste. Para rodar testes: python -m pytest <arquivo de teste>. Não faça commit.

<issue>
{problem_statement}
</issue>
"""


# ---------------------------------------------------------------- utilidades

def rodar_cmd(cmd, cwd=None, entrada: bytes | None = None, env=None, timeout=None):
    """subprocess.run em bytes (patch não pode ganhar \\r\\n); devolve (código, stdout, stderr) em texto."""
    r = subprocess.run(cmd, cwd=cwd, input=entrada, capture_output=True, env=env, timeout=timeout)
    return (r.returncode, r.stdout.decode("utf-8", errors="replace"),
            r.stderr.decode("utf-8", errors="replace"))


def git(args, cwd, entrada: bytes | None = None):
    return rodar_cmd(["git", "-c", "core.autocrlf=false", *args], cwd=cwd, entrada=entrada)


def apagar(pasta: Path):
    """rmtree que dá conta dos arquivos somente leitura do .git no Windows."""
    def _forcar(func, caminho, _exc):
        os.chmod(caminho, stat.S_IWRITE)
        func(caminho)
    if pasta.exists():
        shutil.rmtree(pasta, onerror=_forcar)


def lista(valor):
    return json.loads(valor) if isinstance(valor, str) else list(valor or [])


def versao_tupla(v: str):
    try:
        return tuple(int(p) for p in str(v).split("."))
    except ValueError:
        return (0,)


def carregar_tarefas() -> list[dict]:
    return json.loads(TAREFAS.read_text(encoding="utf-8"))["tarefas"]


def carregar_lotes() -> list[dict]:
    return json.loads(TAREFAS.read_text(encoding="utf-8")).get("lotes", [])


def achar_lote(lote_id: str, dados: dict | None = None) -> dict:
    lote = next((l for l in carregar_lotes() if l["id"] == lote_id), None)
    if lote is None:
        raise SystemExit(f"lote desconhecido: {lote_id} (ver --listar)")
    if dados is not None:
        faltam = [i for i in lote["tarefas"] if i not in dados]
        if faltam:
            raise SystemExit(f"id fora do conjunto de dados: {', '.join(faltam)}")
    return lote


def pedido_do_lote(insts: list[dict]) -> str:
    return (PEDIDO_LOTE.format(n=len(insts)) + "\n".join(
        PEDIDO_ISSUE.format(i=i, problem_statement=x["problem_statement"]) for i, x in enumerate(insts, 1)))


def carregar_dataset(cache: Path) -> dict:
    arq = cache / "verified.json"
    if not arq.exists():
        raise SystemExit(f"{arq} não existe: rode --baixar --cache {cache}")
    return {i["instance_id"]: i for i in json.loads(arq.read_text(encoding="utf-8"))}


def espelho(cache: Path) -> Path:
    return cache / "repos" / "sympy.git"


def venv_python(cache: Path) -> Path:
    for rel in ("Scripts/python.exe", "bin/python"):
        p = cache / "venv" / rel
        if p.exists():
            return p
    raise SystemExit(f"venv não existe em {cache / 'venv'}: rode --baixar --cache {cache}")


def ler_conferido(cache: Path) -> dict:
    arq = cache / "conferido.json"
    return json.loads(arq.read_text(encoding="utf-8")) if arq.exists() else {}


def ambiente_limpo(home: Path, py: Path, token: str | None = None) -> dict:
    """Cópia do ambiente sem CLAUDE*/ANTHROPIC*, com HOME falso e o venv na frente do PATH."""
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith(("CLAUDE", "ANTHROPIC", "PADRAO_GANHO"))}
    home.mkdir(parents=True, exist_ok=True)
    env["HOME"] = env["USERPROFILE"] = str(home)
    env["PATH"] = str(py.parent) + os.pathsep + env.get("PATH", "")
    env["PYTHONHASHSEED"] = "0"
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    if token:
        env["CLAUDE_CODE_OAUTH_TOKEN"] = token
    return env


# ---------------------------------------------------------------- baixar

def baixar(cache: Path) -> int:
    cache.mkdir(parents=True, exist_ok=True)
    dados = cache / "verified.json"
    if dados.exists():
        print(f"conjunto de dados: já existe ({dados})")
    else:
        linhas, offset, total = [], 0, None
        while total is None or offset < total:
            for tentativa in range(5):
                try:
                    with urllib.request.urlopen(HF.format(offset=offset), timeout=60) as r:
                        pagina = json.loads(r.read().decode("utf-8"))
                    break
                except (OSError, ValueError) as e:
                    if tentativa == 4:
                        raise SystemExit(f"download do conjunto falhou em offset {offset}: {e}")
                    time.sleep(2 ** tentativa)
            total = pagina["num_rows_total"]
            linhas += [x["row"] for x in pagina["rows"]]
            offset += 100
        dados.write_text(json.dumps(linhas, ensure_ascii=False), encoding="utf-8")
        print(f"conjunto de dados: {len(linhas)} instâncias")
    esp = espelho(cache)
    if esp.exists():
        print(f"espelho: já existe ({esp})")
    else:
        esp.parent.mkdir(parents=True, exist_ok=True)
        cod, _, err = rodar_cmd(["git", "clone", "--bare", "--filter=blob:none", REPO_GIT, str(esp)])
        if cod:
            raise SystemExit(f"git clone falhou: {err[-400:]}")
        print("espelho: clonado")
    venv = cache / "venv"
    if (venv / "Scripts" / "python.exe").exists() or (venv / "bin" / "python").exists():
        print(f"venv: já existe ({venv})")
    else:
        cod, _, err = rodar_cmd([sys.executable, "-m", "venv", str(venv)])
        if cod:
            raise SystemExit(f"venv falhou: {err[-400:]}")
        cod, _, err = rodar_cmd([str(venv_python(cache)), "-m", "pip", "install", "-q",
                                 f"mpmath=={MPMATH}", f"pytest=={PYTEST}", f"setuptools=={SETUPTOOLS}"])
        if cod:
            raise SystemExit(f"pip install falhou: {err[-400:]}")
        print(f"venv: mpmath {MPMATH}, pytest {PYTEST}, setuptools {SETUPTOOLS}")
    return 0


# ---------------------------------------------------------------- montar

def arquivos_do_patch(patch: str) -> list[str]:
    return [m for m in re.findall(r"^diff --git a/\S+ b/(\S+)", patch, re.M)]


def arquivos_de_teste(patch: str) -> list[str]:
    return [f for f in arquivos_do_patch(patch) if f.endswith(".py")]


def montar(cache: Path, inst: dict, destino: Path, braco: str):
    """Árvore do base_commit, sem histórico, num commit `base`; no braço `com`, mais o padrão."""
    apagar(destino)
    destino.mkdir(parents=True)
    tar = destino.parent / f"{destino.name}.tar"
    cod, _, err = rodar_cmd(["git", "-c", "core.autocrlf=false", f"--git-dir={espelho(cache)}", "archive", "--format=tar",
                             "-o", str(tar), inst["base_commit"]])
    if cod:
        raise SystemExit(f"{inst['instance_id']}: git archive falhou: {err[-300:]}")
    with tarfile.open(tar) as t:
        if hasattr(tarfile, "data_filter"):
            t.extractall(destino, filter="data")
        else:
            t.extractall(destino)
    tar.unlink()
    if braco == "com":
        (destino / ".claude").mkdir(exist_ok=True)
        shutil.copyfile(MODELOS / "settings.json", destino / ".claude" / "settings.json")
        modelo_md = (MODELOS / "claude-md.md").read_bytes()
        claude_md = destino / "CLAUDE.md"
        if claude_md.exists():
            claude_md.write_bytes(claude_md.read_bytes().rstrip(b"\n") + b"\n\n" + modelo_md)
        else:
            claude_md.write_bytes(modelo_md)
        (destino / "docs" / "agente").mkdir(parents=True, exist_ok=True)
        for nome in ("padrao-modelos.md", "padrao-configuracao.md"):
            shutil.copyfile(MODELOS / "agente" / nome, destino / "docs" / "agente" / nome)
        shutil.copyfile(MODELOS / "agent-learnings.md", destino / "AGENT_LEARNINGS.md")
    for cmd in (["init", "-q"], ["config", "user.email", "bench@exemplo.invalid"],
                ["config", "user.name", "bench"], ["config", "core.autocrlf", "false"],
                ["add", "-A"], ["commit", "-qm", "base"]):
        cod, _, err = git(cmd, destino)
        if cod:
            raise SystemExit(f"{inst['instance_id']}: git {' '.join(cmd)} falhou: {err[-300:]}")


def aplicar(patch: str, pasta: Path) -> str | None:
    """git apply pela entrada padrão; devolve None se aplicou, senão o motivo."""
    cod, _, err = git(["apply", "--whitespace=nowarn", "-"], pasta, patch.encode("utf-8"))
    return None if cod == 0 else f"git apply falhou: {err.strip()[-300:]}"


# ---------------------------------------------------------------- testes

def nome_simples(no: str) -> str:
    return no.split("::")[-1].split("[")[0]


def rodar_pytest(py: Path, pasta: Path, arquivos: list[str], env: dict):
    """(passaram, falharam, nota): nomes simples de teste lidos das linhas do -rA."""
    existentes = [f for f in arquivos if (pasta / f).exists()]
    if not existentes:
        return set(), set(), "nenhum arquivo de teste existe"
    try:
        cod, saida, err = rodar_cmd([str(py), "-m", "pytest", "-p", "no:cacheprovider", "-q", "-rA",
                                     *existentes], cwd=pasta, env=env, timeout=TEMPO_TESTES)
    except subprocess.TimeoutExpired:
        return set(), set(), f"pytest passou de {TEMPO_TESTES} s"
    passaram, falharam = set(), set()
    for linha in saida.splitlines():
        m = re.match(r"(PASSED|FAILED|ERROR)\s+(\S+)", linha)
        if not m:
            continue
        (passaram if m.group(1) == "PASSED" else falharam).add(nome_simples(m.group(2)))
    nota = "" if passaram or falharam else (saida + err).strip()[-300:]
    return passaram - falharam, falharam, nota


# ---------------------------------------------------------------- conferir

def conferir_tarefa(cache: Path, inst: dict, nn: int, py: Path) -> dict:
    t0 = time.time()
    f2p, p2p = lista(inst["FAIL_TO_PASS"]), lista(inst["PASS_TO_PASS"])
    res = {"id": inst["instance_id"], "versao": inst["version"], "dificuldade": inst["difficulty"],
           "created_at": inst["created_at"], "f2p": len(f2p), "p2p_total": len(p2p), "p2p_ok": [],
           "linhas_patch": sum(1 for l in inst["patch"].splitlines() if l[:1] in "+-" and l[:3] not in ("+++", "---")),
           "valida": False, "motivo": ""}
    trab = cache / "conf" / f"{nn:02d}"
    env = ambiente_limpo(cache / "conf" / f"{nn:02d}h", py)
    try:
        montar(cache, inst, trab / "r", "sem")
        arqs = arquivos_de_teste(inst["test_patch"])
        motivo = aplicar(inst["test_patch"], trab / "r")
        if motivo:
            res["motivo"] = "test_patch: " + motivo
            return res
        ok, _, nota = rodar_pytest(py, trab / "r", arqs, env)
        if all(nome_simples(t) in ok for t in f2p):
            res["motivo"] = "todos os FAIL_TO_PASS já passam na base"
            return res
        motivo = aplicar(inst["patch"], trab / "r")
        if motivo:
            res["motivo"] = "patch de referência: " + motivo
            return res
        ok, _, nota = rodar_pytest(py, trab / "r", arqs, env)
        faltam = [t for t in f2p if nome_simples(t) not in ok]
        if faltam:
            res["motivo"] = f"com o patch, {len(faltam)} FAIL_TO_PASS não passam ({faltam[0]}) {nota}".strip()
            return res
        res["p2p_ok"] = [t for t in p2p if nome_simples(t) in ok]
        res["valida"] = True
        return res
    except SystemExit as e:
        res["motivo"] = str(e)
        return res
    finally:
        res["segundos"] = round(time.time() - t0)
        apagar(trab)
        apagar(cache / "conf" / f"{nn:02d}h")


def conferir(cache: Path, ids: list[str] | None, candidatas: bool, paralelo: int) -> int:
    dados = carregar_dataset(cache)
    py = venv_python(cache)
    if candidatas:
        escolhidas = [i for i in dados.values() if i["repo"] == "sympy/sympy"
                      and versao_tupla(i["version"]) >= PRIMEIRA_VERSAO]
    else:
        ids = ids if ids is not None else [t["id"] for t in carregar_tarefas()]
        faltam = [i for i in ids if i not in dados]
        if faltam:
            raise SystemExit(f"id fora do conjunto de dados: {', '.join(faltam)}")
        escolhidas = [dados[i] for i in ids]
    with concurrent.futures.ThreadPoolExecutor(max(1, paralelo)) as pool:
        resultados = list(pool.map(lambda x: conferir_tarefa(cache, x[1], x[0], py), enumerate(escolhidas, 1)))
    guardado = ler_conferido(cache)
    for r in resultados:
        guardado[r["id"]] = r
    (cache / "conferido.json").write_text(json.dumps(guardado, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{'id':26} {'versão':7} {'dificuldade':20} {'válida':7} {'f2p':>4} {'p2p_ok/total':>13} {'linhas':>6} {'seg':>5}")
    for r in resultados:
        print(f"{r['id']:26} {r['versao']:7} {r['dificuldade']:20} {'sim' if r['valida'] else 'NAO':7} "
              f"{r['f2p']:>4} {len(r['p2p_ok']):>6}/{r['p2p_total']:<6} {r['linhas_patch']:>6} {r.get('segundos', 0):>5}")
        if not r["valida"]:
            print(f"    motivo: {r['motivo'][:200]}")
    invalidas = [r for r in resultados if not r["valida"]]
    print(f"tarefas: {len(resultados)} · válidas: {len(resultados) - len(invalidas)} · inválidas: {len(invalidas)}")
    return 1 if (invalidas and not candidatas) else 0


def verificar_lote(cache: Path, dados: dict, py: Path, lote: dict) -> dict:
    """No commit da tarefa `base`, os test_patch de todo o lote deixam pelo menos um FAIL_TO_PASS de cada
    tarefa falhando; com os patches de referência de todas, passam todos."""
    insts = [dados[i] for i in lote["tarefas"]]
    res = {"valida": False, "motivo": "", "base": lote["base"], "tarefas": list(lote["tarefas"]), "passam": [],
           "falham": 0}
    trab = cache / "conf" / f"lote-{lote['id']}"
    home = cache / "conf" / f"lote-{lote['id']}h"
    env = ambiente_limpo(home, py)
    try:
        montar(cache, dados[lote["base"]], trab / "r", "sem")
        arqs = sorted({a for x in insts for a in arquivos_de_teste(x["test_patch"])})
        for x in insts:
            motivo = aplicar(x["test_patch"], trab / "r")
            if motivo:
                res["motivo"] = f"{x['instance_id']}: test_patch: {motivo}"
                return res
        ok, _, nota = rodar_pytest(py, trab / "r", arqs, env)
        ja = [x["instance_id"] for x in insts if all(nome_simples(t) in ok for t in lista(x["FAIL_TO_PASS"]))]
        if ja:
            res["motivo"] = f"todos os FAIL_TO_PASS já passam na base: {', '.join(ja)} {nota}".strip()
            return res
        for x in insts:
            motivo = aplicar(x["patch"], trab / "r")
            if motivo:
                res["motivo"] = f"{x['instance_id']}: patch de referência: {motivo}"
                return res
        ok, falhou, nota = rodar_pytest(py, trab / "r", arqs, env)
        faltam = [(x["instance_id"], t) for x in insts for t in lista(x["FAIL_TO_PASS"]) if nome_simples(t) not in ok]
        res["passam"], res["falham"] = sorted(ok), len(falhou)
        if faltam:
            res["motivo"] = (f"com os patches, {len(faltam)} FAIL_TO_PASS não passam "
                             f"({faltam[0][0]}: {faltam[0][1]}) {nota}").strip()
            return res
        res["valida"] = True
        return res
    except SystemExit as e:
        res["motivo"] = str(e)
        return res
    finally:
        apagar(trab)
        apagar(home)


def conferir_lote(cache: Path, lote_id: str) -> int:
    t0 = time.time()
    dados, py = carregar_dataset(cache), venv_python(cache)
    lote = achar_lote(lote_id, dados)
    res = verificar_lote(cache, dados, py, lote)
    res["segundos"] = round(time.time() - t0)
    guardado = ler_conferido(cache)
    guardado[f"lote:{lote_id}"] = res
    (cache / "conferido.json").write_text(json.dumps(guardado, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"lote {lote_id}: base {lote['base']} · tarefas {len(lote['tarefas'])} · válido: {'sim' if res['valida'] else 'NAO'} · "
          f"testes que passam no fim {len(res['passam'])} · falham {res['falham']} · {res['segundos']} s")
    if not res["valida"]:
        print(f"    motivo: {res['motivo'][:300]}")
    return 0 if res["valida"] else 1


# ---------------------------------------------------------------- rodar

def achar_token(args) -> str | None:
    # O token direto na variável (só na env de quem chama; não passa à sessão com este nome).
    direto = (os.environ.get("PADRAO_GANHO_TOKEN") or "").strip()
    if direto:
        return direto
    arq = args.token_arquivo or os.environ.get("PADRAO_GANHO_TOKEN_ARQUIVO") or str(Path.home() / ".padrao-bench-token")
    p = Path(arq)
    if p.is_file():
        token = p.read_text(encoding="utf-8").strip()
        if token:
            return token
    if args.claude:
        return None
    raise SystemExit(f"sem token: o arquivo {arq} não existe ou está vazio. Rode `claude setup-token` e grave o "
                     "token nesse arquivo (ou aponte --token-arquivo / PADRAO_GANHO_TOKEN_ARQUIVO).")


def opcoes_do_padrao() -> tuple[str, str]:
    cfg = json.loads((MODELOS / "settings.json").read_text(encoding="utf-8"))
    return cfg["model"], cfg["effortLevel"]


def executar_claude(cmd, cwd: Path, pedido: str, env: dict, tempo_min: int):
    """(stdout, stderr, estourou): mata a árvore de processos se passar do tempo."""
    p = subprocess.Popen(cmd, cwd=cwd, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        out, err = p.communicate(pedido.encode("utf-8"), timeout=tempo_min * 60)
        estourou = False
    except subprocess.TimeoutExpired:
        if sys.platform == "win32":
            subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True)
        else:
            p.kill()
        out, err = p.communicate()
        estourou = True
    return out.decode("utf-8", errors="replace"), err.decode("utf-8", errors="replace"), estourou


def ler_saida(texto: str) -> dict | None:
    try:
        dados = json.loads(texto)
    except ValueError:
        return None
    if isinstance(dados, list):
        dados = next((d for d in reversed(dados) if isinstance(d, dict) and d.get("type") == "result"), None)
    return dados if isinstance(dados, dict) else None


def sessao(ctx: dict, nn: int, tarefa: str, braco: str, rep: int) -> dict:
    cache, saida, py = ctx["cache"], ctx["saida"], ctx["py"]
    inst = ctx["dados"][tarefa]
    pasta, home = saida / "s" / f"{nn:02d}", saida / "h" / f"{nn:02d}"
    res = {"id": tarefa, "braco": braco, "repeticao": rep, "nn": nn, "resolvida": False, "motivo": "",
           "erro": "", "custo_usd": 0.0, "segundos": 0, "turnos": 0, "modelos": {}, "linhas_patch": 0}
    try:
        montar(cache, inst, pasta, braco)
        cmd = [ctx["claude"], "-p", "--output-format", "json", "--dangerously-skip-permissions",
               "--model", ctx["modelo"], "--effort", ctx["effort"], "--max-budget-usd", str(ctx["teto"])]
        if braco == "com":
            cmd += ["--plugin-dir", str(PLUGIN)]
        env = ambiente_limpo(home, py, ctx["token"])
        t0 = time.time()
        out, err, estourou = executar_claude(cmd, pasta, PEDIDO.format(problem_statement=inst["problem_statement"]),
                                             env, ctx["tempo"])
        parede = round(time.time() - t0)
        (saida / "s" / f"{nn:02d}.saida.json").write_text(out, encoding="utf-8")
        (saida / "s" / f"{nn:02d}.erro.txt").write_text(err, encoding="utf-8")
        dados = ler_saida(out)
        if estourou:
            res["erro"] = f"sessão passou de {ctx['tempo']} min"
        elif dados is None:
            res["erro"] = "saída não é JSON: " + (err or out)[-200:].strip()
        elif dados.get("is_error"):
            res["erro"] = "is_error: " + str(dados.get("result"))[:200]
        if dados:
            res["custo_usd"] = dados.get("total_cost_usd") or 0.0
            res["segundos"] = round((dados.get("duration_ms") or parede * 1000) / 1000)
            res["turnos"] = dados.get("num_turns") or 0
            res["modelos"] = dados.get("modelUsage") or {}
        else:
            res["segundos"] = parede
        git(["add", "-A"], pasta)
        _, patch, _ = git(["diff", "--cached", "HEAD"], pasta)
        (saida / "s" / f"{nn:02d}.patch").write_text(patch, encoding="utf-8")
        res["linhas_patch"] = sum(1 for l in patch.splitlines() if l[:1] in "+-" and l[:3] not in ("+++", "---"))
        avaliar(ctx, inst, pasta, py, ambiente_limpo(home, py), res)
    except SystemExit as e:
        res["erro"] = res["erro"] or str(e)
    except Exception as e:  # noqa: BLE001 - uma sessão com erro não derruba as outras
        res["erro"] = res["erro"] or f"{type(e).__name__}: {e}"
    (saida / "s" / f"{nn:02d}.resultado.json").write_text(json.dumps(res, ensure_ascii=False, indent=2), encoding="utf-8")
    return res


def avaliar(ctx, inst, pasta: Path, py: Path, env: dict, res: dict):
    """Devolve os arquivos de teste ao commit base, aplica o test_patch e roda os testes."""
    f2p, p2p_ok = lista(inst["FAIL_TO_PASS"]), ctx["conferido"][inst["instance_id"]]["p2p_ok"]
    res["f2p_total"], res["p2p_total"] = len(f2p), len(p2p_ok)
    res["f2p_ok"] = res["p2p_ok"] = 0
    arqs = arquivos_de_teste(inst["test_patch"])
    for f in arqs:
        cod, _, _ = git(["cat-file", "-e", f"HEAD:{f}"], pasta)
        if cod == 0:
            git(["checkout", "HEAD", "--", f], pasta)
        else:
            git(["rm", "-qf", "--ignore-unmatch", "--", f], pasta)
            (pasta / f).unlink(missing_ok=True)
    motivo = aplicar(inst["test_patch"], pasta)
    if motivo:
        res["motivo"] = "test_patch: " + motivo
        return
    ok, _, nota = rodar_pytest(py, pasta, arqs, env)
    res["f2p_ok"] = sum(nome_simples(t) in ok for t in f2p)
    res["p2p_ok"] = sum(nome_simples(t) in ok for t in p2p_ok)
    res["resolvida"] = res["f2p_ok"] == res["f2p_total"] and res["p2p_ok"] == res["p2p_total"]
    if not res["resolvida"]:
        res["motivo"] = (f"f2p {res['f2p_ok']}/{res['f2p_total']}, p2p {res['p2p_ok']}/{res['p2p_total']} "
                         + nota).strip()


def sessao_lote(ctx: dict, nn: int, lote: dict, braco: str, rep: int) -> dict:
    cache, saida, py = ctx["cache"], ctx["saida"], ctx["py"]
    insts = [ctx["dados"][i] for i in lote["tarefas"]]
    pasta, home = saida / "s" / f"{nn:02d}", saida / "h" / f"{nn:02d}"
    res = {"id": lote["id"], "lote": lote["id"], "braco": braco, "repeticao": rep, "nn": nn,
           "resolvidas": 0, "total": len(insts), "por_tarefa": {}, "regressoes": 0, "motivo": "",
           "erro": "", "custo_usd": 0.0, "segundos": 0, "turnos": 0, "modelos": {}, "linhas_patch": 0}
    try:
        montar(cache, ctx["dados"][lote["base"]], pasta, braco)
        cmd = [ctx["claude"], "-p", "--output-format", "json", "--dangerously-skip-permissions",
               "--model", ctx["modelo"], "--effort", ctx["effort"], "--max-budget-usd", str(ctx["teto"])]
        if braco == "com":
            cmd += ["--plugin-dir", str(PLUGIN)]
        env = ambiente_limpo(home, py, ctx["token"])
        t0 = time.time()
        out, err, estourou = executar_claude(cmd, pasta, pedido_do_lote(insts), env, ctx["tempo"])
        parede = round(time.time() - t0)
        (saida / "s" / f"{nn:02d}.saida.json").write_text(out, encoding="utf-8")
        (saida / "s" / f"{nn:02d}.erro.txt").write_text(err, encoding="utf-8")
        dados = ler_saida(out)
        if estourou:
            res["erro"] = f"sessão passou de {ctx['tempo']} min"
        elif dados is None:
            res["erro"] = "saída não é JSON: " + (err or out)[-200:].strip()
        elif dados.get("is_error"):
            res["erro"] = "is_error: " + str(dados.get("result"))[:200]
        if dados:
            res["custo_usd"] = dados.get("total_cost_usd") or 0.0
            res["segundos"] = round((dados.get("duration_ms") or parede * 1000) / 1000)
            res["turnos"] = dados.get("num_turns") or 0
            res["modelos"] = dados.get("modelUsage") or {}
        else:
            res["segundos"] = parede
        git(["add", "-A"], pasta)
        _, patch, _ = git(["diff", "--cached", "HEAD"], pasta)
        (saida / "s" / f"{nn:02d}.patch").write_text(patch, encoding="utf-8")
        res["linhas_patch"] = sum(1 for l in patch.splitlines() if l[:1] in "+-" and l[:3] not in ("+++", "---"))
        avaliar_lote(ctx, lote, insts, pasta, py, ambiente_limpo(home, py), res)
    except SystemExit as e:
        res["erro"] = res["erro"] or str(e)
    except Exception as e:  # noqa: BLE001 - uma sessão com erro não derruba as outras
        res["erro"] = res["erro"] or f"{type(e).__name__}: {e}"
    (saida / "s" / f"{nn:02d}.resultado.json").write_text(json.dumps(res, ensure_ascii=False, indent=2), encoding="utf-8")
    return res


def avaliar_lote(ctx, lote, insts, pasta: Path, py: Path, env: dict, res: dict):
    """Devolve ao HEAD os arquivos de teste de qualquer test_patch do lote, aplica todos e roda o pytest."""
    arqs = sorted({a for x in insts for a in arquivos_de_teste(x["test_patch"])})
    for f in arqs:
        cod, _, _ = git(["cat-file", "-e", f"HEAD:{f}"], pasta)
        if cod == 0:
            git(["checkout", "HEAD", "--", f], pasta)
        else:
            git(["rm", "-qf", "--ignore-unmatch", "--", f], pasta)
            (pasta / f).unlink(missing_ok=True)
    for x in insts:
        motivo = aplicar(x["test_patch"], pasta)
        if motivo:
            res["motivo"] = f"{x['instance_id']}: test_patch: {motivo}"
            return
    ok, _, nota = rodar_pytest(py, pasta, arqs, env)
    f2p_geral = set()
    for x in insts:
        f2p = lista(x["FAIL_TO_PASS"])
        f2p_geral.update(nome_simples(t) for t in f2p)
        res["por_tarefa"][x["instance_id"]] = all(nome_simples(t) in ok for t in f2p)
    res["resolvidas"] = sum(res["por_tarefa"].values())
    cobrados = [t for t in ctx["conferido"][f"lote:{lote['id']}"]["passam"] if t not in f2p_geral]
    res["regressoes"] = sum(t not in ok for t in cobrados)
    if res["resolvidas"] < res["total"] or res["regressoes"]:
        res["motivo"] = f"resolvidas {res['resolvidas']}/{res['total']}, regressões {res['regressoes']} {nota}".strip()


def rodar_lote(args, token, dados, conferido, py) -> int:
    cache, saida = args.cache, args.saida
    lote = achar_lote(args.lote, dados)
    if not conferido.get(f"lote:{lote['id']}", {}).get("valida"):
        raise SystemExit(f"lote sem conferência válida em {cache / 'conferido.json'}: {lote['id']} "
                         f"(rode --conferir --lote {lote['id']})")
    bracos = [b for b in args.bracos.split(",") if b]
    if not bracos or any(b not in BRACOS for b in bracos):
        raise SystemExit(f"--bracos: use {','.join(BRACOS)}")
    claude = args.claude or shutil.which("claude")
    if not claude:
        raise SystemExit("claude não está no PATH")
    modelo, effort = opcoes_do_padrao()
    ctx = {"cache": cache, "saida": saida, "py": py, "dados": dados, "conferido": conferido, "token": token,
           "claude": claude, "modelo": modelo, "effort": effort, "teto": args.teto_usd, "tempo": args.tempo_min}
    (saida / "s").mkdir(parents=True, exist_ok=True)
    trabalhos = list(enumerate(((b, r) for r in range(1, args.repeticoes + 1) for b in bracos), 1))
    print(f"lote {lote['id']}: {len(lote['tarefas'])} issues por sessão · sessões: {len(trabalhos)} · "
          f"paralelo {args.paralelo} · teto US$ {args.teto_usd} por sessão · {modelo} / {effort}")
    with concurrent.futures.ThreadPoolExecutor(args.paralelo) as pool:
        futuros = [pool.submit(sessao_lote, ctx, n, lote, b, r) for n, (b, r) in trabalhos]
        for f in futuros:
            x = f.result()
            print(f"{x['nn']:02d} {x['id']} {x['braco']} #{x['repeticao']}: "
                  f"{x['resolvidas']}/{x['total']} resolvidas · {x['regressoes']} regressões · "
                  f"US$ {x['custo_usd']:.2f} · {x['segundos']} s"
                  f"{' · ERRO: ' + x['erro'][:100] if x['erro'] else ''}")
    return 0


def rodar(args) -> int:
    token = achar_token(args)  # antes de montar qualquer coisa
    cache, saida = args.cache, args.saida
    dados, conferido, py = carregar_dataset(cache), ler_conferido(cache), venv_python(cache)
    if args.lote:
        return rodar_lote(args, token, dados, conferido, py)
    if args.tarefas:
        ids = [i for i in args.tarefas.split(",") if i]
    elif args.piloto:
        ids = [t["id"] for t in carregar_tarefas() if t.get("piloto")]
    else:
        ids = [t["id"] for t in carregar_tarefas()]
    if not ids:
        raise SystemExit("nenhuma tarefa escolhida")
    ruins = [i for i in ids if i not in dados or not conferido.get(i, {}).get("valida")]
    if ruins:
        raise SystemExit(f"tarefa sem conferência válida em {cache / 'conferido.json'}: {', '.join(ruins)} (rode --conferir)")
    bracos = [b for b in args.bracos.split(",") if b]
    if not bracos or any(b not in BRACOS for b in bracos):
        raise SystemExit(f"--bracos: use {','.join(BRACOS)}")
    claude = args.claude or shutil.which("claude")
    if not claude:
        raise SystemExit("claude não está no PATH")
    modelo, effort = opcoes_do_padrao()
    ctx = {"cache": cache, "saida": saida, "py": py, "dados": dados, "conferido": conferido, "token": token,
           "claude": claude, "modelo": modelo, "effort": effort, "teto": args.teto_usd, "tempo": args.tempo_min}
    (saida / "s").mkdir(parents=True, exist_ok=True)
    trabalhos = [(n, t, b, r) for n, (t, b, r) in enumerate(
        ((t, b, r) for t in ids for r in range(1, args.repeticoes + 1) for b in bracos), 1)]
    print(f"sessões: {len(trabalhos)} · paralelo {args.paralelo} · teto US$ {args.teto_usd} por sessão · {modelo} / {effort}")
    with concurrent.futures.ThreadPoolExecutor(args.paralelo) as pool:
        futuros = [pool.submit(sessao, ctx, n, t, b, r) for n, t, b, r in trabalhos]
        for f in futuros:
            x = f.result()
            print(f"{x['nn']:02d} {x['id']} {x['braco']} #{x['repeticao']}: "
                  f"{'resolvida' if x['resolvida'] else 'nao resolvida'} · US$ {x['custo_usd']:.2f} · {x['segundos']} s"
                  f"{' · ERRO: ' + x['erro'][:100] if x['erro'] else ''}")
    return 0


# ---------------------------------------------------------------- relatório

def mediana(xs):
    return statistics.median(xs) if xs else 0.0


def resumir(rs: list[dict]) -> dict:
    por_modelo: dict[str, float] = {}
    for r in rs:
        for m, u in (r.get("modelos") or {}).items():
            por_modelo[m] = por_modelo.get(m, 0.0) + (u.get("costUSD") or 0.0)
    total = sum(r.get("custo_usd") or 0.0 for r in rs)
    soma_m = sum(por_modelo.values())
    multi = sum(sum(1 for u in (r.get("modelos") or {}).values() if (u.get("costUSD") or 0) > 0) > 1 for r in rs)
    return {"sessoes": len(rs), "multi_modelo": multi, "resolvidas": sum(bool(r.get("resolvida")) for r in rs),
            "com_erro": sum(bool(r.get("erro")) for r in rs),
            "custo_total": total, "custo_mediano": mediana([r.get("custo_usd") or 0.0 for r in rs]),
            "tempo_mediano": mediana([r.get("segundos") or 0 for r in rs]),
            "turnos_medianos": mediana([r.get("turnos") or 0 for r in rs]),
            "custo_por_modelo": {m: {"usd": c, "pct": (100 * c / soma_m if soma_m else 0.0)}
                                 for m, c in sorted(por_modelo.items())}}


def variacao(a: float, b: float) -> str:
    return f"{b - a:+.2f} US$ ({100 * (b - a) / a:+.1f}%)" if a else f"{b - a:+.2f} US$"


def relatorio_lote(saida: Path, rs: list[dict]) -> int:
    resumo = {"bracos": {}, "tarefas": {}}
    for b in BRACOS:
        sel = [r for r in rs if r["braco"] == b]
        if sel:
            s = resumir(sel)
            s["resolvidas"] = sum(r.get("resolvidas") or 0 for r in sel)
            s["total"] = sum(r.get("total") or 0 for r in sel)
            s["resolvidas_medianas"] = mediana([r.get("resolvidas") or 0 for r in sel])
            s["regressoes"] = sum(r.get("regressoes") or 0 for r in sel)
            resumo["bracos"][b] = s
    for b, s in resumo["bracos"].items():
        print(f"== braço {b}: {s['sessoes']} sessões · issues resolvidas {s['resolvidas']}/{s['total']} "
              f"(mediana {s['resolvidas_medianas']:g} por sessão) · regressões {s['regressoes']} · com erro {s['com_erro']}")
        print(f"   custo total US$ {s['custo_total']:.2f} · mediano US$ {s['custo_mediano']:.2f} · "
              f"tempo mediano {s['tempo_mediano']:.0f} s · turnos medianos {s['turnos_medianos']:.0f}")
        print(f"   sessões com mais de um modelo: {s['multi_modelo']}/{s['sessoes']}")
        for m, c in s["custo_por_modelo"].items():
            print(f"   {m:32} US$ {c['usd']:.2f}  {c['pct']:.0f}%")
    print("== por issue (sessões em que foi resolvida)")
    for t in sorted({t for r in rs for t in (r.get("por_tarefa") or {})}):
        resumo["tarefas"][t] = {}
        for b in BRACOS:
            sel = [r for r in rs if r["braco"] == b]
            if sel:
                resumo["tarefas"][t][b] = {"sessoes": len(sel),
                                           "resolvidas": sum(bool((r.get("por_tarefa") or {}).get(t)) for r in sel)}
        print(f"{t:26} " + " · ".join(f"{b} {v['resolvidas']}/{v['sessoes']}" for b, v in resumo["tarefas"][t].items()))
    if len(resumo["bracos"]) == 2:
        a, b = resumo["bracos"]["sem"], resumo["bracos"]["com"]
        resumo["diferenca"] = {
            "custo_mediano_usd": b["custo_mediano"] - a["custo_mediano"],
            "custo_total_usd": b["custo_total"] - a["custo_total"],
            "resolvidas": b["resolvidas"] - a["resolvidas"], "regressoes": b["regressoes"] - a["regressoes"]}
        print("== com contra sem")
        print(f"   custo mediano {variacao(a['custo_mediano'], b['custo_mediano'])}")
        print(f"   custo total   {variacao(a['custo_total'], b['custo_total'])}")
        print(f"   issues resolvidas {a['resolvidas']}/{a['total']} -> {b['resolvidas']}/{b['total']}")
        print(f"   regressões        {a['regressoes']} -> {b['regressoes']}")
    (saida / "resumo.json").write_text(json.dumps(resumo, ensure_ascii=False, indent=2), encoding="utf-8")
    return 0


def relatorio(saida: Path) -> int:
    rs = [json.loads(p.read_text(encoding="utf-8")) for p in sorted((saida / "s").glob("*.resultado.json"))]
    if not rs:
        raise SystemExit(f"nenhum resultado em {saida / 's'}")
    lotes = sum("lote" in r for r in rs)
    if lotes and lotes != len(rs):
        raise SystemExit(f"{saida / 's'} mistura resultados de lote e de tarefa avulsa: use uma pasta para cada")
    if lotes:
        return relatorio_lote(saida, rs)
    resumo = {"bracos": {}, "tarefas": {}}
    for b in BRACOS:
        sel = [r for r in rs if r["braco"] == b]
        if sel:
            resumo["bracos"][b] = resumir(sel)
    for b, s in resumo["bracos"].items():
        print(f"== braço {b}: {s['sessoes']} sessões · resolvidas {s['resolvidas']}/{s['sessoes']} · com erro {s['com_erro']}")
        print(f"   custo total US$ {s['custo_total']:.2f} · mediano US$ {s['custo_mediano']:.2f} · "
              f"tempo mediano {s['tempo_mediano']:.0f} s · turnos medianos {s['turnos_medianos']:.0f}")
        print(f"   sessões com mais de um modelo: {s['multi_modelo']}/{s['sessoes']}")
        for m, c in s["custo_por_modelo"].items():
            print(f"   {m:32} US$ {c['usd']:.2f}  {c['pct']:.0f}%")
    print("== por tarefa")
    print(f"{'tarefa':26} {'braço':6} {'resolvidas':>10} {'custo med.':>11} {'tempo med.':>11}")
    for t in sorted({r["id"] for r in rs}):
        resumo["tarefas"][t] = {}
        for b in BRACOS:
            sel = [r for r in rs if r["id"] == t and r["braco"] == b]
            if not sel:
                continue
            s = {"sessoes": len(sel), "resolvidas": sum(bool(r["resolvida"]) for r in sel),
                 "custo_mediano": mediana([r["custo_usd"] for r in sel]),
                 "tempo_mediano": mediana([r["segundos"] for r in sel])}
            resumo["tarefas"][t][b] = s
            print(f"{t:26} {b:6} {s['resolvidas']:>5}/{s['sessoes']:<4} {s['custo_mediano']:>10.2f} {s['tempo_mediano']:>10.0f}s")
    if len(resumo["bracos"]) == 2:
        a, b = resumo["bracos"]["sem"], resumo["bracos"]["com"]
        resumo["diferenca"] = {
            "custo_mediano_usd": b["custo_mediano"] - a["custo_mediano"],
            "custo_total_usd": b["custo_total"] - a["custo_total"],
            "resolvidas": b["resolvidas"] - a["resolvidas"]}
        print("== com contra sem")
        print(f"   custo mediano {variacao(a['custo_mediano'], b['custo_mediano'])}")
        print(f"   custo total   {variacao(a['custo_total'], b['custo_total'])}")
        print(f"   resolvidas    {a['resolvidas']}/{a['sessoes']} -> {b['resolvidas']}/{b['sessoes']}")
    (saida / "resumo.json").write_text(json.dumps(resumo, ensure_ascii=False, indent=2), encoding="utf-8")
    return 0


# ---------------------------------------------------------------- main

def main() -> int:
    ap = argparse.ArgumentParser(description="Benchmark do ganho do plugin padrao (SWE-bench Verified, sympy).")
    modo = ap.add_mutually_exclusive_group(required=True)
    modo.add_argument("--listar", action="store_true", help="ids de tarefas.json (sem rede, sem cache)")
    modo.add_argument("--baixar", action="store_true", help="dados, espelho do sympy e venv no --cache")
    modo.add_argument("--conferir", action="store_true", help="sem Claude: o teste novo falha na base e passa com o patch")
    modo.add_argument("--rodar", action="store_true", help="as sessões (PAGAS, a não ser com --claude de teste)")
    modo.add_argument("--relatorio", type=Path, metavar="DIR2", help="resumo das sessões em DIR2")
    ap.add_argument("--cache", type=Path, help="pasta de trabalho (dados, espelho, venv, conferido.json)")
    ap.add_argument("--saida", type=Path, help="--rodar: pasta das sessões e dos resultados")
    ap.add_argument("--tarefas", default="", help="ids separados por vírgula (padrão: tarefas.json)")
    ap.add_argument("--candidatas", action="store_true", help="--conferir: todo sympy/sympy da versão 1.8 em diante")
    ap.add_argument("--lote", help="--conferir/--rodar: id de um lote de tarefas.json (várias issues numa sessão)")
    ap.add_argument("--piloto", action="store_true", help="--rodar: só as tarefas do piloto")
    ap.add_argument("--bracos", default=",".join(BRACOS))
    ap.add_argument("--repeticoes", type=int, default=1)
    ap.add_argument("--paralelo", type=int, default=None, help="--rodar: padrão 2, no máximo 2; --conferir: padrão 1")
    ap.add_argument("--teto-usd", type=float, default=5.0, help="teto por sessão (--max-budget-usd)")
    ap.add_argument("--tempo-min", type=int, default=None, help="tempo por sessão, em minutos (padrão 45; 90 com --lote)")
    ap.add_argument("--token-arquivo", help="arquivo com o token (padrão: $PADRAO_GANHO_TOKEN_ARQUIVO ou ~/.padrao-bench-token)")
    ap.add_argument("--claude", help="executável no lugar do claude (teste sem custo)")
    args = ap.parse_args()
    for s in (sys.stdout, sys.stderr):
        s.reconfigure(encoding="utf-8")
    if args.lote and (args.tarefas or args.piloto or args.candidatas):
        ap.error("--lote não se combina com --tarefas, --piloto nem --candidatas")
    if args.lote and not (args.conferir or args.rodar):
        ap.error("--lote só vale com --conferir ou --rodar")
    if args.tempo_min is None:
        args.tempo_min = 90 if args.lote else 45
    if args.listar:
        for t in carregar_tarefas():
            print(t["id"] + ("  (piloto)" if t.get("piloto") else ""))
        for l in carregar_lotes():
            print(f"lote {l['id']}  (base {l['base']}, {len(l['tarefas'])} issues)")
        return 0
    if args.relatorio:
        return relatorio(args.relatorio)
    if not args.cache:
        ap.error("--cache é obrigatório")
    if args.baixar:
        return baixar(args.cache)
    if args.conferir and args.lote:
        return conferir_lote(args.cache, args.lote)
    if args.conferir:
        ids = [i for i in args.tarefas.split(",") if i] or None
        if args.tarefas and args.candidatas:
            ap.error("--tarefas e --candidatas não se misturam")
        return conferir(args.cache, ids, args.candidatas, args.paralelo or 1)
    if not args.saida:
        ap.error("--saida é obrigatória com --rodar")
    if args.paralelo is None:
        args.paralelo = 2
    if not 1 <= args.paralelo <= 2:
        ap.error("--paralelo: no máximo 2")
    if args.repeticoes < 1:
        ap.error("--repeticoes: pelo menos 1")
    return rodar(args)


if __name__ == "__main__":
    sys.exit(main())
