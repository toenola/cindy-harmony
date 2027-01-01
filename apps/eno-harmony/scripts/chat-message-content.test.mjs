import { rejectedRichColumns } from '../entry/src/main/ets/core/messages/portable/taskPresentation.js';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import { chatTopicTitle, loadGroupProcess, normalizeBotGroupTopicTitle } from '../entry/src/main/ets/core/chat/groupCards.js';

const root = new URL('../entry/src/main/ets/core/', import.meta.url);
const read = path => readFileSync(new URL(path + '.ets', root), 'utf8');
const source = ['messages/UrlTextBoundary', 'messages/MarkdownParser', 'messages/MarkdownTableLayout', 'chat/ChatCards', 'chat/HostCards']
  .map(read).join('\n').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const { parseMarkdown, buildMarkdownTableColumnWidths, chatCards, chatBodyText, hostChatBody, chatProcess, chatModeNotice } =
  Function(stripTypeScriptTypes(source) + '\nreturn { parseMarkdown, buildMarkdownTableColumnWidths, chatCards, chatBodyText, hostChatBody, chatProcess, chatModeNotice };')();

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
  view.initialTableWidth = 396;
  assert.deepEqual(view.tableColumnWidths(table), [132, 132, 132]);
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
  assert.deepEqual(result.segments.map(row => [row.kind, row.text, row.lines.length]), [['text', 'Checking the totals.', 0], ['work', '', 1]]);
  assert.deepEqual((await loadGroupProcess({ clientId: 'anchor' }, readPage, () => true)).segments, []);
});

test('the inline process groups tools between commentary and names them like the task page', async () => {
  const tool = (clientId, toolName, input) => ({ clientId, role: 'tool_use', toolUseId: clientId, content: { toolName, input } });
  const rows = [
    { clientId: 'anchor', role: 'user', content: 'question' },
    { clientId: 'thought', role: 'thinking', content: 'private reasoning' },
    { clientId: 'comment', role: 'assistant', content: 'Checking the logs.', agentMeta: { assistantPhase: 'commentary' } },
    tool('bare', 'exec', null),
    tool('query', 'mcp:orders:mysql_execute_sql', { sql: 'select 1' }),
    tool('read', 'Read', { file_path: '/work/report.md' }),
    { clientId: 'done', role: 'assistant', content: 'answer', agentMeta: { assistantPhase: 'final_answer', turnCompleted: true } },
  ];
  const { segments } = await loadGroupProcess({ clientId: 'anchor' }, async id => id === 'anchor' ? rows : rows.slice(-1), () => false);
  const naming = ['tasks/TaskModels', 'messages/WaitDuration', 'messages/HistoryLinePresentation'].map(read).join('\n')
    .replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '');
  const formatHistoryWorkLine = Function(stripTypeScriptTypes(naming) + '\nreturn formatHistoryWorkLine;')();
  const label = line => formatHistoryWorkLine(line, (key, args) => [key.replace('v132_history_action_', ''), ...args].join(' ').trim());
  assert.deepEqual(segments.map(row => row.kind), ['work', 'text', 'work']);
  assert.equal(segments[0].title, undefined);
  assert.doesNotMatch(JSON.stringify(segments), /private reasoning/);
  assert.deepEqual(segments[2].lines.map(label), ['run_command', 'use orders · mysql execute sql', 'read report.md']);
  assert.equal(label(segments[2].title), 'read report.md');
});

function richSender(page) {
  const source = read('../pages/chat/' + page);
  const method = ['private async sendRich', 'private followOwnSend'].map(name => {
    const start = source.indexOf('  ' + name + '(');
    return source.slice(start, source.indexOf('\n  }', start) + 4);
  }).join('\n');
  return Function(stripTypeScriptTypes('class Page {' + method + '}') + '\nreturn new Page();')();
}

test('a cloud rich button sends to the current topic and mentions the active source bot', async () => {
  const calls = [];
  const workspace = richSender('ChatWorkspace');
  workspace.store = {
    page: { threadRootId: 'topic', snapshot: { room: { kind: 'group' }, members: [{ id: 'bot', state: 'joined' }] } },
    threadRoot: () => ({ locked: false }),
    async send(body, _quote, enqueued) { calls.push(body); enqueued(); },
  };
  let bottom = 0;
  Object.assign(workspace, { alive: true, hasNewMessages: true, timelineScroll: { jumpLatest() { bottom++; } } });
  const source = { authorId: 'bot', author: { kind: 'bot' } };
  assert.equal(await workspace.sendRich(source, 'Button message', 'operation'), true);
  assert.deepEqual(calls, [{ operationId: 'operation', threadRootId: 'topic',
    mentions: ['bot'], content: [{ type: 'text', text: 'Button message' }] }]);
  workspace.store.threadRoot = () => ({ locked: true });
  assert.equal(await workspace.sendRich(source, 'Locked topic', 'other'), false);
  assert.equal(calls.length, 1);
  assert.equal(bottom, 1);
  assert.equal(workspace.hasNewMessages, false);
});

test('a hosted group rich button uses the current group and never sends a topic reply to the main timeline', async () => {
  const calls = [];
  const workspace = richSender('ChatResourceWorkspace');
  workspace.store = {
    groupData: () => ({ members: [{ botId: 'bot', status: 'active' }] }),
    async send(text, mentions, id, attachments, enqueued) {
      calls.push([text, mentions, id, attachments]);
      enqueued();
    },
  };
  let bottom = 0;
  Object.assign(workspace, { alive: true, hasNewMessages: true, timelineScroll: { jumpLatest() { bottom++; } } });
  const source = { authorBotId: 'bot', authorKind: 'bot' };
  assert.equal(await workspace.sendRich(source, 'Button message', 'operation'), true);
  assert.deepEqual(calls, [['Button message', ['bot'], 'operation', []]]);
  assert.equal(bottom, 1);
  assert.equal(workspace.hasNewMessages, false);
  workspace.topicId = 'topic';
  assert.equal(await workspace.sendRich(source, 'Topic only', 'other'), false);
  assert.equal(calls.length, 1);
});

function methods(path, ...names) {
  const source = read(path);
  return names.map(name => {
    const start = source.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'));
    assert.notEqual(start, -1, name);
    return source.slice(start, source.indexOf('\n  }', start) + 4);
  }).join('\n');
}

function componentMethods(path, names, globals = {}) {
  return Function(...Object.keys(globals), stripTypeScriptTypes('class Component {' + methods(path, ...names) + '}') +
    '\nreturn new Component();')(...Object.values(globals));
}

test('tapping a copied markdown image token still opens the gallery for its own message', () => {
  const task = componentMethods('../pages/TaskPage', ['ensureInlineImageSources', 'openMarkdownGallery']);
  const opens = [];
  Object.assign(task, {
    markdownGalleries: new Map(), messageGalleries: new WeakMap(),
    markdownImageRef: token => token, ensureImageSource() {}, openGalleryUrls: (...args) => opens.push(args),
  });
  const first = parseMarkdown('![shared](https://example.test/shared.png) ![first](https://example.test/1.png)')[0].inlineTokens;
  const second = parseMarkdown('![shared](https://example.test/shared.png) ![second](https://example.test/2.png)')[0].inlineTokens;
  task.ensureInlineImageSources(first, []);
  task.ensureInlineImageSources(second, []);
  task.openMarkdownGallery(structuredClone(second[0]));
  task.openMarkdownGallery(structuredClone(first[0]));
  assert.deepEqual(opens, [
    ['https://example.test/shared.png', ['https://example.test/shared.png', 'https://example.test/2.png']],
    ['https://example.test/shared.png', ['https://example.test/shared.png', 'https://example.test/1.png']],
  ]);
});

