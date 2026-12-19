import test from 'node:test'
import assert from 'node:assert/strict'
import { chatMentionSegments, chatGroupMemberName, attachmentPreviewKind } from '../entry/src/main/ets/core/chat/groupCards.js'
import { checkUpdates, verifyUpdate, owner, saveMobilePeerUpdatePolicy, updateEntry, updatePolicy } from '../entry/src/main/ets/core/management/portable.js'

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

test('automatic verification forces a fresh check while keeping the available update visible', async () => {
  owner('monitor')
  const status = { state: 'ready', currentVersion: '1.6.1', targetVersion: '1.6.2', channelChecked: true }
  await verifyUpdate(async () => status, 'pc', status.currentVersion)
  let request
  let finish
  const pending = verifyUpdate((_id, _channel, [input]) => {
    request = input
    return new Promise(resolve => { finish = resolve })
  }, 'pc', status.currentVersion)
  assert.deepEqual(request, { action: 'status', forceRefresh: true })
  assert.equal(updateEntry('pc').kind, 'available')
  finish({ state: 'up-to-date', currentVersion: '1.6.2', channelChecked: true })
  await pending
  assert.equal(updateEntry('pc').kind, 'up-to-date')
})

test('group mentions distinguish confirmed self and everyone from another member and email', () => {
  const members = ['Amy', 'Ben'].map(name => ({ name, id: name, kind: 'human', state: 'joined' }))
  const message = { mentions: ['Amy', 'Ben'], mentionAudience: 'humans' }
  const text = '@Amy @Ben @所有人 x@Amy'
  const parts = chatMentionSegments(text, message, members, 'Amy')
  assert.equal(parts.map(part => part.text).join(''), text)
  assert.deepEqual(parts.filter(part => part.tone !== 'text').map(part => part.tone), ['self', 'plain', 'all'])
  assert.equal(chatMentionSegments('@Amy', {}, members, 'Amy')[0].tone, 'plain')
})
