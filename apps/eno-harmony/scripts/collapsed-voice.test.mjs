import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import assert from 'node:assert/strict'
import test from 'node:test'

const source = file => readFileSync(new URL('../entry/src/main/ets/' + file, import.meta.url), 'utf8')
const methods = (code, names) => names.map(name => {
  const start = code.indexOf('  private ' + name + '(')
  assert.notEqual(start, -1, name)
  const firstLine = code.slice(start, code.indexOf('\n', start))
  return firstLine.endsWith(' }') ? firstLine : code.slice(start, code.indexOf('\n  }', start) + 4)
}).join('\n')
const VoicePhase = Object.fromEntries(['Idle', 'Preparing', 'Listening', 'Stopping', 'Transcribing', 'Refining', 'Done', 'Error', 'Cancelled']
  .map(value => [value, value.toLowerCase()]))
const clean = code => code.replace(/^import .*\n/gm, '').replace(/^export /gm, '')
const load = (code, output, deps) => Function(...Object.keys(deps), stripTypeScriptTypes(code) + '\nreturn ' + output)(...Object.values(deps))
const core = load(clean(source('core/voice/VoicePageRun.ets')),
  '{ toggleVoiceRecording, voiceIsRecording, voiceIsProcessing }', { VoicePhase })
const sizing = load(clean(source('pages/TaskScrollState.ets').slice(
  source('pages/TaskScrollState.ets').indexOf('export function composerEditorExpanded'),
  source('pages/TaskScrollState.ets').indexOf('export function latestTurnReplyIndex'))),
'{ composerEditorExpanded, composerEditorViewport, composerEditingBodyLimit, composerBodyMinimum }', {})
const Composer = load('class Composer {' + methods(source('components/ConversationComposer.ets'), [
  'hasVoice', 'shownVoicePhase', 'shownVoicePreview', 'editorText', 'interruptVoiceForEdit', 'applyEditorChange',
  'collapsedLabel', 'activateMicrophone', 'startVoice', 'stopVoice', 'voiceRecording', 'voiceProcessing', 'submitInput',
  'expanded', 'hasEditorAttachments', 'editorBottomInset', 'editorChrome', 'editorSpaceWithoutAttachments', 'attachmentLimit', 'editingBodyLimit',
  'beginEditorDrag', 'updateEditorDrag', 'endEditorDrag'
]) + '}', 'Composer', { VoicePhase, ...core, ...sizing, UI_SPACE_TIGHT: 4, UI_TOUCH_TARGET_MIN: 44 })

function setup() {
  const events = []
  const composer = Object.assign(new Composer(), {
    voiceAvailable: true, voicePhase: VoicePhase.Idle, input: '', placeholder: '输入远程消息',
    composerEnabled: true, editorViewportHeight: 600, images: [], files: [], atoms: [], editorDragHeight: 0,
    floatingGlass: true, floatingBottomInset: 16, editorInset: 8, editorBorder: 1, editorGap: 6, grabberExtent: 14, statusExtent: 0,
    onVoiceStart() { this.surfaceExpanded = true; events.push('start') },
    onVoiceStop(send) { events.push(send ? 'schedule send' : 'stop') },
    onInterruptVoice(preserve) { events.push(preserve ? 'preserve' : 'retire') },
    onSend() { events.push('send') },
    onInputChange(value) { events.push(value) },
  })
  return { composer, events }
}

test('the collapsed field uses its placeholder and a microphone tap expands without focusing the keyboard', () => {
  const { composer, events } = setup()
  assert.equal(composer.collapsedLabel(), composer.placeholder)
  assert.equal(!!composer.expanded(), false)
  composer.activateMicrophone()
  assert.equal(composer.expanded(), true)
  assert.equal(composer.focused, undefined)
  assert.deepEqual(events, ['start'])
})

for (const phase of [VoicePhase.Preparing, VoicePhase.Listening]) {
  test('a second microphone tap stops from ' + phase + ' without hiding the editor', () => {
    const { composer, events } = setup()
    composer.activateMicrophone()
    composer.voicePhase = phase
    composer.activateMicrophone()
    assert.deepEqual(events, ['start', 'stop'])
    assert.equal(composer.expanded(), true)
  })
}

