// O mod do padrao: a linha de cada subagent no painel de agentes (hook `ui.render` no
// componente `AgentRow`) e, mais abaixo, a política de modelos no `agent.spawn`.
//
// A linha substituiu o `subagentStatusLine` do settings.json do plugin, obsoleto no Claude
// Code (saiu na 2.13.0).
//
//     tipo · Modelo 5.5 · effort · ctx 12% (120k) · US$ 0.03 · 1m32s · descrição
//
// Modelo fora dos que o padrao fixa sai em vermelho: a família 5.5, o Fable 5.2 e
// o Mythos 5.2 (só o `fork` de uma sessão escalada chega neles). Haiku com mais de 100K de
// contexto paga a requisição cinco vezes mais: sai o aviso em vermelho.
import type { Register } from 'claude-code'

const ESC = '\u001b['
const GREEN = `${ESC}32m`
const YELLOW = `${ESC}33m`
const RED = `${ESC}31m`
const CYAN = `${ESC}36m`
const MAGENTA = `${ESC}35m`
const BOLD = `${ESC}1m`
const RESET = `${ESC}0m`
const GRAY = `${ESC}38;5;244m`
const SEP = ` ${GRAY}·${RESET} `

const FAMILIA: Record<string, string> = { opus: MAGENTA, sonnet: CYAN, haiku: GREEN, fable: YELLOW, mythos: YELLOW }
const FIXADO: Record<string, string> = { opus: '5.5', sonnet: '5.5', haiku: '5.5', fable: '5.2', mythos: '5.2' }
const STATUS: Record<string, string> = {
  completed: `${GREEN}✓${RESET}`,
  failed: `${RED}✗${RESET}`,
  killed: `${GRAY}■${RESET}`,
}
const HAIKU_LIMITE = 100_000

type Linha = {
  type: string
  name?: string
  model?: string
  effort?: string | number | null
  tokenCount: number
  contextWindowSize?: number
  startTime: number
  taskStatus: string
  label: string
  cost?: { usd: number }
}

function familia(m: string | undefined): string {
  return /^claude-([a-z]+)-/.exec(m ?? '')?.[1] ?? ''
}

function modelo(m: string | undefined): string {
  if (!m) return `${GRAY}…${RESET}`
  const r = /^claude-([a-z]+)-(\d+)-(\d+)/.exec(m)
  if (!r) return `${RED}${m}${RESET}`
  const fam = r[1] ?? ''
  const maj = r[2] ?? ''
  const men = r[3] ?? ''
  const nome = `${fam.charAt(0).toUpperCase()}${fam.slice(1)} ${maj}.${men}`
  const cor = FIXADO[fam] === `${maj}.${men}` ? (FAMILIA[fam] ?? RED) : RED
  return `${BOLD}${cor}${nome}${RESET}`
}

// Conta em inteiros, meio para cima, como fazia a reserva em Python: `toFixed` e o
// arredondamento do Python divergem no meio exato (2.500 saía 3k aqui e 2k lá).
function tokens(n: number): string {
  if (n >= 1_000_000) {
    const d = Math.floor((n + 50_000) / 100_000)

    return `${Math.floor(d / 10)}.${d % 10}M`.replace('.0M', 'M')
  }

  return n >= 1000 ? `${Math.floor((n + 500) / 1000)}k` : String(n)
}

function contexto(t: Linha): string {
  const n = t.tokenCount || 0
  const caro = familia(t.model) === 'haiku' && n > HAIKU_LIMITE ? ` ${RED}acima de 100K: 5×${RESET}` : ''
  if (!t.contextWindowSize) return `${tokens(n)} tok${caro}`
  const pct = Math.floor((n * 100) / t.contextWindowSize)
  const cor = pct >= 90 ? RED : pct >= 70 ? YELLOW : GREEN
  return `ctx ${cor}${pct}%${RESET} ${GRAY}(${tokens(n)})${RESET}${caro}`
}