test('a rich image opens a message gallery in display order with Markdown images and repeated URLs', () => {
  const raw = read('messages/RichAnswer').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const { richGalleryMarkdown, splitRichAnswer } = Function('rejectedRichColumns', stripTypeScriptTypes(raw) +
    '\nreturn { richGalleryMarkdown, splitRichAnswer };')(rejectedRichColumns);
  const content = read('../components/MessageContent');
  const gallerySource = content.slice(content.indexOf('export function richMessageImageUrls'), content.indexOf('\n@Builder'));
  const collect = Function('parseMarkdown', 'richGalleryMarkdown', stripTypeScriptTypes(gallerySource.replace('export ', '')) +
    '\nreturn richMessageImageUrls;')(parseMarkdown, richGalleryMarkdown);
  const url = name => 'https://example.test/' + name + '.png';
  const images = ['second', 'first', 'third'].map((name, index) => JSON.stringify({
    version: index === 0 ? 1 : undefined, seq: index + 1, op: 'create', id: 'photo' + index, kind: 'image',
    props: { src: url(name) },
  }));
  const message = ['![first](' + url('first') + ')', '', '```cindy-ui', ...images, '```', '',
    '![last](' + url('last') + ')'].join('\n');
  const parts = splitRichAnswer(message).map(part => ({ ...part, complete: true, mdBlocks: parseMarkdown(part.source) }));
  const gallery = collect(parts, () => new Map());
  const expected = ['first', 'second', 'third', 'last'].map(url);
  assert.deepEqual(gallery, expected);
  const task = componentMethods('../pages/TaskPage', ['openMarkdownGallery']);
  const opens = [];
  Object.assign(task, { markdownGalleries: new Map(), openGalleryUrls: (...args) => opens.push(args) });
  task.openMarkdownGallery({ url: url('third'), seq: 0 }, gallery);
  assert.deepEqual(opens, [[url('third'), expected]]);
});

test('only cards actually rendered disappear from body text, including a hosted plan with an available card', () => {
  const message = { id: 'm', content: [
    { type: 'text', text: 'Body' },
    { type: 'card', namespace: 'cindy.task', schemaRevision: 2, data: { title: 'Shown', state: 'done' }, fallback: 'Task card' },
    { type: 'card', namespace: 'cindy.plan', schemaRevision: 1, data: {}, fallback: 'Plan card' },
    { type: 'card', namespace: 'cindy.task', schemaRevision: 2, data: { title: '', state: 'done' }, fallback: 'Empty title fallback' },
    { type: 'card', namespace: 'cindy.task', schemaRevision: 2, data: { title: 'Unknown', state: 'unrecognized' }, fallback: 'Unknown state fallback' },
  ] };
  assert.deepEqual(chatCards(message).map(card => card.title), ['Shown', 'Plan card']);
  assert.equal(chatBodyText(message), 'Body\nEmpty title fallback\nUnknown state fallback');
  const resource = { blocks: [{ primitive: 'bot-group-chat', data: { plans: [{ id: 'p' }] } }] };
  assert.equal(hostChatBody('Plan card', resource, { kind: 'plan', planId: 'p' }), '');
  assert.equal(hostChatBody('Missing plan fallback', resource, { kind: 'plan', planId: 'gone' }), 'Missing plan fallback');
  assert.equal(hostChatBody('Task commentary', resource, { kind: 'message', task: { taskId: 't' } }), 'Task commentary');
});

test('group block selection is disabled independently of task streaming selection', () => {
  const view = componentMethods('../components/MessageContent', ['blockCopyOption', 'blockSelectionMode'], {
    CopyOptions: { LocalDevice: 'local', None: 'none' },
    TextSelectableMode: { SELECTABLE_UNFOCUSABLE: 'selectable', UNSELECTABLE: 'unselectable' },
  });
  view.selectable = false;
  view.allowBlockSelection = true;
  assert.deepEqual([view.blockCopyOption(), view.blockSelectionMode()], ['local', 'selectable']);
  view.allowBlockSelection = false;
  assert.deepEqual([view.blockCopyOption(), view.blockSelectionMode()], ['none', 'unselectable']);
});

test('my group messages preserve Markdown punctuation and whitespace and still highlight mentions', () => {
  const markdownTypes = Function(stripTypeScriptTypes(source) + '\nreturn { InlineToken, MdBlock };')();
  const view = componentMethods('../components/chat/ChatMessageBody', ['blocks', 'literalBlocks', 'prepareTokens'],
    { ...markdownTypes, parseMarkdown });
  const text = '  **bold**\n\n  @Ada code';
  Object.assign(view, {
    content: text, plain: true, rich: false,
    mentions(value) {
      const i = value.indexOf('@Ada');
      return i < 0 ? [{ text: value, tone: 'text' }] :
        [{ text: value.slice(0, i), tone: 'text' }, { text: '@Ada', tone: 'plain' }, { text: value.slice(i + 4), tone: 'text' }];
    },
  });
  const [block] = view.blocks();
  assert.equal(block.inlineTokens[0].value, text);
  assert.deepEqual(view.prepareTokens(block.inlineTokens).map(t => [t.kind, t.value]), [
    ['text', '  **bold**\n\n  '], ['mention', '@Ada'], ['text', ' code'],
  ]);
  view.plain = false;
  assert.equal(view.blocks()[0].inlineTokens.some(t => t.kind === 'strong'), true);
});

test('a reaction update refreshes the badges without replacing the process row', () => {
  const timeline = componentMethods('../components/chat/ChatTimeline', ['rowKey', 'liveReactions']);
  const message = { id: 'm', authorId: 'bot', revision: 1, content: [{ type: 'text', text: 'hello' }] };
  Object.assign(timeline, { messages: [message], canLock: () => false, canRename: () => false, author: () => 'Bot' });
  const key = timeline.rowKey(message);
  const updated = { ...message, revision: 2, reactions: [{ emoji: '👍', count: 1, me: true }] };
  timeline.messages = [updated];
  assert.equal(timeline.rowKey(updated), key);
  assert.deepEqual(timeline.liveReactions('m'), updated.reactions);
  assert.notEqual(timeline.rowKey({ ...updated, content: [{ type: 'text', text: 'edited' }] }), key);
});

test('returning to an expanded process retries an interrupted read but not an already loaded one', () => {
  const line = componentMethods('../components/chat/ChatProcessLine', ['foregroundChanged']);
  let loads = 0;
  Object.assign(line, { expanded: true, pending: true, loaded: false, failed: false, request: 1, load() { loads++; } });
  line.foreground = false;
  line.foregroundChanged();
  assert.equal(line.pending, false);
  assert.equal(line.request, 2);
  line.foreground = true;
  line.foregroundChanged();
  assert.equal(loads, 1);
  line.failed = true;
  line.foregroundChanged();
  assert.equal(loads, 2);
  line.loaded = true;
  line.foregroundChanged();
  assert.equal(loads, 2);
});

