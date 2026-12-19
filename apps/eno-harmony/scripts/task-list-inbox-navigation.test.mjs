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

test('a newer inbox turn prevents clearing attention at each remote boundary', async () => {
  const store = readFileSync(new URL('../entry/src/main/ets/core/tasks/OfflineInboxStore.ets', import.meta.url), 'utf8')
  const start = store.indexOf('  async markRead(')
  const method = store.slice(start, store.indexOf('\n  }', start) + 4)
  for (const conflict of ['patch', 'index', 'clear', 'none']) {
    const calls = []
    let same = true
    const app = {
      tasks: {
        getLiveActivity: () => ({ phase: 'completed', completionToken: 'old' }),
        applyHomePatch() {},
        clearReadAttention: () => calls.push('local')
      },
      async invokeOwnedModule(device, channel, args) {
        calls.push(channel)
        if (channel === 'local-db:sessions:patch-meta') {
          if (conflict === 'patch') throw new Error('[PRECONDITION_FAILED] Inbox activity changed before completion')
          assert.equal(args[1].inboxHandled, 'original')
          return { inboxHandledAt: 'original' }
        }
        if (channel === 'maker:schedule:list-sidebar-index-runs') {
          same = conflict !== 'index'
          return { runs: [] }
        }
        assert.deepEqual(args, ['task', 'explicit', 'old'])
        same = conflict !== 'clear'
      }
    }
    const Store = Function('AppServices', 'recordOrEmpty', 'readStr', 'isWorktreeChannelNotAllowedError',
      stripTypeScriptTypes('class Store {' + method + '}') + ';return Store')({ instance: app }, v => v, (row, key) => row[key], () => false)
    const instance = Object.assign(new Store(), { read: () => calls.push('read') })
    const result = instance.markRead('device', 'task', { inboxHandledAt: '', lastActivityAt: 'original' }, () => true, () => same)
    if (conflict === 'none') await result
    else await assert.rejects(result, /Inbox activity changed/)
    const expected = ['local-db:sessions:patch-meta', 'maker:schedule:list-sidebar-index-runs',
      'notification:clear-session-attention', 'local', 'read']
    assert.deepEqual(calls, expected.slice(0, { patch: 1, index: 2, clear: 3, none: 5 }[conflict]))
  }
})