function duracao(inicio: number, agora: number): string {
  if (!inicio) return ''
  const s = Math.max(0, Math.floor((agora - inicio) / 1000))
  const dois = (n: number) => String(n).padStart(2, '0')
  if (s >= 3600) return `${Math.floor(s / 3600)}h${dois(Math.floor((s % 3600) / 60))}m`
  return s >= 60 ? `${Math.floor(s / 60)}m${dois(s % 60)}s` : `${s}s`
}

export function linha(t: Linha, agora: number): string {
  const marca = STATUS[t.taskStatus]
  const partes = [`${marca ? `${marca} ` : ''}${BOLD}${t.name || t.type || 'agente'}${RESET}`, modelo(t.model)]
  if (t.effort != null) partes.push(`${GRAY}${t.effort}${RESET}`)
  partes.push(contexto(t))
  if (t.cost && t.cost.usd >= 0.005) partes.push(`${GRAY}US$ ${t.cost.usd.toFixed(2)}${RESET}`)
  partes.push(duracao(t.startTime, agora))
  const descricao = (t.label || '').replace(/\s+/g, ' ').trim()
  if (descricao) partes.push(`${GRAY}${descricao}${RESET}`)
  return partes.filter(Boolean).join(SEP)
}

// Política de modelos no `agent.spawn`: o evento de todo agente que vai subir, antes de o
// modelo ser resolvido. O hook em sh (`travar-modelo-subagent.sh`, PreToolUse em `Agent`) só
// vê a chamada da ferramenta Agent; aqui passam também o `agent()` de um workflow e o
// teammate. As decisões são as dele, com duas diferenças: ID completo da família vira o alias
// (num workflow, recusar derruba o `agent()` do script) e o agente que só lê não sobe como
// teammate — a trava de leitura reconhece o agente pelo tipo, e no teammate os hooks recebem
// o nome dado na chamada.
const PAPEL: Record<string, string> = {
  Plan: 'opus',
  Explore: 'haiku',
  'padrao:coletor': 'haiku',
  'padrao:leitor': 'haiku',
  'padrao:revisor': 'sonnet',
  'padrao:executor': 'sonnet',
}
const SO_LE = ['Explore', 'padrao:coletor', 'padrao:leitor', 'padrao:revisor']
const ALIAS = ['haiku', 'sonnet', 'opus']

type Spawn = {
  subagentType: string
  model?: string
  fork: boolean
  isTeammate?: true
  resume?: object
}

// `null`: o agente sobe como veio. `model`: sobe com esse alias. `deny`: não sobe.
export type Decisao = { deny: string } | { model: string } | null

// O modelo de cada papel: o padrão acima, trocado pelo projeto em `env.PADRAO_MODELO_PLANO`,
// `_EXECUCAO`, `_REVISAO` e `_COLETA`. Só haiku, sonnet e opus (exatos, minúsculos) valem; vazio,
// ausente ou qualquer outro valor deixa o padrão do papel.
export type ModelosPapel = { plano?: string; execucao?: string; revisao?: string; coleta?: string }

export function papeis(v: ModelosPapel = {}): Record<string, string> {
  const vale = (x: string | undefined, padrao: string): string => (x !== undefined && ALIAS.includes(x) ? x : padrao)
  const plano = vale(v.plano, 'opus')
  const execucao = vale(v.execucao, 'sonnet')
  const revisao = vale(v.revisao, 'sonnet')
  const coleta = vale(v.coleta, 'haiku')

  return {
    Plan: plano,
    Explore: coleta,
    'padrao:coletor': coleta,
    'padrao:leitor': coleta,
    'padrao:revisor': revisao,
    'padrao:executor': execucao,
  }
}

