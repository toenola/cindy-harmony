import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8')
const method = (code, name) => {
  const found = code.match(new RegExp('^  private ' + name + '\\((?:[^\\n]*\\}$|[\\s\\S]*?^  \\})', 'm'))
  assert.ok(found, name)
  return found[0]
}
const constant = (path, name) => Number(read(path).match(new RegExp('const ' + name + ' = (\\d+(?:\\.\\d+)?);'))[1])
const build = (path, names, deps) => {
  const code = read(path)
  return Function(...Object.keys(deps), stripTypeScriptTypes('class View {' + names.map(name => method(code, name)).join('\n') + '}') +
    '\nreturn new View()')(...Object.values(deps))
}
const scroll = read('pages/TaskScrollState.ets')
const sizing = Function(stripTypeScriptTypes(scroll.slice(scroll.indexOf('export function composerEditingBodyLimit'),
  scroll.indexOf('export function latestTurnReplyIndex')).replace(/^export /gm, '')) +
  '\nreturn { composerEditingBodyLimit, composerEditorViewport, composerBodyMinimum }')()
const TOUCH = constant('components/UiKit.ets', 'UI_TOUCH_TARGET_MIN')
const GAP = constant('components/UiKit.ets', 'UI_SPACE_INLINE')
const PICKER = constant('components/common/UiSurfaceTokens.ets', 'GROUP_MENTION_PICKER_HEIGHT')
const COMPOSER = 'components/ConversationComposer.ets'
const QUOTE_ROW = TOUCH
const PENDING_ROW = TOUCH + 2 * GAP
const SLOWMODE_ROW = 36
const HEADER_BOTTOM = 90
const LANDSCAPE_KEYBOARD = 369
const PORTRAIT_KEYBOARD = 620

function arrange(page, { bottom, accessories = 0, quoteId = '', pending = [], options = 5, demand = 0, status = 0, fontScale = 1 }) {
  const source = read('pages/chat/' + page + '.ets')
  const expression = name => Function(...['UI_SPACE_INLINE'], 'return function () { return ' +
    source.match(new RegExp('ChatMentionPicker\\(\\{[\\s\\S]*?' + name + ': ([^\\n]+),\\n'))[1] + ' }')(GAP)
  const host = { quoteId, fullScreenInput: false, roomPending: () => pending, dockViewport: 0, editorMinimum: 0, paneHeight: 0 }
  const reports = []
  const scaffold = Object.assign(build('components/ConversationScaffold.ets', ['emitEditorViewport'], sizing), {
    bodyTop: 0, bodyBottom: bottom, headerBottom: HEADER_BOTTOM, accessoriesExtent: accessories, candidatesExtent: 0,
    onDockViewportHeight: height => { reports.push(height); host.dockViewport = height },
    onEditorViewportHeight: height => { host.paneHeight = height },
  })
  const composer = Object.assign(build(COMPOSER, ['editorBottomInset', 'editorChrome', 'reportMinimumHeight',
    'editorSpaceWithoutAttachments', 'hasEditorAttachments', 'attachmentLimit', 'editingBodyLimit'], { ...sizing,
    UI_TOUCH_TARGET_MIN: TOUCH, UI_SPACE_TIGHT: 4, UI_FONT_BODY: '16fp', getSystemFontSizeScale: () => fontScale,
    COMPOSER_BODY_PADDING: constant(COMPOSER, 'COMPOSER_BODY_PADDING'),
    COMPOSER_BODY_LINE_RATIO: constant(COMPOSER, 'COMPOSER_BODY_LINE_RATIO') }), {
    floatingGlass: true, floatingBottomInset: 0, grabberExtent: 14, editorGap: 6, editorInset: 8, editorBorder: 1,
    statusExtent: status, editorDragHeight: 0, attachmentExtent: 0, images: [], files: [], atoms: [],
    onMinimumHeight: height => { host.editorMinimum = height },
  })
  const picker = Object.assign(build('components/chat/ChatMentionPicker.ets', ['gap', 'listHeight', 'strip'],
    { GROUP_MENTION_PICKER_HEIGHT: PICKER, UI_TOUCH_TARGET_MIN: TOUCH }), { options: Array(options).fill({}) })
  composer.reportMinimumHeight()
  scaffold.emitEditorViewport()
  const settle = () => {
    picker.topGap = expression('topGap').call(host)
    picker.availableHeight = expression('availableHeight').call(host)
    const list = Math.min(picker.strip() ? TOUCH : options * TOUCH, picker.listHeight())
    scaffold.candidatesExtent = list + picker.gap()
    scaffold.emitEditorViewport()
    composer.editorViewportHeight = host.paneHeight
    const limit = composer.editingBodyLimit()
    const body = Math.min(limit, Math.max(sizing.composerBodyMinimum(limit, 0), demand))
    return { list, body, strip: picker.strip(), limit: picker.listHeight(),
      dock: accessories + scaffold.candidatesExtent + composer.editorBottomInset() + composer.editorChrome() + body }
  }
  const first = settle()
  assert.deepEqual(settle(), first)
  assert.equal(new Set(reports).size, 1)
  return { ...first, space: bottom - HEADER_BOTTOM }
}

