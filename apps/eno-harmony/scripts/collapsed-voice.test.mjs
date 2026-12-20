import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import assert from 'node:assert/strict'
import test from 'node:test'

const source = readFileSync(new URL('../entry/src/main/ets/components/ConversationComposer.ets', import.meta.url), 'utf8')
const VoicePhase = { Listening: 'listening', Preparing: 'preparing', Idle: 'idle', Cancelled: 'cancelled', Error: 'error', Refining: 'refining' }
const feedback = readFileSync(new URL('../entry/src/main/ets/components/VoiceHoldFeedback.ets', import.meta.url), 'utf8')
const {VoiceHoldFeedback, VOICE_MIC_HOLD_MS, applyVoiceRecordingAction, voicePointerExpired, voiceComposerPresentation, VoicePressClick} = Function('VoicePhase',
  stripTypeScriptTypes(feedback.replace(/^import .*\n/gm, '').replace(/^export /gm, '')) +
  '; return {VoiceHoldFeedback, VOICE_MIC_HOLD_MS, applyVoiceRecordingAction, voicePointerExpired, voiceComposerPresentation, VoicePressClick}')(VoicePhase)
const methods = ['voiceRecording', 'voiceProcessing', 'finishVoicePointer', 'handleVoicePointer',
  'collapsedLabel', 'startCollapsedHold', 'collapsedTouch', 'activateCollapsedInput', 'activateMicrophone', 'voiceCoversInput', 'voicePresentation',
  'resetVoicePointer', 'resetExpiredVoicePointer', 'onVoiceFeedbackPhase', 'endCueAllowed', 'shownVoiceElapsed',
  'readVoiceMotionPreference', 'applyVoiceAction', 'voiceFeedback', 'hasVoice', 'shownVoicePhase', 'startVoice', 'stopVoice', 'cancelVoice']
