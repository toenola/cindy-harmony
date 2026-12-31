// Exercise the timeline callback with unchanged visible indices and no visibility events.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
const source = name => readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
const timeline = source('components/chat/ChatTimeline')
const store = source('core/chat/ChatStore')
const resume = store.slice(store.indexOf('  resumeRoomReading('), store.indexOf('  async markRead('))
const callback = timeline.slice(timeline.indexOf('.onWillScroll('), timeline.indexOf('.parallelGesture(TapGesture()', timeline.indexOf('.onWillScroll(')))
const reportStart = timeline.indexOf('  private reportViewport(')
const reportViewport = timeline.slice(reportStart, timeline.indexOf('\n  }', reportStart) + 4)
const Pane = Function('ScrollSource', stripTypeScriptTypes('class Pane { ' + resume + reportViewport + ' bind() { this' + callback + ' } }') + ';return Pane')({ DRAG: 0, SCROLL_BAR: 4, OTHER_USER_INPUT: 3, SCROLLER: 6 })

test('group headers use the workspace locale when ArkUI invokes their builders on a child', () => {
  for (const file of ['ChatWorkspace', 'ChatResourceWorkspace']) {
    const workspace = source('pages/chat/' + file);
    const start = workspace.indexOf('TaskCenteredHeader({');
    assert.notEqual(start, -1);
    const invocation = workspace.slice(start, workspace.indexOf('}).width', start) + 2);
    const render = Function('TaskCenteredHeader', 'return function () {' + stripTypeScriptTypes(invocation) + '}');
    const rendered = [];
    const leading = function () { rendered.push(this.locale.startsWith('zh')); };
    const owner = { locale: 'zh-CN', headerLeading: leading, store: {page: {snapshot: {room: {name: 'Cindy'}}}},
      headerText: () => 'Cindy', headerStatusText: () => '2 位成员', openHeaderSettings() { rendered.push(this.locale); },
      headerTitle() { rendered.push(this.locale); }, headerTrailing() { rendered.push(this.locale); } };
    render(child => {
      assert.equal(child.titleText, 'Cindy');
      assert.equal(child.statusText, '2 位成员');
      child.leading(); child.title(); child.trailing(); child.onStatusPress();
    }).call(owner);
    assert.deepEqual(rendered, [true, 'zh-CN', 'zh-CN', 'zh-CN']);
  }
});
test('only the first user drag after location rechecks an unchanged bottom viewport', () => {
  const calls = []
  const pane = Object.assign(new Pane(), { locatedTail: '30', visible: new Set(['mention', 'tail']),
    atEnd: true, timelineScroll: { viewport() {}, userScroll() {}, readIds: ids => Array.from(ids) }, onWillScroll(fn) { this.scroll = fn },
    onUserScroll() { return this.resumeRoomReading() }, fillHistory() {}, onViewport(...args) { calls.push(args) } })
  pane.scroller = { isAtEnd: () => pane.atEnd }
  pane.bind()
  pane.scroll(1, 0, 6)
  assert.equal(pane.locatedTail, '30')
  for (let frame = 0; frame < 6; frame++) pane.scroll(1, 0, 0)
  assert.deepEqual(calls, [[['mention', 'tail'], true]])
  pane.locatedTail = '30'; pane.atEnd = false; pane.scroll(1, 0, 4)
  assert.equal(pane.locatedTail, '')
  assert.equal(calls.length, 1)
})

test('back closes the group overlay before returning from a topic to its root in the group', async () => {
  const workspace = source('pages/chat/ChatWorkspace');
  const methods = workspace.slice(workspace.indexOf('  private closeMenu()'), workspace.indexOf('  private openMenu('));
  const Group = Function(stripTypeScriptTypes('class Group {' + methods + '}') + ';return Group')();
  const visits = [];
  const page = { snapshot: { room: { id: 'group' } }, threadRootId: 'topic' };
  const store = { page, closeTopics() { visits.push('close topics'); }, async open(room, topic = '') {
    visits.push([room, topic, group.returnAnchor]); this.page = { snapshot: page.snapshot, threadRootId: topic };
  } };
  let navigation;
  const group = Object.assign(new Group(), { store, menu: 'topics', gallery: [], publicImages: [], run(action) { navigation = action(); } });

  assert.equal(group.handlePaneBack(), true);
  assert.deepEqual(visits, ['close topics']);
  assert.equal(group.handlePaneBack(), true);
  await navigation;
  assert.deepEqual(visits, ['close topics', ['group', '', 'topic']]);
  assert.equal(group.returnAnchor, '');
  assert.equal(group.handlePaneBack(), false);
});

