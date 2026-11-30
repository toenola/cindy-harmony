// Tier 1. Exercise the touch handlers with native events and a mock voice/page port.
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import assert from 'node:assert/strict'
import test from 'node:test'

const source = readFileSync(new URL('../entry/src/main/ets/components/ConversationComposer.ets', import.meta.url), 'utf8')
const methods = ['voiceRecording', 'voiceProcessing', 'finishVoicePointer', 'handleVoicePointer',
  'collapsedLabel', 'startCollapsedHold', 'collapsedTouch', 'activateCollapsedInput']
const body = methods.map(name => {
  const start = source.indexOf('  private ' + name + '(')
  assert.notEqual(start, -1)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const TouchType = { Down: 0, Move: 1, Up: 2, Cancel: 3 }
const VoicePhase = { Listening: 'listening', Preparing: 'preparing', Idle: 'idle' }
const Composer = Function('TouchType', 'VoicePhase', '$r', stripTypeScriptTypes('class Composer {' + body + '}') +
  '; return Composer')(TouchType, VoicePhase, id => ({id}))

function setup(available = true) {
  const composer = new Composer()
  const events = []
  Object.assign(composer, {voiceAvailable: available, composerEnabled: true, voicePhase: 'idle', input: '',
    placeholder: '输入远程消息', collapsedReleased: 0,
    getUIContext: () => ({getHostContext: () => ({resourceManager: {getStringSync: key => key}})}),
    onExpand: () => events.push('edit'), onVoiceStart: () => events.push('start'),
    onVoiceStop: () => events.push('stop'), onVoiceCancel: () => events.push('cancel')})
  function touch(type, x = 0, y = 100) {
    composer.collapsedTouch({type, changedTouches: [{displayX: x, displayY: y}]})
  }
  touch(TouchType.Down)
  return {composer, events, touch}
}

test('tap opens editor and disabled voice keeps the caller placeholder', () => {
  for (const available of [false, true]) {
    const {composer, events, touch} = setup(available)
    if (!available) composer.startCollapsedHold()
    assert.equal(composer.collapsedLabel(), available ? 'app.string.collapsed_voice_placeholder' : composer.placeholder)
    touch(TouchType.Up)
    composer.activateCollapsedInput()
    assert.deepEqual(events, ['edit'])
  }
})
for (const [name, x, y, expected] of [['release', 0, 100, 'stop'], ['drag up', 0, 50, 'cancel'],
  ['drag sideways', 80, 100, 'cancel']]) {
  test(name + ' finishes once without opening editor', () => {
    const {composer, touch, events} = setup()
    composer.voiceDownAt -= 600
    composer.startCollapsedHold()
    composer.voicePhase = 'listening'
    touch(TouchType.Move, x, y)
    touch(TouchType.Up, x, y)
    composer.activateCollapsedInput()
    assert.deepEqual(events, ['start', expected])
  })
}