for (const page of ['ChatWorkspace', 'ChatResourceWorkspace']) {
  test(page + ' keeps a full input line and the toolbar while mentioning above a landscape keyboard', () => {
    const view = arrange(page, { bottom: LANDSCAPE_KEYBOARD })
    assert.ok(view.body >= 52)
    assert.ok(view.dock <= view.space)
    assert.equal(view.strip, false)
    assert.ok(view.list >= 2 * TOUCH && view.list < 5 * TOUCH)
  })

  test(page + ' keeps the full picker height when a portrait screen has room for it', () => {
    const view = arrange(page, { bottom: PORTRAIT_KEYBOARD, options: 8, demand: 400 })
    assert.equal(view.list, PICKER)
    assert.equal(view.strip, false)
    assert.equal(view.dock, view.space)
    const filtered = arrange(page, { bottom: PORTRAIT_KEYBOARD, options: 1, demand: 400 })
    assert.equal(filtered.limit, view.limit)
    assert.equal(filtered.body, view.body + PICKER - TOUCH)
  })

  test(page + ' shares the landscape space with a quote, a failed message or a slow mode notice', () => {
    for (const [name, input] of Object.entries({
      quote: { accessories: QUOTE_ROW, quoteId: 'quoted' },
      pending: { accessories: PENDING_ROW + (page === 'ChatResourceWorkspace' ? GAP : 0), pending: [{}] },
      slowmode: { accessories: SLOWMODE_ROW + GAP },
    })) {
      const view = arrange(page, { bottom: LANDSCAPE_KEYBOARD, ...input })
      assert.ok(view.body >= 52, name)
      assert.ok(view.dock <= view.space, name)
      assert.ok(view.list >= TOUCH, name)
      assert.equal(view.strip, view.limit < 2 * TOUCH, name)
    }
    assert.equal(arrange(page, { bottom: LANDSCAPE_KEYBOARD, accessories: QUOTE_ROW, quoteId: 'quoted' }).strip, true)
    assert.equal(arrange(page, { bottom: LANDSCAPE_KEYBOARD, accessories: QUOTE_ROW, quoteId: 'quoted', options: 1 }).strip, false)
  })

  test(page + ' gives up picker space before the input when notices or large text use the rest', () => {
    const crowded = arrange(page, { bottom: LANDSCAPE_KEYBOARD, quoteId: 'quoted', accessories: 126 })
    assert.ok(crowded.body >= 52)
    assert.ok(crowded.dock <= crowded.space)
    const voice = arrange(page, { bottom: LANDSCAPE_KEYBOARD, status: 20 })
    assert.ok(voice.body >= 52 && voice.dock <= voice.space)
    const large = arrange(page, { bottom: LANDSCAPE_KEYBOARD, fontScale: 3.2, demand: 88 })
    assert.ok(large.body >= 88 && large.dock <= large.space)
  })
}
