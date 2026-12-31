import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import { inflateSync } from 'node:zlib'

const read = file => readFileSync(new URL(`../entry/src/main/ets/${file}`, import.meta.url), 'utf8')
const plain = source => source.replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '')
const durations = read('components/common/UiSurfaceTokens.ets').match(/const UI_MOTION_\w+_MS = \d+;/g).join('\n')
const resolveLoginSurface = Function(stripTypeScriptTypes(durations + plain(read('components/auth/LoginStage.ets'))) + ';return resolveLoginSurface')()

function startup(authenticated, replaceUrl = async () => {}) {
  let now = 0
  let next = 0
  const timers = new Map()
  const phases = []
  const routes = []
  const gate = Function('AppStorage', 'setTimeout', 'clearTimeout',
    stripTypeScriptTypes(durations + plain(read('components/common/StartupSplash.ets').split('@Component')[0])) + ';return coldStartup')(
    { setOrCreate: (_key, phase) => phases.push([now, phase]) },
    (run, delay) => { timers.set(++next, { at: now + delay, run }); return next }, id => timers.delete(id))
  const index = read('pages/Index.ets')
  const app = { init() {}, composerDrafts:{clearExisting(){}}, auth: { restoreSession: async () => authenticated }, accountClientsReady() {}, restoreTaskListSnapshot() {},
    landingPage: async () => 'pages/TaskListPage', client: { start() {} } }
  const Index = Function('getContext', 'coldStartup', 'AppServices', 'router', 'harmonyV12String', stripTypeScriptTypes('class Index {'
    + index.slice(index.indexOf('  private async bootstrap'), index.indexOf('  onBackPress')) + '}') + ';return Index')(
    () => null, gate, { instance: app }, { replaceUrl: route => { routes.push(route); return replaceUrl() } }, (_context, key) => key)
  const advance = ms => {
    now += ms
    for (const [id, timer] of [...timers]) if (timer.at <= now) { timers.delete(id); timer.run() }
  }
  const page = Object.assign(new Index(), { bootError: '' })
  return { gate, phases, routes, page, advance, boot: () => page.bootstrap() }
}

test('a signed-in cold start holds the brand until home is ready, then fades for 220 ms', async () => {
  const { gate, phases, routes, advance, boot } = startup(true)
  gate.start()
  await boot()
  assert.deepEqual(routes, [{ url: 'pages/TaskListPage', params: { coldSplash: true } }])
  advance(700)
  gate.release()
  advance(219)
  assert.deepEqual(phases, [[0, 'waiting'], [700, 'fading']])
  advance(1)
  assert.deepEqual(phases.at(-1), [920, 'done'])
})

test('a signed-out cold start hands the brand to login at once and settles when the slogan is in', async () => {
  const { gate, phases, routes, advance, boot } = startup(false)
  gate.start()
  await boot()
  assert.deepEqual(routes, [{ url: 'pages/LoginPage', params: { coldSplash: true } }])
  assert.deepEqual(phases, [[0, 'waiting'], [0, 'handoff']])
  gate.settle(resolveLoginSurface(390, 780).handoffMs())
  advance(1609)
  assert.equal(phases.at(-1)[1], 'handoff')
  advance(1)
  assert.deepEqual(phases.at(-1), [1610, 'done'])
})

test('a page that fails to open leaves the splash with an error and a retry instead of a frozen screen', async () => {
  for (const authenticated of [true, false]) {
    const { gate, phases, page, boot } = startup(authenticated, async () => { throw new Error('route') })
    gate.start()
    await boot()
    assert.equal(phases.at(-1)[1], 'done')
    assert.equal(page.bootError, 'v160_boot_failed')
  }
})

