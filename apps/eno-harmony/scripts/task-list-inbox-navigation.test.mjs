import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const source = readFileSync(new URL('../entry/src/main/ets/pages/TaskListPage.ets', import.meta.url), 'utf8')
const handlers = ['switchHomeMode', 'setActiveListTab', 'selectListTab', 'listTabIndex', 'listTabCategory',
  'handleListTabChange'].map(name => {
  const start = source.indexOf('  private ' + name + '(')
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const Page = Function(stripTypeScriptTypes('class Page {' + handlers + '}') + ';return Page')()

test('inbox keeps the visible list and restores the previous task tab after a deep link', () => {
  const indices = []
  const page = Object.assign(new Page(), {
    inboxMode: false, activeListTab: 'dialogues', listTabsAppeared: true,
    listTabController: { changeIndex(index) { indices.push(index) } },
    closeScopeMenu() {}, splitLayoutEnabled: () => true, selectedTaskKey: () => 'peer:session',
    closeUsage() {}, configureInbox() {}, persistPreferences() {},
  })
  page.switchHomeMode(true)
  assert.equal(indices.at(-1), 0)
  page.setActiveListTab('automations')
  page.handleListTabChange(2)
  assert.equal(page.activeListTab, 'projects')
  page.switchHomeMode(false)
  assert.equal(page.activeListTab, 'dialogues')
  assert.equal(indices.at(-1), 1)
  assert.ok(indices.slice(0, -1).every(index => index === 0))
})