// `semModelo` (`PADRAO_DESLIGAR=modelo`): a política de modelos não decide, mas o agente que só
// lê segue recusado como teammate — essa recusa é da trava de leitura, que não tem chave.
export function decidir(e: Spawn, modelos: Record<string, string> = PAPEL, semModelo = false): Decisao {
  if (e.fork) return null // roda no modelo da sessão e ignora `model`
  const tipo = e.subagentType
  if (e.isTeammate && SO_LE.includes(tipo)) {
    return {
      deny: `padrao: '${tipo}' só lê e não roda como teammate (a trava de leitura reconhece o agente pelo tipo, e no teammate o hook recebe o nome). Chame o Agent sem \`name\`: ele sobe como subagent comum.`,
    }
  }
  if (semModelo) return null
  if (e.resume) return null // retomada: o hook só pode recusar, e o agente segue no modelo em que subiu
  const m = e.model ?? ''
  // `hasOwnProperty`: um tipo chamado `constructor` ou `toString` não pode valer por papel
  const papel = Object.prototype.hasOwnProperty.call(modelos, tipo) ? modelos[tipo] : undefined
  if (papel) {
    // agente do plugin sem `model`: o frontmatter já traz o do papel padrão; com o papel em
    // outro modelo a chamada é corrigida, porque o `model` da chamada vence o frontmatter
    return m === papel || (m === '' && tipo.startsWith('padrao:') && papel === PAPEL[tipo]) ? null : { model: papel }
  }
  if (m === '' || ALIAS.includes(m)) return null // sem `model`: CLAUDE_CODE_SUBAGENT_MODEL (sonnet)
  const fam = /^claude-(haiku|sonnet|opus)-/.exec(m)?.[1]
  if (fam) return { model: fam }

  return {
    deny: `padrao: model='${m}' fora da política. Use opus (decidir, planejar, o difícil), sonnet (executar lote com ficha fechada, revisar diff) ou haiku (coletar: busca, leitura, log); sem model o subagent roda em sonnet. Fable e Mythos só na sessão (/model, tecla s), nunca em subagent. Detalhes em docs/agente/padrao-modelos.md.`,
  }
}

// Configuração por projeto: `PADRAO_DESLIGAR` (no `env` do settings do projeto) lista as peças
// desligadas, separadas por vírgula, espaço, tab e/ou quebra de linha (como o `desligada.sh`). Aqui valem `modelo` (o `agent.spawn`) e `linha`
// (o `ui.render`); as outras são dos hooks em sh.
export function desligadas(valor: string | undefined): string[] {
  return (valor ?? '').split(/[ ,\t\n]+/).filter(Boolean)
}

// Erro ao ler = nada desligado: a política segue valendo (falha fechado).
async function lerDesligadas($: { env: { get: (nome: string) => Promise<string | undefined> } }): Promise<string[]> {
  try {
    return desligadas(await $.env.get('PADRAO_DESLIGAR'))
  } catch {
    return []
  }
}

// Os quatro nomes são literais: o `$.env.get` não aceita nome montado. Erro ao ler = os padrões
// (a política segue valendo, falha fechado).
async function lerPapeis($: { env: { get: (nome: string) => Promise<string | undefined> } }): Promise<Record<string, string>> {
  try {
    return papeis({
      plano: await $.env.get('PADRAO_MODELO_PLANO'),
      execucao: await $.env.get('PADRAO_MODELO_EXECUCAO'),
      revisao: await $.env.get('PADRAO_MODELO_REVISAO'),
      coleta: await $.env.get('PADRAO_MODELO_COLETA'),
    })
  } catch {
    return papeis()
  }
}

export const register: Register = on => {
  on('ui.render', { component: 'AgentRow' }, async ($, e, next) => {
    if ((await lerDesligadas($)).includes('linha')) return next(e)
    const agora = await $.clock.now()

    return next({ ...e, props: { ...e.props, body: linha(e.props, agora) } })
  })

  // Falha fechado, como o hook em sh (`onFailure: "block"`): sem o `.catch`, um erro aqui
  // pularia o hook e o agente subiria sem a trava.
  on('agent.spawn', async ($, e, next) => {
    const semModelo = (await lerDesligadas($)).includes('modelo')
    const d = decidir(e, semModelo ? undefined : await lerPapeis($), semModelo)
    if (!d) return next(e)

    return 'deny' in d ? d : next({ ...e, model: d.model })
  }).catch(($, e, next) =>
    next.called ? next(e) : { deny: 'padrao: a trava de modelo do mod falhou e o agente não subiu. Tente de novo; se repetir, rode claude --debug e veja a linha do plugin padrao.' },
  )
}
