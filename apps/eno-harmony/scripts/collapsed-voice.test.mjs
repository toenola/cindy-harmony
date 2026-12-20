import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import assert from 'node:assert/strict'
import test from 'node:test'

const source = readFileSync(new URL('../entry/src/main/ets/components/ConversationComposer.ets', import.meta.url), 'utf8')
const feedback = readFileSync(new URL('../entry/src/main/ets/components/VoiceHoldFeedback.ets', import.meta.url), 'utf8')
const {VoiceHoldFeedback, VOICE_MIC_HOLD_MS, applyVoiceRecordingAction} = Function(
  stripTypeScriptTypes(feedback.replace(/^export /gm, '')) +
  '; return {VoiceHoldFeedback, VOICE_MIC_HOLD_MS, applyVoiceRecordingAction}')()
const methods = ['voiceRecording', 'voiceProcessing', 'finishVoicePointer', 'handleVoicePointer',
  'collapsedLabel', 'startCollapsedHold', 'collapsedTouch', 'activateCollapsedInput', 'voiceCoversInput',
  'readVoiceMotionPreference', 'applyVoiceAction', 'voiceFeedback', 'hasVoice', 'shownVoicePhase', 'startVoice', 'stopVoice', 'cancelVoice']
const body = methods.map(name => {
  const start = source.indexOf('  private ' + name + '(')
  assert.notEqual(start, -1)
  const firstLine = source.slice(start, source.indexOf('\n', start))
  return firstLine.endsWith(' }') ? firstLine : source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const TouchType = { Down: 0, Move: 1, Up: 2, Cancel: 3 }
const VoicePhase = { Listening: 'listening', Preparing: 'preparing', Idle: 'idle' }
const Composer = Function('TouchType', 'VoicePhase', '$r', 'accessibility', 'VOICE_MIC_HOLD_MS', 'applyVoiceRecordingAction', stripTypeScriptTypes('class Composer {' + body + '}') +
  '; return Composer')(TouchType, VoicePhase, id => ({id}), {isAnimationReduceEnabledSync: () => false}, VOICE_MIC_HOLD_MS, applyVoiceRecordingAction)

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
  function mic(type, y = 100) {
    composer.handleVoicePointer({type, changedTouches: [{id: 0, displayX: 0, displayY: y}]})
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
for (const [label, y, moves, expected] of [
  ['release inserts', 100, [], ['stop']],
  ['upward release cancels', 56, [], ['haptic', 'cancel']],
  ['sliding back restores insert', 57, [40, 41, 57], ['haptic', 'haptic', 'stop']],
]) {
  test(label, () => {
    const {composer, touch, events} = setup()
    composer.startCollapsedHold()
    composer.voicePhase = VoicePhase.Listening
    touch(TouchType.Up, 0, 100, 1)
    for (const move of moves) touch(TouchType.Move, 210, move)
    touch(TouchType.Up, 280, y)
    touch(TouchType.Up, 280, y)
    composer.activateCollapsedInput()
    assert.deepEqual(events, ['start', ...expected])
  })
}

test('system cancellation discards the hold', () => {
  const {composer, events, touch} = setup()
  composer.startCollapsedHold()
  touch(TouchType.Cancel)
  assert.deepEqual(events, ['start', 'cancel'])
})

for (const [action, outcome] of [['finish', 'stop'], ['send', 'send'], ['cancel', 'cancel']]) {
  test('mic tap leaves recording active until ' + action, (t) => {
    let clock = 1000
    t.mock.method(Date, 'now', () => clock)
    const {composer, events, mic} = setup()
    mic(TouchType.Down)
    composer.voicePhase = VoicePhase.Listening
    clock += 100
    mic(TouchType.Up)
    assert.deepEqual(events, ['start'])
    composer.applyVoiceAction(action)
    assert.deepEqual(events, ['start', outcome])
  })
}

test('held microphone uses the same upward threshold and cannot send', (t) => {
  let clock = 1000
  t.mock.method(Date, 'now', () => clock)
  for (const [y, expected] of [[57, ['stop']], [56, ['haptic', 'cancel']]]) {
    const {composer, events, mic} = setup()
    mic(TouchType.Down)
    composer.voicePhase = VoicePhase.Listening
    clock += 400
    mic(TouchType.Up, y)
    assert.deepEqual(events, ['start', ...expected])
  }
})
