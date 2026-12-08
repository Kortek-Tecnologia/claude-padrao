# carregado pelo scripts/testar.sh (mesmo shell): trava de leitura: decisoes basicas
# Os dois últimos casos são entrada cortada (o jq falha e não devolve nada): o agente que só
# lê é negado, como sem jq; os demais seguem.
rodar trava-leitura.sh raw <<'CASOS'
PASSA	{"agent_type":"Explore","tool_name":"Bash","tool_input":{"command":"grep -rn x src | head"}}
PASSA	{"agent_type":"padrao:revisor","tool_name":"Bash","tool_input":{"command":"git diff HEAD"}}
PASSA	{"agent_type":"general-purpose","tool_name":"PowerShell","tool_input":{"command":"Set-Content f x"}}
deny	{"agent_type":"Explore","tool_name":"PowerShell","tool_input":{"command":"Get-Content f"}}
deny	{"agent_type":"padrao:coletor","tool_name":"Bash","tool_input":{"command":"touch f"}}
deny	{"agent_type":"padrao:leitor","tool_name":"Bash","tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"padrao:leitor","tool_name":"Bash","tool_input":{"command":"git log --oneline -5"}}
PASSA	{"tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"general-purpose","tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"revisor","tool_name":"Bash","tool_input":{"command":"touch f"}}
PASSA	{"agent_type":"Explore","tool_input":{"command":"git log --oneline -5"}}
deny	{"agent_type":"Explore","tool_input":{"command":"grep x src > /tmp/x"}}
deny	{"agent_type":"Explore","tool_input":{"command":"touch f"}}
deny	{"agent_type":"Explore","tool_input":{"command":"git commit -m x"}}
deny	{"agent_type":"Explore","tool_name":"mcp__github__create_issue","tool_input":{"title":"x"}}
deny	{"agent_type":"padrao:coletor","tool_name":"Monitor","tool_input":{"command":"touch f"}}
deny	{"agent_type":"Explore","tool_name":"Workflow","tool_input":{"script":"x"}}
deny	{"agent_type":"Explore","tool_name":"DesignSync","tool_input":{"method":"write_files"}}
PASSA	{"agent_type":"general-purpose","tool_name":"mcp__github__create_issue","tool_input":{"title":"x"}}
PASSA	{"tool_name":"mcp__github__create_issue","tool_input":{"title":"x"}}
deny	{"agent_type":"padrao:coletor","tool_name":"Bash","tool_input":{"command":"touch f"}
PASSA	{"agent_type":"general-purpose","tool_name":"Bash","tool_input":{"command":"touch f"}
CASOS

# A trava de leitura nao tem chave: PADRAO_DESLIGAR nao a toca, com todas as pecas na lista.
PADRAO_DESLIGAR="leitura,trava,abertura,global,modelo,docs,pendencias,compactacao" rodar trava-leitura.sh raw <<'CASOS'
deny	{"agent_type":"padrao:coletor","tool_name":"Bash","tool_input":{"command":"touch f"}}
deny	{"agent_type":"Explore","tool_name":"PowerShell","tool_input":{"command":"Get-Content f"}}
PASSA	{"agent_type":"Explore","tool_name":"Bash","tool_input":{"command":"git log --oneline -5"}}
CASOS
PADRAO_DESLIGAR="leitura,trava,abertura,global,modelo,docs,pendencias,compactacao" rodar trava-leitura.sh ro <<'CASOS'
deny	touch f
PASSA	git diff HEAD
CASOS


# `tool_input` que não é objeto: o jq falha, e o agente que só lê é negado (antes da 3.0.0 o jq
# já tinha impresso duas linhas e o comando passava como vazio).
rodar trava-leitura.sh raw <<'CASOS'
deny	{"agent_type":"padrao:coletor","tool_name":"Bash","tool_input":"touch f"}
PASSA	{"agent_type":"general-purpose","tool_name":"Bash","tool_input":"touch f"}
CASOS
