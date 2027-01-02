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

function devicePanel(policy) {
  const source = read('components/devices/DeviceManagementPanel')
  const shells = Function('return ' + source.match(/^const SHELLS: string\[\] = (\[.*\]);$/m)[1])()
  const view = create(members(source, ['goBack', 'closeDetail', 'shellLabel', 'startLabel', 'durationLabel', 'choiceOptions',
    'choiceIndex', 'pickOption']), { SHELLS: shells, DAY_HOURS: 24, DEFAULT_WINDOW_HOURS: 2 })
  const saved = []
  Object.assign(view, { policy, target: { row: {} }, choice: '', shellIndex: 0, renaming: null, iconEditing: null, error: '',
    monitor() {}, copy: (key, count) => count === undefined ? key : key + ':' + count,
    savePolicy: async patch => { saved.push(patch) } })
  return { view, saved }
}

test('device sub-lists show every former option, mark the current one and save the same policy values', () => {
  const { view, saved } = devicePanel({ autoRelaunchOnIdle: true, autoUpdateWindow: { startHour: 3, durationHours: 5 } })
  view.choice = 'start'
  assert.equal(view.choiceOptions().length, 25)
  assert.equal(view.choiceOptions()[view.choiceIndex()], '03:00')
  view.pickOption(4)
  view.pickOption(0)
  view.pickOption(24)
  view.choice = 'duration'
  assert.equal(view.choiceOptions().length, 24)
  assert.equal(view.choiceOptions()[view.choiceIndex()], 'link162_windowHours_other:5')
  view.pickOption(0)
  assert.deepEqual(saved, [{ autoUpdateWindow: null }, { autoUpdateWindow: { startHour: 23, durationHours: 5 } },
    { autoUpdateWindow: { startHour: 3, durationHours: 1 } }])
  view.choice = 'shell'
  view.pickOption(1)
  assert.equal(view.choiceOptions()[view.choiceIndex()], 'zsh')
  assert.equal(saved.length, 3)
})

test('a first start time uses a two hour window', () => {
  const { view, saved } = devicePanel({ autoRelaunchOnIdle: true, autoUpdateWindow: null })
  view.choice = 'start'
  assert.equal(view.choiceIndex(), 0)
  view.pickOption(1)
  assert.deepEqual(saved, [{ autoUpdateWindow: { startHour: 0, durationHours: 2 } }])
})

test('back leaves a device sub-list before the device and the device before the page', () => {
  const { view } = devicePanel(undefined)
  view.choice = 'shell'
  assert.equal(view.goBack(), true)
  assert.equal(view.choice, '')
  assert.ok(view.target)
  assert.equal(view.goBack(), true)
  assert.equal(view.target, null)
  assert.equal(view.goBack(), false)
})

