import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const read = name => readFileSync(new URL('../entry/src/main/ets/core/chat/' + name + '.ets', import.meta.url), 'utf8');
const store = read('ChatStore');
const models = read('ChatModels');
const manage = store.slice(store.indexOf('  async manage('), store.indexOf('  async revokeInvite('));
const Store = Function(stripTypeScriptTypes(models.replace(/^import .*$/gm, '').replace(/^export /gm, '') +
  '\nclass Store {' + manage + "\ncapability(key) { return this.me.capabilities[key] === 1; }\n}") + '\nreturn Store;')();

function setup(capabilities = {}, role = 'owner', extra = []) {
  const self = { id: 'me', kind: 'human', state: 'joined', role };
  const recipient = { id: '00000000-0000-4000-8000-000000000001', kind: 'human', state: 'joined', role: 'member' };
  const snapshot = { room: { id: 'room', kind: 'group', revision: 12 }, members: [self, recipient, ...extra] };
  const calls = [];
  return { calls, instance: Object.assign(new Store(), {
    page: { snapshot }, me: { actor: self, capabilities }, management: new Map(),
    current: () => true, refresh: async () => {}, notify() {},
    api: { snapshot: async () => snapshot, async manage(...args) { calls.push(args); return {}; } },
  }) };
}

test('group updates keep the revision, manager and all supported settings including false and null', async () => {
  const { instance, calls } = setup({ groupTopicMode: 1, groupBotReplyInThread: 1, groupAssistant: 1 });
  const change = { chatMode: 'topic', topicPostPermission: 'managers', botReplyInThread: false, assistant: false,
    responseMode: 'mentioned', speakingMode: 'sequential', organizerId: null, allowMentionAllBots: false };
  await instance.manage('update', change, 'op');
  assert.deepEqual(calls, [['room', '', 'PATCH', { operationId: 'op', expectedRevision: 12, ...change }, 'me']]);
  for (const field of ['chatMode', 'topicPostPermission', 'botReplyInThread', 'assistant']) {
    const unsupported = setup();
    await assert.rejects(unsupported.instance.manage('update', { [field]: change[field] }, 'op'), /UNSUPPORTED_OPERATION/);
    assert.deepEqual(unsupported.calls, []);
  }
});

test('assistant device uses the current user identity without a manager header', async () => {
  const { instance, calls } = setup({}, 'member');
  await instance.manage('assistantDevice', { deviceId: 'computer' }, 'op');
  assert.deepEqual(calls, [['room', '/assistant-device', 'POST', { operationId: 'op', deviceId: 'computer' }, undefined]]);
});

test('owner transfer and leave uses the atomic request when supported and the existing transfer route otherwise', async () => {
  for (const confirmed of [true, false]) {
    const { instance, calls } = setup(confirmed ? { groupOwnerTransferLeave: 1 } : {});
    await instance.manage('leave', { transferToActorId: '00000000-0000-4000-8000-000000000001' }, 'op');
    const leave = { operationId: 'op', action: 'leave', actorId: 'me' };
    assert.deepEqual(calls, confirmed
      ? [['room', '/members', 'POST', { ...leave, transferOwnerTo: '00000000-0000-4000-8000-000000000001' }, undefined]]
      : [['room', '/transfer', 'POST', { operationId: 'op:transfer', actorId: '00000000-0000-4000-8000-000000000001' }, 'me'],
        ['room', '/members', 'POST', leave, undefined]]);
    assert.equal(instance.page, null);
  }
});