test('ordinary Markdown and HTML image tokens render alt text without constructing remote images', () => {
  const parser = Function(stripTypeScriptTypes(source) + '\nreturn { InlineToken, MdBlock };')();
  const richSource = read('messages/RichAnswer').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const { hasRichAnswer, splitRichAnswer } = Function(stripTypeScriptTypes(richSource) +
    '\nreturn { hasRichAnswer, splitRichAnswer };')();
  const markdown = '![chart](https://example.test/chart.png)\n\n<img src="https://example.test/logo.png" alt="logo">';
  const requests = [], labels = [];
  const chain = new Proxy({}, { get: () => () => chain });
  const view = componentMethods('../components/chat/ChatMessageBody', ['blocks', 'literalBlocks', 'parts', 'publicImage'], {
    ...parser, parseMarkdown,
    buildRichParts: (_key, text) => hasRichAnswer(text) ? splitRichAnswer(text) : [],
    Image: url => { requests.push(url); return chain; },
    Text: label => { labels.push(label); return chain; },
    readingFont: () => 12, UI_FONT_CAPTION: 12, $r: key => key,
    TextSelectableMode: { UNSELECTABLE: 'unselectable' },
    ImageFit: { Contain: 'contain' },
  });
  Object.assign(view, { content: markdown, rich: true });
  const tokens = view.blocks().flatMap(block => block.inlineTokens).filter(token => token.kind === 'image');
  assert.equal(tokens.length, 2);
  tokens.forEach(token => view.publicImage(token));
  assert.deepEqual(requests, []);
  assert.deepEqual(labels, ['[chart]', '[logo]']);
  view.content += '\n\n```cindy-ui\n{"version":1,"seq":1,"op":"create","id":"heading","kind":"heading"}\n```';
  tokens.forEach(token => view.publicImage(token));
  view.publicImage({ ...tokens[0], url: 'http://example.test/chart.png' });
  assert.deepEqual(requests, ['https://example.test/chart.png', 'https://example.test/logo.png']);
  assert.deepEqual(labels, ['[chart]', '[logo]', '[chart]']);
});

test('parsed rich tables resolve row expressions, formatted values, links and edits', async () => {
  const { projectRichTable, editRichTable, projectRichSteps, richContentValues } = await import('../entry/src/main/ets/core/messages/richAnswerContent.js');
  const raw = read('messages/RichAnswer').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const RichAnswerStream = Function('rejectedRichColumns', stripTypeScriptTypes(raw) + '\nreturn RichAnswerStream;')(rejectedRichColumns);
  const columns = [
    { key: 'name', label: '商户', align: 'left', link: 'url', input: 'text' },
    { key: 'orders', label: '订单量', input: 'number' },
    { key: 'total', label: '应付', value: { op: 'mul', args: [{ ref: 'row.orders' }, { ref: 'price' }] } },
  ];
  const create = [
    { version: 1, seq: 1, op: 'create', id: 'report', kind: 'table',
      props: { columns, rows: { op: 'sort', args: [{ ref: 'items' }, 'orders', 'desc'] } } },
    { seq: 2, op: 'create', id: 'review', kind: 'table', props: { columns, bind: 'rows',
      default: [{ name: 'Ada', orders: 2, url: 'https://example.test/' }] } },
    { seq: 3, op: 'create', id: 'steps', kind: 'steps', props: { items: [{ name: 'Review', status: 'completed', approver: 'Ada' }] } },
    { seq: 4, op: 'create', id: 'badge', kind: 'badge', props: { text: 'Ready' } },
  ];
  const doc = new RichAnswerStream().update(create.map(line => JSON.stringify(line)).join('\n'), true);
  assert.equal(doc.issues, 0);
  const price = 5.25;
  const report = projectRichTable(doc.nodes.get('report'), { price, items: [
    { name: 'Small', orders: 1 }, { name: 'Rice | Tea', orders: 2000 },
  ] });
  assert.deepEqual(report.headings, ['商户', '订单量', '应付']);
  assert.equal(report.rows[0][0].text, 'Rice | Tea');
  assert.equal(report.rows[0][2].text, (10500).toLocaleString());
  assert.equal(report.rows[0][2].align, 'right');
  const review = doc.nodes.get('review');
  const values = richContentValues(doc.nodes, new Map([['price', price]]), new Map());
  assert.equal(projectRichTable(review, values).rows[0][0].link, 'https://example.test/');
  const rows = JSON.parse(editRichTable(review, values, 0, 1, '6'));
  assert.deepEqual(rows, [{ name: 'Ada', orders: 6, url: 'https://example.test/' }]);
  const edited = richContentValues(doc.nodes, new Map([['price', price]]), new Map([['rows', rows]]));
  assert.equal(projectRichTable(review, edited).rows[0][2].text, (31.5).toLocaleString());
  assert.deepEqual(projectRichSteps(doc.nodes.get('steps'), {}), [{ label: 'Review', status: 'done', detail: 'Ada' }]);
});

test('rich images preserve raw remote filesystem paths through Markdown tokenization', () => {
  const raw = read('messages/RichAnswer').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const richMediaMarkdown = Function(stripTypeScriptTypes(raw) + '\nreturn richMediaMarkdown;')();
  for (const src of [
    '/Users/eno/Library/Application Support/Cindy/报表 (1) 25%.png',
    'file:///Users/eno/Library/Application%20Support/Cindy/报表%20(1)%2025%25.png',
    'https://example.test/chart%20(1).png',
  ]) {
    const markdown = richMediaMarkdown({ kind: 'image', props: { src } }, '', '');
    const tokens = parseMarkdown(markdown)[0].inlineTokens;
    assert.deepEqual(tokens.map(token => [token.kind, token.url]), [['image', src]]);
  }
});

test('entry selects an explicit target ahead of unread and defaults to the newest row', () => {
  const source = read('chat/ChatTimelinePresentation').replace(/^export /gm, '');
  const chatEntryIndex = Function(stripTypeScriptTypes(source) + '\nreturn chatEntryIndex;')();
  const ids = ['early', 'unread', 'recent', 'newest'];
  assert.equal(chatEntryIndex(ids, '', ''), -1);
  assert.equal(chatEntryIndex(ids, '', 'unread'), 1);
  assert.equal(chatEntryIndex(ids, '', 'early'), -1);
  assert.equal(chatEntryIndex(ids, '', 'early', true), 0);
  assert.equal(chatEntryIndex(ids, 'early', 'unread'), 0);
  assert.equal(chatEntryIndex(['older', ...ids], 'recent', 'unread'), 3);
  assert.equal(chatEntryIndex(['topic', 'reply-one', 'reply-two'], '', ''), -1);
  assert.equal(chatEntryIndex([], '', ''), -1);
});

test('computer group entry uses the read receipt, host read time or topic unread count', () => {
  const presentation = read('chat/ChatTimelinePresentation').replace(/^export /gm, '');
  const { chatEntryIndex } = Function(stripTypeScriptTypes(presentation) + '\nreturn { chatEntryIndex };')();
  const view = componentMethods('../pages/chat/ChatResourceWorkspace', ['entryIndex', 'listedMessages', 'enterTopic', 'messageIds', 'restoredReadingPosition'], {
    chatEntryIndex,
    compareChatSequence: (a, b) => Number(BigInt(a) - BigInt(b)),
  });
  const messages = [
    { id: 'root', kind: 'message', createdAt: 1, serverSequence: '1', threadUnreadCount: 1 },
    { id: 'second', kind: 'message', createdAt: 2, serverSequence: '2' },
    { id: 'own', kind: 'message', createdAt: 3, serverSequence: '3', isSelf: true },
    { id: 'reply-old', threadRootId: 'root', kind: 'message' },
    { id: 'reply-new', threadRootId: 'root', kind: 'message' },
    { id: 'reply-mine', threadRootId: 'root', kind: 'message', isSelf: true },
  ];
  const store = { messages, groupData: () => ({ readSequence: '1' }), resource: {} };
  Object.assign(view, { store, topicId: '', timelineScroll: { readingPosition: () => undefined } });
  assert.equal(view.entryIndex(), 1);
  store.groupData = () => ({});
  store.resource.display = { lastReadAt: 1 };
  assert.equal(view.entryIndex(), 1);
  store.resource.display = {};
  assert.equal(view.entryIndex(), -1);
  view.enterTopic('root');
  assert.equal(view.entryIndex(), 2);
  messages[0].threadUnreadCount = 2;
  assert.equal(view.entryIndex(), 1);
  view.topicId = '';
  assert.equal(view.entryIndex(), 0);
  view.timelineScroll.readingPosition = () => ({ id: 'second', y: 26, atEnd: false });
  view.enterTopic('root');
  view.topicId = '';
  assert.equal(view.entryIndex(), 1);
  view.timelineScroll.readingPosition = () => ({ id: 'own', y: 16, atEnd: true });
  view.enterTopic('root');
  view.topicId = '';
  assert.equal(view.entryIndex(), -1);
  store.messages = messages.filter(message => message.id !== 'own');
  assert.equal(view.entryIndex(), 0);
});

