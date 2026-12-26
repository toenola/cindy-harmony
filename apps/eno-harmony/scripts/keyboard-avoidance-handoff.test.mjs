import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8')
const KeyboardAvoidMode = { OFFSET: 'offset', NONE: 'none' }
const owner = read('components/common/ManualKeyboardAvoidance.ets').replace(/^import .*\n/gm, '').replace('export ', '')

function method(source, name) {
  const start = source.search(new RegExp(`^  (?:private )?${name}\\(`, 'm'))
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}

function harness() {
  const ui = { mode: KeyboardAvoidMode.OFFSET, setKeyboardAvoidMode(mode) { this.mode = mode } }
  const quiet = () => new Proxy(function () {}, {
    get: (_, key) => key === Symbol.toPrimitive ? () => 0 : key === Symbol.iterator ? [][Symbol.iterator] : quiet(),
    apply: () => undefined,
  })
  const globals = { KeyboardAvoidMode, AppServices: { instance: quiet() }, router: { getParams: () => ({}) },
    recordOrEmpty: value => value, readStr: () => '', clearTimeout() {}, clearInterval() {} }
  const sources = {
    list: [read('pages/TaskListPage.ets'), ['updateKeyboardAvoidance', 'aboutToDisappear']],
    task: [read('pages/TaskPage.ets').split('\nstruct TaskPage {')[1], ['aboutToAppear', 'aboutToDisappear']],
    editor: [read('pages/NewSessionPage.ets').split('\nstruct NewSessionPage {')[1], ['aboutToAppear', 'aboutToDisappear']],
  }
  const body = Object.entries(sources).map(([name, [source, names]]) =>
    `class ${name} {${names.map(item => method(source, item)).join('\n')}}`).join('\n')
  const pages = Function(...Object.keys(globals), stripTypeScriptTypes(owner + body)
    + ';return { list, task, editor, ManualKeyboardAvoidance }')(...Object.values(globals))
  const open = name => new Proxy(Object.assign(new pages[name](), {
    getUIContext: () => ui, keyboardAvoidance: new pages.ManualKeyboardAvoidance(), unsubs: [],
    manualKeyboardAvoidance: () => true, observeKeyboardHeight() {}, stopKeyboardHeightObservation() {},
  }), { get: (target, key) => key in target ? target[key] : quiet() })
  return { ui, open }
}

for (const [from, to] of [['list', 'editor'], ['editor', 'task'], ['task', 'editor']]) {
  test(`replacing the ${from} page with the ${to} page leaves one keyboard inset in either lifecycle order`, () => {
    for (const newPageFirst of [true, false]) {
      const { ui, open } = harness()
      const previous = open(from)
      if (from === 'list') previous.updateKeyboardAvoidance()
      else previous.aboutToAppear()
      const next = open(to)
      if (newPageFirst) next.aboutToAppear()
      previous.aboutToDisappear()
      if (!newPageFirst) next.aboutToAppear()
      assert.equal(ui.mode, KeyboardAvoidMode.NONE)
      next.aboutToDisappear()
      assert.equal(ui.mode, KeyboardAvoidMode.OFFSET)
    }
  })
}
