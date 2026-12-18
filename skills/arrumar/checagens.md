# Checagens da trilha B

Lista fechada de desvios de segurança que a trilha B do `/padrao:arrumar` confere. Quem
confere é a sessão, não o `padrao:leitor`: os comandos abaixo são git e `gh` de consulta.

- **Só o item cujo "Vale quando" bate vira desvio**: projeto sem CI não ganha desvio de CI (S6), CLI
  sem servidor não ganha desvio de produção. O `INFRA.md` fecha com uma linha por checagem e o
  resultado dela: `desvio`, `sem desvio`, `não se aplica` ou `não verificável`.
- **Sem evidência, não é desvio.** O comando de "Conferir" tem de devolver `arquivo:linha`,
  commit ou tempo medido. Ferramenta que o ambiente não tem (não instale) ou dado que o
  repositório não mostra → `não verificável`.
- **Nunca o valor de um segredo**, nem em `_audit/`: os comandos abaixo imprimem só arquivo,
  linha e commit. Não troque `-l`, `cut` ou `--name-only` por saída que mostre a linha casada.
- **Correção** diz o destino do desvio: `infra` entra em lote (CI, `.gitignore`, compose,
  Dockerfile, configuração versionada); `código` e `usuário` ficam de fora do plano e vão para o
  relatório — este fluxo não altera o que o código faz (só o lugar do arquivo-fonte, em lote de
  mover: `mover.md`), e revogar chave é de quem tem a conta.
- Cada desvio vira um `INF-*` em `PENDENCIAS.md`, com o id da checagem na evidência (`S2`).

Padrão de segredo (formatos comuns de token e chave privada), para S1 e S2:

    P='(sk-ant-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|xox[baprs]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----)'

Não é scanner de entropia: senha em texto puro e token de formato próprio escapam. Diga isso no
`INFRA.md` quando S1 e S2 saírem vazios.

## Segurança

### S1 — Segredo versionado
- Vale quando: é repositório git.
- Conferir: `git grep -nIE "$P" | cut -d: -f1,2` e
  `git ls-files | grep -Ei '(^|/)\.env($|\.)|\.(pem|key|p12|pfx)$|(^|/)id_(rsa|ed25519)$'`
  (`.env.example` e `.env.sample` não contam).
- Desvio: qualquer linha devolvida que não seja valor de exemplo ou de teste (abra o arquivo e
  confirme; o valor não vai para lugar nenhum).
- Gravidade: alta.
- Correção: `infra` — tirar do git e pôr no `.gitignore`; e `usuário` — a chave já foi exposta:
  revogar e trocar.

### S2 — Segredo no histórico
- Vale quando: é repositório git e S1 não cobriu (o segredo saiu da árvore, ficou nos commits).
- Conferir: `git log --all -G "$P" --format='%h' --name-only`.
- Desvio: commit que acrescenta ou remove linha com o padrão, fora de valor de exemplo ou teste.
- Gravidade: alta.
- Correção: `usuário` — revogar e trocar a chave; reescrever o histórico é decisão dele. Vai em
  primeiro lugar no relatório.

### S3 — `.env` fora do `.gitignore`
- Vale quando: existe `.env*` na pasta ou o código lê um (`dotenv`, `env_file`, `--env-file`).
- Conferir: `git check-ignore -q .env || echo "não ignorado"`; e o S1 para os já versionados.
- Desvio: `.env` não ignorado.
- Gravidade: média (alta se já houver `.env` com valor real na pasta).
- Correção: `infra`.

### S4 — Debug ligado em produção
- Vale quando: há configuração de produção versionada (compose ou Dockerfile de produção,
  manifesto de deploy, arquivo de settings de produção).
- Conferir: nesses arquivos, `DEBUG` ligado, `NODE_ENV` ou equivalente fora de produção,
  servidor de desenvolvimento ou recarga automática no comando (`--reload`, `--debug`, `dev`).
- Desvio: a ocorrência, com `arquivo:linha`. Arquivo só de desenvolvimento não conta.
- Gravidade: alta.
- Correção: `infra` em arquivo de configuração; `código` se o valor estiver fixo no código.

### S5 — Dependência com vulnerabilidade conhecida
- Vale quando: há lockfile e a ferramenta de auditoria do gerenciador já está instalada
  (`npm audit`, `pnpm audit`, `pip-audit`, `cargo audit`…).
- Conferir: rode a auditoria só de leitura (sem `fix`) e guarde a contagem por gravidade.
- Desvio: vulnerabilidade alta ou crítica em dependência de produção.
- Gravidade: alta (crítica ou alta), média (o resto). Sem a ferramenta: `não verificável`.
- Correção: `código` — atualizar dependência muda o lockfile e pode quebrar; vai para o relatório
  com o pacote e a versão que corrige.

### S6 — CI com permissão larga
- Vale quando: há `.github/workflows/`.
- Conferir: workflow sem bloco `permissions:` (herda a permissão do repositório, em geral
  escrita); `pull_request_target` com checkout do código do PR; segredo usado em job que roda em
  PR de fork.
- Desvio: cada ocorrência, com `arquivo:linha`.
- Gravidade: alta (`pull_request_target` com código do PR), média (o resto).
- Correção: `infra` — `permissions: contents: read` no topo e o que cada job precisar a mais.

### S7 — Skill com efeito colateral que o modelo dispara sozinho
- Vale quando: o projeto tem skill ou comando próprio (`.claude/skills/*/SKILL.md`,
  `.claude/commands/*.md`).
- Conferir: `grep -L '^disable-model-invocation: *true' .claude/skills/*/SKILL.md .claude/commands/*.md 2>/dev/null`
  e, em cada arquivo devolvido, o que ele manda fazer: deploy, release, publicação, push, envio
  de mensagem, migração ou remoção de dado.
- Desvio: a skill que faz uma dessas coisas sem a chave, com `arquivo:linha` do passo. Skill que
  só lê, explica ou edita arquivo do projeto não conta.
- Gravidade: média (alta se o passo alcança produção).
- Correção: `infra` — `disable-model-invocation: true` no frontmatter: a skill passa a rodar só
  quando o usuário a chama.

### S8 — Branch padrão sem proteção
- Vale quando: o `origin` é do GitHub e o `gh` está autenticado (`gh auth status`).
- Conferir: `b=$(gh repo view --json defaultBranchRef -q .defaultBranchRef.name)`, depois
  `gh api "repos/{owner}/{repo}/rules/branches/$b" --jq '[.[].type] | unique'` (regras de
  ruleset; não pede admin) e
  `gh api "repos/{owner}/{repo}/branches/$b/protection" --jq '[(.required_pull_request_reviews != null), (.required_status_checks.contexts // [] | length), .enforce_admins.enabled]'`
  (proteção clássica; `Branch not protected` é a resposta de quem não tem). Erro 403 nas duas
  (sem admin, ou repositório privado em plano grátis) → `não verificável`.
- Desvio: nem ruleset com `pull_request` nem proteção clássica com revisão obrigatória (aceita
  push direto); ou, com CI no repositório, nenhum job exigido (`required_status_checks`). Regra
  e instrução no `CLAUDE.md` não seguram o merge de uma sessão na nuvem: só a branch protegida.
- Gravidade: média; alta se o merge na branch padrão faz deploy sozinho.
- Correção: `usuário` — proteger a branch no GitHub (PR obrigatório, o job do CI exigido, sem
  bypass de admin); é configuração da conta, fora do repositório.
