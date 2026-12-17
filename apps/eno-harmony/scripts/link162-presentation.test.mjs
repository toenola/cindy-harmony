import test from 'node:test'
import assert from 'node:assert/strict'
import { chatGroupMemberName, attachmentPreviewKind } from '../entry/src/main/ets/core/chat/groupCards.js'
import { checkUpdates, owner, saveMobilePeerUpdatePolicy, updateEntry, updatePolicy } from '../entry/src/main/ets/core/management/portable.js'

test('group names include the owner only when another joined member occupies that name', () => {
  const bot = { id: 'bot', kind: 'bot', name: 'Eva', ownerName: 'Ana', state: 'joined' }
  const other = { ...bot, id: 'other', ownerName: 'Ben', state: 'left' }
  assert.equal(chatGroupMemberName(bot, [bot, other]), 'Eva')
  other.state = 'joined'
  assert.equal(chatGroupMemberName(bot, [bot, other]), 'Eva (Ana)')
})

test('unsupported media takes the file export path and images retain their preview', () => {
  assert.equal(attachmentPreviewKind('archive.zip', 'application/zip'), 'file')
  assert.equal(attachmentPreviewKind('photo.png', 'image/png'), 'image')
})

test('peer update policy requires the computer to confirm a write and expires with the route', async () => {
  owner('first')
  const computer = { deviceId: 'pc', platform: 'win32', online: true, remoteControlEnabled: true, appVersion: '1.6.1' }
  const status = { currentVersion: '1.6.1', targetVersion: '1.6.2', state: 'ready', channelChecked: true,
    unattendedInstallSupported: true, canManageAutoUpdate: true, autoRelaunchOnIdle: false, autoUpdateWindow: null, timeZone: 'Asia/Taipei' }
  const calls = []
  const invoke = async (device, channel, [request]) => {
    assert.equal(device, 'pc')
    assert.equal(channel, 'device-link:peer-app-update:v1')
    calls.push(request)
    return status
  }
  await checkUpdates(invoke, [computer], true, () => true)
  assert.equal(updateEntry('pc').ready, true)
  assert.equal(updatePolicy('pc').timeZone, status.timeZone)
  assert.equal(await saveMobilePeerUpdatePolicy(invoke, 'pc', { autoRelaunchOnIdle: true }), false)
  assert.deepEqual(calls, [{ action: 'status', forceRefresh: true }, { action: 'set-policy', autoRelaunchOnIdle: true }, { action: 'status' }])
  owner('second')
  assert.equal(updatePolicy('pc'), undefined)
  assert.equal(updateEntry('pc').kind, '')
})
