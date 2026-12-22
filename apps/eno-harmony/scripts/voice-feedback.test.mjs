// Tier 1. Exercise the composer's live feedback dispatcher with an in-memory
// device port. Repeated snapshots and a cancelled startup must not emit cues.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'

const components = new URL('../entry/src/main/ets/components/', import.meta.url)
const contract = new URL('../core/voice/VoiceContract.ets', components)
const timing = new URL('VoiceFeedbackTiming.ets', components)
registerHooks({
  resolve(name, context, next) {
    if (context.parentURL === timing.href && name === '../core/voice/VoiceContract') {
      return { url: contract.href, shortCircuit: true }
    }
    return next(name, context)
  },
  load(url, context, next) {
    if (url === timing.href || url === contract.href) {
      const source = stripTypeScriptTypes(readFileSync(new URL(url), 'utf8'), { mode: 'transform' })
      return { format: 'module', source, shortCircuit: true }
    }
    return next(url, context)
  }
})
const { VoiceFeedbackTiming } = await import(timing)
const { VoicePhase: P } = await import(contract)

function setup() {
  const feedback = new VoiceFeedbackTiming()
  const events = []
  const port = {
    captureStarted: () => events.push('haptic'),
    captureStopped: () => events.push('cue')
  }
  return { events, update: (phase, elapsed = 0, cueAllowed = true) => feedback.update(phase, elapsed, cueAllowed, port) }
}

test('one haptic after first audio and one cue after microphone release', () => {
  const { events, update } = setup()
  update(P.Preparing)
  update(P.Listening)
  assert.deepEqual(events, [])
  update(P.Listening, 20)
  update(P.Listening, 80)
  update(P.Stopping, 80)
  assert.deepEqual(events, ['haptic'])
  update(P.Transcribing, 80)
  update(P.Transcribing, 80)
  update(P.Refining, 80)
  update(P.Done, 80)
  assert.deepEqual(events, ['haptic', 'cue'])
})

test('permission denial, interrupted recording and capture errors have no stop cue', () => {
  const { events, update } = setup()
  update(P.Preparing)
  update(P.Error)
  update(P.Preparing)
  update(P.Listening, 20)
  update(P.Cancelled, 20)
  update(P.Preparing)
  update(P.Listening, 20)
  update(P.Stopping, 20)
  update(P.Error, 20)
  assert.deepEqual(events, ['haptic', 'haptic'])
})

test('normal stop without PCM still cues, unless sound is disabled', () => {
  const { events, update } = setup()
  update(P.Preparing)
  update(P.Listening)
  update(P.Stopping)
  update(P.Transcribing)
  update(P.Error)
  update(P.Preparing)
  update(P.Listening, 20, false)
  update(P.Stopping, 20, false)
  update(P.Transcribing, 20, false)
  assert.deepEqual(events, ['cue', 'haptic'])
})
