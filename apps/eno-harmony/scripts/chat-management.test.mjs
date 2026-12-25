import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const read = name => readFileSync(new URL('../entry/src/main/ets/core/chat/' + name + '.ets', import.meta.url), 'utf8');
const store = read('ChatStore');
const models = read('ChatModels');
const manage = store.slice(store.indexOf('  async manage('), store.indexOf('  async revokeInvite('));
const listState = store.slice(store.indexOf('  private mergeListState('), store.indexOf('  async actorHead('));
const roomId = '00000000-0000-4000-8000-000000000010';
const Store = Function(stripTypeScriptTypes(models.replace(/^import .*$/gm, '').replace(/^export /gm, '') +
  '\nclass Store {' + manage + listState + "\ncapability(key) { return this.me.capabilities[key] === 1; }\n}") + '\nreturn Store;')();

function setup(capabilities = {}, role = 'owner') {
  const self = { id: 'me', kind: 'human', state: 'joined', role };
  const recipient = { id: '00000000-0000-4000-8000-000000000001', kind: 'human', state: 'joined', role: 'member' };
  const snapshot = { room: { id: roomId, kind: 'group', revision: 12 }, members: [self, recipient] };
  const calls = [];
  return { calls, instance: Object.assign(new Store(), {
    page: { snapshot }, rooms: [snapshot.room], navigation: 1, listStates: new Map(),
    summaryRequested: new Map(), summaryFailures: new Map(), me: { actor: self, capabilities }, management: new Map(),
    current: () => true, refresh: async () => {}, notify() {},
    api: { snapshot: async () => snapshot, async manage(...args) { calls.push(args); return {}; } },
  }) };
}

test('group updates keep the revision, manager and all supported settings including false and null', async () => {
  const { instance, calls } = setup({ groupTopicMode: 1, groupBotReplyInThread: 1, groupAssistant: 1, groupAvatar: 1 });
  const change = { chatMode: 'topic', topicPostPermission: 'managers', botReplyInThread: false, assistant: false,
    responseMode: 'mentioned', speakingMode: 'sequential', avatar: null, allowMentionAllBots: false };
  await instance.manage('update', change, 'op');
  assert.deepEqual(calls, [[roomId, '', 'PATCH', { operationId: 'op', expectedRevision: 12, ...change }, 'me']]);
  for (const field of ['chatMode', 'topicPostPermission', 'botReplyInThread', 'assistant']) {
    const unsupported = setup();
    await assert.rejects(unsupported.instance.manage('update', { [field]: change[field] }, 'op'), /UNSUPPORTED_OPERATION/);
    assert.deepEqual(unsupported.calls, []);
  }
});

test('assistant device uses the current user identity without a manager header', async () => {
  const { instance, calls } = setup({}, 'member');
  await instance.manage('assistantDevice', { deviceId: 'computer' }, 'op');
  assert.deepEqual(calls, [[roomId, '/assistant-device', 'POST', { operationId: 'op', deviceId: 'computer' }, undefined]]);
});

test('owner transfer and leave uses the atomic request when supported and the existing transfer route otherwise', async () => {
  for (const confirmed of [true, false]) {
    const { instance, calls } = setup(confirmed ? { groupOwnerTransferLeave: 1 } : {});
    await instance.manage('leave', { transferToActorId: '00000000-0000-4000-8000-000000000001' }, 'op');
    const leave = { operationId: 'op', action: 'leave', actorId: 'me' };
    assert.deepEqual(calls, confirmed
      ? [[roomId, '/members', 'POST', { ...leave, transferOwnerTo: '00000000-0000-4000-8000-000000000001' }, undefined]]
      : [[roomId, '/transfer', 'POST', { operationId: 'op:transfer', actorId: '00000000-0000-4000-8000-000000000001' }, 'me'],
        [roomId, '/members', 'POST', leave, undefined]]);
    assert.equal(instance.page, null);
  }
});

test('archived groups can be left or dissolved and other writes still fail closed', async () => {
  for (const [action, suffix] of [['leave', '/members'], ['dissolve', '/dissolve']]) {
    const { instance, calls } = setup({ groupLifecycleVersion: 1 });
    instance.page.snapshot.room.archived = true;
    await assert.rejects(instance.manage('update', { name: 'New name' }, 'update'), /GROUP_CLOSED/);
    await instance.manage(action, {}, 'op');
    assert.deepEqual(calls.map(call => call[1]), [suffix]);
    const closed = setup({ groupLifecycleVersion: 1 });
    closed.instance.page.snapshot.room.dissolved_at = '2026-12-25';
    await assert.rejects(closed.instance.manage(action, {}, 'op'), /GROUP_CLOSED/);
    assert.deepEqual(closed.calls, []);
  }
});

