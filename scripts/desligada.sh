# shellcheck shell=sh
# Biblioteca dos hooks (sourced; não é hook): `desligada` e a normalização de
# PADRAO_DESLIGAR, uma só para os cinco scripts que a usam.
#
# Quem dá source lê a variável do ambiente antes de qualquer jq/git/awk; aqui não
# se abre processo. Separadores das peças: vírgula, espaço, tab e quebra de linha.
#
# normaliza_lista TEXTO: deixa em $lista o texto só com vírgulas entre as peças.
# desligada PECA: PECA está em PADRAO_DESLIGAR; deixa a lista normalizada em $lista
# (o conferir-padrao.sh a lê depois para apontar o que não é peça).
normaliza_lista() {
  lista=$1
  _tab='	'
  _nl='
'
  while :; do
    case "$lista" in
      *" "*) lista=${lista%% *},${lista#* } ;;
      *"$_tab"*) lista=${lista%%"$_tab"*},${lista#*"$_tab"} ;;
      *"$_nl"*) lista=${lista%%"$_nl"*},${lista#*"$_nl"} ;;
      *) break ;;
    esac
  done
}
desligada() {
  lista=${PADRAO_DESLIGAR:-}
  [ -n "$lista" ] || return 1
  normaliza_lista "$lista"
  case ",$lista," in *",$1,"*) return 0 ;; esac
  return 1
}
