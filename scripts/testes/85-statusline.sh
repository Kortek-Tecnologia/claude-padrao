# carregado pelo scripts/testar.sh (mesmo shell): status line
# Status line principal: o padrão na linha 1 (vermelho = \033[31m).
SL=statusline/statusline.py
# no Git Bash o mktemp devolve /tmp/...; o Claude Code passa caminho do Windows
nativo() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
PADRAO_DIR=$(nativo "$(mktemp -d)"); mkdir -p "$PADRAO_DIR/.claude"
cp skills/aplicar/modelos/settings.json "$PADRAO_DIR/.claude/settings.json"
SOLTA=$(nativo "$(mktemp -d)")
linha1() {  # linha1 ID JANELA EFFORT PASTA
  printf '{"model":{"id":"%s","display_name":"M"},"context_window":{"context_window_size":%s},"effort":{"level":"%s"},"workspace":{"current_dir":"%s","project_dir":"%s"}}' \
    "$1" "$2" "$3" "$4" "$4" | COLUMNS=120 sh "$D/py.sh" "$SL" | head -n 1
}
confere_sl() {  # confere_sl DESCRICAO SAIDA PADRAO_ESPERADO(s/n)
  case "$2" in *"$3"*) [ "$4" = s ] && return ;; *) [ "$4" = n ] && return ;; esac
  echo "divergiu: statusline: $1"; FALHAS=$((FALHAS + 1))
}
VERM=$(printf '\033[31m'); AMAR=$(printf '\033[33m')
confere_sl "no padrao, nada vermelho" "$(linha1 claude-opus-5-5 1000000 medium "$PADRAO_DIR")" "$VERM" n
confere_sl "no padrao, sem marca" "$(linha1 claude-opus-5-5 1000000 medium "$PADRAO_DIR")" "sem padrão" n
confere_sl "sonnet na principal = vermelho" "$(linha1 claude-sonnet-5-5 1000000 medium "$PADRAO_DIR")" "${VERM}M" s
confere_sl "janela 200k = vermelho" "$(linha1 claude-opus-5-5 200000 medium "$PADRAO_DIR")" "${VERM}M" s
# o Fable 5.2 é degrau de escalada da sessão: amarelo, como o effort fora de medium
confere_sl "fable na principal = amarelo" "$(linha1 claude-fable-5-2 1000000 medium "$PADRAO_DIR")" "${AMAR}M" s
confere_sl "fable 5.1 = vermelho" "$(linha1 claude-fable-5-1 1000000 medium "$PADRAO_DIR")" "${VERM}M" s
# o Mythos 5.2 é o mesmo degrau (organização verificada): amarelo; outra versão, vermelho
confere_sl "mythos na principal = amarelo" "$(linha1 claude-mythos-5-2 1000000 medium "$PADRAO_DIR")" "${AMAR}M" s
confere_sl "mythos 5.1 = vermelho" "$(linha1 claude-mythos-5-1 1000000 medium "$PADRAO_DIR")" "${VERM}M" s
# effort fora de medium é ajuste da sessão (a próxima abre em medium): amarelo
confere_sl "effort high = amarelo" "$(linha1 claude-opus-5-5 1000000 high "$PADRAO_DIR")" "${AMAR}high" s
confere_sl "effort high nao e vermelho" "$(linha1 claude-opus-5-5 1000000 high "$PADRAO_DIR")" "$VERM" n
confere_sl "pasta solta = sem padrao" "$(linha1 claude-opus-5-5 1000000 medium "$SOLTA")" "sem padrão" s
rm -rf "$PADRAO_DIR" "$SOLTA"
jq -e '.statusLine.refreshInterval >= 1' skills/aplicar/modelos/global.json >/dev/null ||
  { echo "divergiu: global.json sem statusLine.refreshInterval"; FALHAS=$((FALHAS + 1)); }

# A linha dos subagents é o mod (hooks/register.ts; testes em hooks/register.test.tsx). A
# reserva `subagentStatusLine` saiu do plugin na 2.13.0 e o global não traz a chave.
jq -e 'has("subagentStatusLine") | not' skills/aplicar/modelos/global.json >/dev/null ||
  { echo "divergiu: global.json ainda traz subagentStatusLine"; FALHAS=$((FALHAS + 1)); }

