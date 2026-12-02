# A decisão da trava de SÓ-LEITURA, num processo só (antes eram uns 20 por
# comando: no Windows cada um custa de 100 a 800 ms, e o hook estourava o tempo).
# Roda junto de segmentos.awk:  awk -f segmentos.awk -f so-le.awk
#
# Entrada: o comando do Bash. Com -v cab=1 (trava-leitura.sh), as duas primeiras
# linhas são o `agent_type` e o `tool_name` da chamada, e -v so_leem traz os
# agentes que só leem (regex): fora deles, silêncio; neles, ferramenta que não é
# o Bash é negada inteira. -v quem é o nome do agente na mensagem.
#
# Regra: FECHADA POR PADRÃO, por segmento. Cada segmento precisa começar por um
# leitor conhecido (git só com subcomando de leitura) e não redirecionar para
# arquivo; qualquer outra forma é NEGADA. Silêncio = segue.
#
# A regra olha o comando como o shell o entrega, não como foi escrito: as
# palavras sem aspas nem barra invertida (`sort "-o" f` grava como `sort -o f`).
# Comando com opção que grava ou executa (sort, uniq, file, rg, sed, awk, find,
# git) não leva substituição de comando nem variável onde ela possa virar opção
# (`sort a $(echo -o f)`, `sort $1-o f`); e o comando inteiro é negado quando
# traz forma que o corte não acompanha (SEG_RUIM, em segmentos.awk).
#
# Variável que o próprio comando preenche não entra em segmento nenhum: `$_` vale
# o último argumento do comando anterior (`true -oout; sort $_ x` grava) e as
# `$BASH...` trazem o texto do comando. Pelo mesmo motivo o `printf` não leva
# `-v` nem `%n`, que gravam variável do shell (`printf -v PATH`), nem o formato
# vindo de variável ou substituição; e o `test` não
# leva `-v`: o bash avalia o índice de `a[...]` e executa a substituição que
# estiver nele, mesmo entre aspas simples (`test -v 'a[$(touch f)]'`).
#
# O comando pode rodar em zsh (o shell padrão do macOS), que expande mais que o
# bash: a variável seguida de `:` leva modificador (`sort $HOME:s@/root@-o@ f`
# grava), o `printf` faz a conta do argumento numérico e o `test -t` a do
# operando — e a conta executa a substituição escrita num subscrito. O subscrito
# solto (`$X[...]`) e as marcas `$=X`, `$~X`, `$^X` são negados no corte.
#
# Opção longa vale abreviada (`--outp`, `--in-pl`, `--pro`, `--op`): por isso
# cada regra casa o menor prefixo que já não é ambíguo, e não o nome inteiro.
#
# POSIX awk (gawk, mawk, busybox): sem classes [[:...:]] nem intervalo {n}.

