import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const root = new URL('../entry/src/main/ets/', import.meta.url)
const source = name => readFileSync(new URL(name, root), 'utf8')
const common = name => source('components/common/' + name + '.ets')
const scopeSource = common('UiGlassScope')

function methods(file) {
  const matches = [...file.matchAll(/^  (?:(?:private|public|protected|async) )*([A-Za-z]\w*)\([^\n]*/gm)]
  return new Map(matches.flatMap((match, i) => {
    if (match[1] !== 'build' && !file.slice(0, match.index).trimEnd().endsWith('@Builder')) return []
    const end = matches[i + 1]?.index ?? file.length
    return [[match[1], file.slice(match.index, end)]]
  }))
}

test('cards find the nearest sheet through rendered wrappers without changing their plain siblings', () => {
  const body = scopeSource.replace(/^import .*\n/m, '').replace(/^export /gm, '')
  const { cardIsOnGlass, newCardSurfaceId, UI_GLASS_SCOPE } = Function(stripTypeScriptTypes(body)
    + '\nreturn { cardIsOnGlass, newCardSurfaceId, UI_GLASS_SCOPE }')()
  const node = (parent, glass = false) => ({
    getParent: () => parent, getCustomProperty: name => name === UI_GLASS_SCOPE && glass,
  })
  const page = node(null)
  const lookup = new Map()
  const sheetId = newCardSurfaceId()
  const plainId = newCardSurfaceId()
  lookup.set(sheetId, node(node(node(page, true))))
  lookup.set(plainId, node(page))
  const ctx = { getFrameNodeById: id => lookup.get(id) }
  assert.equal(cardIsOnGlass(ctx, sheetId), true)
  assert.equal(cardIsOnGlass(ctx, plainId), false)
})

test('sheet cards share the L2 recipe and sheet builders do not declare opaque card fills', () => {
  const list = common('UiList')
  const style = common('UiSurfaceModifiers')
  assert.match(common('UiPaneSheet'), /\.attributeModifier\(new SheetBase\(\)\)\s*\.translate\(\{ y: this\.keyboardGap \}\)\s*\.customProperty\(UI_GLASS_SCOPE, true\)/)
  assert.match(list, /new UiCardSurface\(this\.onGlass, this\.outlined\)/)
  assert.match(list, /this\.onGlass = cardIsOnGlass\(this\.getUIContext\(\), this\.surfaceId\)/)
  assert.match(list, /UiCard\(\{ inset: 0, outlined: this\.outlined \}\)/)
  assert.match(style, /if \(this\.onGlass\) \{\s*target\.backgroundColor\(Color\.Transparent\);\s*new GlassCardStyle\(\)\.applyNormalAttribute\(target\);/)
  assert.doesNotMatch(list, /\.backgroundColor\(\$r\('app\.color\.bg_card'\)\)/)

  const nativeScopes = new Map([
    ['pages/TaskPage.ets', 'contextSheet'],
    ['pages/NewSessionPage.ets', 'contextSheet'],
    ['pages/TaskListPage.ets', 'projectFolderSheet'],
  ])
  const opaqueFill = /\.backgroundColor\([^\n]*(?:app\.color\.(?:bg_card|bg_page)|sys\.color\.(?:background_primary|comp_background_primary)|Color\.White|['"]#(?:FF)?FFFFFF['"])/i
  for (const path of readdirSync(root, { recursive: true }).filter(path => path.endsWith('.ets'))) {
    const file = source(path)
    if (!file.includes('UiPaneSheet(') && !nativeScopes.has(path)) continue
    const builders = methods(file)
    const pending = [...builders].filter(([, body]) => body.includes('UiPaneSheet(')).map(([name]) => name)
    const native = nativeScopes.get(path)
    if (native) {
      assert.match(builders.get(native), /\.customProperty\(UI_GLASS_SCOPE, true\)/)
      pending.push(native)
    }
    const checked = new Set()
    while (pending.length) {
      const name = pending.pop()
      if (checked.has(name) || !builders.has(name)) continue
      checked.add(name)
      const body = builders.get(name)
      const surface = name === 'contextSheet' && name === native
        ? body.replace(/\.backgroundColor\(\$r\('app\.color\.bg_card'\)\)\s*\.customProperty\(UI_GLASS_SCOPE, true\)/, '')
        : name === 'interactionSecondaryButton' && path === 'pages/TaskPage.ets'
          ? body.replace(".backgroundColor($r('app.color.bg_card'))", '')
          : body
      const opaque = surface.match(opaqueFill)
      assert.equal(opaque?.[0], undefined, path + ' · ' + name)
      for (const [, called] of body.matchAll(/\bthis\.(\w+)\(/g)) {
        if (path === 'pages/TaskPage.ets' && name === 'subagentDetailPanel' && called === 'workGroupChild') continue
        pending.push(called)
      }
    }
  }
})

test('drawer applies the floating composer tint and dock blur in both themes', () => {
  const tokens = common('UiSurfaceTokens')
  const modifier = common('UiSurfaceModifiers').split('export class DrawerSurface')[1].split('\n}')[0]
  const apply = Function('$r', 'glassSurfaceShadow', 'glassRim', stripTypeScriptTypes(
    tokens.match(/^export const (?:COMPOSER_DOCK_BLUR_RADIUS|GLASS_RIM_WIDTH|UI_RADIUS_SHEET_TOP) = .*$/gm)
      .join('\n').replaceAll('export ', '') + '\nclass Drawer' + modifier.replace(' implements AttributeModifier<CommonAttribute>', '') +
      '\n}') + ';return new Drawer()')(key => key.split('.').pop(), () => 'shadow', () => 'rim')
  const result = {}
  apply.applyNormalAttribute(new Proxy({}, {get: (_, key) => value => { result[key] = value }}))
  assert.equal(result.backdropBlur, 16)
  assert.equal(result.shadow, 'shadow')
  for (const [mode, tint] of [['base', '#99FFFFFF'], ['dark', '#88353538']]) {
    const colors = JSON.parse(source('../resources/' + mode + '/element/color.json')).color
    assert.equal(colors.find(color => color.name === result.backgroundColor).value, tint)
  }
})
