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
  'showVoiceHold', 'beginVoiceHoldFeedback', 'updateVoiceHoldFeedback', 'voiceFeedback']
const body = methods.map(name => {
  const start = source.indexOf('  private ' + name + '(')
  assert.notEqual(start, -1)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const TouchType = { Down: 0, Move: 1, Up: 2, Cancel: 3 }
const VoicePhase = { Listening: 'listening', Preparing: 'preparing', Idle: 'idle' }
const Composer = Function('TouchType', 'VoicePhase', '$r', 'accessibility', stripTypeScriptTypes('class Composer {' + body + '}') +
  '; return Composer')(TouchType, VoicePhase, id => ({id}), {isAnimationReduceEnabledSync: () => false})

function setup(available = true) {
  const composer = new Composer()
  const events = []
  const feedbackPort = {cancelArmed: () => events.push('haptic')}
  Object.assign(composer, {voiceAvailable: available, composerEnabled: true, voicePhase: 'idle', input: '',
    placeholder: '输入远程消息', collapsedReleased: 0, expanded: () => false,
    voiceHoldFeedback: new VoiceHoldFeedback(), voiceFeedbackPort: feedbackPort,
    getUIContext: () => ({getHostContext: () => ({resourceManager: {getStringSync: key => key}})}),
    onExpand: () => events.push('edit'), onVoiceStart: () => events.push('start'),
    onVoiceStop: () => events.push('stop'), onVoiceCancel: () => events.push('cancel')})
  function touch(type, x = 0, y = 100) {
    composer.collapsedTouch({type, changedTouches: [{displayX: x, displayY: y}]})
  }
  function mic(type) {
    composer.handleVoicePointer({type, changedTouches: [{displayX: 0, displayY: 100}]})
  }
  touch(TouchType.Down)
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
    assert.deepEqual(events, expected === 'cancel' ? ['start', 'haptic', 'cancel'] : ['start', expected])
  })
}

// Review #2. Previous touch coverage never tapped the active hands-free pill.
test('a second mic tap stops hands-free recording without showing the hold overlay', (t) => {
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

for (const [releasedAt, expected] of [[40, 'cancel'], [35, 'stop']]) {
  test('release at ' + releasedAt + 'vp after entering cancellation fires one haptic and ' + expected, () => {
    const {composer, events, touch} = setup()
    composer.voiceDownAt -= 600
    composer.startCollapsedHold()
    composer.voicePhase = VoicePhase.Listening
    touch(TouchType.Move, 0, 56)
    touch(TouchType.Move, 0, 53)
    touch(TouchType.Up, 0, 100 - releasedAt)
    assert.deepEqual(events, ['start', 'haptic', expected])
  })
}

// Review #5. Crossing for the first time on release cancels without a late pulse.
test('crossing the threshold on touch-up cancels without haptic feedback', () => {
  const {composer, events, touch} = setup()
  composer.voiceDownAt -= 600
  composer.startCollapsedHold()
  composer.voicePhase = VoicePhase.Listening
  touch(TouchType.Move, 0, 57)
  touch(TouchType.Up, 0, 56)
  assert.deepEqual(events, ['start', 'cancel'])
})
