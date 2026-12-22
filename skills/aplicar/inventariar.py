#!/usr/bin/env python3
"""Inventário do que mora FORA dos projetos (~/.claude e ~/.claude.json), com o
destino sugerido de cada item pelo padrão. Só LÊ; imprime JSON.

    sh <plugin>/scripts/py.sh <dir da skill>/inventariar.py [--projeto P]

Segredos não saem: do `env` do settings global e de MCP vêm só os NOMES das
variáveis/cabeçalhos, nunca os valores, e a URL de MCP sai sem usuário, senha,
query nem segmento de caminho que pareça chave (o JSON vai para o transcript).
Nos demais valores (regra de permissão, hook, `statusLine`, chave desconhecida, `command`
de MCP) sai `(oculto)` só o trecho com cara de credencial: valor depois de `Bearer`,
`token`, `password`, `secret`, `authorization` etc., formatos conhecidos de token e
usuário:senha de URL. O projeto é o diretório corrente, ou
o dado em --projeto.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit

G = Path.home() / ".claude"

# Destino de cada chave de ~/.claude/settings.json:
#   padrao  = o modelo do plugin define (o valor global é descartado)
#   descartar = auto memory desligado ou sobra de modelo antigo: a chave não tem mais lugar
#   time    = .claude/settings.json (vai para o git)
#   local   = .claude/settings.local.json (pessoal, fora do git)
#   global  = só vale no escopo user (o Claude Code recusa de projeto)
DESTINO = {
    "model": "padrao",
    "effortLevel": "padrao",
    "fallbackModel": "padrao",  # fora do padrão: sem a chave, indisponibilidade não troca de modelo
    "modelSettings": "padrao",
    "autoMemoryEnabled": "global",  # false no global: pasta sem o padrão não cria memória
    "autoMemoryDirectory": "descartar",  # auto memory desligado
    "autoDreamEnabled": "descartar",  # idem
    "alwaysThinkingEnabled": "descartar",  # o Opus 5.6 ignora
    "maxEffortLevel": "descartar",  # vale o menor teto: no global, prende o effort em todo projeto
    "cleanupPeriodDays": "padrao",
    "workflowSizeGuideline": "padrao",  # o `/config` grava no global; o projeto fixa `medium`
    "env": "time",
    "hooks": "time",
    "enabledPlugins": "time",
    "extraKnownMarketplaces": "time",
    "disableClaudeAiConnectors": "padrao",
    "statusLine": "global",
    "subagentStatusLine": "padrao",  # obsoleta: o padrão não traz linha dos subagents
    "language": "local",
    "tui": "local",
    "theme": "local",
    "outputStyle": "local",
    "skipDangerousModePermissionPrompt": "global",
    "switchModelsOnFlag": "local",
    "autoMode": "global",
    "sandbox": "global",  # o que o usuário isola em toda pasta
    "advisorModel": "local",  # o /advisor grava no global; vale de qualquer settings
}

# Variável de `env` que só vale no escopo user: o Claude Code a descarta dos
# settings de projeto, então fica no global.
ENV_GLOBAL = {"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE"}

# Variável de modelo antigo: o Opus 5.6 ignora as duas primeiras, e a terceira corta o turno longo
# (o raciocínio conta no limite). A mesma lista mora no scripts/conferir-padrao.sh.
ENV_DESCARTAR = {"MAX_THINKING_TOKENS", "CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING", "CLAUDE_CODE_MAX_OUTPUT_TOKENS"}

# permissions.<chave>: `allow` pode ser regra do time ou liberação pessoal
# (pergunte); diretórios extras são caminhos desta máquina; `deny` vale para toda
# pasta (~/.ssh, ~/.aws): fica; o resto é do time.
PERMISSOES = {"defaultMode": "global", "deny": "global", "allow": "avaliar", "additionalDirectories": "local"}

# Variável de `env` com nome de segredo vai para o settings.local.json (fora do
# git). Na dúvida, local: URL de banco costuma levar senha.
SEGREDO = re.compile(r"TOKEN|KEY|SECRET|PASS|PWD|CREDENTIAL|AUTH|COOKIE|PRIVATE|DSN|URL", re.I)

# As variáveis de `env` que o padrão já define: o valor global é descartado.
MODELO = Path(__file__).resolve().parent / "modelos" / "settings.json"


def chave_projeto(caminho: str) -> str:
    """Nome da pasta em ~/.claude/projects: não alfanumérico vira "-"."""
    return re.sub(r"[^A-Za-z0-9]", "-", caminho)


def ler_json(arq: Path):
    # utf-8-sig: editor do Windows grava BOM, e com ele o arquivo contaria como vazio
    try:
        return json.loads(arq.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return None


# Trecho com cara de credencial dentro de uma string (regra de permissão, comando de hook,
# chave desconhecida): sai `(oculto)` e o resto fica legível.
OCULTO = "(oculto)"
_NAO_OCULTO = r"(?!\(oculto\))"
_VALOR = r"[^\s\"'&;,)]+"
# usuário e senha de URL
_URL_USUARIO = re.compile(r"://[^/\s:@]+:[^/\s@]+@")
# formatos conhecidos de token, onde aparecerem
_FORMATOS = re.compile(
    r"sk-[A-Za-z0-9_-]{16,}"
    r"|(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9_]{20,}"
    r"|github_pat_[A-Za-z0-9_]{20,}"
    r"|glpat-[A-Za-z0-9_-]{16,}"
    r"|xox[abprs]-[A-Za-z0-9-]{10,}"
    r"|AKIA[0-9A-Z]{16}"
    r"|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]*)?"
)
# O valor depois de um rótulo (o rótulo fica); `Bearer X` / `Basic X` depois do rótulo contam
# juntos. Só com `=` ou `:` — "token count" é texto — e nunca o `*` do fim de uma regra
# (`Bash(gh auth token:*)` segue inteira).
_ROTULO = re.compile(
    r"(token|apikey|api_key|api-key|password|passwd|secret|authorization)([\"']?\s*[=:]\s*[\"']?)"
    + _NAO_OCULTO + r"(?!\*)(?:(?:Bearer|Basic)\s+)?" + _VALOR,
    re.I,
)
# opção de linha de comando com o valor na palavra seguinte (`--token X`, `--api-key X`)
_OPCAO = re.compile(
    r"(--?[A-Za-z-]*(?:token|apikey|api-key|password|passwd|secret)[A-Za-z-]*)(\s+)"
    + _NAO_OCULTO + r"(?![-*])" + _VALOR,
    re.I,
)
# `Bearer X` e `Basic X` soltos: só com cara de credencial ("Basic usage" é texto)
_ESQUEMA = re.compile(r"\b(Bearer|Basic)(\s+)" + _NAO_OCULTO + r"[A-Za-z0-9+/=._~-]{8,}", re.I)


def sem_segredo(valor):
    """Percorre str, list e dict; em cada string, troca por `(oculto)` só o trecho com cara
    de credencial. Os outros tipos voltam como estão."""
    if isinstance(valor, str):
        s = _URL_USUARIO.sub("://" + OCULTO + "@", valor)
        s = _FORMATOS.sub(OCULTO, s)
        s = _ROTULO.sub(lambda m: m.group(1) + m.group(2) + OCULTO, s)
        s = _OPCAO.sub(lambda m: m.group(1) + m.group(2) + OCULTO, s)
        return _ESQUEMA.sub(lambda m: m.group(1) + m.group(2) + OCULTO, s)
    if isinstance(valor, list):
        return [sem_segredo(v) for v in valor]
    if isinstance(valor, dict):
        return {k: sem_segredo(v) for k, v in valor.items()}
    return valor


def segmento_com_chave(seg: str) -> bool:
    """Segmento de caminho de URL que parece chave embutida: 20+ de [A-Za-z0-9_-], com letra e dígito."""
    return bool(re.fullmatch(r"[A-Za-z0-9_-]{20,}", seg)) and bool(re.search(r"[A-Za-z]", seg)) and bool(re.search(r"\d", seg))


def url_sem_segredo(url):
    """A URL do servidor sem o que costuma levar credencial: usuário e senha, query
    e fragmento (`?api_key=...`) e o segmento do caminho que parece chave (20+ caracteres
    com letra e dígito). Fica o bastante para reconhecer o servidor."""
    if not isinstance(url, str):
        return None
    try:
        p = urlsplit(url)
    except ValueError:
        return "(oculto)"
    caminho = "/".join(OCULTO if segmento_com_chave(s) else s for s in p.path.split("/"))
    limpa = urlunsplit((p.scheme, p.netloc.rsplit("@", 1)[-1], caminho, "", ""))
    return limpa + ("?(oculto)" if p.query or p.fragment else "")


def destino_settings(cfg: dict) -> list[dict]:
    env_padrao = set(((ler_json(MODELO) or {}).get("env") or {}))
    itens = []
    for k, v in cfg.items():
        if k == "permissions" and isinstance(v, dict):
            for pk, pv in v.items():
                itens.append({"chave": f"permissions.{pk}", "valor": sem_segredo(pv), "destino": PERMISSOES.get(pk, "time")})
            continue
        if k == "env" and isinstance(v, dict):
            for nome in sorted(v):
                d = (
                    "padrao" if nome in env_padrao
                    else "global" if nome in ENV_GLOBAL
                    else "descartar" if nome in ENV_DESCARTAR
                    else "local" if SEGREDO.search(nome)
                    else "time"
                )
                itens.append({"chave": f"env.{nome}", "valor": "(oculto)", "destino": d})
            continue
        if k == "env":  # settings inválido (não é objeto): o valor pode ser segredo
            itens.append({"chave": "env", "valor": "(oculto)", "destino": "avaliar"})
            continue
        itens.append({"chave": k, "valor": sem_segredo(v), "destino": DESTINO.get(k, "avaliar")})
    return itens


def args_sem_segredo(a):
    """Juntar os args com espaço faz `--token X` (valor na palavra seguinte) sair `--token (oculto)`."""
    if not isinstance(a, list):
        return None
    return sem_segredo(" ".join(str(i) for i in a))


def resumo_mcp(servidores: dict) -> list[dict]:
    out = []
    for nome, s in (servidores or {}).items():
        s = s if isinstance(s, dict) else {}
        out.append(
            {
                "nome": nome,
                "tipo": s.get("type") or ("stdio" if "command" in s else "?"),
                "command": sem_segredo(s.get("command")),
                "args": args_sem_segredo(s.get("args")),
                "url": url_sem_segredo(s.get("url")),
                "env": sorted((s.get("env") or {}).keys()),
                "headers": sorted((s.get("headers") or {}).keys()),
            }
        )
    return out


def listar(d: Path, ignorar: set[str] = frozenset(), ocultos: bool = True) -> list[str]:
    if not d.is_dir():
        return []
    return sorted(p.name for p in d.iterdir() if p.name not in ignorar and (ocultos or not p.name.startswith(".")))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--projeto", type=Path, default=None)
    args = ap.parse_args()
    sys.stdout.reconfigure(encoding="utf-8")
    raiz = (args.projeto or Path.cwd()).resolve()

    estado = ler_json(Path.home() / ".claude.json") or {}
    projetos_conhecidos = {chave_projeto(k): k for k in (estado.get("projects") or {})}

    settings = ler_json(G / "settings.json") or {}
    sobras = sorted(
        p.name
        for p in G.glob("settings*")
        if p.name != "settings.json"
    )

    memorias = []
    for mem in sorted(G.glob("projects/*/memory")):
        arquivos = listar(mem)
        if not arquivos:
            continue
        pasta = mem.parent.name
        caminho = projetos_conhecidos.get(pasta)
        memorias.append(
            {
                "pasta": str(mem),
                "projeto": caminho,
                "projeto_existe": bool(caminho) and Path(caminho).is_dir(),
                "eh_este_projeto": pasta == chave_projeto(str(raiz)),
                "eh_home": caminho is not None and Path(caminho).resolve() == Path.home().resolve(),
                "arquivos": arquivos,
            }
        )

    instalados = (ler_json(G / "plugins" / "installed_plugins.json") or {}).get("plugins") or {}
    plugins = [
        {"plugin": nome, "escopo": i.get("scope"), "projeto": i.get("projectPath"), "versao": i.get("version")}
        for nome, lista in instalados.items()
        for i in lista
    ]

    mcp_local = []
    for caminho, p in (estado.get("projects") or {}).items():
        servidores = resumo_mcp((p or {}).get("mcpServers"))
        if servidores:
            mcp_local.append({"projeto": caminho, "projeto_existe": Path(caminho).is_dir(), "servidores": servidores})

    projetos = []
    for chave, caminho in sorted(projetos_conhecidos.items()):
        cfg = ler_json(Path(caminho) / ".claude" / "settings.json") or {}
        if Path(caminho).is_dir():
            projetos.append(
                {
                    "projeto": caminho,
                    "padrao_aplicado": any((cfg.get("enabledPlugins") or {}).get(p) for p in ("padrao@claude-padrao", "padrao@kortek-tools", "padrao@padrao")),
                }
            )

    print(
        json.dumps(
            {
                "projeto_atual": str(raiz),
                "settings_global": destino_settings(settings),
                "settings_sobras": sobras,
                "arquivos_globais": {
                    "CLAUDE.md": (G / "CLAUDE.md").is_file(),
                    "agents": listar(G / "agents"),
                    "commands": listar(G / "commands"),
                    "skills": listar(G / "skills", {"synced"}, ocultos=False),
                    "output-styles": listar(G / "output-styles"),
                    "rules": listar(G / "rules"),
                    "workflows": listar(G / "workflows"),
                    "statusline": sorted(p.name for p in G.glob("*statusline*") if p.name != "statusline.py"),
                    "keybindings.json": (G / "keybindings.json").is_file(),
                },
                "plugins": plugins,
                "mcp_user": resumo_mcp(estado.get("mcpServers")),
                "mcp_local": mcp_local,
                "memorias": memorias,
                "projetos": projetos,
            },
            ensure_ascii=False,
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
