import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import { loadGroupProcess } from '../entry/src/main/ets/core/chat/groupCards.js';

const root = new URL('../entry/src/main/ets/core/', import.meta.url);
const read = path => readFileSync(new URL(path + '.ets', root), 'utf8');
const source = ['messages/UrlTextBoundary', 'messages/MarkdownParser', 'messages/MarkdownTableLayout', 'chat/ChatCards']
  .map(read).join('\n').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const { parseMarkdown, buildMarkdownTableColumnWidths, chatCards, chatProcess, chatModeNotice } =
  Function(stripTypeScriptTypes(source) + '\nreturn { parseMarkdown, buildMarkdownTableColumnWidths, chatCards, chatProcess, chatModeNotice };')();

test('human group markdown preserves explicit line breaks and still parses emphasis', () => {
  const content = 'First **line**\nnext line\n\nLast paragraph';
  const [body, ...rest] = parseMarkdown(content, true);
  assert.deepEqual(rest, []);
  assert.equal(body.text, 'First **line**\nnext line\n\nLast paragraph');
  assert.deepEqual(body.inlineTokens.map(token => [token.kind, token.value]), [
    ['text', 'First '], ['strong', 'line'], ['text', '\nnext line'], ['text', '\n\n'], ['text', 'Last paragraph'],
  ]);
  assert.equal(parseMarkdown(content)[0].text, 'First **line** next line');
});

test('the message table adapts to its own viewport and keeps wide columns readable', () => {
  const [table] = parseMarkdown('| item | price | status |\n| --- | --- | --- |\n| Rice | 20 | Paid |');
  const renderer = read('../components/MessageContent');
  const widthMethod = renderer.slice(renderer.indexOf('  private tableColumnWidths('), renderer.indexOf('  private tableColumnIndexes('));
  const resize = renderer.slice(renderer.indexOf('    .onAreaChange((_previous: Area, area: Area)'));
  const onResize = resize.slice(resize.indexOf('{') + 1, resize.indexOf('    })'));
  const view = Function('buildMarkdownTableColumnWidths',
    stripTypeScriptTypes('class View {' + widthMethod + 'resize(b, area) {' + onResize + '}}') + '\nreturn new View();')(
    buildMarkdownTableColumnWidths);
  view.tableViewports = new Map();
  view.tableWidths = new Map();
  view.resize(table, { width: 256 });
  assert.deepEqual(view.tableColumnWidths(table), [96, 96, 96]);
  view.resize(table, { width: 401 });
  assert.deepEqual(view.tableColumnWidths(table), [134, 134, 133]);
  view.resize(table, { width: 256 });
  assert.deepEqual(view.tableColumnWidths(table), [96, 96, 96]);
});

test('work records produce a process row instead of a titleless card', () => {
  const work = { type: 'card', namespace: 'cindy.work-record', schemaRevision: 1, fallback: '',
    data: { groupId: 'room', sessionId: 'task', clientId: 'anchor', executionId: 'execution', durationMs: 17000 } };
  const emptyTask = { type: 'card', namespace: 'cindy.task', schemaRevision: 1, data: { title: ' ', state: 'completed' } };
  const message = { id: 'message', content: [work, emptyTask] };
  assert.deepEqual(chatCards(message), []);
  assert.equal(chatProcess(message, 'room').durationMs, 17000);
  assert.equal(chatProcess(message, 'different room'), undefined);
  assert.equal(chatProcess({ ...message, deleted: true }, 'room'), undefined);
});

test('mode dividers use structured metadata only', () => {
  const body = { type: 'text', text: 'eno switched this group to Topic Mode' };
  const event = { type: 'card', namespace: 'cindy.chat-mode-changed', schemaRevision: 1, data: { chatMode: 'topic', actorName: 'eno' } };
  assert.equal(chatModeNotice({ origin: 'system', content: [body] }), undefined);
  assert.deepEqual(chatModeNotice({ origin: 'system', content: [body, event] }), { chatMode: 'topic', actorName: 'eno' });
  assert.equal(chatModeNotice({ origin: 'integration', content: [event] }), undefined);
  assert.equal(chatModeNotice({ origin: 'system', content: [event], threadRootId: 'thread' }), undefined);
});

test('the inline process shows commentary and tools before the next prompt, and discards a cancelled result', async () => {
  const rows = [
    { clientId: 'anchor', role: 'user', content: 'question' },
    { clientId: 'comment', role: 'assistant', content: 'Checking the totals.', agentMeta: { assistantPhase: 'commentary' } },
    { clientId: 'use', role: 'tool_use', content: { toolName: 'Read', input: {} } },
    { clientId: 'private', role: 'assistant', content: 'private', agentMeta: { assistantPhase: 'commentary', botPrivateReply: true } },
    { clientId: 'done', role: 'assistant', content: 'answer', agentMeta: { assistantPhase: 'final_answer', turnCompleted: true } },
    { clientId: 'next', role: 'user', content: 'next question' },
  ];
  const readPage = async id => { assert.equal(id, 'anchor'); return rows; };
  const result = await loadGroupProcess({ clientId: 'anchor' }, readPage, () => false);
  assert.deepEqual(result.entries.map(row => [row.kind, row.value]), [['text', 'Checking the totals.'], ['tool', 'Read']]);
  assert.deepEqual((await loadGroupProcess({ clientId: 'anchor' }, readPage, () => true)).entries, []);
});

function richSender(page) {
  const source = read('../pages/chat/' + page);
  const start = source.indexOf('  private async sendRich(');
  const method = source.slice(start, source.indexOf('\n  }', start) + 4);
  return Function(stripTypeScriptTypes('class Page {' + method + '}') + '\nreturn new Page();')();
}

test('a cloud rich button sends to the current topic and mentions the active source bot', async () => {
  const calls = [];
  const workspace = richSender('ChatWorkspace');
  workspace.store = {
    page: { threadRootId: 'topic', snapshot: { room: { kind: 'group' }, members: [{ id: 'bot', state: 'joined' }] } },
    threadRoot: () => ({ locked: false }),
    async send(body) { calls.push(body); },
  };
  const source = { authorId: 'bot', author: { kind: 'bot' } };
  assert.equal(await workspace.sendRich(source, 'Button message', 'operation'), true);
  assert.deepEqual(calls, [{ operationId: 'operation', threadRootId: 'topic',
    mentions: ['bot'], content: [{ type: 'text', text: 'Button message' }] }]);
  workspace.store.threadRoot = () => ({ locked: true });
  assert.equal(await workspace.sendRich(source, 'Locked topic', 'other'), false);
  assert.equal(calls.length, 1);
});

test('a hosted group rich button uses the current group and never sends a topic reply to the main timeline', async () => {
  const calls = [];
  const workspace = richSender('ChatResourceWorkspace');
  workspace.store = {
    groupData: () => ({ members: [{ botId: 'bot', status: 'active' }] }),
    async send(...args) { calls.push(args); },
  };
  const source = { authorBotId: 'bot', authorKind: 'bot' };
  assert.equal(await workspace.sendRich(source, 'Button message', 'operation'), true);
  assert.deepEqual(calls, [['Button message', ['bot'], 'operation']]);
  workspace.topicId = 'topic';
  assert.equal(await workspace.sendRich(source, 'Topic only', 'other'), false);
  assert.equal(calls.length, 1);
});
