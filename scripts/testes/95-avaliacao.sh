# carregado pelo scripts/testar.sh (mesmo shell): avaliacao do revisor e benchmark do ganho
# Avaliação do revisor: os casos aplicam, o gabarito tem linha e os testes de cada diff passam
# (sem chamar o Claude; a rodada de verdade é paga e roda à parte).
sh "$D/py.sh" avaliacao/revisor/avaliar.py --conferir >/dev/null 2>&1 ||
  { echo "divergiu: avaliacao do revisor: $(sh "$D/py.sh" avaliacao/revisor/avaliar.py --conferir 2>&1 | tail -n 3)"; FALHAS=$((FALHAS + 1)); }
# --casos com id que nao existe sai com erro e diz qual (nao filtra para lista vazia e sai 0)
saida=$(sh "$D/py.sh" avaliacao/revisor/avaliar.py --conferir --casos id-que-nao-existe 2>&1) &&
  { echo "divergiu: avaliacao do revisor: --casos com id inexistente saiu com 0"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *"id-que-nao-existe"*) ;; *) echo "divergiu: avaliacao do revisor: --casos nao diz qual id nao existe: $saida"; FALHAS=$((FALHAS + 1)) ;; esac

# Benchmark do ganho: --listar nao precisa de rede nem de cache; --rodar sem --cache recusa (nada que custe)
saida=$(sh "$D/py.sh" avaliacao/ganho/rodar.py --listar 2>&1) || { echo "divergiu: benchmark do ganho: --listar nao saiu com 0: $saida"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *sympy__sympy-*) ;; *) echo "divergiu: benchmark do ganho: --listar nao lista tarefa: $saida"; FALHAS=$((FALHAS + 1)) ;; esac
sh "$D/py.sh" avaliacao/ganho/rodar.py --rodar >/dev/null 2>&1 &&
  { echo "divergiu: benchmark do ganho: --rodar sem --cache saiu com 0"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *sympy-1.8-a*) ;; *) echo "divergiu: benchmark do ganho: --listar nao lista o lote sympy-1.8-a: $saida"; FALHAS=$((FALHAS + 1)) ;; esac
# --lote nao se combina com --piloto (recusa antes de qualquer cache, rede ou sessao)
saida=$(sh "$D/py.sh" avaliacao/ganho/rodar.py --rodar --lote x --piloto 2>&1) &&
  { echo "divergiu: benchmark do ganho: --rodar --lote com --piloto saiu com 0"; FALHAS=$((FALHAS + 1)); }
case "$saida" in *"--lote nao se combina"*|*"--lote não se combina"*) ;; *) echo "divergiu: benchmark do ganho: --lote com --piloto nao diz o motivo: $saida"; FALHAS=$((FALHAS + 1)) ;; esac