function negar(porque) {
  # aspas, barra e caractere de controle (quebra de linha dentro de aspas, tab)
  # deixariam o JSON inválido, e recusa que não se lê não recusa
  gsub(/["\\]/, "", porque)
  gsub("[\001-\037]", " ", porque)
  printf "{\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\",\"permissionDecision\":\"deny\",\"permissionDecisionReason\":\"%s so le: %s\"}}\n", quem, porque
  negou = 1
  exit 0
}

# junta(CH): põe um caractere na palavra em construção. Um `-` logo depois de
# uma expansão que pode vir vazia abriria uma opção (`$1-o`): fica anotado.
function junta(ch) {
  if (PECA == "" && APOS && ch == "-") EXP_OPCAO = 1
  PAL = PAL ch; PECA = PECA ch
}

# palavras(SEG, W): as palavras do segmento como o shell as entrega ao comando —
# sem aspas nem barra invertida — e quantas são. A expansão de variável ($X,
# ${X}, $1, $@...) fica como está escrita, e EXP_OPCAO diz se alguma pode virar
# opção ou pedaço de uma: colada a um `-` (`-$X`, `--out$X`), ou seguida de `-`
# quando vier vazia ou partir a palavra (`$1-o`, `a$IFS-o`). GLOB diz se há
# curinga fora de aspas; EXP, se há alguma expansão de variável (ela pode partir
# a palavra em duas: `a${IFS}b`, `"$@"`). VAR_RUIM traz o nome da variável que o
# próprio comando preenche (`_`, `BASH...`, `ZSH...`), e WEXP[n] diz se a palavra n tem
# alguma expansão de variável. A variável seguida de `:` também conta em EXP_OPCAO: no
# zsh ali começa um modificador (`$X:s@a@-o@`), que troca o valor.
function palavras(s, w,    i, c, d, k, q, n, aberta, nome, ini, chaves) {
  n = 0; q = ""; aberta = 0; ini = 0; PAL = ""; PECA = ""; APOS = 0; EXP_OPCAO = 0; GLOB = 0; EXP = 0; VAR_RUIM = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == M_GT) c = ">"
    if (q == "\047") { if (c == "\047") q = ""; else junta(c); continue }
    if (c == "\\") { i++; junta(substr(s, i, 1)); aberta = 1; continue }
    if (c == "$") {
      d = substr(s, i + 1); k = 0; nome = ""
      # o nome como o zsh o lê (nome_var, em segmentos.awk): com acento e com todos os
      # dígitos do posicional (`$é-o` e `$10-o` viram `-o` nele; no bash são texto)
      chaves = 0
      if (match(d, /^[{][A-Za-z_][A-Za-z0-9_]*[}]/)) { k = RLENGTH; nome = substr(d, 2, k - 2); chaves = 1 }
      else { k = nome_var(d); if (k) nome = substr(d, 1, k) }
      if (k) {
        EXP = 1
        if (nome == "_" || nome ~ /^(BASH|ZSH)/) VAR_RUIM = nome
        ini = 1
        if (PECA ~ /^-[A-Za-z0-9-]*$/) EXP_OPCAO = 1
        # zsh: `$X:s@a@-o@` e os outros modificadores trocam o valor, que pode virar opção
        # (`${X}:s...` é texto nos dois shells)
        if (!chaves && substr(s, i + k + 1, 1) == ":") EXP_OPCAO = 1
        if (q == "") { PECA = ""; APOS = 1 } else if (PECA == "") APOS = 1
        PAL = PAL substr(s, i, k + 1); aberta = 1; i += k
        continue
      }
    }
    if (q == "\"") { if (c == "\"") q = ""; else junta(c); continue }
    if (c == "\047" || c == "\"") { q = c; aberta = 1; continue }
    if (c == " " || c == "\t" || c == "\n") {
      if (aberta) { w[++n] = PAL; WEXP[n] = ini }
      PAL = ""; PECA = ""; APOS = 0; aberta = 0; ini = 0
      continue
    }
    if (c == "*" || c == "?" || c == "[") GLOB = 1
    junta(c); aberta = 1
  }
  if (aberta) { w[++n] = PAL; WEXP[n] = ini }
  return n
}

# tipos_printf(FMT): uma letra por argumento que o formato consome, na ordem: `n` onde o
# argumento é número (conversão numérica, `%(...)T` e cada `*` de largura ou precisão) e
# `s` onde é texto (%s %b %q %c). O formato se repete enquanto houver argumento.
function tipos_printf(fmt,    tipos, p, c) {
  tipos = ""
  gsub(/%%/, "", fmt)
  while ((p = index(fmt, "%")) > 0) {
    fmt = substr(fmt, p + 1)
    while (fmt != "" && index("-+ #0\047", substr(fmt, 1, 1))) fmt = substr(fmt, 2)
    if (substr(fmt, 1, 1) == "*") { tipos = tipos "n"; fmt = substr(fmt, 2) }
    else while (substr(fmt, 1, 1) ~ /^[0-9]$/) fmt = substr(fmt, 2)
    if (substr(fmt, 1, 1) == ".") {
      fmt = substr(fmt, 2)
      if (substr(fmt, 1, 1) == "*") { tipos = tipos "n"; fmt = substr(fmt, 2) }
      else while (substr(fmt, 1, 1) ~ /^[0-9]$/) fmt = substr(fmt, 2)
    }
    # `%(...)T` (bash): o texto entre parênteses é do strftime, não conversão
    if (substr(fmt, 1, 1) == "(") { tipos = tipos "n"; p = index(fmt, ")"); fmt = p ? substr(fmt, p + 2) : ""; continue }
    while (fmt != "" && index("hjlLtz", substr(fmt, 1, 1))) fmt = substr(fmt, 2)
    c = substr(fmt, 1, 1)
    tipos = tipos ((c != "" && index("sbqQc", c)) ? "s" : "n")
    fmt = substr(fmt, 2)
  }
  return tipos
}

