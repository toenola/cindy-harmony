import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const read = name => readFileSync(new URL(`../entry/src/main/ets/${name}.ets`, import.meta.url), 'utf8')
const members = (source, names) => names.map(name => {
  const found = source.match(new RegExp(`^  (?:private )?(?:async )?${name}\\((?:.* }$|[\\s\\S]*?^  }$)`, 'm'))
  assert.ok(found, name)
  return found[0]
}).join('\n')
const create = (body, scope = {}) => Function(...Object.keys(scope),
  stripTypeScriptTypes(`class View {${body}}`) + '\nreturn new View()')(...Object.values(scope))

const SliderChangeMode = { Begin: 0, Moving: 1, End: 2, Click: 3 }
function slider(onCommit) {
  const view = create(members(read('components/settings/SettingsSliderRow'), ['showSaved', 'show', 'commit', 'slide']),
    { SliderChangeMode })
  const previews = []
  const commits = []
  Object.assign(view, { savedIndex: 2, shownIndex: 2, committing: false, onPreview: index => previews.push(index),
    onCommit: async index => { commits.push(index); return onCommit(index, view) } })
  return { view, previews, commits }
}

test('dragging the reading size only previews it and releasing saves the final step once', async () => {
  const { view, previews, commits } = slider(async (index, row) => { await null; row.savedIndex = index; return true })
  view.slide(2, SliderChangeMode.Begin)
  view.slide(3, SliderChangeMode.Moving)
  view.slide(4, SliderChangeMode.Moving)
  assert.deepEqual(commits, [])
  view.slide(4, SliderChangeMode.Click)
  view.slide(4, SliderChangeMode.End)
  await new Promise(setImmediate)
  assert.deepEqual(previews, [3, 4])
  assert.deepEqual(commits, [4])
  assert.equal(view.shownIndex, 4)
})

test('a reading size that cannot be saved returns the slider and the preview to the saved step', async () => {
  const { view, previews } = slider(async () => false)
  view.slide(0, SliderChangeMode.End)
  await new Promise(setImmediate)
  assert.equal(view.shownIndex, 2)
  assert.deepEqual(previews, [0, 2])
})

function languageNames(LANGUAGES) {
  const source = read('core/settings/LanguageNames').replace(/^import .*$/gm, '').replace(/^export /gm, '')
  return Function('LANGUAGES', '$r', stripTypeScriptTypes(source) + '\nreturn { LANGUAGE_NAMES, languageIndex }')(LANGUAGES, key => key)
}

test('the general page names the chosen language, including both classical scripts, and opens appearance', () => {
  const source = read('core/settings/AppAppearance')
  const names = languageNames(Function('return ' + source.match(/LANGUAGES: string\[\] = (\[.*\]);/)[1])())
  const row = read('pages/SettingsPage').match(/SettingsRow\(\{ label: \$r\('app\.string\.settings_audit_language'\)[\s\S]*?\}\)\n/)[0]
  const opened = []
  const shown = language => Function('SettingsRow', '$r', 'AppAppearance', 'LANGUAGE_NAMES', 'languageIndex',
    'return ' + stripTypeScriptTypes('(' + row.trim() + ')')).call({ openCategory: category => opened.push(category) }, props => props, key => key,
    { instance: { language } }, names.LANGUAGE_NAMES, names.languageIndex)
  assert.deepEqual(['system', 'en', 'zh-TW', 'zh-Hans-x-lzh', 'zh-Hant-x-lzh'].map(language => shown(language).value),
    ['system', 'en', 'zh_TW', 'classical', 'classical'].map(name => 'app.string.display_lang_' + name))
  shown('en').onRowClick()
  assert.deepEqual(opened, ['appearance'])
})

for (const file of ['components/settings/AppearanceSettings', 'components/VoiceSettingsGroup']) {
  test(file + ' keeps its main page mounted but out of reach while a sub-list is open', () => {
    const build = read(file).match(/^  build\(\) \{[\s\S]*?^  \}/m)[0]
    const [main, subpage] = build.split("if (this.page !== 'main') {")
    assert.equal(main.match(/SettingsScaffold\(/g).length, 1)
    assert.equal(subpage.match(/SettingsScaffold\(/g).length, 1)
    const state = (attribute, page) => Function('Visibility', 'return ' + main.match(new RegExp(`\\.${attribute}\\((.*)\\)`))[1])
      .call({ page }, { Visible: 'visible', Hidden: 'hidden' })
    assert.deepEqual(['main', 'language'].map(page => state('visibility', page)), ['visible', 'hidden'])
    assert.deepEqual(['main', 'language'].map(page => state('accessibilityLevel', page)), ['auto', 'no-hide-descendants'])
  })
}

test('appearance options list the same languages and reply styles that can be saved', () => {
  const settings = read('core/settings/AppAppearance')
  const source = read('core/settings/LanguageNames') + read('components/settings/AppearanceSettings')
  const saved = name => Function('return ' + settings.match(new RegExp(`${name}: string\\[\\] = (\\[[\\s\\S]*?\\])`))[1])()
  const shown = name => [...source.match(new RegExp(`${name}: Resource\\[\\] = \\[([\\s\\S]*?)\\];`))[1]
    .matchAll(/app\.string\.(\w+)/g)].map(match => match[1])
  assert.deepEqual(shown('LANGUAGE_NAMES'), saved('LANGUAGES').map(id => 'display_lang_' + id.replaceAll('-', '_')))
  assert.deepEqual(shown('STYLE_NAMES'), saved('STYLES').map(id => 'display_style_' + id.replaceAll('-', '_')))
})

test('appearance sub-lists save the picked option and back returns to the appearance page first', async () => {
  const changes = []
  const instance = { theme: 0, language: 'system', style: 'prose', change: async (key, value) => {
    changes.push([key, value])
    instance[key === 'classical' ? 'style' : key] = value
  } }
  const view = create(members(read('components/settings/AppearanceSettings'),
    ['closeSubpage', 'choose', 'pickLanguage', 'subpageIndex', 'pickOption']), {
    AppAppearance: { instance }, languageIndex: languageNames(['system', 'en', 'classical']).languageIndex,
    LANGUAGES: ['system', 'en', 'classical'], STYLES: ['prose', 'plain'],
    SCRIPT_TAGS: ['zh-Hans-x-lzh', 'zh-Hant-x-lzh'] })
  Object.assign(view, { page: 'language', language: 'system', styleId: 'prose', effectiveLanguage: 'zh-TW' })
  view.pickOption(0)
  view.pickOption(2)
  await new Promise(setImmediate)
  view.pickOption(2)
  view.page = 'script'
  view.pickOption(0)
  await new Promise(setImmediate)
  view.page = 'style'
  view.pickOption(1)
  await new Promise(setImmediate)
  assert.deepEqual(changes, [['language', 'zh-Hant-x-lzh'], ['language', 'zh-Hans-x-lzh'], ['classical', 'plain']])
  assert.equal(view.closeSubpage(), true)
  assert.equal(view.page, 'main')
  assert.equal(view.closeSubpage(), false)
})