test('selecting a mention from a topic lands on the target in the main timeline', async () => {
  const presentation = read('chat/ChatTimelinePresentation').replace(/^export /gm, '');
  const chatEntryIndex = Function(stripTypeScriptTypes(presentation) + '\nreturn chatEntryIndex;')();
  const view = componentMethods('../pages/chat/ChatWorkspace', ['selectMention']);
  const timeline = componentMethods('../components/chat/ChatTimeline', ['entryIndex'], { chatEntryIndex });
  const mention = { id: 'mention', threadRootId: '' };
  const store = {
    async locate(message, active) {
      assert.equal(active(), true);
      view.readingPosition = { id: 'previously-visible', y: 26, atEnd: false };
      return message.id;
    },
  };
  Object.assign(view, { store, menu: 'mentions', alive: true, foreground: true,
    mentionDwell: { clear() {} }, updateMentionRead() {} });
  await view.selectMention(mention);
  Object.assign(timeline, {
    messageIds: () => ['topic', 'previously-visible', 'mention'],
    readingPosition: view.readingPosition, targetMessage: view.targetMessage,
  });
  assert.equal(timeline.entryIndex(), 2);
});

test('rebuilding the main timeline after fullscreen input drops used topic anchors and preserves pending ones', () => {
  const presentation = read('chat/ChatTimelinePresentation').replace(/^export /gm, '');
  const chatEntryIndex = Function(stripTypeScriptTypes(presentation) + '\nreturn chatEntryIndex;')();
  const cloud = componentMethods('../pages/chat/ChatWorkspace', ['changeFullScreen']);
  const timeline = componentMethods('../components/chat/ChatTimeline', ['entryIndex'], { chatEntryIndex });
  const host = componentMethods('../pages/chat/ChatResourceWorkspace',
    ['changeFullScreen', 'enterTopic', 'entryIndex', 'listedMessages', 'messageIds', 'restoredReadingPosition'], { chatEntryIndex });
  const position = { id: 'previously-visible', y: 26, atEnd: false };
  const ids = ['topic', position.id, 'newest'];
  const messages = ids.map(id => ({ id, kind: 'message' }));
  Object.assign(timeline, { messageIds: () => ids, targetMessage: '' });
  Object.assign(host, { store: { messages, groupData: () => ({}) }, topicId: '',
    timelineScroll: { readingPosition: () => position } });

  cloud.topicReturnPosition = position;
  cloud.changeFullScreen(true);
  cloud.changeFullScreen(false);
  assert.equal(cloud.topicReturnPosition, position);
  cloud.readingPosition = position;
  timeline.readingPosition = cloud.readingPosition;
  assert.equal(timeline.entryIndex(), 1);
  cloud.changeFullScreen(true);
  cloud.changeFullScreen(false);
  timeline.readingPosition = cloud.readingPosition;
  assert.equal(timeline.entryIndex(), -1);

  host.enterTopic('topic');
  host.changeFullScreen(true);
  host.changeFullScreen(false);
  host.topicId = '';
  assert.equal(host.entryIndex(), 1);
  host.changeFullScreen(true);
  host.changeFullScreen(false);
  assert.equal(host.entryIndex(), -1);
});

test('cloud and hosted mention panels display the localized empty state only with no rows', () => {
  const key = 'app.string.group169_mentions_empty';
  const cases = [
    ['ChatWorkspace', 'panelContent', { menu: 'mentions', version: 0, panelLoaded: true, panelRows() { return this.rows; } }],
    ['ChatResourceWorkspace', 'mentionsContent', { version: 0, mentionsBusy: false, mentionError: '' }],
  ];
  for (const [page, builder, initial] of cases) {
    const content = methods('../pages/chat/' + page, builder);
    const branch = content.match(/else if (\([^\n]+\)) \{\n +(UiEmptyState\(\{ heading: \$r\('app.string.group169_mentions_empty'\) \}\))\n +}/);
    assert.ok(branch, page);
    const headings = [];
    const render = Function('UiEmptyState', '$r', 'return function () { if ' + branch[1] + ' ' + branch[2] + '; }')(
      ({ heading }) => headings.push(heading), value => value);
    const state = { ...initial, rows: [], store: { mentions: [] } };
    render.call(state);
    state.rows = state.store.mentions = [{ id: 'mentioned' }];
    render.call(state);
    assert.deepEqual(headings, [key]);
  }
});

