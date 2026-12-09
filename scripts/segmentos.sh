# shellcheck shell=sh
# Biblioteca do cobrar-docs.sh (sourced; não é hook). O corte em segmentos mora
# em segmentos.awk, no mesmo diretório. A trava de leitura não usa este corte.
#
# Quem dá source define antes SEGMENTOS_DIR, a pasta deste arquivo (um script
# lido por source não sabe onde está).
#
# segmentar CMD: imprime um segmento por linha, respeitando aspas. As regras do
# corte estão no cabeçalho de segmentos.awk.
segmentar() {
  printf '%s\n' "$1" | awk -v listar=1 -f "${SEGMENTOS_DIR:-.}/segmentos.awk"
}
