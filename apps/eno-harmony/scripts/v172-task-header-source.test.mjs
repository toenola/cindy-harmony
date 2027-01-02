import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const read = name => readFileSync(new URL(`../entry/src/main/ets/${name}.ets`, import.meta.url), 'utf8')
const task = readFileSync(process.env.TASK_PAGE_SOURCE ?? new URL('../entry/src/main/ets/pages/TaskPage.ets', import.meta.url), 'utf8')
const evaluate = (code, scope, result) => Function(...Object.keys(scope), stripTypeScriptTypes(code, { mode: 'transform' }) +
  `\nreturn ${result}`)(...Object.values(scope))
const tokens = { UI_TOUCH_TARGET_MIN: 44, UI_SPACE_INLINE: 8, UI_SPACE_TIGHT: 4, UI_FONT_TITLE_S: '20fp', UI_FONT_CAPTION: '12fp',
  FontWeight: { Bold: 1 }, uiFontSize: value => value }
const limits = task.match(/  private sourceLink(?:Limit|Width)\(\): number \{[\s\S]*?\n  }/)[0]
const gap = task.match(/^const SOURCE_LINK_GAP.*$/m)?.[0] ?? ''
const link = task.slice(task.indexOf('  taskCreationSourceLink() {'), task.indexOf('  private presentationSourceBadges'))
const box = link.slice(link.indexOf('.type(ButtonType.Normal)'))
const fixed = box.match(/\.width\((.+)\)\n/)?.[1]
const bounds = box.match(/\.constraintSize\((\{.+\})\)/)[1]
const labelled = link.match(/if \((this\.sourceLink\w+\(\) > UI_TOUCH_TARGET_MIN)\)/)[1]
const layout = read('pages/TaskSplitLayout')
const centered = read('pages/TaskCenteredHeader')
const spaceClass = layout.slice(layout.indexOf('export class TaskHeaderTitleSpace'), layout.indexOf('let readingVisitSequence')).replace('export ', '')
const headerBody = centered.slice(centered.indexOf('  private leadingSize'), centered.indexOf('  build()'))

let fontScale = 1
const scope = { ...tokens, getSystemFontSizeScale: () => fontScale }
const Page = evaluate(`${gap}\nclass Page { ${limits} box() { return { width: ${fixed ?? 'undefined'}, labelled: ${labelled}, ...${bounds} } } }`, scope, 'Page')
const Header = evaluate(`${spaceClass}\nclass Header { ${headerBody} }`, scope, 'Header')

function header({ bar, title, label, scale = 1, tags = 0, status = 0, pixels = 2.75 }) {
  fontScale = scale
  const snap = value => Math.ceil(value * pixels - 1e-6) / pixels
  const page = new Page()
  const titleWidth = title * scale
  Object.assign(page, { taskBarWidth: bar, narrowTaskHeader: bar < 360, sessionTitle: () => 'title', detailTaskTags: Array(tags).fill({}),
    getUIContext: () => ({ px2vp: value => value / pixels, getMeasureUtils: () => ({ measureTextSize: () => ({ width: titleWidth * pixels }) }) }) })
  const sized = page.box()
  const natural = sized.labelled ? 16 + 14 + 6 + label * 13 * scale + 6 + 14 * scale : 30
  const source = snap(sized.width ?? Math.min(sized.maxWidth, Math.max(sized.minWidth, natural)))
  const textStart = 8 + 44 + 4 + 8 + Math.max(0, (source - natural) / 2)
  const view = Object.assign(new Header(), { gap: 4, titleText: 't', statusText: status ? 's' : '' })
  const positions = [], sizes = []
  const children = [44 + 4 + source, 4 + (tags ? tags * 13 - 3 : 0) + titleWidth, 92, ...(status ? [status] : [])].map((width, index) => ({
    measure: ({ maxWidth }) => sizes[index] = { width: Math.min(snap(width), maxWidth), height: 44 }, layout: position => { positions[index] = position } }))
  view.onMeasureSize({}, children, { maxWidth: bar, maxHeight: 80, minHeight: 44 })
  view.onPlaceChildren({}, children, {})
  return { source, textStart, labelled: sized.labelled, shortened: sized.labelled && source < natural - 0.5, minHeight: sized.minHeight,
    sourceEnd: 56 + source, titleStart: positions[1].x, titleEnd: positions[1].x + sizes[1].width,
    middle: positions[1].x + sizes[1].width / 2, statusStart: positions[3]?.x, statusWidth: sizes[3]?.width }
}
const centredIn = (result, bar) => {
  assert.ok(Math.abs(result.middle - bar / 2) < 0.01, `the title is ${result.middle - bar / 2}vp off the middle`)
  assert.ok(result.sourceEnd + 4 <= result.titleStart + 0.01)
}
const besideButton = result => assert.ok(Math.abs(result.textStart - 64) < 1 / 2.75, `the source text starts at ${result.textStart}vp`)
const SHOT = { bar: 843, title: 250, label: 10 }

