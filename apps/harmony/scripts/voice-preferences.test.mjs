// Unit: exercise the settings store used by the pages, including Preferences
// hydration and flush. Voice-run tests do not cover defaults or local opt-outs.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'

const entry = new URL('../entry/src/main/ets/core/voice/VoiceInputPreferences.ets', import.meta.url)
const arkData = 'data:text/javascript,export const preferences = { getPreferences: async (context, options) => context.open(options.name) }'
const ability = 'data:text/javascript,export const common = {}'
registerHooks({
  resolve(name, context, next) {
    if (context.parentURL === entry.href && name === '@kit.ArkData') return { url: arkData, shortCircuit: true }
    if (context.parentURL === entry.href && name === '@kit.AbilityKit') return { url: ability, shortCircuit: true }
    return next(name, context)
  },
  load(url, context, next) {
    if (url !== entry.href) return next(url, context)
    const source = stripTypeScriptTypes(readFileSync(entry, 'utf8'), { mode: 'transform' })
    return { format: 'module', source, shortCircuit: true }
  }
})

const { VoiceInputPreferences, voiceInputVisible, VOICE_INPUT_ENABLED_KEY, VOICE_END_CUE_KEY } = await import(entry)

function memoryDevice() {
  const disk = new Map()
  return {
    disk,
    failFlush: false,
    open() {
      const pending = new Map(disk)
      return {
        get: async (key, fallback) => pending.get(key) ?? fallback,
        put: async (key, value) => pending.set(key, value),
        flush: async () => {
          if (this.failFlush) throw new Error('disk unavailable')
          for (const pair of pending) disk.set(...pair)
        }
      }
    }
  }
}

async function boot(device) {
  const live = new Map()
  const pref = new VoiceInputPreferences((key, value) => live.set(key, value))
  await pref.init(device)
  return { pref, live, entryVisible: (loggedIn) => voiceInputVisible(loggedIn, live.get(VOICE_INPUT_ENABLED_KEY)) }
}

test('fresh install enables dictation and its cue without bypassing the existing sign-in gate', async () => {
  const { pref, live, entryVisible } = await boot(memoryDevice())
  assert.equal(entryVisible(true), true)
  assert.equal(entryVisible(false), false)
  assert.equal(pref.allowsEndCue(), true)
  assert.equal(live.get(VOICE_END_CUE_KEY), true)
})

test('turning voice off hides entry and blocks new runs before disk flush, with both choices restored after restart', async () => {
  const device = memoryDevice()
  const { pref, entryVisible } = await boot(device)
  await pref.setEndCueAllowed(false)
  assert.equal(entryVisible(true), true)
  const saving = pref.setInputEnabled(false)
  assert.equal(entryVisible(true), false)
  assert.equal(pref.canUseVoice(true), false)
  await saving

  const reopened = await boot(device)
  assert.equal(reopened.entryVisible(true), false)
  assert.equal(reopened.pref.allowsEndCue(), false)
  await reopened.pref.setInputEnabled(true)
  assert.equal(reopened.entryVisible(true), true)
  assert.equal(reopened.pref.allowsEndCue(), false)
})

test('a failed flush reports an error and rolls back the visible choice', async () => {
  const device = memoryDevice()
  const { pref, entryVisible } = await boot(device)
  device.failFlush = true
  await assert.rejects(pref.setInputEnabled(false), /could not be saved/)
  assert.equal(entryVisible(true), true)
  assert.equal((await boot(device)).entryVisible(true), true)
})
