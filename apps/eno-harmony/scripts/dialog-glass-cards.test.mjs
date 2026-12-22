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
  assert.match(list, /new UiCardSurface\(this\.onGlass, this\.outlined, this\.glassColorMode\)/)
  assert.match(list, /this\.onGlass = cardIsOnGlass\(this\.getUIContext\(\), this\.surfaceId\)/)
  assert.match(list, /UiCard\(\{ inset: 0, outlined: this\.outlined \}\)/)
  assert.match(style, /if \(this\.onGlass\) \{\s*new GlassCardStyle\(this\.colorMode\)\.applyNormalAttribute\(target\);/)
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
      if (path === 'pages/TaskPage.ets') {
        assert.match(builders.get(native), /ConversationContextSheet\(/)
        assert.match(source('components/ConversationContextSheet.ets'), /\.customProperty\(UI_GLASS_SCOPE, true\)/)
      } else {
        assert.match(builders.get(native), /\.customProperty\(UI_GLASS_SCOPE, true\)/)
      }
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

const blurNames = ['COMPONENT_ULTRA_THIN', 'COMPONENT_THIN', 'COMPONENT_REGULAR', 'COMPONENT_THICK', 'COMPONENT_ULTRA_THICK']
const BlurStyle = Object.fromEntries([...blurNames, 'NONE'].map(name => [name, name]))
const tokens = common('UiSurfaceTokens')
const levels = tokens.slice(tokens.indexOf('export enum GlassLevel'), tokens.indexOf('export const UI_MOTION_FEEDBACK_MS'))
const geometry = tokens.replace(levels, '').match(/^export const (?:GLASS_[A-Z_]+|UI_RADIUS_(?:CONTENT|CARD|NONE|PILL|CAPSULE|SHEET_TOP)|LOCAL_STATUS_BORDER_WIDTH|STATUS_CAPSULE_BORDER_WIDTH) = .*$/gm)
const modifiers = common('UiSurfaceModifiers').replace(/^import [\s\S]+?from .*;\n/gm, '')

function materialRecipes(mode = 'base', levelTokens = levels) {
  const palette = name => new Map(JSON.parse(source('../resources/' + name + '/element/color.json')).color.map(row => [row.name, row.value]))
  let colors = palette(mode)
  let reads = 0
  const colorMetrics = {
    resourceColor(name) {
      reads += 1
      const hex = colors.get(name)
      const [alpha, red, green, blue] = hex.slice(1).match(/../g).map(byte => Number.parseInt(byte, 16))
      return { alpha, red, green, blue }
    },
    rgba(red, green, blue, alpha) {
      return { color: JSON.stringify([red, green, blue, Math.round(alpha * 25500) / 100]) }
    },
  }
  const recipes = Function('$r', 'Color', 'BlurStyle', 'ThemeColorMode', 'AdaptiveColor', 'GradientDirection', 'ColorMetrics', 'vp2px',
    stripTypeScriptTypes([levelTokens, ...geometry, modifiers].join('\n').replace(/^export /gm, ''), { mode: 'transform' }) +
    '\nreturn { GlassLevel, GlassMaterial, ComposerInputSurface, DrawerSurface, SheetBase, FloatingGlass, GlassCardStyle, UiCardSurface, LocalControl, StatusSurface, glassTint }')(
    key => key.split('.').pop(), { Transparent: 'transparent' }, BlurStyle, { SYSTEM: 'system' }, { DEFAULT: 'default' }, { Bottom: 'bottom' }, colorMetrics, value => value * 3)
  return Object.assign(recipes, {
    usePalette: mode => { colors = palette(mode) },
    resourceReads: () => reads,
  })
}

const { GlassLevel, GlassMaterial, ComposerInputSurface, DrawerSurface, SheetBase, FloatingGlass,
  GlassCardStyle, UiCardSurface, LocalControl, StatusSurface, glassTint } = materialRecipes()
const glassLevels = [GlassLevel.UltraThin, GlassLevel.Thin, GlassLevel.Regular, GlassLevel.Thick, GlassLevel.UltraThick]

function attributes(modifier) {
  const result = {}
  modifier.applyNormalAttribute(new Proxy({}, { get: (_, key) => (...values) => { result[key] = values } }))
  return result
}

test('glass grades share the default scale while sheet content keeps its full tint', () => {
  for (const [index, level] of glassLevels.entries()) {
    assert.deepEqual(attributes(new GlassMaterial(level)), {
      backgroundBlurStyle: [blurNames[index], { colorMode: 'system', adaptiveColor: 'default', scale: 0.3 }],
    })
  }
  for (const [mode, expected] of [
    ['base', [[255, 255, 255, 7.5], [255, 255, 255, 204], [255, 255, 255, 45.9], [241, 243, 245, 61.2], [255, 255, 255, 68.7]]],
    ['dark', [[0, 0, 0, 7.5], [255, 255, 255, 20], [0, 0, 0, 30.6], [0, 0, 0, 30.6], [46, 48, 51, 68.7]]],
  ]) {
    const recipes = materialRecipes(mode)
    assert.deepEqual(glassLevels.map(level => JSON.parse(recipes.glassTint(level, mode === 'dark' ? 0 : 1))), expected)
  }
})

test('a single-grade override changes only that grade in both the material and its matching tint', () => {
  const regularOverride = levels.replace(
    'const GLASS_REGULAR_STRENGTH = GLASS_STRENGTH;', 'const GLASS_REGULAR_STRENGTH = 0.4;')
  const recipes = materialRecipes('base', regularOverride)
  const scales = glassLevels.map(level => attributes(new recipes.GlassMaterial(level)).backgroundBlurStyle[1].scale)
  assert.deepEqual(scales, [0.3, 0.3, 0.4, 0.3, 0.3])
  assert.deepEqual(JSON.parse(recipes.glassTint(GlassLevel.Regular, 1)), [255, 255, 255, 61.2])
  for (const level of glassLevels.filter(level => level !== GlassLevel.Regular)) {
    assert.equal(recipes.glassTint(level, 1), glassTint(level, 1))
  }
})

test('each independent surface applies its glass grade without a second tint or blur', () => {
  for (const [modifier, level] of [
    [new FloatingGlass(), GlassLevel.Regular],
    [new StatusSurface('recording'), GlassLevel.Regular], [new StatusSurface('turn'), GlassLevel.Thick],
    [new StatusSurface('thinking'), GlassLevel.Thick], [new StatusSurface('voiceRecording'), GlassLevel.UltraThick],
  ]) {
    const props = attributes(modifier)
    assert.equal(props.backgroundBlurStyle[0], blurNames[level - 1])
    assert.equal(props.backgroundBlurStyle[1].scale, 0.3)
    for (const key of ['backgroundColor', 'backdropBlur', 'backgroundEffect', 'linearGradient']) {
      assert.ok(!(key in props), modifier.constructor.name + ' · ' + key)
    }
  }
})

test('surfaces above a scrim carry their own luminance and stay brighter than the dimmed page', () => {
  for (const modifier of [new SheetBase(), new DrawerSurface(), new DrawerSurface(true)]) {
    const props = attributes(modifier)
    assert.deepEqual(props.backgroundEffect, [{ radius: 72, color: 'raised_luminance' }])
    assert.ok(!('backgroundBlurStyle' in props) && !('backgroundColor' in props), modifier.constructor.name)
  }
  const luminance = ([, red, green, blue]) => (red + green + blue) / 3
  const over = (top, below) => (top[0] * luminance(top) + (255 - top[0]) * below) / 255
  for (const [mode, page] of [['base', 255], ['dark', 0]]) {
    const colors = new Map(JSON.parse(source('../resources/' + mode + '/element/color.json')).color.map(row => [row.name, row.value]))
    const argb = name => colors.get(name).slice(1).match(/../g).map(byte => Number.parseInt(byte, 16))
    const dimmed = over(argb('overlay'), page)
    const sheet = over(argb('raised_luminance'), dimmed)
    const card = over(argb('glass_tint_thin'), sheet)
    assert.ok(sheet > dimmed + 20, mode)
    assert.ok(card > sheet + 8, mode)
  }
})

test('glass content layers use their underlay tint without sampling the background again', () => {
  const thin = glassTint(GlassLevel.Thin, 1)
  const regular = glassTint(GlassLevel.Regular, 1)
  for (const [modifier, tint] of [
    [new GlassCardStyle(1), thin], [new LocalControl(thin), thin],
    [new LocalControl(regular, true), regular],
    [new GlassMaterial(GlassLevel.Regular, regular), regular],
    [new FloatingGlass(thin), thin],
    [new StatusSurface('voiceRecording', thin), thin],
    [new StatusSurface('thinking', regular), regular],
  ]) {
    const props = attributes(modifier)
    assert.equal(props.backgroundColor[0], tint)
    assert.ok(!props.backgroundBlurStyle || props.backgroundBlurStyle[0] === 'NONE')
    assert.ok(!props.backgroundEffect && !props.backdropBlur)
  }
  const card = attributes(new GlassCardStyle(1))
  assert.ok(card.linearGradient && card.border && card.shadow)
  assert.equal(card.linearGradient[0].colors[1][1], 0.45)
})

test('existing glass surfaces can repaint in the new palette with one resource read per needed grade', () => {
  const recipes = materialRecipes()
  const tintOf = modifier => JSON.parse(attributes(modifier).backgroundColor[0])
  const paint = mode => {
    const thin = recipes.glassTint(GlassLevel.Thin, mode)
    const regular = recipes.glassTint(GlassLevel.Regular, mode)
    const thick = recipes.glassTint(GlassLevel.Thick, mode)
    return [
      tintOf(new recipes.GlassCardStyle(mode)),
      tintOf(new recipes.UiCardSurface(true, true, mode)),
      tintOf(new recipes.LocalControl(thin)),
      tintOf(new recipes.LocalControl(thick, true)),
      tintOf(new recipes.GlassMaterial(GlassLevel.Regular, regular)),
      tintOf(new recipes.FloatingGlass(thin)),
      tintOf(new recipes.StatusSurface('thinking', regular)),
    ]
  }
  const light = [[255, 255, 255, 204], [255, 255, 255, 204], [255, 255, 255, 204], [241, 243, 245, 61.2], [255, 255, 255, 45.9],
    [255, 255, 255, 204], [255, 255, 255, 45.9]]
  const dark = [[255, 255, 255, 20], [255, 255, 255, 20], [255, 255, 255, 20], [0, 0, 0, 30.6], [0, 0, 0, 30.6], [255, 255, 255, 20], [0, 0, 0, 30.6]]
  assert.deepEqual(paint(1), light)
  assert.deepEqual(paint(1), light)
  assert.equal(recipes.resourceReads(), 3)
  recipes.usePalette('dark')
  assert.deepEqual(paint(0), dark)
  assert.deepEqual(paint(0), dark)
  assert.equal(recipes.resourceReads(), 6)
  recipes.usePalette('base')
  assert.deepEqual(paint(1), light)
  assert.equal(recipes.resourceReads(), 9)
})

test('composer and outlined L0 surfaces use only the attributes their hosts need', () => {
  const plain = attributes(new ComposerInputSurface(false))
  assert.equal(plain.backgroundColor[0], 'composer_surface')
  assert.equal(plain.backgroundBlurStyle, undefined)
  const floating = attributes(new ComposerInputSurface(true))
  assert.equal(floating.backgroundBlurStyle[0], 'COMPONENT_REGULAR')
  assert.equal(floating.backgroundColor, undefined)
  const card = attributes(new UiCardSurface(false, true))
  assert.equal(card.backgroundColor[0], 'bg_card')
  assert.deepEqual(card.border, [{ width: 1, color: 'border' }])
  assert.equal(card.shadow, undefined)
})

test('icon buttons keep the plain face in the folder sheet and preserve explicitly styled local controls', () => {
  const icon = common('UiActions').split('export struct UiIconButton')[1].split('  build()')[1]
  const [floating, local] = [...icon.matchAll(/if \((this\.[^)]+)\) \{\s*Stack\(/g)].map(match => match[1])
  const face = Function('return function(){ return ' + floating + ' ? "floating" : ' + local + ' ? "local" : "plain" }')()
  const folder = source('pages/files/WorkdirBrowser.ets')
  const header = folder.slice(folder.indexOf('  header()'), folder.indexOf('  pillButton('))
  const folderButtons = [...header.matchAll(/floating: ([^,]+), glassUnderlay: ([^,]+),/g)]
  assert.equal(folderButtons.length, 3)
  assert.doesNotMatch(header, /localGlass: true/)
  for (const [, floatingValue, underlay] of folderButtons) {
    const params = Function('SHEET_GLASS_LEVEL', 'FLOATING_GLASS_LEVEL',
      'return function(){ return { floating: ' + floatingValue + ', glassUnderlay: ' + underlay + ' } }')(
      GlassLevel.Thin, GlassLevel.Regular)
    const inSheet = params.call({ onSheet: true, panelEmbedded: false })
    assert.equal(inSheet.glassUnderlay, GlassLevel.Thin)
    assert.equal(face.call(inSheet), 'plain')
    const inPanel = params.call({ onSheet: false, panelEmbedded: true })
    assert.equal(inPanel.glassUnderlay, GlassLevel.Regular)
    assert.equal(face.call(inPanel), 'floating')
  }
  for (const [file, level] of [
    ['pages/TaskListPage.ets', 'DRAWER_GLASS_LEVEL'],
    ['components/common/UiSingleLineInput.ets', 'SHEET_GLASS_LEVEL'],
  ]) {
    assert.equal(source(file).match(new RegExp('localGlass: true, glassUnderlay: ' + level, 'g')).length, 2)
  }
  assert.equal(face.call({ floating: false, localGlass: true, glassUnderlay: GlassLevel.Thin }), 'local')
})

test('application surfaces share one blur entry and contain no legacy backdrops or tint tokens', () => {
  const obsolete = /ComposerDockBackdrop|COMPOSER_DOCK_BLUR_RADIUS|UI_GLASS_(?:BLUR_RADIUS|SATURATION)|composer_dock_capsule|glass_l[12]_|glass_l3_control_tint|glass_drawer_tint/
  for (const path of readdirSync(root, { recursive: true }).filter(path => path.endsWith('.ets'))) {
    assert.doesNotMatch(source(path), obsolete, path)
    assert.doesNotMatch(source(path), /\.backdropBlur\(/, path)
    if (path !== 'components/common/UiSurfaceModifiers.ets') assert.doesNotMatch(source(path), /\.(?:backgroundBlurStyle|backgroundEffect)\(/, path)
  }
  for (const mode of ['base', 'dark']) {
    assert.doesNotMatch(source('../resources/' + mode + '/element/color.json'), obsolete)
  }
})