test('the unfolded header from the report keeps the title in the middle and the source beside the button', () => {
  const result = header(SHOT)
  centredIn(result, SHOT.bar)
  besideButton(result)
  assert.ok(Math.abs(result.source - 186) < 0.5)
  assert.equal(result.shortened, false)
  assert.equal(result.minHeight, 44)
})

test('a long source name is shortened before the title moves and never passes three tenths of the bar', () => {
  for (const [title, limit] of [[250, 234], [120, 252], [400, 158]]) {
    const result = header({ ...SHOT, title, label: 60 })
    centredIn(result, SHOT.bar)
    besideButton(result)
    assert.equal(result.shortened, true)
    assert.ok(result.source <= limit + 1 / 2.75 && result.source > limit - 4, `${result.source}vp`)
  }
})

test('only the icon stays when a few words no longer fit, then the title uses the space between the buttons', () => {
  const tight = header({ ...SHOT, title: 540 })
  assert.equal(tight.labelled, false)
  assert.equal(tight.source, 44)
  centredIn(tight, SHOT.bar)
  const long = header({ ...SHOT, title: 2000 })
  assert.equal(long.source, 44)
  assert.ok(Math.abs(long.titleStart - 104) < 0.01 && Math.abs(long.titleEnd - 739) < 0.01)
})

test('every width, title, tag count and font size leaves the title centred whenever the icon alone leaves room', () => {
  for (const bar of [320, 359, 390, 480, 605, 768, 843, 1105, 1220]) for (const scale of [1, 1.3, 1.75, 2]) for (const pixels of [2.75, 3.25])
    for (const tags of [0, 1, 4]) for (let title = 20; title < 700; title += 7.3) for (const label of [5, 10, 60]) {
      const result = header({ bar, title, label, scale, tags, pixels })
      const group = 4 + (tags ? tags * 13 - 3 : 0) + title * scale
      if ((bar - group) / 2 >= 105) centredIn(result, bar)
      assert.ok(result.source <= Math.max(44, bar * 0.3) + 0.4)
      assert.ok(result.titleStart >= result.sourceEnd + 4 - 0.01)
      if (result.labelled) assert.ok(result.source >= 16 + 14 + 12 + 14 * scale + 52 * scale - 0.01)
    }
})

test('narrow bars show only the icon, and large system text shortens the source first', () => {
  assert.equal(header({ bar: 359, title: 60, label: 10 }).labelled, false)
  const normal = header(SHOT), large = header({ ...SHOT, scale: 1.3 })
  assert.equal(normal.shortened, false)
  assert.equal(large.shortened, true)
  centredIn(large, SHOT.bar)
})

test('a status stays to the right of the title and moves neither the title nor the source', () => {
  const plain = header(SHOT), running = header({ ...SHOT, status: 60 })
  centredIn(running, SHOT.bar)
  assert.equal(running.titleStart, plain.titleStart)
  assert.equal(running.source, plain.source)
  assert.ok(Math.abs(running.statusStart - running.titleEnd - 4) < 0.01)
  assert.ok(running.statusWidth >= 60)
})