test('mention empty state waits for its own load and stays hidden during location', async () => {
  const workspace = '../pages/chat/ChatWorkspace';
  const view = componentMethods(workspace, ['openMenu', 'closeMenu', 'run', 'selectMention']);
  const content = methods(workspace, 'panelContent');
  const empty = content.match(/else if (\([^\n]+\)) \{\n +UiEmptyState\(\{ heading: \$r\('app.string.group169_mentions_empty'\)/)[1];
  const showsEmpty = Function('return function () { return ' + empty + '; }');
  const topics = Promise.withResolvers(), failedMentions = Promise.withResolvers();
  const loadedMentions = Promise.withResolvers(), locate = Promise.withResolvers();
  const store = {
    closeTopics() {},
    loadTopics: () => topics.promise,
    loadMentions: () => failedMentions.promise,
    locate: () => locate.promise,
  };
  Object.assign(view, { store, menu: '', panelLoadRevision: 0, version: 0, panelRows: () => [], alive: true,
    mentionDwell: { clear() {} }, updateMentionRead() {} });
  const run = view.run.bind(view);
  let completed;
  view.run = action => (completed = run(action));
  const visible = showsEmpty().bind(view);

  view.openMenu('topics');
  const earlier = completed;
  view.openMenu('mentions');
  assert.equal(visible(), false);
  topics.resolve();
  await earlier;
  assert.equal(visible(), false);
  failedMentions.reject(new Error('CHAT_UNAVAILABLE'));
  await completed;
  assert.equal(visible(), false);

  store.loadMentions = () => loadedMentions.promise;
  view.openMenu('mentions');
  loadedMentions.resolve();
  await completed;
  assert.equal(visible(), true);
  const positioning = view.selectMention({ id: 'mention' });
  assert.equal(visible(), false);
  locate.resolve('mention');
  await positioning;
  assert.equal(view.targetMessage, 'mention');
});

test('hosted group controls react to the first resource after opening an existing or newly created group', async () => {
  const workspace = '../pages/chat/ChatResourceWorkspace';
  const code = read(workspace);
  const header = methods(workspace, 'groupHeaderActions')
    .replace(/if \(this\.topicRoot\(\)\?\.canRename\) \{[\s\S]*?\n    \} else \{/, '{');
  const editor = methods(workspace, 'conversationEditor').split('\n        .bindContentCover')[0] + '\n  }';
  const attachments = code.match(/^  private attachmentsAllowed\(\).+$/m)[0];
  const resourceMethod = code.includes('private currentResource(') ? methods(workspace, 'currentResource') : '';
  const storeSource = read('chat/ChatResourceStore').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const Store = Function('chatError', 'DlError', 'normalizeBotGroupTopicTitle', stripTypeScriptTypes(storeSource) + '\nreturn ChatResourceStore;')(
    error => error.message, class extends Error {}, normalizeBotGroupTopicTitle);
  const panelPath = '../components/chat/ChatHomePanel';
  const panelCode = read(panelPath);
  const created = panelCode.match(/onCreated:(\(id:string,device:string\):void=>\{[^\n]+?\}),onReviewUnknown/)[1];
  const createBinding = stripTypeScriptTypes('function created() { return ' + created + '; }');
  const create = componentMethods('../components/chat/ChatGroupCreatePanel', ['create', 'candidates']);
  const strings = () => ({ settings: 'settings', topics: 'topics', mentions: 'mentions' });

  for (const newlyCreated of [false, true]) {
    const readResource = Promise.withResolvers();
    const fetchStarted = Promise.withResolvers();
    const adapter = { deviceId: 'pc', get(id) { fetchStarted.resolve(id); return readResource.promise; } };
    const disk = { read: async () => [] };
    const makePanel = Function('AppServices', 'ChatResourceStore', 'ChatResourceAdapter', 'ChatHostOutbox',
      stripTypeScriptTypes('class Panel {' + methods(panelPath, 'openHost') + '}' + createBinding) +
      '\nreturn { panel: new Panel(), created };');
    const { panel, created: bindCreate } = makePanel({instance:{pendingHostReads:{}}}, Store, function () { return adapter; }, function () { return disk; });
    Object.assign(panel, { alive: true, storage: {}, cloudStore: { owner: 'me', registerOwnedDrain() {} }, generation: 1, hostNavigation: 0, selectedDevice: 'pc',
      closeTail: Promise.resolve(), current: () => true, scopedInvoke() {}, checkHostedRestore() {}, syncCloudVisibility() {},
      releaseHost() { this.hostNavigation++; }, onGroupSelection(device, group) { assert.deepEqual([device, group], ['pc', 'group']); } });
    let opening;
    const openHost = panel.openHost.bind(panel);
    panel.openHost = (...args) => { opening = openHost(...args); return opening; };
    if (newlyCreated) {
      Object.assign(create, { mounted: true, name: 'New group', selected: [], actors: [], companions: [],
        onCreated: bindCreate.call(panel),
        adapter: { deviceId: 'pc', create: async () => ({
          effects: [{ kind: 'navigate', target: { kind: 'resource', ref: { collectionId: 'bot-groups', kind: 'bot-group', id: 'group' } } }],
        }) } });
      await create.create();
    } else {
      void panel.openHost('group', 'pc');
    }
    assert.ok(opening, create.error);
    const requested = await Promise.race([fetchStarted.promise, opening.then(() => '')]);
    assert.equal(requested, 'group');
    assert.equal(panel.mode, 'host');

    const controls = new Map(), dependencies = new Map();
    let readingVersion = false;
    const remember = (name, enabled) => {
      controls.set(name, enabled);
      dependencies.set(name, readingVersion);
      readingVersion = false;
    };
    const makeWorkspace = Function('ConversationHeaderButton', 'ConversationComposer', 'chatStrings', 'chatActionStrings',
      'isWideSingleTaskPane', 'CHAT_SINGLE_PANE_MAX_WIDTH', 'UI_SPACE_GROUP', 'UI_SPACE_PAGE', '$r', 'ChatHostThumbnailQueue',
      stripTypeScriptTypes('class Workspace {' + header + editor + attachments + resourceMethod +
        methods(workspace, 'aboutToAppear') + '}') + '\nreturn new Workspace();');
    const view = makeWorkspace(({ label, actionEnabled }) => remember(label, actionEnabled),
      ({ showAddButton }) => remember('attach', showAddButton), strings, strings, () => false, 700, 16, 20,
      key => key, class {});
    let revision = 0;
    Object.defineProperty(view, 'version', {
      get() { readingVersion = true; return revision; },
      set(value) { revision = value; readingVersion = false; if (dependencies.get('settings')) view.groupHeaderActions();
        if (dependencies.get('attach')) view.conversationEditor(); },
    });
    Object.assign(view, { store: panel.host, draft: '', images: [], files: [], imageQueue: { allSettled: () => true },
      fileQueue: { allSettled: () => true }, registerPaneBack() {}, topicChanged() {}, syncCooldown() {}, trackLatestMessage() {},
      updateMentionRead() {}, restoreDraft() {}, topics: () => [] });
    view.aboutToAppear();
    view.groupHeaderActions();
    view.conversationEditor();
    assert.equal(controls.get('settings'), false);
    assert.equal(controls.get('attach'), false);

    const data = { supportsAttachments: newlyCreated, messages: [] };
    readResource.resolve({ blocks: [{ primitive: 'bot-group-chat', data }] });
    await panel.host.refresh();
    assert.equal(controls.get('settings'), true);
    assert.equal(controls.get('attach'), newlyCreated);
    adapter.get = async () => { throw new Error('[NOT_FOUND] group'); };
    await panel.host.refresh();
    assert.equal(controls.get('settings'), false);
    assert.equal(controls.get('attach'), false);
  }
});

test('hosted group pending rows appear after send failure and disappear during retry', async () => {
  const storeSource = ['chat/ChatSendActivity', 'chat/ChatResourceStore'].map(read).join('\n')
    .replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const { Store, activity } = Function('chatError', stripTypeScriptTypes(storeSource) +
    '\nreturn { Store: ChatResourceStore, activity: chatSendActivity };')(error => error.message);
  const attempts = Array.from({ length: 2 }, () => ({ started: Promise.withResolvers(), reply: Promise.withResolvers() }));
  const requests = [];
  const store = new Store('me', 'group', {
    deviceId: 'pc',
    get: async () => ({ blocks: [{ primitive: 'bot-group-chat', data: { messages: [] } }] }),
    act(_resource, action, input) {
      const attempt = attempts[requests.length];
      requests.push([action, input.clientId, input.text]);
      attempt.started.resolve();
      return attempt.reply.promise;
    },
  }, { write: async () => {} });
  await store.refresh();

  const dock = methods('../pages/chat/ChatResourceWorkspace', 'conversationDockAccessories');
  const start = dock.indexOf('ForEach(');
  const rowSource = dock.slice(start, dock.indexOf('\n      if (', start));
  const renderPending = Function('UiActionButton', 'chatStrings',
    'return ' + stripTypeScriptTypes(rowSource
      .replace('ForEach(', 'Array.from(')
      .replace(/Row\([^\n]*\) \{[\s\S]*?(?=UiActionButton)/, 'return ')
      .replace(/\n        \}\.width[^\n]*\n      \}, [^\n]+/, '\n      })')));
  const view = { store, version: 0, locale: 'en' };
  let rows = [];
  store.onChanged(() => {
    view.version++;
    rows = renderPending.call(view, button => button, () => ({ retry: 'Retry' }));
  });

  const sending = store.send('Hello', [], 'message');
  await attempts[0].started.promise;
  assert.equal(store.pending[0].state, 'sending');
  assert.deepEqual(rows, []);
  attempts[0].reply.reject(new Error('SEND_FAILED'));
  await sending;
  assert.equal(store.pending[0].state, 'unknown');
  assert.equal(rows.length, 1);
  assert.equal(rows[0].label, 'Retry');
  assert.notEqual(rows[0].actionEnabled, false);

  const retryFinished = Promise.withResolvers();
  const stop = activity.onIdle(retryFinished.resolve);
  rows[0].onAction();
  await attempts[1].started.promise;
  assert.deepEqual(rows, []);
  attempts[1].reply.resolve();
  await retryFinished.promise;
  stop();
  assert.deepEqual(rows, []);
  assert.deepEqual(store.pending, []);
  assert.deepEqual(requests, [['send', 'message', 'Hello'], ['send', 'message', 'Hello']]);
});

test('the built-in Cindy portrait appears on group messages and thread replies', () => {
  const presentation = read('chat/ChatTimelinePresentation').replace(/^export /gm, '');
  const avatars = read('chat/ChatMemberAvatar').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const hostSource = read('../components/chat/settings/HostGroupSettings');
  const hostAvatar = hostSource.slice(hostSource.indexOf('export function hostMemberAvatar'), hostSource.indexOf('export class HostGroupSettings'));
  const readStr = (row, key) => row?.[key] ?? '';
  class TeammateRosterEntry {}
  const helpers = Function('TeammateRosterEntry', 'readStr', stripTypeScriptTypes(presentation + avatars + hostAvatar.replace('export ', '')) +
    '\nreturn { cloudMemberAvatar, groupAvatarEntry, latestThreadResponders, hostMemberAvatar };')(TeammateRosterEntry, readStr);
  const picture = 'cindy://avatar/preset/cindy';
  const cloud = componentMethods('../components/chat/ChatTimeline', ['avatar', 'authorAvatar', 'threadAvatars', 'replies'], {
    ...helpers, compareChatSequence: (a, b) => Number(a) - Number(b),
  });
  const reply = { authorId: 'cindy', author: { name: 'Cindy' }, threadRootId: 'root', seq: '1' };
  Object.assign(cloud, { author: message => message.author.name, threadReplies: [reply], members: [
    { id: 'cindy', state: 'joined', assistant: true }, { id: 'left', state: 'left', avatar: 'https://example.com/left.png' },
  ] });
  assert.equal(cloud.avatar(reply).avatarValue, picture);
  assert.equal(cloud.threadAvatars('root')[0].avatarValue, picture);
  assert.equal(cloud.avatar({ authorId: 'left', author: { name: 'Original' } }).avatarFallback, 'O');

  const computer = componentMethods('../pages/chat/ChatResourceWorkspace', ['avatar', 'groupMark', 'threadAvatars'], {
    ...helpers, readStr, HomeGroupRow: class {}, TeammateRosterEntry,
  });
  Object.assign(computer, { localCompanions: [], version: 0, title: () => 'Group', store: {
    adapter: { deviceId: 'mac' },
    groupData: () => ({ serverBacked: true, members: [{ botId: 'cindy', name: 'Cindy', assistant: true, avatar: picture }] }),
  } });
  assert.equal(computer.avatar({ authorBotId: 'cindy', authorName: 'Cindy' }).avatarValue, picture);
  assert.equal(computer.threadAvatars({ responders: [{ id: 'cindy', name: 'Cindy' }] })[0].avatarValue, picture);
  assert.equal(computer.avatar({ authorBotId: 'left', authorName: 'Original' }).avatarFallback, 'O');
});

test('bound table subtotals feed aggregate labels and both forms of send', async () => {
  const {
    richContentValues, richContentLabel, richContentUnavailable, richStructuredSend, editRichTable,
  } = await import('../entry/src/main/ets/core/messages/richAnswerContent.js');
  const ref = key => ({ ref: key });
  const expr = (op, ...args) => ({ op, args });
  const table = { id: 'ordersTable', kind: 'table', props: { bind: 'orders', columns: [
    { key: 'qty', input: 'number' }, { key: 'price' },
    { key: 'sub', value: expr('mul', ref('row.qty'), ref('row.price')) },
  ], default: [{ name: null, qty: 2, price: 3 }, { qty: 1, price: 5 }] } };
  const total = { id: 'total', kind: 'stat', props: { value: expr('sum', ref('orders'), 'sub') } };
  const count = { id: 'count', kind: 'text', props: { value: expr('len', ref('orders')) } };
  const receipt = { id: 'receipt', kind: 'button', props: { send: expr('concat', 'Total: ', ref('total')) } };
  const sendTable = { id: 'sendTable', kind: 'form', props: { send: expr('json', ref('orders')) } };
  const nodes = new Map([table, total, count, receipt, sendTable].map(node => [node.id, { ...node, children: [] }]));
  const context = richContentValues(nodes, new Map(), new Map());
  assert.equal(richContentUnavailable(total, context), false);
  assert.equal(richContentLabel(total, context), '11');
  assert.equal(richContentLabel(count, context), '2');
  assert.equal(richStructuredSend(receipt, context), 'Total: 11');
  assert.deepEqual(JSON.parse(richStructuredSend(sendTable, context)), [
    { qty: 2, price: 3, sub: 6 }, { qty: 1, price: 5, sub: 5 },
  ]);
  const edited = JSON.parse(editRichTable(table, context, 0, 0, '3'));
  const updated = richContentValues(nodes, new Map(), new Map([['orders', edited]]));
  assert.equal(richContentLabel(total, updated), '14');
});

test('retained rich table cells read their current row after a middle deletion and a subtotal edit', () => {
  const cell = componentMethods('../components/RichAnswerTable', ['item', 'text']);
  const table = rows => ({ rows: rows.map(text => [{ text }]) });
  Object.assign(cell, { cells: { table: table(['first', 'removed', 'third']) }, row: 1, column: 0 });
  assert.equal(cell.text(), 'removed');
  cell.cells.table = table(['first', 'third']);
  assert.equal(cell.text(), 'third');
  cell.cells.table = table(['first', 'new subtotal']);
  assert.equal(cell.text(), 'new subtotal');
});

function timelineController() {
  const source = read('../components/chat/ChatTimelineScroll').replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const Scroll = Function('LengthMetrics', 'ScrollAlign', 'Edge', 'CONVERSATION_LIST_TOP_INSET',
    stripTypeScriptTypes(source) + '\nreturn ChatTimelineScroll;')(
    { vp: value => value }, { START: 'start', END: 'end' }, { Bottom: 'bottom' }, 48);
  return new Scroll();
}

test('timeline follows append and tail growth, using the latest viewport when earlier messages arrive', () => {
  const timeline = timelineController();
  const calls = [];
  const scroller = {
    scrollEdge: edge => calls.push(edge),
    scrollToIndex: (...args) => calls.push(args),
    getItemRect: index => { assert.equal(index, 1); return { height: 120, y: 26 }; },
  };
  timeline.viewportHeight = 600;
  timeline.reset(['a', 'b']);
  timeline.viewport(true);
  assert.equal(timeline.update(['a', 'b', 'c'], scroller), false);
  timeline.rowResized('c', 50, 100, scroller);
  assert.deepEqual(calls, [[2, false, 'end'], 'bottom']);
  timeline.userScroll();
  assert.equal(timeline.update(['a', 'b', 'c', 'd'], scroller), true);
  timeline.layout(0, 1, false, scroller);
  timeline.layout(1, 2, false, scroller);
  assert.equal(timeline.update(['older', 'a', 'b', 'c', 'd'], scroller), false);
  assert.deepEqual(calls[2], [2, false, 'end', { extraOffset: 454 }]);
});

test('returning from a topic restores the visible row offset or resumes bottom following', () => {
  const timeline = timelineController();
  const calls = [];
  let atEnd = false;
  const scroller = {
    isAtEnd: () => atEnd,
    getItemRect: index => { assert.equal(index, 1); return { height: 120, y: 26 }; },
    scrollToIndex: (...args) => calls.push(args),
    scrollEdge: edge => calls.push(edge),
  };
  timeline.reset(['root', 'reading', 'tail']);
  timeline.layout(1, 2, false, scroller);
  const position = timeline.readingPosition(scroller);
  timeline.reset(['root', 'reply']);
  timeline.layout(1, 1, false, scroller);
  timeline.reset(['root', 'reading', 'tail']);
  timeline.layout(1, 2, false, scroller, position);
  assert.deepEqual(calls.splice(0), [[1, false, 'start', { extraOffset: 22 }]]);
  assert.equal(timeline.update(['root', 'reading', 'tail', 'new'], scroller), true);
  atEnd = true;
  const bottom = timeline.readingPosition(scroller);
  timeline.reset(['root', 'reading', 'tail', 'new']);
  timeline.layout(1, 3, true, scroller, bottom);
  assert.equal(timeline.update(['root', 'reading', 'tail', 'new', 'next'], scroller), false);
  assert.deepEqual(calls, ['bottom', [4, false, 'end']]);
});

test('the full process and its tool disclosure suspend following until the reader returns to the bottom', () => {
  const timeline = timelineController(), calls = [];
  const scroller = { scrollEdge: edge => calls.push(edge) };
  const toggles = read('../components/chat/ChatProcessLine').match(/^  private toggle\(\)[\s\S]+?^  \}/gm);
  assert.equal(toggles.length, 2);
  for (const method of toggles) {
    timeline.reset(['tail']);
    timeline.viewport(true);
    const Process = Function('uiAnimateState', stripTypeScriptTypes('class Process {' + method + '}') + '\nreturn Process;')(
      (_, apply) => apply());
    const process = Object.assign(new Process(), { expanded: false, loaded: true, memory: {}, opened: new Set(), segment: { id: 'work' }, getUIContext() {},
      onDisclosure() { assert.equal(process.expanded, false); timeline.release(); } });
    process.toggle();
    timeline.viewport(true);
    timeline.rowResized('tail', 50, 100, scroller);
    assert.deepEqual(calls, []);
    timeline.userScroll();
    timeline.viewport(true);
    timeline.rowResized('tail', 100, 150, scroller);
    assert.deepEqual(calls.splice(0), ['bottom']);
  }
});

test('a recreated row restores its own expanded process, known details and image shape', () => {
  const source = read('../components/chat/ChatProcessLine');
  const Memory = Function(stripTypeScriptTypes(source.match(/^export class ChatProcessMemory \{[\s\S]+?^\}/m)[0].replace('export ', '')) +
    '\nreturn ChatProcessMemory;')();
  const timeline = componentMethods('../components/chat/ChatTimeline', ['processMemory'], { ChatProcessMemory: Memory });
  timeline.processes = new Map();
  const line = source.slice(source.indexOf('export struct ChatProcessLine'));
  const Process = Function('uiAnimateState', stripTypeScriptTypes('class Process {' + line.match(/^  aboutToAppear\(\)[\s\S]+?^  \}/m)[0] +
    line.match(/^  private toggle\(\)[\s\S]+?^  \}/m)[0] + '}') + '\nreturn Process;')((_, apply) => apply());
  const mount = id => {
    const row = Object.assign(new Process(), { memory: timeline.processMemory(id), loads: 0, getUIContext() {}, onDisclosure() {}, load() { this.loads++; } });
    row.aboutToAppear();
    return row;
  };
  const opened = mount('one');
  opened.toggle();
  assert.deepEqual([mount('one').expanded, mount('one').loads, mount('two').expanded], [true, 1, false]);
  Object.assign(timeline.processMemory('one'), { loaded: true, segments: ['detail'], measuredDuration: 5 });
  const returned = mount('one');
  assert.deepEqual([returned.expanded, returned.loads, returned.segments, returned.measuredDuration], [true, 0, ['detail'], 5]);
  returned.toggle();
  assert.equal(mount('one').expanded, false);

  const image = componentMethods('../components/chat/ChatHostAttachmentRow', ['aboutToAppear', 'knownRatio']);
  Object.assign(image, { attachment: { reference: 'wide' }, queue: { ratios: new Map([['wide', 1.8]]) } });
  image.aboutToAppear();
  assert.equal(image.ratio, 1.8);
});