test('a start slower than two seconds fades on its own and login then opens in its final state', async () => {
  const { gate, phases, routes, advance, boot } = startup(false)
  gate.start()
  advance(1999)
  assert.equal(phases.at(-1)[1], 'waiting')
  advance(1)
  advance(220)
  await boot()
  assert.deepEqual(phases, [[0, 'waiting'], [2000, 'fading'], [2220, 'done']])
  assert.deepEqual(routes, [{ url: 'pages/LoginPage', params: { coldSplash: false } }])
})

test('reduced motion shortens the home fade to 80 ms', () => {
  const { gate, phases, advance } = startup(true)
  gate.start(true)
  gate.release()
  advance(80)
  assert.deepEqual(phases, [[0, 'waiting'], [0, 'fading'], [80, 'done']])
})

const rounded = box => Object.values(box).map(value => Math.round(value))

test('each window shape resolves the iOS stage coordinates', () => {
  const phone = resolveLoginSurface(375, 812)
  assert.equal(phone.mode, 'phone')
  assert.deepEqual(rounded(phone.place(phone.cindy)), [0, 53, 375, 451])
  assert.deepEqual(rounded(phone.place(phone.word)), [91, 335, 194, 66])
  assert.deepEqual([phone.loginLeft(), phone.loginTop(), phone.loginWidth()], [17.5, 413.5, 340])
  assert.equal(phone.splashOffset, 255)
  assert.deepEqual(phone.spinner, { x: 343, y: 1100, w: 64, h: 64 })

  const portrait = resolveLoginSurface(744, 1133)
  assert.equal(portrait.mode, 'pad-portrait')
  assert.deepEqual(rounded(portrait.place(portrait.cindy)), [99, 80, 546, 657])
  assert.deepEqual([portrait.loginLeft(), portrait.loginTop(), Math.round(portrait.loginWidth())], [105, 621, 540])
  assert.equal(portrait.handoffMs(), 1610)

  const landscape = resolveLoginSurface(1180, 820)
  assert.equal(landscape.mode, 'pad-landscape')
  assert.deepEqual(rounded(landscape.place(landscape.word)), [737, 193, 297, 102])
  assert.deepEqual([landscape.loginLeft(), landscape.loginTop()], [662, 328])
  assert.equal(landscape.handoffMs(), 1610)

  const wide = resolveLoginSurface(780, 360)
  assert.equal(wide.mode, 'compact-wide')
  assert.deepEqual(rounded(wide.place(wide.cindy)), [16, 22, 200, 241])
  assert.deepEqual([Math.round(wide.loginLeft()), Math.round(wide.loginWidth())], [370, 394])
})

test('the splash fills short phones like the tall iOS stage and centers the wide wordmark beside the character', () => {
  assert.equal(resolveLoginSurface(375, 812).splashZoom, 1)
  const folded = resolveLoginSurface(412, 540)
  const hero = folded.place(folded.cindy)
  assert.ok(Math.abs(hero.h * folded.splashZoom / 540 - 902 / 1624) < 0.001)
  assert.ok(hero.w * folded.splashZoom <= 412)
  assert.ok(folded.place(folded.spinner).y + folded.place(folded.spinner).h <= 540)

  for (const [width, height] of [[880, 600], [1180, 820]]) {
    const wide = resolveLoginSurface(width, height)
    const character = wide.place({ ...wide.cindy, y: wide.cindy.y + wide.splashOffset })
    const word = wide.place({ ...wide.word, y: wide.word.y + wide.wordSplashOffset + wide.splashOffset })
    const spinner = wide.place(wide.spinner)
    assert.ok(Math.abs(character.y + character.h / 2 - height / 2) < 0.001)
    assert.ok(Math.abs((word.y + spinner.y + spinner.h) / 2 - height / 2) < 0.001)
    assert.ok(Math.abs(word.x + word.w / 2 - spinner.x - spinner.w / 2) < 0.001)
    assert.ok(word.y + word.h < spinner.y)
  }
})

