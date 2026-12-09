# Corte de um comando do shell em comandos simples, para o cobrar-docs.sh achar o
# `git commit` (por segmentos.sh). A trava de leitura não o usa: so-le.awk nega o que
# teria de interpretar. POSIX awk (gawk, mawk, awk do BSD): sem gensub, sem classes
# [[:...:]] e sem intervalo {n}.
#
# segmentar(T, SEG): corta o comando T nos comandos simples e devolve quantos;
# SEG[1..n] traz um por posição.
# - aspas simples, aspas duplas e barra invertida: `;&|(){}` e quebra de linha só
#   partem FORA de aspas (senão o `(escopo)` de uma mensagem de commit vira
#   segmento);
# - `$(...)` abre um comando novo, também dentro de aspas duplas, e fecha no `)`
#   dele: o de dentro vira segmento e o de fora segue inteiro;
# - `${NOME}` segue inteiro (as chaves dele não partem);
# - crase parte como separador: corta a mais, e por isso o cobrar-docs.sh tira antes
#   o corpo dos heredocs, onde texto costuma citar comando entre crases;
# - comentário (`#` em começo de palavra, fora de aspas) some até o fim da linha.
#
# Redirecionamento não é tratado: `2>&1` parte no `&` e deixa um pedaço a mais, que
# não começa por `git`. O corte serve a um lembrete que falha aberto: errar aqui
# custa um lembrete a mais ou a menos, não um furo.
#
# Com -v listar=1 o arquivo funciona sozinho: lê o comando da entrada e imprime
# um segmento por linha.

# ip = começo de palavra (onde `#` abre comentário). ps/pq/pp = a pilha das
# substituições abertas: o comando de fora, as aspas dele e os parênteses abertos
# dentro dela.
function segmentar(t, seg,    i, c, d, k, q, s, n, ip, np, ps, pq, pp) {
  q = ""; s = ""; n = 0; np = 0; ip = 1
  for (i = 1; i <= length(t); i++) {
    c = substr(t, i, 1)
    if (q == "\047") {
      if (c == "\047") q = ""
      s = s c
      continue
    }
    if (c == "\\") {
      s = s c substr(t, i + 1, 1); i++; ip = 0
      continue
    }
    if (c == "`") {
      seg[++n] = s; s = ""; ip = 1
      continue
    }
    if (c == "$") {
      d = substr(t, i + 1, 1)
      if (d == "(") {
        np++; ps[np] = s; pq[np] = q; pp[np] = 0
        s = ""; q = ""; ip = 1; i++
        continue
      }
      if (d == "{" && match(substr(t, i + 2), /^[A-Za-z_][A-Za-z0-9_]*[}]/)) {
        s = s substr(t, i, RLENGTH + 2); i += RLENGTH + 1; ip = 0
        continue
      }
    }
    if (q == "\"") {
      if (c == "\"") q = ""
      s = s (c == "\n" ? " " : c)
      continue
    }
    if (c == "\047" || c == "\"") { q = c; s = s c; ip = 0; continue }
    if (c == "#" && ip) {
      k = index(substr(t, i), "\n")
      i = k ? i + k - 2 : length(t)
      continue
    }
    if (np && c == "(") pp[np]++
    if (np && c == ")") {
      if (pp[np] > 0) pp[np]--
      else {
        seg[++n] = s; s = ps[np]; q = pq[np]; np--; ip = 0
        continue
      }
    }
    if (index(";&|(){}\n", c)) {
      seg[++n] = s; s = ""; ip = (c != "{" && c != "}")
      continue
    }
    s = s c
    ip = (c == " " || c == "\t")
  }
  seg[++n] = s
  # substituição que não fechou: o shell recusaria; cada pedaço segue para quem lê
  while (np) seg[++n] = ps[np--]
  return n
}

listar { texto_listar = texto_listar $0 "\n" }
END {
  if (listar) {
    total_listar = segmentar(texto_listar, seg_listar)
    for (i_listar = 1; i_listar <= total_listar; i_listar++) {
      nl_listar = split(seg_listar[i_listar], linha_listar, "\n")
      if (nl_listar == 0) { print ""; continue }
      for (j_listar = 1; j_listar <= nl_listar; j_listar++) {
        sub(/^[ \t\r\f\v]+/, "", linha_listar[j_listar])
        print linha_listar[j_listar]
      }
    }
  }
}
