import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import { canRenameChatTopic, normalizeBotGroupTopicTitle } from '../entry/src/main/ets/core/chat/groupCards.js';

const read = name => readFileSync(new URL('../entry/src/main/ets/core/chat/' + name + '.ets', import.meta.url), 'utf8');
const store = read('ChatStore');
const models = read('ChatModels');
const manage = store.slice(store.indexOf('  async manage('), store.indexOf('  async revokeInvite('));
const listState = store.slice(store.indexOf('  private mergeListState('), store.indexOf('  async loadConversations('));
const roomId = '00000000-0000-4000-8000-000000000010';
const canRename = store.slice(store.indexOf('  canRename('), store.indexOf('  topicPost()'));
const threadRoot = store.match(/^  threadRoot\(\)[\s\S]*?\n  \}/m)[0];
const Store = Function('canRenameChatTopic', 'normalizeBotGroupTopicTitle', stripTypeScriptTypes(models.replace(/^import .*$/gm, '').replace(/^export /gm, '') +
  '\nclass Store {' + manage + canRename + threadRoot + listState + "\ncapability(key) { return this.me.capabilities[key] === 1; }\n}") + '\nreturn Store;')(canRenameChatTopic, normalizeBotGroupTopicTitle);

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

test('topic rename follows desktop authority: own topics as the author, others only as a manager', async () => {
  const id = '00000000-0000-4000-8000-000000000020';
  const topic = extra => ({ id, authorId: 'me', author: { kind: 'human', name: 'Me' }, threadRootId: null, deleted: false,
    entryMode: 'topic', content: [{ type: 'text', text: 'Plan' }], ...extra });
  const other = { authorId: 'someone' };
  const rename = async (message, role, capabilities = { groupTopicRename: 1 }, title = '  Launch   plan ') => {
    const { instance, calls } = setup(capabilities, role);
    instance.page.snapshot.room.chat_mode = 'topic';
    instance.page.messages = [message];
    await instance.manage('renameTopic', { messageId: id, title }, 'op');
    return calls;
  };
  const call = actor => [[roomId, `/messages/${id}/title`, 'PATCH', { operationId: 'op', title: normalizeBotGroupTopicTitle('  Launch   plan ') }, actor]];
  assert.deepEqual(await rename(topic(), 'member'), call(undefined));
  assert.deepEqual(await rename(topic(other), 'admin'), call('me'));
  await assert.rejects(rename(topic(other), 'member'), /TOPIC_RENAME_FORBIDDEN/);
  await assert.rejects(rename(topic({ deleted: true }), 'owner'), /TOPIC_RENAME_FORBIDDEN/);
  await assert.rejects(rename(topic({ threadRootId: 'root' }), 'owner'), /TOPIC_RENAME_FORBIDDEN/);
  await assert.rejects(rename(topic(), 'owner', {}), /TOPIC_RENAME_FORBIDDEN/);
  await assert.rejects(rename(topic(), 'owner', { groupTopicRename: 1 }, '   '), /TOPIC_TITLE_REQUIRED/);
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
    blocks: [{ primitive: 'bot-group-chat', data: { openPlan: { id: 'plan' } } }] };
  const calls = [];
  const adapter = new ChatResourceAdapter(async (_device, channel, [request]) => {
    if (channel.endsWith(':get')) return group;
    calls.push(request.actionId);
    return {};
  }, 'computer');
  const store = read('ChatResourceStore');
  const mentionsMethod = store.slice(store.indexOf('  canReadMentions('), store.indexOf('  refreshMentions('));
  const canReadMentions = Function(stripTypeScriptTypes('class Page {' + mentionsMethod + '}') +
    '\nreturn new Page().canReadMentions;')();
  const data = group.blocks[0].data;
  const page = { resource: group, groupData: () => data };
  data.serverBacked = true;
  assert.equal(canReadMentions.call(page), false);
  data.supportsPersonalMask = true;
  assert.equal(canReadMentions.call(page), true);
  data.conversationKind = 'direct';
  assert.equal(canReadMentions.call(page), false);
  data.conversationKind = 'group';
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

test('a hidden notification before the dissolve response preserves success and the newly opened group', async () => {
  const { instance } = setup({ groupLifecycleVersion: 1, groupDissolveHide: 1 });
  const panel = read('../../components/chat/ChatHomePanel');
  const exited = panel.slice(panel.indexOf('  private groupExited('), panel.indexOf('  private groupBack('));
  const Panel = Function(stripTypeScriptTypes('class Panel {' + exited + '}') + '\nreturn Panel;')();
  for (const nextRoom of [undefined, 'another-room']) {
    instance.page = { snapshot: await instance.api.snapshot(roomId) };
    instance.rooms = [instance.page.snapshot.room];
    instance.listStates.clear();
    const listState = { conversationId: roomId, hidden: true, revision: 1 };
    const result = { listState };
    instance.api.manage = async () => {
      await instance.actorChanged({ changes: [{ type: 'conversation.list.changed', data: listState }] }, false);
      assert.equal(instance.page, null);
      if (nextRoom) instance.page = { snapshot: { room: { id: nextRoom } } };
      return result;
    };
    assert.equal(await instance.manage('dissolve', {}, 'dissolve-' + nextRoom), result);
    const view = Object.assign(new Panel(), {
      alive: true, settingsOpen: true, settingsGroupId: roomId, settingsDeviceId: '', mode: 'cloud',
      cloudStore: instance,
    });
    let closes = 0;
    view.closeGroup = () => { closes++; instance.page = null; };
    view.groupExited();
    assert.equal(view.settingsOpen, false);
    assert.equal(closes, nextRoom ? 0 : 1);
    assert.equal(instance.page?.snapshot.room.id, nextRoom);
    view.alive = false;
    view.closeGroup = () => assert.fail('An unmounted panel closed the active conversation');
    instance.page = null;
    view.groupExited();
  }
});

test('leave and atomic transfer-and-leave succeed when a subscription refresh clears the page first', async () => {
  const refresh = store.slice(store.indexOf('  async refresh()'), store.indexOf('  async loadOlder()'));
  class ChatHttpError extends Error { status = 403; }
  const makeRefresh = Function('ChatHttpError', 'chatError',
    stripTypeScriptTypes('class Store {' + refresh + '}') + '\nreturn new Store();');
  for (const input of [{}, { transferToActorId: '00000000-0000-4000-8000-000000000001' }]) {
    const { instance } = setup({ groupOwnerTransferLeave: 1 }, input.transferToActorId ? 'owner' : 'member');
    Object.assign(instance, {
      invalidateRead() {}, coalesce: (_key, read) => read(),
      history: { async page() { throw new ChatHttpError('FORBIDDEN'); } },
    });
    const refreshStore = makeRefresh(ChatHttpError, error => error.message);
    instance.refresh = refreshStore.refresh;
    instance.noteRoomLoadFailure = refreshStore.noteRoomLoadFailure;
    const result = {};
    instance.api.manage = async () => {
      await assert.rejects(instance.refresh(), /FORBIDDEN/);
      assert.equal(instance.page, null);
      return result;
    };
    assert.equal(await instance.manage('leave', input, 'leave'), result);
  }
});

test('a hosted write conflict refreshes once, retaining chat history on transient read failure', async () => {
  const source = read('ChatResourceStore').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  class DlError extends Error { constructor(code) { super(code); this.code = code; } }
  const ChatResourceStore = Function('DlError', 'chatError', 'chatHostAttachments', 'normalizeBotGroupTopicTitle',
    stripTypeScriptTypes(source) + '\nreturn ChatResourceStore;')(DlError, error => error.message, () => [], normalizeBotGroupTopicTitle);
  const conflict = new Error('REVISION_CONFLICT');
  const messages = ['one', 'two', 'three'].map((id, sequence) => ({
    id, kind: 'message', authorKind: 'user', content: id, sequence, createdAt: 1,
  }));
  const group = revision => ({ blocks: [{ primitive: 'bot-group-chat', data: { revision, messages } }] });
  for (const code of ['', 'TIMEOUT', 'NOT_FOUND', 'FORBIDDEN']) {
    let reads = 0, fail = false;
    const instance = new ChatResourceStore('account', 'group', {
      async act() { throw conflict; },
      async get() { reads++; if (fail && code) throw new DlError(code); return group(fail ? 3 : 2); },
    }, {});
    await instance.refresh();
    fail = true;
    await assert.rejects(instance.perform('update', { expectedRevision: 2 }), error => error === conflict);
    assert.equal(reads, 2);
    const unavailable = code === 'NOT_FOUND' || code === 'FORBIDDEN';
    assert.equal(instance.resourceUnavailable, unavailable);
    assert.equal(instance.groupData()?.revision, unavailable ? undefined : code ? 2 : 3);
    assert.deepEqual(instance.messages.map(message => message.id), unavailable ? [] : ['one', 'two', 'three']);
    assert.equal(instance.error, code);
  }
});

test('group settings close on external removal or dissolution and use the exit callback for their own mutation', async () => {
  const sheet = read('../../components/chat/settings/GroupSettingsSheet');
  const methods = ['aboutToAppear', 'sync', 'run', 'exit'].map(name => {
    const start = sheet.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'));
    return sheet.slice(start, sheet.indexOf('\n  }', start) + 4);
  }).join('\n');
  const Sheet = Function('$r', stripTypeScriptTypes('class Sheet {' + methods + '}') + '\nreturn Sheet;')(key => key);
  for (const next of [undefined, { dissolved: true }]) {
    const view = new Sheet(), events = [];
    let data, changed, finish;
    Object.assign(view, {
      pages: [],
      source: {
        read: () => data, candidates: () => [],
        onChanged(fn) { changed = fn; return () => {}; },
        perform: () => new Promise(resolve => { finish = resolve; }),
      },
      registerClose() {}, onClose: () => events.push('close'), onExited: () => events.push('exit'),
    });
    view.aboutToAppear();
    assert.deepEqual(events, []);
    data = { id: 'group' };
    changed();
    assert.equal(view.data, data);
    changed();
    assert.deepEqual(events, []);
    data = next;
    changed();
    assert.deepEqual(events, ['close']);
    events.length = 0;
    data = { id: 'group' };
    changed();
    const pending = view.exit('dissolve', {});
    data = next;
    changed();
    assert.deepEqual(events, []);
    finish();
    await pending;
    assert.deepEqual(events, ['exit']);
  }
});

test('host messages distinguish local authors without a flag from other users in connected groups', () => {
  const source = read('ChatResourceStore').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const chatHostMessages = Function('chatHostAttachments', 'normalizeBotGroupTopicTitle', stripTypeScriptTypes(source) + '\nreturn chatHostMessages;')(() => [], normalizeBotGroupTopicTitle);
  const messages = [
    { authorKind: 'user' }, { authorKind: 'user', isSelf: false },
    { authorKind: 'user', isSelf: true }, { authorKind: 'bot' },
  ].map((row, sequence) => ({ ...row, id: String(sequence), content: 'Hi', sequence, createdAt: 1, kind: 'message' }));
  const resource = { blocks: [{ primitive: 'bot-group-chat', data: { messages } }] };
  assert.deepEqual(chatHostMessages(resource).map(message => message.isSelf), [true, false, true, false]);
  const data = { messages: [{ ...messages[0], canRenameTopic: true, title: ' Launch ' }], supportsTopicRename: true, supportsTopicRenameManagement: true };
  const renamed = change => {
    const [message] = chatHostMessages({ blocks: [{ primitive: 'bot-group-chat', data: { ...data, ...change } }] });
    return [message.title, message.canRename];
  };
  assert.deepEqual(renamed({}), ['Launch', true]);
  assert.deepEqual(renamed({ supportsTopicRenameManagement: false }), ['Launch', false]);
  assert.deepEqual(renamed({ dissolvedAt: 1 }), ['Launch', false]);
});