test('returning through the cloud workspace preserves the reading position without selecting the topic root', async () => {
  const workspace = source('pages/chat/ChatWorkspace');
  const methods = workspace.slice(workspace.indexOf('  private sync()'), workspace.indexOf('  aboutToAppear()')) +
    workspace.slice(workspace.indexOf('  private closeMenu()'), workspace.indexOf('  private openMenu('));
  const Group = Function(stripTypeScriptTypes('class Group {' + methods + '}') + ';return Group')();
  const position = { id: 'reading', y: 26, atEnd: false };
  const snapshot = { room: { id: 'group' }, members: [] };
  const main = { snapshot, threadRootId: '' };
  const resumed = [];
  let navigation;
  const store = {
    page: main, me: { actor: { id: 'me' } },
    async open(_id, threadRootId = '', resume) {
      if (!threadRootId) resumed.push(resume);
      this.page = null; group.sync();
      this.page = { snapshot, threadRootId }; group.sync();
    },
    timelineMessages() { return this.page === null ? [] : rows; },
  };
  let rows = [{ id: 'topic' }, { id: 'reading' }, { id: 'newest' }];
  const group = Object.assign(new Group(), { store, gallery: [], publicImages: [],
    timelineScroll: { readingPosition: () => position },
    drafts: { read() {}, write() {} }, draftContent() {}, applyDraft() {}, updateMentionRead() {}, mentionDwell: { clear() {} }, syncCooldown() {},
    run(action) { navigation = action(); },
  });
  group.sync();
  group.openTopic('topic');
  await navigation;
  assert.equal(store.page.threadRootId, 'topic');
  assert.equal(group.handlePaneBack(), true);
  await navigation;
  assert.deepEqual(resumed, [true]);
  assert.equal(group.readingPosition, position);
  assert.equal(group.targetMessage, '');

  group.openTopic('topic');
  await navigation;
  rows = rows.filter(row => row.id !== 'reading');
  assert.equal(group.handlePaneBack(), true);
  await navigation;
  assert.equal(group.readingPosition, undefined);
  assert.equal(group.targetMessage, 'topic');
});

test('a local link closing leaves the open cloud room alone and reports a host disconnection', () => {
  const panel = source('components/chat/ChatHomePanel');
  const push = panel.slice(panel.indexOf('  private push('), panel.indexOf('  private async avatar('));
  const Group = Function(stripTypeScriptTypes('class Group {' + push + '}') + ';return Group')();
  const failures = [];
  const group = Object.assign(new Group(), { alive: true, current: () => true, selectedDevice: 'pc', mode: 'cloud',
    hostOpenFailed(error) { failures.push(error); } });
  group.push('pc', 'link-closed');
  assert.deepEqual(failures, []);
  group.mode = 'host'; group.host = { disconnect() { failures.push('disconnected'); } }; group.activeHostDevice = 'pc';
  group.push('pc', 'link-closed');
  assert.deepEqual(failures, ['disconnected']);
  group.push('pc', 'link-closed', 'revoked');
  assert.deepEqual(failures, ['disconnected', 'SOURCE_OFFLINE']);
});

test('opening a direct chat stops history pagination at the companion clear time', async () => {
  const methods = ['open','openRoomPage','companionPeer','applyClearBoundary','timelineMessages','olderStatus','loadOlder','syncUnreadMentions'].map(name => {
    const start = store.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'))
    assert.notEqual(start, -1)
    return store.slice(start, store.indexOf('\n  }', start) + 4)
  }).join('\n')
  const Chat = Function('chatId','mergeChatMessages',stripTypeScriptTypes('class Chat {' + methods + '}') +
    ';return Chat')(() => {}, (a,b) => [...a,...b])
  const snapshot = {room:{id:'room',kind:'direct'}, members:[{id:'bot',kind:'bot',ownerActorId:'me'}]}
  const row = time => ({createdAt:new Date(time).toISOString(), seq:String(time)})
  const boundary = Promise.withResolvers()
  let pages = 0
  const chat = Object.assign(new Chat(), {me:{actor:{id:'me'}}, navigation:0, current:()=>true,
    clearPanels(){}, notify(){}, acceptSummary(){}, invalidateRead(){}, fullRead(){}, keepLoaded(){}, settle(){}, coalesce:(_,fn)=>fn(),
    api:{cachedClearBoundary:()=>100,companionClearBoundary: id => {assert.equal(id,'bot');return boundary.promise}},
    history:{cached: async () => null, page: async () => ({snapshot,before:'older',messages: ++pages === 1 ? [row(102)] : [row(101),row(100)]})}})
  await chat.open('room')
  await chat.loadOlder()
  await chat.loadOlder()
  assert.equal(pages,2)
  assert.deepEqual(chat.timelineMessages().map(m=>m.seq),['102','101'])
  assert.equal(chat.page.before,null)
  boundary.resolve(101)
  await boundary.promise
  assert.deepEqual(chat.timelineMessages().map(m=>m.seq),['102'])
  chat.api.cachedClearBoundary=()=>101
  await chat.open('room')
  assert.deepEqual(chat.timelineMessages(),[])
  assert.equal(chat.page.before,null)
})