test('dissolve consumes the hidden receipt or uses the list-state action once even if that action fails', async () => {
  for (const [supportsAtomicHide, hiddenInReceipt, failFallback] of [[true, true, false], [true, false, false], [false, false, true]]) {
    const { instance, calls } = setup({ groupLifecycleVersion: 1, groupDissolveHide: Number(supportsAtomicHide),
      conversationListStateVersion: 1 });
    const listState = { conversationId: roomId, hidden: true, revision: 1 };
    const result = hiddenInReceipt ? { listState } : {};
    instance.api.manage = async (...args) => { calls.push(args); return result; };
    instance.api.listStates = async () => [];
    const hides = [];
    instance.api.hide = async (...args) => {
      hides.push(args);
      if (failFallback) throw new Error('CHAT_UNAVAILABLE');
      return listState;
    };
    assert.equal(await instance.manage('dissolve', {}, 'op'), result);
    assert.deepEqual(calls[0][3], { operationId: 'op', expectedRevision: 12,
      ...(supportsAtomicHide ? { hideFromList: true } : {}) });
    assert.deepEqual(hides, hiddenInReceipt ? [] : [[roomId, true, 0, 'op:hide']]);
    assert.deepEqual(instance.rooms, []);
    assert.equal(instance.page, null);
  }
});

test('a stale profile editor uses its opening revision while other updates use the fresh revision', async () => {
  const { instance, calls } = setup({ groupTopicMode: 1 });
  await instance.manage('update', { name: 'New name', expectedRevision: 8 }, 'profile');
  await instance.manage('update', { chatMode: 'topic' }, 'setting');
  assert.deepEqual(calls.map(call => call[3]), [
    { operationId: 'profile', name: 'New name', expectedRevision: 8 },
    { operationId: 'setting', chatMode: 'topic', expectedRevision: 12 },
  ]);
});

test('hosted resource actions work without a listing and respect explicitly disabled actions', async () => {
  const adapterSource = read('ChatResourceAdapter').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const cards = read('HostCards').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const { ChatResourceAdapter, planAllowed } = Function(stripTypeScriptTypes(adapterSource + cards) +
    '\nreturn { ChatResourceAdapter, planAllowed };')();
  const group = { ref: { id: roomId, kind: 'bot-group', collectionId: 'bot-groups' },
    blocks: [{ primitive: 'bot-group-chat', data: { openPlan: { id: 'plan' }, supportsGroupExecution: true } }] };
  const calls = [];
  const adapter = new ChatResourceAdapter(async (_device, channel, [request]) => {
    if (channel.endsWith(':get')) return group;
    calls.push(request.actionId);
    return {};
  }, 'computer');
  const workspace = read('../../pages/chat/ChatResourceWorkspace');
  const mentionsMethod = workspace.slice(workspace.indexOf('  private canReadMentions('), workspace.indexOf('  private async openMentions('));
  const canReadMentions = Function(stripTypeScriptTypes('class Page {' + mentionsMethod + '}') +
    '\nreturn new Page().canReadMentions;')();
  const data = group.blocks[0].data;
  const page = { store: { resource: group, groupData: () => data } };
  data.serverBacked = true;
  assert.equal(canReadMentions.call(page), false);
  data.supportsPersonalMask = true;
  assert.equal(canReadMentions.call(page), true);
  await adapter.act(group, 'send', { text: 'Message' });
  await adapter.act(group, 'read', { messageId: 'message' });
  await adapter.readMentions(group);
  await assert.rejects(adapter.act(group, 'mask-mentions', {}), /UNSUPPORTED_OPERATION/);
  const plan = { id: 'plan', status: 'proposed', canManage: true };
  assert.equal(planAllowed(group, plan, 'start'), true);
  plan.canManage = false;
  assert.equal(planAllowed(group, plan, 'start'), false);
  plan.canManage = true;
  group.actions = [{ id: 'send', disabled: true }, { id: 'plan-start', disabled: true }, { id: 'mask-mentions', disabled: true }];
  assert.equal(canReadMentions.call(page), false);
  await assert.rejects(adapter.act(group, 'send', { text: 'Blocked' }), /UNSUPPORTED_OPERATION/);
  assert.equal(planAllowed(group, plan, 'start'), false);
  assert.deepEqual(calls, ['send', 'read', 'mask-mentions']);
});