test('default entry aligns a tall tail once and marks it read even below the visibility ratio', () => {
  const timeline = timelineController(), calls = [];
  const scroller = { scrollEdge: edge => calls.push(edge) };
  timeline.reset(['older', 'tall']);
  assert.deepEqual(timeline.readIds(new Set(), true), []);
  timeline.layout(1, 1, true, scroller);
  timeline.layout(1, 1, true, scroller);
  assert.deepEqual(calls.splice(0), ['bottom']);
  assert.deepEqual(timeline.readIds(new Set(), false), []);
  assert.deepEqual(timeline.readIds(new Set(), true), ['tall']);
  assert.deepEqual(timeline.readIds(new Set(['tall']), true), ['tall']);
  timeline.reset(['target', 'tall']);
  timeline.layout(0, 0, false, scroller);
  assert.deepEqual(calls, []);
});

test('table data and aggregate actions use the shared chart and action evaluators', async () => {
  const { richContentValues, richStructuredChart, richStructuredAction } =
    await import('../entry/src/main/ets/core/messages/richAnswerContent.js');
  const table = { id: 'table', kind: 'table', props: { bind: 'rows', default: [{ label: 'A', value: 2 }, { label: 'B', value: 5 }] } };
  const values = richContentValues(new Map([['table', table]]), new Map(), new Map());
  const byRow = { kind: 'chart', props: { data: { ref: 'rows' } } };
  const sum = { op: 'sum', args: [{ ref: 'rows' }, 'value'] };
  const total = { kind: 'chart', props: { data: [{ label: 'Total', value: sum }] } };
  assert.deepEqual(richStructuredChart(byRow, values), [{ label: 'A', value: 2 }, { label: 'B', value: 5 }]);
  assert.deepEqual(richStructuredChart(total, values), [{ label: 'Total', value: 7 }]);
  assert.deepEqual(richStructuredAction({ kind: 'button', props: { set: { result: sum } } }, values), { result: 7 });
});