test('the open sheet ignores count changes and drops late results after a tab change or dismissal', async () => {
  const sheet = source('components/chat/ChatReactions')
  const methods = sheet.slice(sheet.indexOf('  aboutToAppear()'), sheet.indexOf('  @Builder\n  member('))
  const Sheet = Function(stripTypeScriptTypes('class Sheet {' + methods + '}') + ';return Sheet')()
  const requests = []
  const view = Object.assign(new Sheet(), {
    messageId: 'one', reactions: [{ emoji: '👍', count: 1 }, { emoji: '❤️', count: 2 }],
    generation: 0, selection: '', emoji: '👍',
    load: (emoji, current) => new Promise(resolve => requests.push({ emoji, current, resolve }))
  })
  view.aboutToAppear()
  view.reactions[0] = { emoji: '👍', count: 2, me: true }
  view.syncSelection()
  assert.equal(requests.length, 1)
  view.emoji = '❤️'
  view.syncSelection()
  requests[1].resolve(['second'])
  await Promise.resolve()
  requests[0].resolve(['stale'])
  await Promise.resolve()
  assert.deepEqual(view.rows, ['second'])
  view.messageId = 'two'
  view.syncSelection()
  view.aboutToDisappear()
  assert.equal(requests[2].current(), false)
  requests[2].resolve(['closed'])
  await Promise.resolve()
  assert.deepEqual(view.rows, [])
})

test('status appearance changes neither the header height nor the title position', () => {
  const layout = source('pages/TaskSplitLayout');
  const titleSpace = layout.slice(layout.indexOf('export class TaskHeaderTitleSpace'), layout.indexOf('let readingVisitSequence'));
  const header = source('pages/TaskCenteredHeader');
  const production = header.slice(header.indexOf('  private leadingSize'), header.indexOf('  build()'));
  const create = Function('UI_SPACE_INLINE', 'UI_FONT_CAPTION', 'getSystemFontSizeScale', stripTypeScriptTypes(titleSpace.replace('export ', '') +
    'class Header { ' + production + '}') + '; return new Header()');
  const exercise = (status, titleWidth, scale = 1) => {
    const bar = Object.assign(create(8, '12fp', () => scale), {gap: 4, titleText: 'Cindy', statusText: status ? '正在同步' : ''});
    const boxes = [[44, 44], [titleWidth, 28], [84, 44]];
    if (status) boxes.push([200, 70]);
    const measured = [], positions = [];
    const children = boxes.map(([width, height], index) => ({
      measure({maxWidth, maxHeight}) { return measured[index] = {width: Math.min(width, maxWidth), height: Math.min(height, maxHeight)}; },
      layout(position) { positions[index] = position; },
    }));
    const size = bar.onMeasureSize({}, children, {maxWidth: 360, maxHeight: 80, minHeight: 44});
    bar.onPlaceChildren({}, children, {});
    return {size, measured, positions, spokenTitle: bar.spokenTitle()};
  };
  for (const [titleWidth, scale, statusWidth] of [[86, 1, 37], [88, 1, 36], [90, 1, 0], [86, 1.5, 0], [260, 1, 0]]) {
    const plain = exercise(false, titleWidth, scale), withStatus = exercise(true, titleWidth, scale);
    assert.deepEqual(withStatus.positions.slice(0, 3), plain.positions);
    assert.deepEqual(withStatus.size, plain.size);
    assert.equal(withStatus.measured[1].width, plain.measured[1].width);
    assert.equal(withStatus.measured[3].width, statusWidth);
    if (statusWidth === 0) assert.equal(withStatus.measured[3].height, 0);
    assert.equal(withStatus.spokenTitle, 'Cindy · 正在同步');
  }
});
