// Unit #14684. Use the production formatter and local preference service with an in-memory
// Preferences port. Minimum regressions are a scale change, restore, and a failed write.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const path = new URL('../entry/src/main/ets/core/settings/ReadingAppearance.ets', import.meta.url)
const body = readFileSync(path, 'utf8').replace(/^import .*\n/gm, '').replace(/^export /gm, '')
function fixture() {
  const disk = new Map(), visible = new Map()
  let fail = false
  const adapter = {
    get: async (key, fallback) => disk.get(key) ?? fallback,
    put: async (key, value) => { disk.set(key, value) },
    delete: async key => { disk.delete(key) },
    flush: async () => { if (fail) throw new Error('flush') },
  }
  const production = Function('preferences', 'AppStorage', stripTypeScriptTypes(body) +
    '\nreturn { ReadingAppearance, readingFont, READING_SIZE_KEY, FRIENDLY_STATUS_KEY, DRAWER_RIGHT_KEY, DRAWER_WIDTH_KEY }')(
    { getPreferences: async () => adapter }, { setOrCreate: (key, value) => { visible.set(key, value) } },
  )
  return { ...production, disk, visible, fail: () => { fail = true } }
}

test('five reading sizes preserve the default and scale both text and line height', () => {
  const { readingFont } = fixture()
  assert.deepEqual([0, 1, 2, 3, 4].map(i => readingFont('17fp', i)), ['14.96fp','15.98fp','17fp','19.04fp','21.25fp'])
  assert.equal(readingFont('27fp', 4), '33.75fp')
})

test('local setting changes restore on startup, and a failed save does not change the live preference', async () => {
  const { ReadingAppearance, READING_SIZE_KEY, FRIENDLY_STATUS_KEY, DRAWER_RIGHT_KEY, disk, visible, fail } = fixture()
  const original = new ReadingAppearance()
  await original.init(null)
  assert.equal(visible.get(DRAWER_RIGHT_KEY), false)
  await original.setDrawerRight(true)
  await original.setReadingSize(4)
  await original.setFriendlyStatus(true)
  visible.clear()
  await new ReadingAppearance().init(null)
  assert.equal(visible.get(DRAWER_RIGHT_KEY), true)
  assert.equal(visible.get(READING_SIZE_KEY), 4)
  assert.equal(visible.get(FRIENDLY_STATUS_KEY), true)
  await original.setReadingSize(2)
  assert.equal(disk.has(READING_SIZE_KEY), false)
  fail()
  await assert.rejects(() => original.setFriendlyStatus(false), /flush/)
  assert.equal(visible.get(FRIENDLY_STATUS_KEY), true)
  assert.equal(disk.get(FRIENDLY_STATUS_KEY), true)
  await assert.rejects(() => original.setDrawerRight(false), /flush/)
  assert.equal(visible.get(DRAWER_RIGHT_KEY), true)
  assert.equal(disk.get(DRAWER_RIGHT_KEY), true)
})

test('the drawer width is restored on startup, ignores damaged values and stays for this run when saving fails', async () => {
  const { ReadingAppearance, DRAWER_WIDTH_KEY, disk, visible, fail } = fixture()
  const original = new ReadingAppearance()
  await original.init(null)
  assert.equal(visible.get(DRAWER_WIDTH_KEY), 0)
  await original.setDrawerWidth(400)
  visible.clear()
  await new ReadingAppearance().init(null)
  assert.equal(visible.get(DRAWER_WIDTH_KEY), 400)
  for (const damaged of ['400', NaN, -20]) {
    disk.set(DRAWER_WIDTH_KEY, damaged)
    await new ReadingAppearance().init(null)
    assert.equal(visible.get(DRAWER_WIDTH_KEY), 0)
  }
  disk.set(DRAWER_WIDTH_KEY, 400)
  fail()
  await assert.rejects(() => original.setDrawerWidth(360), /flush/)
  assert.equal(visible.get(DRAWER_WIDTH_KEY), 360)
  assert.equal(disk.get(DRAWER_WIDTH_KEY), 400)
})