test('an active send waits for the run while an idle send follows the ordinary entry', () => {
  const { composer, events } = setup()
  for (const phase of [VoicePhase.Listening, VoicePhase.Transcribing, VoicePhase.Refining]) {
    composer.voicePhase = phase
    composer.submitInput()
  }
  composer.voicePhase = VoicePhase.Done
  composer.submitInput()
  assert.deepEqual(events, ['schedule send', 'schedule send', 'schedule send', 'send'])
})

test('a programmatic preview echo is ignored while an actual edit ends the run before committing', () => {
  const { composer, events } = setup()
  composer.input = 'left right'
  composer.voicePhase = VoicePhase.Listening
  composer.voicePreview = { text: 'left words right', caret: 10 }
  assert.equal(composer.editorText(), 'left words right')
  composer.applyEditorChange('left words right')
  assert.deepEqual(events, [])
  composer.applyEditorChange('left edited right')
  assert.deepEqual(events, ['retire', 'left edited right'])
})

test('refinement cannot start another recording and the next terminal-state tap can', () => {
  const { composer, events } = setup()
  for (const phase of [VoicePhase.Stopping, VoicePhase.Transcribing, VoicePhase.Refining]) {
    composer.voicePhase = phase
    composer.activateMicrophone()
  }
  assert.deepEqual(events, [])
  for (const phase of [VoicePhase.Error, VoicePhase.Cancelled, VoicePhase.Done]) {
    composer.voicePhase = phase
    composer.activateMicrophone()
  }
  assert.deepEqual(events, ['start', 'start', 'start'])
})

test('full-screen stays expanded and an active embedded editor continues to show the same text', () => {
  const { composer } = setup()
  composer.voicePhase = VoicePhase.Listening
  composer.voicePreview = { text: 'visible', caret: 7 }
  for (const fullScreen of [true, false]) {
    composer.fullScreen = fullScreen
    assert.equal(composer.expanded(), true)
    assert.equal(composer.editorText(), 'visible')
  }
})

test('editor clamps intrinsic text demand at the measured ceiling, then shrinks to the drag minimum', () => {
  const { composer } = setup()
  composer.editorViewportHeight = sizing.composerEditorViewport(20, 500, 80, 20)
  composer.statusExtent = 30
  composer.measuredEditorHeight = 80
  composer.surfaceExpanded = true
  composer.beginEditorDrag()
  composer.updateEditorDrag(-30)
  composer.endEditorDrag(false)
  assert.equal(composer.editorDragHeight, 110)
  const heightForDemand = demand => {
    const limit = composer.editingBodyLimit()
    return Math.min(limit, Math.max(sizing.composerBodyMinimum(limit, composer.editorDragHeight), demand))
  }
  assert.deepEqual([heightForDemand(52), heightForDemand(158), heightForDemand(550), heightForDemand(52)], [110, 158, 260, 110])
  composer.editorViewportHeight = sizing.composerEditorViewport(20, 280, 80, 20)
  assert.equal(heightForDemand(550), 40)
  assert.equal(composer.editorDragHeight, 110)
  composer.editorViewportHeight = sizing.composerEditorViewport(20, 500, 80, 20)
  composer.images = [{}]
  composer.attachmentExtent = 70
  assert.equal(heightForDemand(550), 184)
  composer.attachmentExtent = 500
  assert.equal(heightForDemand(550), 110)
})

test('the shared microphone pulses only in capture phases when system motion is allowed', () => {
  const timers = new Map()
  let reduced = false, next = 0
  const Microphone = load('class Microphone {' +
    methods(source('components/DictationMicrophone.ets'), ['updatePulse']) + '}', 'Microphone', {
    VoicePhase, ...core, accessibility: { isAnimationReduceEnabledSync: () => reduced },
    setInterval: fn => { timers.set(++next, fn); return next },
    clearInterval: id => timers.delete(id),
  })
  const microphone = new Microphone()
  for (const phase of [VoicePhase.Preparing, VoicePhase.Listening]) {
    microphone.phase = phase
    microphone.updatePulse()
    assert.equal(microphone.bright, true)
    assert.equal(timers.size, 1)
    timers.values().next().value()
    assert.equal(microphone.bright, false)
  }
  reduced = true
  microphone.updatePulse()
  assert.equal(microphone.bright, true)
  assert.equal(timers.size, 0)
  reduced = false
  microphone.phase = VoicePhase.Refining
  microphone.updatePulse()
  assert.equal(timers.size, 0)
})
