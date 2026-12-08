import { expect, mock, test } from 'claude-code/testing'

import { decidir, desligadas, papeis } from './register'

const AGORA = 1_700_000_100_000

const LINHA = {
  plugin: 'padrao',
  component: 'AgentRow',
  requestId: 'a1',
  props: {
    id: 'a1',
    description: 'ler o app',
    type: 'padrao:coletor',
    status: 'running',
    kind: 'local_agent',
    taskStatus: 'running',
    label: 'lendo\napp.py',
    startTime: AGORA - 75_000,
    cwd: '/x',
    model: 'claude-haiku-5-5',
    effort: 'medium',
    contextWindowSize: 1_000_000,
    tokenCount: 42_000,
    tokenSamples: [],
    hasRow: true,
    rowIds: ['a1'],
    isHidden: false,
  },
} as const

// Tira as cores: o teste confere o texto e, à parte, a cor que importa.
const semCor = (s: string) => s.replace(/@\[[0-9;]*m/g, '')

// Os hooks abaixo do plugin fazem o papel do Claude Code; entram uma vez, antes da primeira
// chamada em `$`. Um Text não aceita sequência de escape (só o `body` aceita): o ESC vira `@`.
function motor(on: any): void {
  on('clock.now', () => ({ value: AGORA }))
  on('ui.render', ($: any, e: any) => {
    const { Text } = $.ui.resolve(e)

    return <Text>{`[${String(e.props.body).split('\u001b').join('@')}]`}</Text>
  })
}

async function corpo($: any, props: object): Promise<string> {
  const ui = await $.ui.mount({ ...LINHA, props: { ...LINHA.props, ...props }, surface: 'terminal' })
  const texto = (await ui.find({ type: 'Text' }))?.text ?? ''
  await ui.unmount()

  return texto
}

test('a linha do coletor: tipo, modelo, effort, contexto, tempo e descrição numa linha só', async ($, on) => {
  motor(on)
  const texto = await corpo($, {})

  expect(semCor(texto)).toBe('[padrao:coletor · Haiku 5.5 · medium · ctx 4% (42k) · 1m15s · lendo app.py]')
})

test('modelo fora dos fixados sai em vermelho; o fixado, na cor da família', async ($, on) => {
  motor(on)
  expect(await corpo($, { model: 'claude-haiku-4-5' })).toContain('@[31mHaiku 4.5')
  expect(await corpo($, {})).toContain('@[32mHaiku 5.5')
})

test('Haiku acima de 100K avisa o sobrepreço; Sonnet com o mesmo contexto, não', async ($, on) => {
  motor(on)
  expect(semCor(await corpo($, { tokenCount: 150_000 }))).toContain('ctx 15% (150k) acima de 100K: 5×')
  expect(semCor(await corpo($, { tokenCount: 150_000, model: 'claude-sonnet-5-5' }))).not.toContain('acima de 100K')
})

test('custo aparece a partir de um centavo; terminado leva a marca', async ($, on) => {
  motor(on)
  const texto = semCor(await corpo($, { cost: { usd: 0.034 }, taskStatus: 'completed' }))

  expect(texto).toContain('US$ 0.03')
  expect(texto.startsWith('[✓ padrao:coletor')).toBe(true)
  expect(semCor(await corpo($, { cost: { usd: 0.001 } }))).not.toContain('US$')
})

test('tokens arredondam o meio para cima; effort nulo não aparece', async ($, on) => {
  motor(on)
  expect(semCor(await corpo($, { tokenCount: 2_500 }))).toContain('(3k)')
  expect(semCor(await corpo($, { tokenCount: 1_150_000 }))).toContain('(1.2M)')
  expect(semCor(await corpo($, { tokenCount: 2_000_000 }))).toContain('(2M)')
  expect(semCor(await corpo($, { effort: null }))).toBe('[padrao:coletor · Haiku 5.5 · ctx 4% (42k) · 1m15s · lendo app.py]')
})

// O hook de baixo faz o papel do Claude Code no `agent.spawn`: guarda a entrada como os hooks
// do plugin a deixaram e responde com o modelo que chegou.
function motorSpawn(on: any, vistos: any[]): void {
  on('agent.spawn', (_$: any, e: any) => {
    vistos.push(e)

    return { model: e.model ?? 'sem-model', agentId: 'a1' }
  })
}

// O teste dá só o `prompt` e o que quer conferir; o resto da entrada o Claude Code preenche
// (daí o `any`: o tipo do `$` pede a entrada inteira).
const sobe = ($: any, pedido: object): Promise<any> => $.agent.spawn({ prompt: 'x', ...pedido })

test('agent.spawn: papel fixo sobe no modelo do papel, qualquer que seja o pedido', async ($, on) => {
  const vistos: any[] = []
  motorSpawn(on, vistos)

  expect((await sobe($, { subagentType: 'Explore' })).model).toBe('haiku')
  expect((await sobe($, { subagentType: 'Plan', model: 'sonnet' })).model).toBe('opus')
  expect((await sobe($, { subagentType: 'padrao:executor', model: 'opus' })).model).toBe('sonnet')
  expect((await sobe($, { subagentType: 'padrao:coletor', model: 'opus' })).model).toBe('haiku')
  expect(vistos.length).toBe(4)
})

test('agent.spawn: agente do plugin sem model e tipo livre com alias passam como vieram', async ($, on) => {
  const vistos: any[] = []
  motorSpawn(on, vistos)

  expect((await sobe($, { subagentType: 'padrao:coletor' })).model).toBe('sem-model')
  expect((await sobe($, { subagentType: 'general-purpose' })).model).toBe('sem-model')
  expect((await sobe($, { subagentType: 'general-purpose', model: 'haiku' })).model).toBe('haiku')
})

test('agent.spawn: Fable, Mythos e inherit são recusados e nada sobe; ID da família vira o alias', async ($, on) => {
  const vistos: any[] = []
  motorSpawn(on, vistos)

  for (const model of ['fable', 'claude-fable-5-2', 'claude-mythos-5-2', 'inherit']) {
    const r = await sobe($, { subagentType: 'general-purpose', model })

    expect(r.deny).toContain(`model='${model}' fora da política`)
  }
  expect(vistos.length).toBe(0)
  expect((await sobe($, { subagentType: 'general-purpose', model: 'claude-haiku-5-5' })).model).toBe('haiku')
})

// O que o `$.agent.spawn` de um teste não deixa montar (teammate, workflow, retomada, fork).
test('decidir: fork e retomada passam; agente que só lê não sobe como teammate; no workflow vale a mesma regra', () => {
  const base = { subagentType: 'general-purpose', fork: false }

  expect(decidir({ ...base, subagentType: 'fork', fork: true, model: 'fable' })).toBe(null)
  expect(decidir({ ...base, subagentType: 'Explore', model: 'opus', resume: { agentId: 'a1' } })).toBe(null)
  for (const subagentType of ['Explore', 'padrao:coletor', 'padrao:leitor', 'padrao:revisor']) {
    const d = decidir({ ...base, subagentType, isTeammate: true })

    expect(d && 'deny' in d ? d.deny : '').toContain('não roda como teammate')
  }
  expect(decidir({ ...base, subagentType: 'padrao:executor', isTeammate: true, model: 'opus' })).toEqual({ model: 'sonnet' })
  expect(decidir({ ...base, subagentType: 'teammate', isTeammate: true })).toBe(null)
  expect(decidir({ ...base, subagentType: 'Explore', workflow: { runId: 'wf_1', agentIndex: 1 } } as any)).toEqual({ model: 'haiku' })
  // o `decidir` não lê `workflow` de propósito: a regra é a mesma do subagent
  const dwf = decidir({ ...base, subagentType: 'general-purpose', model: 'fable', workflow: { runId: 'wf_1', agentIndex: 1 } } as any)
  expect(dwf && 'deny' in dwf).toBe(true)
  // o que passa como veio (no teste de ponta a ponta, sem o hook o resultado seria o mesmo)
  expect(decidir({ ...base, subagentType: 'padrao:coletor' })).toBe(null)
  expect(decidir(base)).toBe(null)
  expect(decidir({ ...base, model: 'haiku' })).toBe(null)
  expect(decidir({ ...base, subagentType: 'constructor' })).toBe(null)
  expect(decidir({ ...base, model: 'claude-sonnet-5-5' })).toEqual({ model: 'sonnet' })
  expect(decidir({ ...base, model: 'gpt-x' })).not.toBe(null)
})

test('sem modelo resolvido ainda e sem janela: reticências e só os tokens', async ($, on) => {
  motor(on)
  const texto = semCor(await corpo($, { model: undefined, contextWindowSize: undefined, effort: undefined }))

  expect(texto).toBe('[padrao:coletor · … · 42k tok · 1m15s · lendo app.py]')
})

test('desligadas: lista por vírgula, espaço, tab ou quebra de linha; vazio ou ausente não desliga nada', () => {
  expect(desligadas('docs, modelo')).toEqual(['docs', 'modelo'])
  expect(desligadas('docs,modelo')).toEqual(['docs', 'modelo'])
  expect(desligadas(' docs  linha ,, ')).toEqual(['docs', 'linha'])
  expect(desligadas('')).toEqual([])
  // vírgula, espaço, tab e quebra de linha separam, como no `desligada` dos hooks em sh
  expect(desligadas('docs\tmodelo')).toEqual(['docs', 'modelo'])
  expect(desligadas('docs\nlinha')).toEqual(['docs', 'linha'])
  expect(desligadas(undefined)).toEqual([])
})

test('PADRAO_DESLIGAR=modelo: o pedido recusado sobe como veio e o papel fixo não é corrigido', async ($, on) => {
  const vistos: any[] = []
  mock.env(on, { PADRAO_DESLIGAR: 'docs, modelo' })
  motorSpawn(on, vistos)

  expect((await sobe($, { subagentType: 'general-purpose', model: 'fable' })).model).toBe('fable')
  expect((await sobe($, { subagentType: 'Explore', model: 'opus' })).model).toBe('opus')
  expect(vistos.length).toBe(2)
})

test('PADRAO_DESLIGAR sem modelo (ou ausente): a política segue valendo', async ($, on) => {
  const vistos: any[] = []
  mock.env(on, { PADRAO_DESLIGAR: 'docs,pendencias' })
  motorSpawn(on, vistos)

  expect((await sobe($, { subagentType: 'Explore', model: 'opus' })).model).toBe('haiku')
  expect((await sobe($, { subagentType: 'general-purpose', model: 'fable' })).deny).toContain('fora da política')
})

test('PADRAO_DESLIGAR=linha: a linha é a do Claude Code, não a do plugin', async ($, on) => {
  mock.env(on, { PADRAO_DESLIGAR: 'linha' })
  motor(on)
  const texto = semCor(await corpo($, {}))

  expect(texto).not.toContain('Haiku 5.5')
  expect(texto).not.toContain('ctx 4%')
})

test('papeis: valor válido troca o papel; vazio, ausente e inválido ficam no padrão', () => {
  expect(papeis()).toEqual({
    Plan: 'opus',
    Explore: 'haiku',
    'padrao:coletor': 'haiku',
    'padrao:leitor': 'haiku',
    'padrao:revisor': 'sonnet',
    'padrao:executor': 'sonnet',
  })
  const m = papeis({ plano: 'sonnet', execucao: 'opus', revisao: 'haiku', coleta: 'sonnet' })

  expect(m.Plan).toBe('sonnet')
  expect(m['padrao:executor']).toBe('opus')
  expect(m['padrao:revisor']).toBe('haiku')
  expect([m.Explore, m['padrao:coletor'], m['padrao:leitor']]).toEqual(['sonnet', 'sonnet', 'sonnet'])
  // inválidos: vazio, maiúscula, Fable, Mythos, inherit, ID completo
  for (const coleta of ['', 'Opus', 'fable', 'mythos', 'inherit', 'claude-sonnet-5-5', undefined]) {
    expect(papeis({ coleta }).Explore).toBe('haiku')
  }
})

test('decidir com mapa: o papel configurado vale, inclusive para o agente do plugin sem model', () => {
  const base = { subagentType: 'general-purpose', fork: false }
  const coleta = papeis({ coleta: 'sonnet' })

  expect(decidir({ ...base, subagentType: 'padrao:coletor' }, coleta)).toEqual({ model: 'sonnet' })
  expect(decidir({ ...base, subagentType: 'padrao:coletor', model: 'sonnet' }, coleta)).toBe(null)
  expect(decidir({ ...base, subagentType: 'Explore', model: 'haiku' }, coleta)).toEqual({ model: 'sonnet' })
  // papel no padrão: como sempre
  expect(decidir({ ...base, subagentType: 'padrao:executor' }, coleta)).toBe(null)
  expect(decidir({ ...base, subagentType: 'padrao:coletor' }, papeis())).toBe(null)
  expect(decidir({ ...base, subagentType: 'padrao:coletor' }, papeis({ coleta: 'fable' }))).toBe(null)
  // tipo livre: o mapa não o toca
  const livre = decidir({ ...base, model: 'fable' }, coleta)

  expect(livre !== null && 'deny' in livre).toBe(true)
})

test('PADRAO_MODELO_*: o agent.spawn sobe com o modelo configurado do papel', async ($, on) => {
  const vistos: any[] = []
  mock.env(on, { PADRAO_MODELO_COLETA: 'sonnet', PADRAO_MODELO_EXECUCAO: 'opus', PADRAO_MODELO_PLANO: 'Opus', PADRAO_MODELO_REVISAO: 'fable' })
  motorSpawn(on, vistos)

  expect((await sobe($, { subagentType: 'Explore', model: 'haiku' })).model).toBe('sonnet')
  expect((await sobe($, { subagentType: 'padrao:coletor' })).model).toBe('sonnet')
  expect((await sobe($, { subagentType: 'padrao:executor' })).model).toBe('opus')
  // inválidos: valem os padrões dos papéis
  expect((await sobe($, { subagentType: 'Plan', model: 'sonnet' })).model).toBe('opus')
  expect((await sobe($, { subagentType: 'padrao:revisor', model: 'opus' })).model).toBe('sonnet')
  expect((await sobe($, { subagentType: 'padrao:revisor' })).model).toBe('sem-model')
  // tipo livre: a recusa de sempre
  expect((await sobe($, { subagentType: 'general-purpose', model: 'fable' })).deny).toContain('fora da política')
})

test('PADRAO_DESLIGAR=modelo não solta o teammate que só lê: a recusa é da trava de leitura', async ($, on) => {
  const vistos: any[] = []
  mock.env(on, { PADRAO_DESLIGAR: 'modelo' })
  motorSpawn(on, vistos)

  expect(decidir({ subagentType: 'padrao:coletor', fork: false, isTeammate: true }, undefined, true)).toHaveProperty('deny')
  expect(decidir({ subagentType: 'general-purpose', model: 'fable', fork: false, isTeammate: true }, undefined, true)).toBe(null)
  expect((await sobe($, { subagentType: 'padrao:coletor', isTeammate: true })).deny).toContain('não roda como teammate')
  expect((await sobe($, { subagentType: 'Explore', isTeammate: true })).deny).toContain('não roda como teammate')
})

test('PADRAO_DESLIGAR=modelo vence PADRAO_MODELO_*: nada é corrigido', async ($, on) => {
  const vistos: any[] = []
  mock.env(on, { PADRAO_DESLIGAR: 'modelo', PADRAO_MODELO_COLETA: 'sonnet' })
  motorSpawn(on, vistos)

  expect((await sobe($, { subagentType: 'Explore', model: 'haiku' })).model).toBe('haiku')
  expect((await sobe($, { subagentType: 'padrao:coletor' })).model).toBe('sem-model')
})