# motivo(SEG): por que o segmento é negado, ou "" se é leitura. As regras de
# opção olham T: as palavras sem aspas e, atrás delas, o texto cru (o que casava
# antes continua casando).
function motivo(s,    w, nw, i, n, t, f, fim, sub_git, grava) {
  grava = "opcao que grava arquivo ou executa programa"
  if (index(s, ">")) return "grava em arquivo (redirecionamento)"
  nw = palavras(s, w)
  if (nw == 0) return ""
  if (VAR_RUIM != "") return "variavel $" VAR_RUIM ", que o shell preenche com texto do proprio comando: escreva o valor"
  if (w[1] == "printf") {
    # A opção só vale como primeiro argumento; depois de `--` o que vem é o
    # formato. Opção e formato têm de estar escritos: variável ou substituição
    # ali poderia trazer o -v ou o %n (`printf '%'$(echo n) PATH`).
    f = (w[2] == "--") ? 3 : 2
    for (i = 2; i <= f && i <= nw; i++)
      if (WEXP[i] || index(w[i], M_SUB)) return "printf com a opcao ou o formato vindo de variavel ou substituicao (-v e %n gravam variavel do shell): escreva o formato"
    if (w[2] ~ /^-/ && w[2] != "--") return "printf com opcao (-v grava variavel do shell)"
    # No formato só passam as conversões conhecidas: o %n tem muitas grafias
    # (%ln, %hn, %'n, % n).
    t = w[f]
    gsub(/%%/, "", t)          # `%%` é o sinal de porcento, não uma conversão
    gsub("%[-+ #0-9.*]*[(][^)]*[)]T", "", t)
    gsub("%[-+ #0-9.*\047]*[hjlLtz]*[sdiouxXeEfFgGaAcbqQ]", "", t)
    if (index(t, "%")) return "printf com conversao fora da lista (%n grava variavel do shell)"
    # zsh: na conversão numérica (e na largura `*`) o printf faz a conta do argumento, e a
    # conta executa a substituição escrita num subscrito (`printf %d 'path[$(touch f)]'`).
    # O argumento que cai numa conversão numérica tem de ser número escrito.
    t = tipos_printf(w[f]); n = length(t)
    # A conta é pela posição escrita, e o shell conta depois de expandir: a variável vazia
    # e a substituição sem saída somem, o curinga e a lista viram várias palavras
    # (`printf "%s %d" $X 1 "path[...]"` põe o terceiro no %d).
    if (index(t, "n") && (EXP || GLOB || index(s, M_SUB))) return "printf com conversao numerica e variavel, substituicao ou curinga entre os argumentos (a palavra que some ou se parte muda qual argumento e o numero): escreva os valores ou use %s"
    if (n)
      for (i = f + 1; i <= nw; i++)
        if (substr(t, (i - f - 1) % n + 1, 1) == "n" && w[i] !~ /^[-+]?(0[xX][0-9a-fA-F]+|[0-9]+[.]?[0-9]*|[.][0-9]+)$/) return "printf com conversao numerica e argumento que nao e numero escrito (o zsh faz a conta do argumento e executa a substituicao que estiver nela): use %s"
    return ""
  }
  if (w[1] == "test" || w[1] == "[") {
    if (index(s, M_SUB)) return "substituicao de comando em test (ela pode virar -v, que executa): rode o comando antes e escreva o valor"
    if (EXP_OPCAO) return "variavel onde pode virar opcao de test: escreva o valor"
    for (i = 2; i <= nw; i++) {
      if (w[i] == "-v" || index(w[i], "$(") || index(w[i], "`")) return "test -v ou texto com substituicao (o bash avalia o indice de a[...] e executa o que estiver nele)"
      # zsh: `-t` faz a conta do operando (`[ -t 'path[...]' ]`)
      if (w[i] == "-t" && w[i + 1] !~ /^[0-9]+$/) return "test -t com operando que nao e numero escrito (o zsh faz a conta dele)"
    }
    return ""
  }
  if (w[1] ~ /^(cat|grep|egrep|fgrep|head|tail|wc|ls|stat|diff|cmp|echo|printf|jq|test|\[|readlink|realpath|basename|dirname|true|false|cd|pwd|cut|tr|column|nl)$/) return ""
  if (w[1] !~ /^(sort|uniq|file|rg|sed|awk|find|git)$/) {
    if (index(w[1], M_SUB)) return "o comando viria de uma substituicao"
    return "comando fora da lista de leitura; para ler arquivo use Read/Grep/Glob"
  }
  # Daqui para baixo o comando tem opção que grava ou executa: o que o shell só
  # resolve na hora não entra onde possa virar opção.
  if (index(s, M_SUB)) return "substituicao de comando em " w[1] ", que tem opcao que grava: rode-a antes e escreva o valor (git diff A...B ja parte do merge-base)"
  if (EXP_OPCAO) return "variavel onde pode virar opcao de " w[1] ": escreva o valor"
  t = w[1]
  for (i = 2; i <= nw; i++) t = t " " w[i]
  t = t " " s
  if (w[1] == "sort") return (t ~ /[ \t](-[A-Za-z]*o|--o|--co)/) ? grava : ""
  if (w[1] == "uniq") {
    # `uniq ENTRADA SAIDA` grava SAIDA: nega com dois operandos, com curinga
    # (`uniq [ab].txt` vira dois) e com variável, que o shell pode partir em duas
    # palavras (`uniq a${IFS}b` grava b). `-` sozinho é a entrada padrão e conta
    # como operando (`uniq - saida`); depois de `--`, tudo conta.
    if (GLOB) return "uniq com curinga (o segundo arquivo seria gravado)"
    if (EXP) return "uniq com variavel (o shell pode parti-la em dois arquivos, e o segundo seria gravado): escreva o nome"
    n = 0; fim = 0
    for (i = 2; i <= nw; i++) {
      if (!fim && w[i] == "--") { fim = 1; continue }
      if (!fim && w[i] ~ /^-[fsw]$/) { i++; continue }
      if (fim || w[i] == "-" || w[i] !~ /^-/) n++
    }
    return (n >= 2) ? grava : ""
  }
  if (w[1] == "file") return (t ~ /[ \t](-[A-Za-z]*C|--co)/) ? grava : ""
  # --hostname-bin roda o programa dado para descobrir o host.
  if (w[1] == "rg") return (t ~ /--pre|--hostname-bin/) ? grava : ""
  # sed e awk são linguagens: filtro de texto não fecha (s|a|b|e executa com
  # qualquer delimitador, o gawk chama system() por @f). Só passam com
  # --sandbox logo após o nome — antes de um `--`, que o tornaria nome de
  # arquivo —, que recusa e/r/w no sed e system, redirecionamento e extensão
  # no gawk. O mawk não tem --sandbox: falha, e fica fechado.
  if (w[1] == "sed") {
    if (w[2] != "--sandbox") return "sed e awk so com --sandbox logo apos o nome"
    # o --sandbox não impede -i (grava no lugar)
    return (t ~ /[ \t](-[A-Za-z]*i|--i)/) ? grava : ""
  }
  if (w[1] == "awk") {
    if (w[2] != "--sandbox") return "sed e awk so com --sandbox logo apos o nome"
    # o --sandbox não impede -d/-p/-o (gravam variáveis, perfil e programa em
    # arquivo) nem o depurador (-D); -W leva as mesmas opções pelo nome, na palavra
    # seguinte (`-W dump-variables=f`)
    return (t ~ /[ \t](-[A-Za-z]*[dDpoW]|--d|--pr)/) ? grava : ""
  }
  if (w[1] == "find") return (t ~ /-(exec|execdir|ok|okdir|delete|fprint|fls)/) ? grava : ""
  # Só resta o git. -c/--config-env mudam config na hora (core.fsmonitor,
  # diff.external executam programa); --git-dir/--work-tree apontariam para um
  # repositório com config de fora.
  # `--outp` pega também a forma abreviada de --output (grava em arquivo, em qualquer subcomando).
  if (t ~ /--outp|--config-env|--exec-path|--ext-diff|--git-dir|--work-tree/) return grava
  sub_git = ""
  for (i = 2; i <= nw; i++) {
    if (w[i] == "-C") { i++; continue }
    if (w[i] ~ /^-/) {
      # Opção global com o valor na palavra seguinte faria o valor passar por
      # subcomando (`git --namespace log commit` commita): antes do subcomando só
      # entram as que não levam valor.
      if (w[i] !~ /^(--no-pager|-P|--no-optional-locks|--no-replace-objects|--literal-pathspecs|--glob-pathspecs|--noglob-pathspecs|--icase-pathspecs|--no-advice)$/) return "opcao global do git fora da lista (antes do subcomando, so -C dir e --no-pager)"
      continue
    }
    sub_git = w[i]; break
  }
  # -O/--open-files-in-pager só executam no `git grep` (abrem o pager); o `-O` também colado a
  # outras opções curtas (`-nO./prog`) e a forma abreviada (`--op=./prog`). No `git diff` o
  # `-O<arquivo>` é o orderfile (só lê). `-c` depois do subcomando é diff combinado
  # (`git log -c`), não config: o `-c` global, antes do subcomando, já cai no laço acima.
  if (sub_git == "grep" && t ~ /[ \t](-[A-Za-z0-9]*O|--op)/) return grava
  if (sub_git ~ /^(log|show|diff|blame|grep|status|ls-files|ls-tree|rev-parse|rev-list|cat-file|shortlog|merge-base|name-rev|describe)$/) return ""
  return "git so com subcomando de leitura (log, show, diff, status, grep...)"
}

{ sub(/\r$/, "") }          # o jq do Windows termina a linha em CRLF
cab && NR == 1 { tipo = $0; next }
cab && NR == 2 { ferramenta = $0; next }
{ comando = comando $0 "\n" }

END {
  if (negou) exit 0
  # com cabeçalho, o jq sempre entrega as duas linhas dele: menos que isso é jq
  # que falhou, e quem chamou (trava-leitura.sh) nega o agente que só lê
  if (cab && NR < 2) exit 3
  if (quem == "") quem = "subagent"
  if (cab) {
    if (tipo !~ ("^(" so_leem ")$")) exit 0
    quem = tipo
    if (ferramenta != "Bash") negar(ferramenta " fechado. Use Read/Grep/Glob ou Bash de leitura.")
  }
  if (comando ~ /^\n*$/) exit 0
  total = segmentar(comando, seg)
  if (SEG_RUIM != "") negar("forma que a trava nao acompanha: " SEG_RUIM)
  for (k = 1; k <= total; k++) {
    if (seg[k] == "") continue
    m = motivo(seg[k])
    if (m != "") {
      limpo = seg[k]
      gsub(M_SUB, "$(...)", limpo); gsub(M_GT, ">", limpo); gsub(/["\\]/, "", limpo); sub(/^[ \t]+/, "", limpo)
      negar(m ": " substr(limpo, 1, 80))
    }
  }
}
