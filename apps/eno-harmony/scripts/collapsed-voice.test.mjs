// Tier 1. Exercise the touch handlers with native events and a mock voice/page port.
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import assert from 'node:assert/strict'
import test from 'node:test'

const source = readFileSync(new URL('../entry/src/main/ets/components/ConversationComposer.ets', import.meta.url), 'utf8')
const feedback = readFileSync(new URL('../entry/src/main/ets/components/VoiceHoldFeedback.ets', import.meta.url), 'utf8')
const VoiceHoldFeedback = Function(stripTypeScriptTypes(feedback.replace(/^export /gm, '')) +
  '; return VoiceHoldFeedback')()
const methods = ['voiceRecording', 'voiceProcessing', 'finishVoicePointer', 'handleVoicePointer',
  'collapsedLabel', 'startCollapsedHold', 'collapsedTouch', 'activateCollapsedInput',
  'showVoiceHold', 'beginVoiceHoldFeedback', 'voiceFeedback', 'hasVoice', 'shownVoicePhase', 'startVoice', 'stopVoice', 'cancelVoice']
const body = methods.map(name => {
  const start = source.indexOf('  private ' + name + '(')
  assert.notEqual(start, -1)
  const firstLine = source.slice(start, source.indexOf('\n', start))
  return firstLine.endsWith(' }') ? firstLine : source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const TouchType = { Down: 0, Move: 1, Up: 2, Cancel: 3 }
const VoicePhase = { Listening: 'listening', Preparing: 'preparing', Idle: 'idle' }
const Composer = Function('TouchType', 'VoicePhase', '$r', 'accessibility', stripTypeScriptTypes('class Composer {' + body + '}') +
  '; return Composer')(TouchType, VoicePhase, id => ({id}), {isAnimationReduceEnabledSync: () => false})

function setup(available = true) {
  const composer = new Composer()
  const events = []
  const feedbackPort = {targetEntered: () => events.push('haptic')}
  Object.assign(composer, {voiceAvailable: available, composerEnabled: true, voicePhase: 'idle', input: '',
    placeholder: '输入远程消息', collapsedReleased: 0, expanded: () => false,
    voiceHoldFeedback: new VoiceHoldFeedback(), voiceFeedbackPort: feedbackPort,
    getUIContext: () => ({getHostContext: () => ({resourceManager: {getStringSync: key => key}})}),
    onExpand: () => events.push('edit'), onVoiceStart: () => events.push('start'),
    onVoiceStop: send => events.push(send ? 'send' : 'stop'), onVoiceCancel: () => events.push('cancel')})
  function touch(type, x = 0, y = 100, id = 0) {
    composer.collapsedTouch({type, changedTouches: [{id, windowX: x, windowY: y, displayX: x + 400, displayY: y + 300}]})
  }
  function mic(type) {
    composer.handleVoicePointer({type, changedTouches: [{id: 0, displayX: 0, displayY: 100}]})
  }
  touch(TouchType.Down, 115)
  return {composer, events, touch, mic}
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
// Tier 1. A large drag between the actual circles still inserts. A release directly
// inside either padded window rectangle must use the last point, even without a move.
for (const [label, x, y, result] of [['between', 100, 0, 'stop'], ['left', 11, 25, 'cancel'],
  ['right', 190, 25, 'send']]) {
  test(label + ' releases once without opening the editor', () => {
    const {composer, touch, events} = setup()
    composer.voiceDownAt -= 600
    composer.startCollapsedHold()
    composer.voicePhase = 'listening'
    composer.voiceHoldFeedback.cancelBounds = {left: 20, top: 20, width: 32, height: 32}
    composer.voiceHoldFeedback.sendBounds = {left: 200, top: 20, width: 32, height: 32}
    touch(TouchType.Down, 201, 25, 1)
    touch(TouchType.Up, 201, 25, 1)
    touch(TouchType.Move, 100, 25)
    assert.equal(composer.voiceAnchorWindowX, 115)
    touch(TouchType.Up, x, y)
    touch(TouchType.Up, x, y)
    composer.activateCollapsedInput()
    assert.deepEqual(events, ['start', result])
  })
}

// Review #2. Previous touch coverage never tapped the active hands-free pill.
test('a second mic tap stops hands-free recording without showing the hold row', (t) => {
  let clock = 1000
  t.mock.method(Date, 'now', () => clock)
  const {composer, events, mic} = setup()
  mic(TouchType.Down)
  composer.voicePhase = VoicePhase.Listening
  assert.equal(composer.showVoiceHold(), true)
  clock += 100
  mic(TouchType.Up)
  assert.deepEqual(events, ['start'])
  assert.equal(composer.showVoiceHold(), false)
  clock += 500
  mic(TouchType.Down)
  assert.equal(composer.showVoiceHold(), false)
  mic(TouchType.Up)
  assert.deepEqual(events, ['start', 'stop'])
})
