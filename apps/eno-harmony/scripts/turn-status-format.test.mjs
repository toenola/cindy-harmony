import assert from 'node:assert/strict'
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const ets = new URL('../entry/src/main/ets/', import.meta.url)
const resources = new URL('../entry/src/main/resources/', import.meta.url)
const read = name => readFileSync(new URL(name, ets), 'utf8')
const activity = read('core/messages/SessionActivityPresentation.ets')
const generation = read('core/messages/GenerationStatus.ets')
const strings = read('core/HarmonyStrings.ets')
const bar = read('components/TurnStatusBar.ets')
const elapsedStart = bar.indexOf('  private elapsedLabel(')
const elapsedMethod = bar.slice(elapsedStart, bar.indexOf('\n  }', elapsedStart) + 4)
const logic = [
  activity.slice(activity.indexOf('export class SessionActivityDuration')),
  activity.slice(activity.indexOf('export function sessionActivityMetrics'), activity.indexOf('export class SessionActivityRetry')),
  generation.slice(generation.indexOf('function compactRate('), generation.indexOf('export function generationStatusLabel(')),
  strings.slice(strings.indexOf('export function harmonyV12String('), strings.indexOf('export function localDateLabel(')),
  'class StatusBar {\n' + elapsedMethod + '\n}',
].join('\n').replace(/^export /gm, '')
const { StatusBar, sessionActivityMetrics, generationOutputLabel, generationRateLabel } =
  Function(stripTypeScriptTypes(logic) + '\nreturn { StatusBar, sessionActivityMetrics, generationOutputLabel, generationRateLabel }')()

test('the turn status row formats the elapsed time in every locale before adding the token metrics', () => {
  const status = { outputTokens: 539, generationDurationMs: 4687, isRunning: true,
    generationActive: true, generationReliable: true }
  const output = generationOutputLabel(status)
  const rate = generationRateLabel(status)
  const locales = readdirSync(resources)
    .map(locale => new URL(locale + '/element/string.json', resources))
    .filter(file => existsSync(file))
  assert.ok(locales.length > 0)
  for (const file of locales) {
    const entries = new Map(JSON.parse(readFileSync(file, 'utf8')).string.map(({ name, value }) => [name, value]))
    const component = new StatusBar()
    component.getUIContext = () => ({
      getHostContext: () => ({
        resourceManager: {
          getStringByNameSync(name, ...args) {
            let next = 0
            return entries.get(name).replace(/%(?:(\d+)\$)?d/g,
              (_match, position) => String(args[position ? Number(position) - 1 : next++]))
          },
        },
      }),
    })
    for (const [seconds, expectedValues] of [[5, ['5']], [185, ['3', '5']], [3900, ['1', '5']], [93780, ['1', '2', '3']]]) {
      component.elapsedMs = seconds * 1000
      const elapsed = component.elapsedLabel()
      assert.doesNotMatch(elapsed, /%(?:\d+\$)?d/, file.pathname)
      assert.deepEqual(elapsed.match(/\d+/g), expectedValues, file.pathname)
      assert.equal(sessionActivityMetrics(elapsed, output, rate, true), elapsed + ' · ↓ 539 tok · 115 tok/s', file.pathname)
    }
  }
  assert.equal(generationOutputLabel({ outputTokens: 1234 }), '↓ 1.2k tok')
})