test('wallpaper sheet content runs under the navigation bar and keeps the bar height free at its end', () => {
  const source = read('components/common/UiPaneSheet')
  const panel = source.match(/\.translate\([^\n]*\n[\s\S]*?\.padding\(\{ bottom: (.*) \}\)/)[1]
  const body = source.match(/\.recordContent[\s\S]*?\.padding\(\{ bottom: (.*) \}\)/)[1]
  const view = create(members(source, ['bottomInset']) + `panel() { return ${panel} } body() { return ${body} }`)
  Object.assign(view, { systemBottomInset: 28, bodyUnderSystemBar: true, coversSystemBottom: () => true })
  assert.deepEqual([view.panel(), view.body()], [0, 28])
  view.bodyUnderSystemBar = false
  assert.deepEqual([view.panel(), view.body()], [28, 0])
  view.coversSystemBottom = () => false
  assert.deepEqual([view.panel(), view.body()], [0, 0])
  for (const file of ['components/WallpaperLayer', 'components/settings/WallpaperSettings']) {
    assert.match(read(file), /UiWindowPaneSheet\(\{[^\n]*bodyUnderSystemBar: true/)
  }
  assert.match(read('components/devices/DeviceManagementPanel'), /UiPaneSheet\(\{ heading: \$r\('app\.string\.v167_dev_icon_change'\), bodyUnderSystemBar: true/)
})

const sheet = Function(stripTypeScriptTypes(read('components/common/PaneSheetExtent').replaceAll('export ', '')) +
  '\nreturn { handle: PANE_SHEET_HANDLE_EXTENT, rest: paneSheetRestExtent }')()
const token = name => Number(read('components/common/UiSurfaceTokens').match(new RegExp(`${name} = (\\d+);`))[1])
const HEADING = 44
const NAVIGATION_BAR = 28
const MEASURED_PANES = [625, 634]

test('wallpaper thumbnails and their marks clear the navigation bar when the sheet opens', () => {
  const used = sheet.handle + HEADING + token('WALL_PREVIEW_HEIGHT') + 12 + token('WALL_TILE_HEIGHT') + 4 + token('IMAGE_CHOICE_MARK_SIZE')
  for (const pane of MEASURED_PANES) assert.ok(used + NAVIGATION_BAR <= sheet.rest(pane, 0, 900, false), String(pane))
})

test('the bubble colour sheet opens at the height of its content', () => {
  assert.match(read('components/auth/UserBubblePanel'), /UiWindowPaneSheet\(\{[^\n]*fitContent: true/)
  assert.match(read('components/common/UiWindowPaneSheet'), /fitContent: this\.fitContent/)
  assert.equal(sheet.rest(625, 0, 565, false, true), 565)
  assert.equal(sheet.rest(634, 0, 630, false, true), 583)
})

test('a market card is rebuilt when a refreshed icon address replaces an expired one', async () => {
  const { pluginMarketIconUri } = await import('../entry/src/main/ets/core/management/portable.js')
  const source = read('components/plugin-market/PluginMarketPanel')
  const key = source.match(/\(item: MarketItem, index: number\): string => (JSON\.stringify\(\[[\s\S]*?\]\))\)/)[1]
  const view = create(`key(item, index) { return ${key} }`, { pluginMarketIconUri })
  view.marketDevice = 'computer'
  const item = (signature, minutes) => ({ pluginId: 'art', releaseId: '1', installState: 'available',
    icon: { url: 'https://icons.invalid/' + signature, expiresAt: new Date(Date.now() + minutes * 60000).toISOString() } })
  assert.notEqual(view.key(item('old', -1), 0), view.key(item('new', 5), 0))
  assert.equal(view.key(item('old', 2), 0), view.key(item('new', 5), 0))
})

test('the gift card field keeps the system look and the bubble row arrow matches the other rows', () => {
  const field = read('components/gift-card/GiftCardPanel').match(/TextInput\(\{[\s\S]*?\.onSubmit/)[0]
  assert.doesNotMatch(field, /backgroundColor|borderRadius/)
  const arrow = (file, glyph) => read(file).slice(read(file).indexOf(glyph)).match(/fontSize\((.*)\)\s*\.?[\s\S]*?margin\((\{[^}]*\})\)/).slice(1)
    .map(part => part.replace(/\).*$/, ')'))
  assert.deepEqual(arrow('components/auth/UserBubblePanel', "SymbolGlyph($r('sys.symbol.chevron_right'))"),
    arrow('components/settings/SettingsList', 'SymbolGlyph(this.chevronGlyph)'))
})

test('buttons at the end of a settings row take their own taps and keep them from the row', () => {
  const tail = read('components/settings/SettingsList').match(/^  private tail\(\) \{[\s\S]*?^  \}/m)[0]
  const mode = (from, to) => tail.slice(tail.indexOf(from), tail.indexOf(to)).match(/HitTestMode\.(\w+)/)[1]
  assert.equal(mode('this.accessory()', 'if (this.switchStandsAlone())'), 'BLOCK_HIERARCHY')
  assert.equal(mode('if (this.switchStandsAlone())', '} else if (this.switchValue'), 'Block')
  assert.match(tail.slice(tail.indexOf('if (this.switchStandsAlone())'), tail.indexOf('} else if (this.switchValue')), /\.onClick\(\(\): void => this\.toggle\(\)\)/)
  const options = read('components/UsageCardOptions')
  assert.deepEqual([...options.matchAll(/accessory: \(\): void => this\.(\w+)/g)].map(match => match[1]), ['modePicker'])
})

test('usage text follows the reading size and stacks earlier when it grows', () => {
  const source = read('components/UsageDashboardPanel')
  const fixed = [...source.matchAll(/^.*fontSize\(UI_FONT_\w+\).*$/gm)].map(match => match[0])
  assert.equal(fixed.length, 3)
  assert.ok(fixed.every(line => /historyAxisDate|usageHistoryTick/.test(line)))
  const multipliers = Function('return ' + read('core/settings/ReadingAppearance').match(/READING_MULTIPLIERS: number\[\] = (\[.*\]);/)[1])()
  const view = create(members(source, ['textScale', 'periodsStacked', 'historyStacked']), { readingMultiplier: index => multipliers[index],
    PERIOD_COLUMN_MIN: 120, HISTORY_ROW_MIN: 240, UI_SPACE_PAGE: 16 })
  Object.assign(view, { fontScale: 1, readingSize: 2, accountsWidth: 300, historyWidth: 290 })
  assert.deepEqual([view.periodsStacked(), view.historyStacked()], [false, false])
  view.readingSize = 4
  assert.deepEqual([view.periodsStacked(), view.historyStacked()], [true, true])
})

test('usage and sharing times are written in the app language, not the system one', () => {
  const source = read('core/HarmonyStrings')
  const body = source.slice(source.indexOf('export function localDateLabel')).replace('export ', '')
  const label = Function('i18n', stripTypeScriptTypes(body) + '\nreturn localDateLabel')({ System: { getSystemLocale: () => 'en-US' } })
  const time = new Date(2025, 0, 2, 17, 50, 48).getTime()
  assert.equal(label(time, true, 'zh-CN'), '2025年1月2日 17:50')
  assert.equal(label(time, true, 'zh-Hans-x-lzh'), '2025年1月2日 17:50')
  assert.equal(label(time, true), 'Jan 2, 2025 17:50')
  const calls = [...read('components/UsageDashboardPanel').matchAll(/usage_updated'\) \+ ' ' \+ (.*?\)) \}/g)].map(match => match[1])
  assert.deepEqual(calls, ['item.balance.fetchedAtMs', 'this.allView.latestUpdatedAtMs'].map(value => `localDateLabel(${value}, true, AppConfig.locale)`))
  const shares = create(members(read('components/ProviderSharesPanel'), ['date']), { localDateLabel: label, AppConfig: { locale: 'zh-CN' } })
  assert.equal(shares.date(time), '2025年1月2日 17:50')
})

test('secondary buttons use the primary text colour while primary and danger keep the system one', () => {
  const body = read('components/common/UiActions').split('export struct UiActionButton')[1].split('@Component')[0].split('  build()')[1]
  const [secondary, emphasized] = body.split('} else if (this.kind === UiActionKind.Secondary) {')[1].split('} else {')
  assert.match(secondary, /ButtonStyleMode\.NORMAL/)
  assert.match(secondary, /\.fontColor\(\$r\('app\.color\.text_primary'\)\)/)
  assert.doesNotMatch(secondary, /backgroundColor|stateEffect/)
  assert.match(emphasized, /ButtonStyleMode\.EMPHASIZED/)
  assert.doesNotMatch(emphasized, /fontColor/)
  for (const face of [secondary, emphasized]) assert.match(face, /\.actionFace\(this\.fullWidth, this\.actionEnabled\)/)
  for (const mode of ['base', 'dark']) {
    const colors = JSON.parse(readFileSync(new URL(`../entry/src/main/resources/${mode}/element/color.json`, import.meta.url), 'utf8')).color
    assert.equal(colors.find(entry => entry.name === 'text_primary').value, '$ohos:color:font_primary')
  }
})
