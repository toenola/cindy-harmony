// Exercise the timeline callback with unchanged visible indices and no visibility events.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
const source = name => readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
const timeline = source('components/chat/ChatTimeline')
const store = source('core/chat/ChatStore')
const resume = store.slice(store.indexOf('  resumeRoomReading('), store.indexOf('  async markRead('))
const callback = timeline.slice(timeline.indexOf('.onWillScroll('), timeline.indexOf(".width('100%').height('100%').backgroundColor($r('app.color.bg_page'))"))
const Pane = Function('ScrollSource', stripTypeScriptTypes('class Pane { ' + resume + ' bind() { this' + callback + ' } }') + ';return Pane')({ DRAG: 0, SCROLL_BAR: 4, OTHER_USER_INPUT: 3, SCROLLER: 6 })
test('only the first user drag after location rechecks an unchanged bottom viewport', () => {
  const calls = []
  const pane = Object.assign(new Pane(), { locatedTail: '30', visible: new Set(['mention', 'tail']),
    first: 1, end: 2, messages: [{}, {}, {}], onWillScroll(fn) { this.scroll = fn },
    onUserScroll() { return this.resumeRoomReading() }, onViewport(...args) { calls.push(args) } })
  pane.bind()
  pane.scroll(1, 0, 6)
  assert.equal(pane.locatedTail, '30')
  for (let frame = 0; frame < 6; frame++) pane.scroll(1, 0, 0)
  assert.deepEqual(calls, [[['mention', 'tail'], true, 1]])
  pane.locatedTail = '30'; pane.end = 1; pane.scroll(1, 0, 4)
  assert.equal(pane.locatedTail, '')
  assert.equal(calls.length, 1)
})
