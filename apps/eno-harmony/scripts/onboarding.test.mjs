import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const read = file => readFileSync(new URL(`../entry/src/main/ets/${file}`, import.meta.url), 'utf8')
const plain = source => source.replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '')
const method = (file, name) => {
  const source = read(file)
  const start = source.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'))
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}
const compile = (names, code, result) => Function(...names, stripTypeScriptTypes(code) + ';return ' + result)
const LoginFlow = compile(['AppConfig', 'authLocale', 'AuthApi', 'AuthApiError'], plain(read('core/auth/LoginFlow.ets')), 'LoginFlow')(
  { region: 'cn' }, () => 'zh-CN', class {}, class extends Error {})
const OnboardingStore = compile(['SecureStore'], plain(read('core/onboarding/OnboardingStore.ets')), 'OnboardingStore')(class {})
const LoginPage = compile(['AppServices', 'enterAccount', 'harmonyV12String', 'getContext', 'LoginOutcome'],
  'class Page {' + method('pages/LoginPage.ets', 'completeLogin') + method('pages/LoginPage.ets', 'goBack') + '}', 'Page')
const Services = compile([], 'class Services {' + method('core/AppServices.ets', 'landingPage') + '}', 'Services')()
const OnboardingPage = compile(['AppServices', 'router'], 'class Page {' + method('pages/OnboardingPage.ets', 'finish') + '}', 'Page')

function phone(saved = new Map()) {
  const storage = { get: async (key, fallback) => saved.get(key) ?? fallback, set: async (key, value) => { saved.set(key, value) } }
  const app = Object.assign(new Services(), { pendingRelayLink: '', pendingModuleInvitation: null, providerShareLinks: { link: null },
    onboarding: new OnboardingStore(storage), auth: { activeMembership: '', acceptLogin: async next => { app.auth.activeMembership = next.membershipId } } })
  const landed = []
  const Page = LoginPage({ instance: app }, async () => { landed.push(await app.landingPage()) }, () => '', () => null, class { status = '' })
  const replies = []
  const reply = async () => replies.shift()
  const page = Object.assign(new Page(), { previous: { status: '' }, flow: new LoginFlow({ outcome: reply, verifyCode: reply }) })
  const step = async next => {
    replies.push(next)
    await page.completeLogin(await page.flow.submit(page.previous, 'phone', '+8613800000000', '123456', 'device', ''), 1)
  }
  const leave = async replay => {
    const routes = []
    const View = OnboardingPage({ instance: app }, { back: () => routes.push('back'), replaceUrl: async route => { routes.push(route.url) } })
    await Object.assign(new View(), { leaving: false, stopDemo() {}, replay, account: app.auth.activeMembership }).finish()
    return routes
  }
  return { app, page, landed, step, leave, saved }
}

const ok = membershipId => ({ status: 'ok', membershipId, accountRefreshToken: 'token', accounts: [] })
const signup = { status: 'signup_required', signupTicket: 'ticket' }
const choose = { status: 'select_account', loginTicket: 'ticket', accounts: [] }
const bind = { status: 'binding_required', bindTicket: 'ticket', bindType: 'email' }

test('a newly registered account sees the introduction until it finishes, then never again', async () => {
  const { landed, step, leave, saved } = phone()
  await step(signup)
  await step(ok('new'))
  assert.deepEqual(landed, ['pages/OnboardingPage'])
  const restarted = phone(saved)
  restarted.app.auth.activeMembership = 'new'
  assert.equal(await restarted.app.landingPage(), 'pages/OnboardingPage')
  assert.deepEqual(await leave(false), ['pages/TaskListPage'])
  const relaunched = phone(saved)
  await relaunched.step(ok('new'))
  assert.deepEqual(relaunched.landed, ['pages/TaskListPage'])
})

test('an existing account goes straight home', async () => {
  const { landed, step, saved } = phone()
  await step(choose)
  await step(ok('old'))
  assert.deepEqual(landed, ['pages/TaskListPage'])
  assert.equal(saved.size, 0)
})

test('registration still counts after binding a contact and choosing an organization', async () => {
  const { app, landed, step } = phone()
  for (const reply of [signup, bind, choose, ok('member')]) await step(reply)
  assert.deepEqual(landed, ['pages/OnboardingPage'])
  assert.equal(await app.onboarding.eligible('member'), true)
})

test('leaving registration halfway does not mark the next account that signs in', async () => {
  const { page, landed, step, saved } = phone()
  await step(signup)
  await step(choose)
  page.goBack()
  await step(ok('other'))
  assert.deepEqual(landed, ['pages/TaskListPage'])
  assert.equal(saved.size, 0)
})

test('replaying from settings returns there and leaves every record alone', async () => {
  const { app, leave, saved } = phone(new Map([['onboarding.v1.waiting', 'eligible']]))
  for (const account of ['waiting', 'old']) {
    app.auth.activeMembership = account
    assert.deepEqual(await leave(true), ['back'])
  }
  assert.deepEqual([...saved], [['onboarding.v1.waiting', 'eligible']])
})

test('an opened invitation is handled before the introduction, which stays available', async () => {
  const { app } = phone(new Map([['onboarding.v1.new', 'eligible']]))
  app.auth.activeMembership = 'new'
  app.pendingRelayLink = 'cindy://relay'
  assert.equal(await app.landingPage(), 'pages/TaskListPage')
  app.pendingRelayLink = ''
  app.providerShareLinks.link = 'pending'
  assert.equal(await app.landingPage(), 'pages/TaskListPage')
  app.providerShareLinks.link = null
  assert.equal(await app.landingPage(), 'pages/OnboardingPage')
})

const pager = compile([], plain(read('core/onboarding/OnboardingLayout.ets')),
  '{ onboardingLayout, onboardingSwipeTarget, onboardingDragOffset }')()

test('the introduction stays within its maximum width and never outgrows a short window', () => {
  for (const [width, height, wide, content] of [[360, 640, false, 360], [390, 760, false, 390], [744, 1080, false, 430], [780, 340, true, 780], [1180, 760, false, 430], [1000, 400, true, 860]]) {
    const layout = pager.onboardingLayout(width, height)
    assert.deepEqual([layout.sideBySide, layout.contentWidth], [wide, content])
    assert.ok(layout.posterHeight <= layout.mediaHeight && layout.glow <= layout.mediaHeight)
    assert.ok(layout.headerHeight + layout.mediaHeight < height)
    assert.equal(Math.round(layout.posterWidth / layout.posterHeight * 100), 200)
  }
})

test('a swipe turns one page past 18 percent of the width and stops at both ends', () => {
  const { onboardingSwipeTarget: target, onboardingDragOffset: drag } = pager
  assert.deepEqual([target(1, -72, 400), target(1, -73, 400), target(1, 73, 400), target(0, 200, 400), target(3, -200, 400)], [1, 2, 0, 0, 3])
  assert.deepEqual([drag(0, 50, 400), drag(1, -50, 400), drag(3, -50, 400)], [0, -450, -1200])
})