const body = methods.map(name => {
  const start = source.indexOf('  private ' + name + '(')
  assert.notEqual(start, -1)
  const firstLine = source.slice(start, source.indexOf('\n', start))
  return firstLine.endsWith(' }') ? firstLine : source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const TouchType = { Down: 0, Move: 1, Up: 2, Cancel: 3 }
const Composer = Function('TouchType', 'VoicePhase', '$r', 'accessibility', 'VOICE_MIC_HOLD_MS', 'applyVoiceRecordingAction', 'voicePointerExpired', 'voiceComposerPresentation', stripTypeScriptTypes('class Composer {' + body + '}') +
  '; return Composer')(TouchType, VoicePhase, id => ({id}), {isAnimationReduceEnabledSync: () => false}, VOICE_MIC_HOLD_MS, applyVoiceRecordingAction, voicePointerExpired, voiceComposerPresentation)

function setup(available = true) {
  const composer = new Composer()
  const events = []
  const feedbackPort = {targetEntered: () => events.push('haptic')}
  Object.assign(composer, {voiceAvailable: available, composerEnabled: true, voicePhase: 'idle', input: '',
    placeholder: '输入远程消息', microphoneClick: new VoicePressClick(), collapsedInputClick: new VoicePressClick(), expanded: () => false,
    voiceHoldFeedback: new VoiceHoldFeedback(), voiceFeedbackPort: feedbackPort,
    voiceFeedbackTiming: {update: () => {}},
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
    composer.activateCollapsedInput(true)
    assert.deepEqual(events, ['edit'])
  }
})
for (const [label, y, moves, expected] of [
  ['release inserts', 100, [], ['stop']],
  ['upward release cancels', 56, [], ['cancel']],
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
    composer.activateCollapsedInput(true)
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
  for (const [y, expected] of [[57, ['stop']], [56, ['cancel']]]) {
    const {composer, events, mic} = setup()
    mic(TouchType.Down)
    composer.voicePhase = VoicePhase.Listening
    clock += 400
    mic(TouchType.Up, y)
    assert.deepEqual(events, ['start', ...expected])
  }
})

test('terminal phase drops the missing Cancel and the next mic tap offers hands-free actions', (t) => {
  let clock = 1000
  t.mock.method(Date, 'now', () => clock)
  const {composer, touch, mic, events} = setup()
  composer.startCollapsedHold()
  composer.voicePhase = VoicePhase.Listening
  touch(TouchType.Move, 70, 55)
  clock += 600
  composer.voicePhase = VoicePhase.Cancelled
  composer.onVoiceFeedbackPhase()
  assert.equal(composer.voicePointerActive, false)
  assert.equal(composer.voiceCancelArmed, false)
  assert.equal(composer.collapsedHeld, false)
  mic(TouchType.Down)
  composer.voicePhase = VoicePhase.Listening
  clock += 100
  mic(TouchType.Up)
  assert.equal(composer.voicePointerActive, false)
  composer.applyVoiceAction('send')
  assert.deepEqual(events, ['start', 'haptic', 'start', 'send'])
})

test('next collapsed press recovers a terminal phase that arrived before the hold interval', (t) => {
  let clock = 1000
  t.mock.method(Date, 'now', () => clock)
  const {composer, touch, events} = setup()
  composer.startCollapsedHold()
  clock += 100
  composer.voicePhase = VoicePhase.Error
  composer.onVoiceFeedbackPhase()
  assert.equal(composer.voicePointerActive, true)
  clock += 500
  touch(TouchType.Down, 50, 100, 2)
  composer.startCollapsedHold()
  composer.voicePhase = VoicePhase.Listening
  touch(TouchType.Up, 50, 100, 2)
  assert.deepEqual(events, ['start', 'start', 'stop'])
})

test('full-screen recording switches the toolbar only and refinement uncovers either editor', () => {
  const {composer, mic, events} = setup()
  composer.fullScreen = true
  mic(TouchType.Down)
  composer.voicePhase = VoicePhase.Listening
  assert.equal(composer.voicePresentation(), 'recordingToolbar')
  assert.equal(composer.voiceCoversInput(), false)
  assert.deepEqual(events, ['start'])
  composer.fullScreen = false
  assert.equal(composer.voicePresentation(), 'recordingCapsule')
  assert.equal(composer.voiceCoversInput(), true)
  composer.voicePhase = VoicePhase.Refining
  for (const fullScreen of [false, true]) {
    composer.fullScreen = fullScreen
    assert.equal(composer.voicePresentation(), 'refiningHint')
    assert.equal(composer.voiceCoversInput(), false)
  }
})

test('late release after recording ends never restarts the microphone or expands the editor', (t) => {
  let clock = 1000
  t.mock.method(Date, 'now', () => clock)
  for (const phase of [VoicePhase.Error, VoicePhase.Cancelled]) {
    for (const collapsed of [false, true]) {
      const {composer, touch, mic, events} = setup()
      if (collapsed) composer.startCollapsedHold()
      else mic(TouchType.Down)
      clock += 600
      composer.voicePhase = phase
      composer.onVoiceFeedbackPhase()
      assert.equal(composer.voicePointerActive, false)
      clock += 5000
      if (collapsed) {
        touch(TouchType.Up)
        composer.activateCollapsedInput(true)
        assert.deepEqual(events, ['start'])
        touch(TouchType.Down)
        touch(TouchType.Up)
        composer.activateCollapsedInput(true)
        assert.deepEqual(events, ['start', 'edit'])
      } else {
        mic(TouchType.Up)
        composer.activateMicrophone(true)
        assert.deepEqual(events, ['start'])
        mic(TouchType.Down)
        composer.voicePhase = VoicePhase.Listening
        mic(TouchType.Up)
        composer.activateMicrophone(true)
        assert.deepEqual(events, ['start', 'start'])
      }
    }
  }
})

test('refinement keeps microphone activation from starting another run', () => {
  const {composer, mic, events} = setup()
  composer.voicePhase = VoicePhase.Refining
  mic(TouchType.Down)
  mic(TouchType.Up)
  composer.activateMicrophone(true)
  composer.activateMicrophone(false)
  assert.deepEqual(events, [])
})