test('an append while bottom following is suspended shows the new messages button in both group views', () => {
  const workspace = read('../pages/chat/ChatWorkspace');
  const handler = workspace.match(/onNewMessages: (\(\): void => \{[^}]+\})/)[1];
  const notifyCloud = Function(stripTypeScriptTypes('function notify() { (' + handler + ')(); }') + ' return notify;')();
  const cloudTimeline = componentMethods('../components/chat/ChatTimeline', ['messagesChanged']);
  const host = componentMethods('../pages/chat/ChatResourceWorkspace', ['trackLatestMessage']);
  const scroller = { scrollToIndex() { assert.fail('The disclosure released bottom following'); } };
  const messages = ['previous', 'incoming'];
  const cloud = { atLatest: true, hasNewMessages: false };
  Object.assign(cloudTimeline, { timelineScroll: timelineController(), scroller, messageIds: () => messages,
    trackRows() {}, onNewMessages: () => notifyCloud.call(cloud) });
  Object.assign(host, { atEnd: true, hasNewMessages: false, timelineScroll: timelineController(),
    conversationScroller: scroller, messageIds: () => messages });
  for (const timeline of [cloudTimeline.timelineScroll, host.timelineScroll]) {
    timeline.reset(['previous']);
    timeline.viewport(true);
    timeline.release();
    timeline.viewport(true);
  }
  cloudTimeline.messagesChanged();
  host.trackLatestMessage();
  assert.deepEqual([cloud.atLatest, cloud.hasNewMessages], [false, true], 'cloud shows its jump button and indicator');
  assert.deepEqual([host.atEnd, host.hasNewMessages], [false, true], 'host shows its jump button and indicator');
});

