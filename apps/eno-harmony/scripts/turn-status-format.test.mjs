import assert from 'node:assert/strict'
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const ets = new URL('../entry/src/main/ets/', import.meta.url)
const resources = new URL('../entry/src/main/resources/', import.meta.url)
const read = name => readFileSync(new URL(name, ets), 'utf8')
const activity = read('core/messages/SessionActivityPresentation.ets')
const generation = read('core/messages/GenerationStatus.ets')
const strings = read('components/common/UiAccessibility.ets')
const bar = read('components/TurnStatusBar.ets')
const logic = [
  activity.slice(activity.indexOf('export class SessionActivityDuration')),
  activity.slice(activity.indexOf('export function sessionActivityMetrics'), activity.indexOf('export class SessionActivityRetry')),
  generation.slice(generation.indexOf('function compactRate('), generation.indexOf('export function generationStatusLabel(')),
  strings.replace(/^import .*\n/gm, ''),
  'class StatusBar {\n' + bar.slice(bar.indexOf('  private durationUnit('), bar.indexOf('  build()')) + '\n}',
].join('\n').replace(/^export /gm, '')
const { StatusBar, uiAccessibleString, sessionActivityMetrics, generationOutputLabel, generationRateLabel } =
  Function('$r', stripTypeScriptTypes(logic) +
    '\nreturn { StatusBar, uiAccessibleString, sessionActivityMetrics, generationOutputLabel, generationRateLabel }')(
    (key, ...params) => ({ id: key.split('.').at(-1), params }),
  )

test('accessible names forward both named and numbered resource arguments', () => {
  const context = { getHostContext: () => ({ resourceManager: {
    getStringSync(_resource, ...args) { return args.join(' · ') },
  } }) }
  assert.equal(uiAccessibleString(context, { id: 17, params: ['Cindy', 2] }), 'Cindy · 2')
  assert.equal(uiAccessibleString(context, { id: -1, params: ['app.string.status', 3] }), '3')
  assert.equal(uiAccessibleString(context, 'Cindy'), 'Cindy')
})

test('the turn status row formats all locales before adding the token metrics', () => {
  const status = { outputTokens: 539, generationDurationMs: 4687, isRunning: true,
    generationActive: true, generationReliable: true }
  const output = generationOutputLabel(status)
  const rate = generationRateLabel(status)
  const locales = readdirSync(resources)
    .filter(locale => existsSync(new URL(locale + '/element/string.json', resources)))
  assert.equal(locales.length, 13)
  const seconds = {
    de: ['1 Sekunde', '2 Sekunden'], es: ['1 segundo', '2 segundos'], fr: ['1 seconde', '2 secondes'],
    pt_BR: ['1 segundo', '2 segundos'], pt_PT: ['1 segundo', '2 segundos'],
  }
  for (const locale of locales) {
    const load = file => JSON.parse(readFileSync(new URL(locale + '/element/' + file + '.json', resources), 'utf8'))[file]
    const entries = new Map(load('string').map(({ name, value }) => [name, value]))
    const plurals = new Map(load('plural').map(({ name, value }) =>
      [name, new Map(value.map(({ quantity, value }) => [quantity, value]))]))
    const language = locale === 'base' || locale.startsWith('lzh_') ? 'zh' : locale.replace('_', '-')
    const rules = new Intl.PluralRules(language)
    const component = new StatusBar()
    component.getUIContext = () => ({
      getHostContext: () => ({
        resourceManager: {
          getStringSync(resource, ...args) {
            return entries.get(resource.id).replace(/%(\d+)\$s/g, (_match, position) => String(args[Number(position) - 1]))
          },
          getIntPluralStringValueSync(id, amount, value) {
            assert.equal(value, amount)
            const forms = plurals.get(id)
            return (forms.get(rules.select(amount)) ?? forms.get('other')).replace('%d', String(value))
          },
        },
      }),
    })
    for (const [seconds, expectedValues] of [[0, ['0']], [1, ['1']], [2, ['2']], [61, ['1', '1']],
      [185, ['3', '5']], [3660, ['1', '1']], [3900, ['1', '5']], [90060, ['1', '1', '1']], [93780, ['1', '2', '3']]]) {
      component.elapsedMs = seconds * 1000
      const elapsed = component.elapsedLabel()
      assert.doesNotMatch(elapsed, /%(?:\d+\$)?[ds]/, locale)
      assert.deepEqual(elapsed.match(/\d+/g), expectedValues, locale)
      assert.equal(sessionActivityMetrics(elapsed, output, rate, true), elapsed + ' · ↓ 539 tok · 115 tok/s', locale)
    }
    if (seconds[locale]) {
      component.elapsedMs = 1000
      assert.equal(component.elapsedLabel(), seconds[locale][0], locale)
      component.elapsedMs = 2000
      assert.equal(component.elapsedLabel(), seconds[locale][1], locale)
    }
  }
  assert.equal(generationOutputLabel({ outputTokens: 1234 }), '↓ 1.2k tok')
})