test('small split windows keep the login panel below the wordmark', () => {
  for (const [width, height] of [[500, 360], [400, 400], [412, 540], [320, 640]]) {
    const surface = resolveLoginSurface(width, height)
    const word = surface.place(surface.word)
    assert.ok(word.y + word.h < surface.loginTop(), `${width}x${height}`)
  }
})

test('brand and login panel stay inside every supported window and never cover each other sideways', () => {
  for (const [width, height] of [[320, 640], [360, 720], [390, 844], [744, 1133], [840, 900], [600, 340], [780, 360], [880, 600], [1180, 820], [1280, 760]]) {
    const surface = resolveLoginSurface(width, height)
    for (const box of [surface.cindy, surface.word, surface.slogan].map(item => surface.place(item))) {
      assert.ok(box.x >= -0.5 && box.y >= 0 && box.x + box.w <= width + 0.5 && box.y + box.h <= height, `${width}x${height}`)
    }
    assert.ok(surface.loginLeft() + surface.loginWidth() <= width, `${width}x${height}`)
    if (surface.mode === 'compact-wide' || surface.mode === 'pad-landscape') {
      const hero = surface.place(surface.cindy)
      assert.ok(hero.x + hero.w <= surface.loginLeft(), `${width}x${height}`)
    }
  }
})

function alphaChannel(name) {
  const file = readFileSync(new URL(`../entry/src/main/resources/base/media/${name}.png`, import.meta.url))
  const width = file.readUInt32BE(16)
  const height = file.readUInt32BE(20)
  const parts = []
  for (let at = 8; at < file.length; at += file.readUInt32BE(at) + 12) {
    if (file.toString('latin1', at + 4, at + 8) === 'IDAT') parts.push(file.subarray(at + 8, at + 8 + file.readUInt32BE(at)))
  }
  const raw = inflateSync(Buffer.concat(parts))
  const stride = width * 4
  const pixels = Buffer.alloc(stride * height)
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)]
    for (let x = 0; x < stride; x++) {
      const left = x >= 4 ? pixels[y * stride + x - 4] : 0
      const up = y ? pixels[(y - 1) * stride + x] : 0
      const corner = x >= 4 && y ? pixels[(y - 1) * stride + x - 4] : 0
      const guess = left + up - corner
      const [a, b, c] = [left, up, corner].map(value => Math.abs(guess - value))
      const paeth = a <= b && a <= c ? left : b <= c ? up : corner
      pixels[y * stride + x] = raw[y * (stride + 1) + 1 + x] + [0, left, up, (left + up) >> 1, paeth][filter]
    }
  }
  return { width, height, alpha: (x, y) => pixels[y * stride + x * 4 + 3] }
}

test('the slogan only sits over transparent parts of the matching character art', () => {
  const art = { phone: 'mobile_login_hero_3x', 'pad-portrait': 'mobile_login_hero_pad_portrait_2x',
    'pad-landscape': 'mobile_login_hero_pad_landscape_2x', 'compact-wide': 'mobile_login_hero_pad_landscape_2x' }
  const images = Object.fromEntries([...new Set(Object.values(art))].map(name => [name, alphaChannel(name)]))
  for (const [width, height] of [[360, 640], [390, 780], [744, 1133], [1180, 820], [780, 360], [880, 600]]) {
    const { mode, cindy, slogan } = resolveLoginSurface(width, height)
    const image = images[art[mode]]
    const column = value => Math.round((value - cindy.x) / cindy.w * image.width)
    const row = value => Math.round((value - cindy.y) / cindy.h * image.height)
    let covered = 0
    for (let y = Math.max(0, row(slogan.y)); y < Math.min(image.height, row(slogan.y + slogan.h)); y++) {
      for (let x = Math.max(0, column(slogan.x)); x < Math.min(image.width, column(slogan.x + slogan.w)); x++) {
        if (image.alpha(x, y) > 16) covered++
      }
    }
    assert.equal(covered, 0, `${mode} ${width}x${height}`)
  }
})