test('message cards stand outside the bubble and every row fits its own column', () => {
  const plan = { type: 'card', namespace: 'cindy.plan', schemaRevision: 1, fallback: '1. Ada\n2. Lin', data: { planId: 'plan' } };
  const text = { type: 'text', text: 'Please start' };
  const view = componentMethods('../components/chat/ChatTimeline', ['hasBubble'], { chatBodyText, chatCards, chatTopicTitle });
  assert.equal(view.hasBubble({ id: 'card', content: [plan] }), false);
  assert.equal(view.hasBubble({ id: 'both', content: [text, plan] }), true);
  assert.equal(view.hasBubble({ id: 'gone', deleted: true, content: [plan] }), true);

  const cloud = read('../components/chat/ChatTimeline');
  const card = cloud.slice(cloud.indexOf('ForEach(chatCards(message)'), cloud.indexOf('(card: ChatCardView): string => card.key'));
  const bubble = cloud.slice(cloud.indexOf('if (this.hasBubble(message))'), cloud.indexOf('ForEach(chatCards(message)'));
  assert.match(bubble, /\.borderRadius\(UI_RADIUS_CONTENT\)/);
  assert.match(card, /\.width\('100%'\)\.alignItems\(HorizontalAlign\.Start\)/);
  assert.match(card, /ChatSwipeReply\(/);
  const title = card.match(/Text\(card\.title\)[\s\S]*?\.maxLines\((.+?)\)(\.textOverflow\(.*\))/);
  const lines = Function('card', 'return ' + title[1]);
  const task = { type: 'card', namespace: 'cindy.task', schemaRevision: 1, data: { title: 'Build', state: 'running' } };
  assert.deepEqual(chatCards({ id: 'kinds', content: [plan, task] }).map(lines), [undefined, 3]);
  assert.match(title[2], /TextOverflow\.Ellipsis/);
  assert.equal(card.match(/bindContextMenu\(this\.messageMenu\(message\)/g).length, 2);
  for (const [source, own] of [[cloud, 'this.isOwn(message)'], [read('../pages/chat/ChatResourceWorkspace'), 'message.isSelf']]) {
    assert.ok(source.includes(`.width(${own} ? '82%' : '100%')`));
    assert.ok(source.includes(`.layoutWeight(${own} ? 0 : 1)`));
    assert.doesNotMatch(source, /maxWidth: [^\n]*'82%'/);
  }
});

test('15 fenced diagrams share three centered previews and release them on scroll and page hide', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const blocks = parseMarkdown(Array.from({length:15}, (_,i) => '```mermaid\ngraph TD\nA-->B' + i + '\n```').join('\n\n'))
  assert.equal(blocks.length,15)
  const source = read('../components/MessageContent')
  assert.match(source.match(/mermaidBlock\(source:[\s\S]*?\.height\(220\)/)[0], /InlineMermaidPreview/)
  const code = read('messages/DiagramSlots').replace(/^export /gm,'')
  const Slots = Function(stripTypeScriptTypes(code,{mode:'transform'}) + ';return DiagramSlots')()
  const slots = new Slots(150)
  const active = new Set()
  let peak = 0
  const rows = blocks.map((block,i) => slots.add(on => {
    if (on) active.add(i)
    else active.delete(i)
    peak = Math.max(peak,active.size)
  }))
  const show = (center) => rows.forEach((row,i) => row.update(true, Math.abs(i-center)<=2, Math.abs(i-center)))
  show(2)
  show(4)
  t.mock.timers.tick(149)
  assert.equal(active.size,0)
  t.mock.timers.tick(1)
  assert.deepEqual([...active].sort((a,b)=>a-b),[3,4,5])
  show(12)
  t.mock.timers.tick(150)
  assert.equal(active.size,0)
  t.mock.timers.tick(150)
  assert.deepEqual([...active].sort((a,b)=>a-b),[11,12,13])
  const open = parseMarkdown('```mermaid\ngraph TD\nA-->B')[0]
  assert.equal(open.fenceClosed,false)
  rows[12].update(true,true,0)
  t.mock.timers.tick(150)
  assert.equal(active.has(12),true)
  rows.forEach(row => row.update(false,true,0))
  assert.equal(active.size,0)
  show(12)
  rows.forEach(row => row.dispose())
  t.mock.timers.tick(300)
  assert.equal(active.size,0)
  assert.equal(peak,3)
})

function diagramSlots(t) {
  t.mock.timers.enable({apis:['setTimeout']})
  const code=read('messages/DiagramSlots').replace(/^export /gm,'')
  const Slots=Function(stripTypeScriptTypes(code,{mode:'transform'})+';return DiagramSlots')()
  return new Slots(150)
}

test('ten streaming message replacements mount no diagrams until final text, including a missing closing fence',t=>{
  const slots=diagramSlots(t)
  const task=read('../pages/TaskPage')
  const enabled=Function('streaming','return '+task.match(/diagramsActive: ([^,]+)/)[1]).bind({paneActive:true,mermaidViewerSource:''})
  let mounts=0
  for(let i=0;i<=10;i++){
    const row=slots.add(active=>{if(active) mounts++})
    row.update(enabled(i<10),true,0)
    t.mock.timers.tick(200)
    row.dispose()
  }
  assert.equal(mounts,1)
  assert.doesNotMatch(read('../components/InlineMermaidPreview'),/\bclosed\b/)
  assert.match(task,/this\.mdBlocks\(item\.mdBlocks,[\s\S]*?this\.messageContentUsesFixedWidth\(item\), item\.message\?\.isStreaming === true/)
  assert.match(task,/this\.canSendRichMessage\(\) && item\.message\?\.isStreaming !== true, item\.message\?\.isStreaming === true/)
})

test('distance changes during sustained scrolling do not postpone visible diagrams indefinitely',t=>{
  const slots=diagramSlots(t)
  let mounts=0
  const row=slots.add(active=>{if(active) mounts++})
  for(let i=0;i<60;i++) {
    row.update(true,true,i)
    t.mock.timers.tick(20)
  }
  assert.equal(mounts,1)
})

test('opening a full-screen chat diagram releases visible inline diagrams in both chat types',t=>{
  const slots=diagramSlots(t)
  for(const name of ['ChatWorkspace','ChatResourceWorkspace']){
    const code=read('../pages/chat/'+name)
    const active=Function('return '+(code.match(/diagramsActive: ([^,]+)/)?.[1]??'true'))
    const state={diagramSource:''}
    let live=0
    const row=slots.add(value=>{live+=value?1:-1})
    row.update(active.call(state),true,0)
    t.mock.timers.tick(150)
    assert.equal(live,1)
    state.diagramSource='graph TD'
    row.update(active.call(state),true,0)
    assert.equal(live,0)
  }
  for(const component of ['ChatTimeline','ChatMessageBody','ChatProcessLine']){
    assert.match(read('../components/chat/'+component),/diagramsActive: this\.diagramsActive/)
  }
})
